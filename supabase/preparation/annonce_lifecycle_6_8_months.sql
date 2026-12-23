-- CANDIDAT DE PREPARATION. Appliquer après les migrations de conservation
-- des conversations et des 30 jours d'archive, et après validation du client.
-- Aucun Cron, aucun envoi WhatsApp et aucune suppression ne sont activés ici.
begin;
create table koteka_moderation.annonce_lifetime_rules (
  family text primary key,
  months integer not null check (months between 6 and 8)
);
alter table koteka_moderation.annonce_lifetime_rules enable row level security;
revoke all on koteka_moderation.annonce_lifetime_rules from public,anon,authenticated;
-- Répartition proposée, à confirmer avant mise en production.
insert into koteka_moderation.annonce_lifetime_rules(family,months) values
 ('Électronique',6),('Autres',6),('Instruments',7),('Électroménager',7),
 ('Maison / Ndaku',7),('Véhicules',8),('Matériel chantier',8),('Prestations de services',8);

create function koteka_moderation.annonce_deadline(p_family text,p_start timestamptz)
returns timestamptz language sql stable set search_path=''
as $$
  select ((p_start at time zone 'UTC')+
    make_interval(months => coalesce((select months
      from koteka_moderation.annonce_lifetime_rules
      where family=p_family),6))) at time zone 'UTC'
$$;
revoke all on function koteka_moderation.annonce_deadline(text,timestamptz) from public,anon,authenticated;

-- Le client ne décide jamais de la date de publication ni de l'échéance.
-- Accès privilégié limité au calcul d'une durée dans la table privée.
create or replace function public.koteka_set_expiration()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
  new.created_at:=now();
  new.renewed_at:=null;
  new.renewal_count:=0;
  new.expires_at:=koteka_moderation.annonce_deadline(new.family,new.created_at);
  return new;
end
$$;
revoke all on function public.koteka_set_expiration() from public,anon,authenticated;
drop trigger if exists trg_koteka_set_expiration on public.annonces;
create trigger trg_koteka_set_expiration before insert on public.annonces
for each row execute function public.koteka_set_expiration();

-- Si quelques annonces existent encore au déploiement, recalculer leur échéance
-- à partir de la dernière publication/du dernier renouvellement. Ce script
-- n'effectue aucune suppression. Les annonces de test sont nettoyées séparément.
update public.annonces set expires_at=koteka_moderation.annonce_deadline(family,coalesce(renewed_at,created_at));
alter table public.annonces alter column expires_at set not null;
create index koteka_annonce_expiration_idx on public.annonces(expires_at);

-- Garder la signature RPC utilisée par Flutter. Un renouvellement gratuit
-- dans les 7 derniers jours ajoute la durée à la date d'expiration actuelle,
-- afin de ne pas perdre les jours restants. Jamais après expiration.
create or replace function public.renew_annonce(p_annonce_id bigint)
returns void language plpgsql security definer set search_path=''
as $$
declare a public.annonces%rowtype; uid uuid:=auth.uid(); t timestamptz:=clock_timestamp();
begin
  if uid is null or koteka_moderation.suspended(uid) then
    raise exception 'Non autorisé' using errcode='42501';
  end if;
  select * into a from public.annonces where id=p_annonce_id for update;
  if not found or a.user_id is distinct from uid then
    raise exception 'Non autorisé' using errcode='42501';
  end if;
  t:=clock_timestamp();
  if not a.is_active or koteka_moderation.ad_hidden(a.id) then
    raise exception 'Annonce indisponible' using errcode='42501';
  end if;
  if a.expires_at<=t or a.expires_at>t+interval '168 hours' then
    raise exception 'Renouvellement possible uniquement pendant les 7 derniers jours' using errcode='22023';
  end if;
  update public.annonces set renewed_at=t,
    expires_at=koteka_moderation.annonce_deadline(a.family,a.expires_at),
    renewal_count=renewal_count+1,price_drop_count=0,last_price_drop_at=null
  where id=a.id;
end
$$;
revoke all on function public.renew_annonce(bigint) from public,anon,authenticated;
grant execute on function public.renew_annonce(bigint) to authenticated;

-- Un utilisateur ne voit que ses propres notifications. Le propriétaire
-- peut voir l'état de sa propre annonce expirée si elle est retenue pour
-- signalement ; les autres visiteurs ne peuvent plus la consulter.
create policy koteka_hide_expired_annonces on public.annonces
as restrictive for select to anon,authenticated
using (expires_at>now() or user_id=(select auth.uid()));

create table public.koteka_annonce_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  annonce_id bigint not null,
  title text not null,
  kind text not null check (kind in ('renewal_due','expired')),
  expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  unique (annonce_id,expires_at,kind)
);
alter table public.koteka_annonce_notifications enable row level security;
revoke all on public.koteka_annonce_notifications from public,anon,authenticated;
grant select on public.koteka_annonce_notifications to authenticated;
create policy koteka_own_annonce_notice on public.koteka_annonce_notifications for select
to authenticated using (user_id=(select auth.uid()) and not koteka_moderation.suspended((select auth.uid())));
create index koteka_annonce_notice_owner_idx on public.koteka_annonce_notifications(user_id,created_at desc);

