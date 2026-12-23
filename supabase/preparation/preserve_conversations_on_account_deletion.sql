-- Preparation only. Do not apply to production until the compatible app is validated.
-- Existing conversations, text, timestamps and other participant are preserved.
-- Identifying FK references to a permanently deleted participant become NULL.
-- Deleting an associated ad also preserves the conversation.
do $migration$
declare
  item record;
  existing_name text;
  matches integer;
begin
  for item in select * from (values
    ('conversations','buyer_id','auth.users','id','conversations_buyer_id_fkey'),
    ('conversations','seller_id','auth.users','id','conversations_seller_id_fkey'),
    ('conversations','annonce_id','public.annonces','id','conversations_annonce_id_fkey'),
    ('messages','sender_id','auth.users','id','messages_sender_id_fkey')
  ) as t(tab,col,parent,parent_col,new_name)
  loop
    select count(*), min(c.conname) into matches, existing_name
    from pg_constraint c
    join pg_attribute a on a.attrelid=c.conrelid and a.attnum=c.conkey[1]
    join pg_attribute b on b.attrelid=c.confrelid and b.attnum=c.confkey[1]
    where c.conrelid=to_regclass('public.'||item.tab) and c.contype='f'
      and cardinality(c.conkey)=1 and cardinality(c.confkey)=1
      and a.attname=item.col and c.confrelid=to_regclass(item.parent)
      and b.attname=item.parent_col;
    if matches<>1 then raise exception 'Unexpected FK on %.%: %',item.tab,item.col,matches; end if;
    execute format('alter table public.%I drop constraint %I, alter column %I drop not null',item.tab,existing_name,item.col);
    execute format('alter table public.%I add constraint %I foreign key (%I) references %s(%I) on delete set null',item.tab,item.new_name,item.col,item.parent,item.parent_col);
  end loop;
end $migration$;

-- Prevent clients creating their own archived conversations or messages with no sender.
create policy koteka_complete_conversation_insert on public.conversations
as restrictive for insert to authenticated
with check (buyer_id is not null and seller_id is not null and annonce_id is not null);

create policy koteka_open_conversation_message_insert on public.messages
as restrictive for insert to authenticated
with check (sender_id=(select auth.uid()) and exists (
  select 1 from public.conversations c
  where c.id=messages.conversation_id and c.buyer_id is not null and c.seller_id is not null
    and ((select auth.uid())=c.buyer_id or (select auth.uid())=c.seller_id)
));

create policy koteka_open_conversation_message_update on public.messages
as restrictive for update to authenticated
using (exists(select 1 from public.conversations c where c.id=messages.conversation_id
  and c.buyer_id is not null and c.seller_id is not null))
with check (exists(select 1 from public.conversations c where c.id=messages.conversation_id
  and c.buyer_id is not null and c.seller_id is not null));

-- Clients never edit message text or participant references. Reading an active
-- conversation can update only the read receipt. No TRUNCATE/DELETE privileges.
revoke all on public.conversations,public.messages from anon;
revoke all on public.conversations,public.messages from authenticated;
grant select,insert on public.conversations,public.messages to authenticated;
grant update(read_at) on public.messages to authenticated;

-- Serialize message insertion against deletion's FK SET NULL update.
-- Trigger runs with owner privileges solely to lock the row (no direct RPC).
create function koteka_moderation.guard_open_conversation_message()
returns trigger language plpgsql security definer set search_path=''
as $function$
declare
  buyer uuid;
  seller uuid;
begin
  select c.buyer_id,c.seller_id into buyer,seller
  from public.conversations c where c.id=new.conversation_id for update;
  if not found or buyer is null or seller is null
     or new.sender_id is null or new.sender_id not in (buyer,seller)
     or koteka_moderation.suspended(buyer) or koteka_moderation.suspended(seller)
     or (auth.uid() is not null and auth.uid()<>new.sender_id) then
    raise exception 'Conversation fermée ou indisponible' using errcode='42501';
  end if;
  return new;
end $function$;
revoke all on function koteka_moderation.guard_open_conversation_message() from public,anon,authenticated;
create trigger koteka_guard_open_conversation_message
before insert on public.messages for each row
execute function koteka_moderation.guard_open_conversation_message();

-- Existing admin MFA, confirmed request, 24-hour preparation and explicit
-- confirmation remain unchanged. Only conversations/messages stop being
-- deletion blockers; linked ads, reports, files, avatars, friends, blocks
-- remain blocked until their own deletion workflow is validated.
create or replace function koteka_moderation.empty_deletion_blockers(p_uid uuid)
returns text[] language sql stable set search_path=''
as $function$
 select array_remove(array[
  case when exists(select 1 from public.annonces where user_id=p_uid) then 'Annonces' end,
  case when exists(select 1 from public.koteka_reports where reporter_id=p_uid or target_user_id=p_uid) then 'Signalements' end,
  case when exists(select 1 from public.koteka_user_blocks where blocker_id=p_uid or blocked_id=p_uid) then 'Blocages' end,
  case when exists(select 1 from public.users u where (u.id<>p_uid and p_uid::text=any(u.friends)) or (u.id=p_uid and cardinality(u.friends)>0)) then 'Relations' end,
  case when exists(select 1 from storage.objects where owner=p_uid or owner_id=p_uid::text or split_part(name,'/',1)=p_uid::text) or exists(select 1 from storage.buckets where owner=p_uid or owner_id=p_uid::text) then 'Fichiers' end,
  case when exists(select 1 from public.users u where u.id=p_uid and coalesce(nullif(u.avatar_path,''),nullif(u.avatar_url,'')) is not null) then 'Avatar' end
 ],null)
$function$;
