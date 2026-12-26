-- Préparation : appliquer uniquement après preserve_conversations_on_account_deletion.sql.
-- Ne pas activer la purge en production avant validation du client et des tests.
-- Le délai démarre lorsque l'annonce est supprimée (FK ON DELETE SET NULL),
-- jamais lors de la seule suppression d'un compte et jamais à la dernière activité.
begin;
alter table public.conversations add column annonce_archive_until timestamptz;
-- Date originale inconnue pour une ancienne annonce déjà détachée : accorder
-- 30 jours entiers à partir de la migration, plutôt que supprimer prématurément.
update public.conversations set annonce_archive_until=now()+interval '720 hours'
where annonce_id is null;
alter table public.conversations add constraint koteka_annonce_archive_deadline
check ((annonce_id is null)=(annonce_archive_until is not null));

create function koteka_moderation.stamp_annonce_archive()
returns trigger language plpgsql set search_path=''
as $function$
begin
  if tg_op='INSERT' then
    new.annonce_archive_until := case when new.annonce_id is null
      then clock_timestamp()+interval '720 hours' else null end;
  elsif old.annonce_id is not null and new.annonce_id is null then
    new.annonce_archive_until:=clock_timestamp()+interval '720 hours';
  elsif new.annonce_id is not null then
    new.annonce_archive_until:=null;
  else
    new.annonce_archive_until:=old.annonce_archive_until;
  end if;
  return new;
end
$function$;
revoke all on function koteka_moderation.stamp_annonce_archive() from public,anon,authenticated;
create trigger koteka_stamp_annonce_archive
before insert or update of annonce_id on public.conversations
for each row execute function koteka_moderation.stamp_annonce_archive();

create index koteka_annonce_archive_until_idx
on public.conversations (annonce_archive_until)
where annonce_id is null;

-- Plus d'accès client après le délai, même lorsque des preuves sont encore
-- indispensables à un signalement. Les politiques existantes restent en place.
create policy koteka_annonce_archive_visible on public.conversations
as restrictive for select to authenticated
using (annonce_archive_until is null or annonce_archive_until>now());

-- La règle de visibilité des messages dépend également de la conversation.
-- Le contrôle explicite du serveur protège en plus les accès directs.
create or replace function koteka_moderation.guard_open_conversation_message()
returns trigger language plpgsql security definer set search_path=''
as $function$
declare buyer uuid; seller uuid; deadline timestamptz;
begin
  select c.buyer_id,c.seller_id,c.annonce_archive_until into buyer,seller,deadline
  from public.conversations c where c.id=new.conversation_id for update;
  if not found or buyer is null or seller is null
     or (deadline is not null and deadline<=clock_timestamp())
     or new.sender_id is null or new.sender_id not in (buyer,seller)
     or koteka_moderation.suspended(buyer) or koteka_moderation.suspended(seller)
     or (auth.uid() is not null and auth.uid()<>new.sender_id) then
    raise exception 'Conversation fermée ou indisponible' using errcode='42501';
  end if;
  return new;
end
$function$;
revoke all on function koteka_moderation.guard_open_conversation_message() from public,anon,authenticated;

-- Exécution privilégiée uniquement par le propriétaire/ordonnanceur SQL.
-- Pas de RPC public et aucun effacement des comptes ou annonces.
-- p_now est utile aux tests isolés et n'est jamais fourni par le client.
create function koteka_moderation.purge_expired_annonce_conversations(p_now timestamptz default now())
returns integer language plpgsql set search_path=''
as $function$
declare deleted_count integer;
begin
  -- Empêcher la modification concurrente des signalements durant ce petit lot.
  lock table public.koteka_reports in share mode;
  with eligible as (
    select c.id from public.conversations c
    where c.annonce_id is null and c.annonce_archive_until<=p_now
      and not exists (
        select 1 from public.messages m join public.koteka_reports r on r.message_id=m.id
        where m.conversation_id=c.id and r.retention_purged_at is null
      )
    order by c.annonce_archive_until,c.id
    limit 200 for update of c skip locked
  )
  delete from public.conversations c using eligible e where c.id=e.id;
  get diagnostics deleted_count=row_count;
  return deleted_count;
end
$function$;
revoke all on function koteka_moderation.purge_expired_annonce_conversations(timestamptz) from public,anon,authenticated;
commit;

-- Activation séparée uniquement après validation et autorisation de mise en service.
-- Exemple : select cron.schedule('koteka-annonce-conversation-retention','15 * * * *',
--   'select koteka_moderation.purge_expired_annonce_conversations()');
