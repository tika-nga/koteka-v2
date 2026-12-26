-- Server notification queue; no SMS, WhatsApp or Firebase send is activated.
begin;
create table public.user_devices(
 user_id uuid not null references auth.users(id) on delete cascade,
 token text not null unique check(length(token) between 20 and 4096),
 platform text not null check(platform in ('android','ios')),
 updated_at timestamptz not null default now(),
 primary key(user_id,token)
);
alter table public.user_devices enable row level security;
revoke all on public.user_devices from public,anon,authenticated;
grant select,insert,update,delete on public.user_devices to authenticated;
create policy koteka_device_owner on public.user_devices for all to authenticated
 using(user_id=(select auth.uid()) and coalesce(auth.jwt()->>'is_anonymous','false')<>'true')
 with check(user_id=(select auth.uid()) and coalesce(auth.jwt()->>'is_anonymous','false')<>'true');
-- Explicit registration transfers an opaque token on a shared device at login.
-- No token enumeration, no public sender endpoint or phone number.
create function koteka_relay_private.register_device(p_token text,p_platform text) returns boolean
language plpgsql security definer set search_path='' as $$
declare u uuid:=koteka_relay_private.actor();
begin
 if not koteka_relay_private.participants_allowed(u,u) then raise exception 'Forbidden' using errcode='42501';end if;
 insert into public.user_devices(user_id,token,platform) values(u,p_token,p_platform)
 on conflict(token) do update set user_id=excluded.user_id,platform=excluded.platform,updated_at=now();
 return true;
end $$;
revoke all on function koteka_relay_private.register_device(text,text) from public,anon,authenticated;
grant execute on function koteka_relay_private.register_device(text,text) to authenticated;
create function public.koteka_register_device(p_token text,p_platform text) returns boolean
language sql security invoker set search_path='' as $$select koteka_relay_private.register_device(p_token,p_platform)$$;
revoke all on function public.koteka_register_device(text,text) from public,anon,authenticated;
grant execute on function public.koteka_register_device(text,text) to authenticated;
create table koteka_relay_private.push_outbox(
 id uuid primary key default gen_random_uuid(),
 recipient_id uuid not null references auth.users(id) on delete cascade,
 source text not null check(source in ('chat','relay')),
 source_id uuid not null,
 created_at timestamptz not null default now(),
 sent_at timestamptz,
 unique(source,source_id,recipient_id)
);
alter table koteka_relay_private.push_outbox enable row level security;
revoke all on koteka_relay_private.push_outbox from public,anon,authenticated;
create function koteka_relay_private.queue_chat_push() returns trigger
language plpgsql security definer set search_path='' as $$
declare recipient uuid;
begin
 select case when c.buyer_id=new.sender_id then c.seller_id when c.seller_id=new.sender_id then c.buyer_id end into recipient
 from public.conversations c where c.id=new.conversation_id;
 if recipient is not null and recipient<>new.sender_id
    and koteka_relay_private.participants_allowed(new.sender_id,recipient) then
  insert into koteka_relay_private.push_outbox(recipient_id,source,source_id) values(recipient,'chat',new.id) on conflict do nothing;
 end if;
 return new;
end $$;
create function koteka_relay_private.queue_relay_push() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 insert into koteka_relay_private.push_outbox(recipient_id,source,source_id) values(new.recipient_id,'relay',new.id) on conflict do nothing;
 return new;
end $$;
revoke all on function koteka_relay_private.queue_chat_push(),koteka_relay_private.queue_relay_push() from public,anon,authenticated;
create trigger koteka_queue_message_push after insert on public.messages for each row execute function koteka_relay_private.queue_chat_push();
create trigger koteka_queue_relay_push after insert on koteka_relay_private.notifications for each row execute function koteka_relay_private.queue_relay_push();
commit;