-- File privée d'attente WhatsApp. Ne contient ni numéro ni jeton.
-- Le futur worker doit obtenir le numéro vérifié et le consentement au moment
-- de l'envoi. AUCUN envoi réseau par cette migration.
create table koteka_moderation.annonce_whatsapp_outbox (
  event_id uuid primary key references public.koteka_annonce_notifications(id) on delete cascade,
  state text not null default 'pending_setup' check (state in ('pending_setup','queued','sending','sent','failed','no_consent')),
  created_at timestamptz not null default now()
);
alter table koteka_moderation.annonce_whatsapp_outbox enable row level security;
revoke all on koteka_moderation.annonce_whatsapp_outbox from public,anon,authenticated;

-- Candidats au nettoyage Storage par API uniquement. Ne pas supprimer
-- automatiquement une URL sans valider le projet, le bucket, le chemin
-- de propriétaire, l'objet et l'absence de référence restante.
create table koteka_moderation.annonce_expired_photo_candidates (
  annonce_id bigint not null, owner_id uuid not null, photo_url text not null,
  created_at timestamptz not null default now(),
  primary key (annonce_id,photo_url),
  check (octet_length(photo_url)<=1500)
);
alter table koteka_moderation.annonce_expired_photo_candidates enable row level security;
revoke all on koteka_moderation.annonce_expired_photo_candidates from public,anon,authenticated;

create function koteka_moderation.process_annonce_lifecycle(p_now timestamptz default now())
returns jsonb language plpgsql set search_path=''
as $$
declare a public.annonces%rowtype; notice uuid; reminders integer:=0;
  expired integer:=0; removed integer:=0; held integer:=0;
begin
  -- Sécurité : ne jamais activer l'effacement avant ON DELETE SET NULL
  -- et le délai des conversations. Préserver la migration déjà préparée.
  if not exists(select 1 from pg_constraint where conrelid='public.conversations'::regclass
    and confrelid='public.annonces'::regclass and contype='f' and confdeltype='n')
     or not exists(select 1 from pg_trigger where tgrelid='public.conversations'::regclass
       and tgname='koteka_stamp_annonce_archive' and tgenabled in ('O','A')) then
    raise exception 'Conservation des conversations non activée';
  end if;
  -- Rappel unique par période; les relances Cron ne dupliquent pas le message.
  for a in select l.* from public.annonces l
    where l.user_id is not null and l.is_active and l.expires_at>p_now
      and l.expires_at<=p_now+interval '168 hours'
      and not koteka_moderation.ad_hidden(l.id)
      and not koteka_moderation.suspended(l.user_id)
      and not exists(select 1 from public.koteka_annonce_notifications n
        where n.annonce_id=l.id and n.expires_at=l.expires_at and n.kind='renewal_due')
    order by l.expires_at,l.id limit 100 for update of l skip locked
  loop
    insert into public.koteka_annonce_notifications(user_id,annonce_id,title,kind,expires_at)
    values(a.user_id,a.id,left(coalesce(nullif(a.title,''),'Annonce'),120),'renewal_due',a.expires_at)
    on conflict (annonce_id,expires_at,kind) do nothing;
    if found then reminders:=reminders+1; end if;
  end loop;
  -- Bloquer la modification des références de signalement pendant le lot.
  lock table public.koteka_reports in share mode;
  for a in select l.* from public.annonces l
    where l.user_id is not null and l.expires_at<=p_now
      and (l.is_active or not exists(select 1 from public.koteka_annonce_notifications n
        where n.annonce_id=l.id and n.expires_at=l.expires_at and n.kind='expired')
        or not exists(select 1 from public.koteka_reports r
          where r.annonce_id=l.id and r.retention_purged_at is null))
    order by l.expires_at,l.id limit 100 for update of l skip locked
  loop
    notice:=null;
    insert into public.koteka_annonce_notifications(user_id,annonce_id,title,kind,expires_at)
    values(a.user_id,a.id,left(coalesce(nullif(a.title,''),'Annonce'),120),'expired',a.expires_at)
    on conflict (annonce_id,expires_at,kind) do nothing returning id into notice;
    if notice is not null then
      expired:=expired+1;
      insert into koteka_moderation.annonce_whatsapp_outbox(event_id) values(notice);
    end if;
    if exists(select 1 from public.koteka_reports r where r.annonce_id=a.id and r.retention_purged_at is null) then
      update public.annonces set is_active=false where id=a.id and is_active;
      held:=held+1;
    else
      insert into koteka_moderation.annonce_expired_photo_candidates(annonce_id,owner_id,photo_url)
      select a.id,a.user_id,u from (select distinct unnest(
        coalesce(a.photo_urls,'{}'::text[])||array[a."imageUrl",a."ImageUrl"]) as u) q
      where u is not null and octet_length(u) between 1 and 1500
      on conflict do nothing;
      delete from public.annonces where id=a.id;
      if found then removed:=removed+1; end if;
    end if;
  end loop;
  return jsonb_build_object('reminders',reminders,'expired',expired,'removed',removed,'held_for_report',held);
end
$$;
revoke all on function koteka_moderation.process_annonce_lifecycle(timestamptz) from public,anon,authenticated;
commit;

-- ACTIVER séparément après test de bout en bout et accord de mise en service :
-- select cron.schedule('koteka-annonce-lifecycle','*/10 * * * *',
--   'select koteka_moderation.process_annonce_lifecycle()');
