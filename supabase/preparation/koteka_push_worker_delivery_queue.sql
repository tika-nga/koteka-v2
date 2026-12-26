-- FCM worker preparation. No scheduler, credential or real alert is enabled.
-- Expand fresh, unread events per active Android installation; process bounded leases.
alter table koteka_relay_private.push_outbox add column expanded_at timestamptz;
create table koteka_relay_private.push_delivery (
 id uuid primary key default gen_random_uuid(),
 event_id uuid not null references koteka_relay_private.push_outbox(id) on delete cascade,
 token text not null,
 state text not null default 'waiting' check(state in ('waiting','leased','retry','sent','skipped','failed')),
 attempts integer not null default 0,
 next_attempt_at timestamptz not null default now(),
 lease_token uuid, lease_until timestamptz,
 unique(event_id, token)
);
alter table koteka_relay_private.push_delivery enable row level security;
revoke all on koteka_relay_private.push_delivery from public,anon,authenticated;
create index koteka_push_delivery_queue on koteka_relay_private.push_delivery(state,next_attempt_at);
create function koteka_relay_private.push_event_live(p_id uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from koteka_relay_private.push_outbox o
 where o.id=p_id and o.created_at>now()-interval '30 minutes'
 and koteka_relay_private.participants_allowed(o.recipient_id,o.recipient_id)
 and (
 (o.source='chat' and exists(select 1 from public.messages m join public.conversations c on c.id=m.conversation_id
 where m.id=o.source_id and m.read_at is null and m.sender_id is not null
 and ((c.buyer_id=o.recipient_id and c.seller_id=m.sender_id) or (c.seller_id=o.recipient_id and c.buyer_id=m.sender_id))
 and koteka_relay_private.participants_allowed(m.sender_id,o.recipient_id)))
 or (o.source='relay' and exists(select 1 from koteka_relay_private.notifications n
 where n.id=o.source_id and n.recipient_id=o.recipient_id and n.read_at is null))))
$$;
revoke all on function koteka_relay_private.push_event_live(uuid) from public,anon,authenticated;
create function public.koteka_authorize_push_worker(p_digest text) returns boolean
language sql stable security definer set search_path='' as $$
 select coalesce(p_digest~'^[0-9a-f]{64}$' and exists(select 1 from vault.decrypted_secrets s
 where s.name='koteka_push_worker_secret' and length(s.decrypted_secret)=64
 and encode(sha256(convert_to(s.decrypted_secret,'UTF8')),'hex')=p_digest),false)
$$;
create function public.koteka_claim_push_deliveries() returns jsonb
language plpgsql security definer set search_path='' as $$
declare results jsonb; ev record;
begin
 -- Do not deliver old backlogs or retain delivery tokens indefinitely.
 delete from koteka_relay_private.push_outbox where created_at<now()-interval '24 hours';
 for ev in select o.id,o.recipient_id from koteka_relay_private.push_outbox o
 where o.expanded_at is null and o.created_at>now()-interval '30 minutes'
 order by o.created_at limit 50 for update skip locked loop
  if koteka_relay_private.push_event_live(ev.id) then
   insert into koteka_relay_private.push_delivery(event_id,token)
   select ev.id,d.token from public.user_devices d where d.user_id=ev.recipient_id
      and d.platform='android' and d.updated_at>now()-interval '30 days'
   order by d.updated_at desc limit 10 on conflict do nothing;
  end if;
  update koteka_relay_private.push_outbox set expanded_at=now() where id=ev.id;
 end loop;
 update koteka_relay_private.push_delivery d set state='skipped',lease_token=null,lease_until=null
 where (d.state in ('waiting','retry') or (d.state='leased' and d.lease_until<=now()))
 and (d.attempts>=5 or not koteka_relay_private.push_event_live(d.event_id)
 or not exists(select 1 from koteka_relay_private.push_outbox o join public.user_devices u on u.user_id=o.recipient_id and u.token=d.token
 where o.id=d.event_id and u.platform='android' and u.updated_at>now()-interval '30 days'));
 with chosen as (
 select d.id from koteka_relay_private.push_delivery d
 where (d.state in ('waiting','retry') and d.next_attempt_at<=now() or d.state='leased' and d.lease_until<=now())
 and d.attempts<5 and koteka_relay_private.push_event_live(d.event_id)
 and exists(select 1 from koteka_relay_private.push_outbox o join public.user_devices u on u.user_id=o.recipient_id and u.token=d.token
 where o.id=d.event_id and u.platform='android' and u.updated_at>now()-interval '30 days')
 order by d.next_attempt_at,d.id limit 5 for update skip locked
 ), claimed as (
 update koteka_relay_private.push_delivery d set state='leased',attempts=d.attempts+1,
 lease_token=gen_random_uuid(),lease_until=now()+interval '2 minutes'
 from chosen c where d.id=c.id
 returning d.id,d.event_id,d.token,d.lease_token
 )
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'lease',c.lease_token,'token',c.token,'source',o.source)),'[]'::jsonb)
 into results from claimed c join koteka_relay_private.push_outbox o on o.id=c.event_id;
 return results;
end $$;
create function public.koteka_validate_push_delivery(p_id uuid,p_lease uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from koteka_relay_private.push_delivery d join koteka_relay_private.push_outbox o on o.id=d.event_id
 join public.user_devices u on u.user_id=o.recipient_id and u.token=d.token
 where d.id=p_id and d.state='leased' and d.lease_token=p_lease and d.lease_until>now()
 and u.platform='android' and u.updated_at>now()-interval '30 days' and koteka_relay_private.push_event_live(o.id))
$$;
create function public.koteka_finish_push_delivery(p_id uuid,p_lease uuid,p_outcome text) returns boolean
language plpgsql security definer set search_path='' as $$
declare c koteka_relay_private.push_delivery%rowtype;
begin
 if p_outcome not in ('sent','retry','invalid','skipped','failed') then raise exception 'Invalid outcome';end if;
 select * into c from koteka_relay_private.push_delivery where id=p_id and state='leased' and lease_token=p_lease and lease_until>now() for update;
 if not found then return false;end if;
 if p_outcome='invalid' then
 -- Remove the invalid token only if still assigned to the original recipient.
 delete from public.user_devices u using koteka_relay_private.push_outbox o
 where o.id=c.event_id and u.user_id=o.recipient_id and u.token=c.token;
 end if;
 update koteka_relay_private.push_delivery set
 state=case when p_outcome='invalid' then 'skipped' when p_outcome='retry' and c.attempts>=5 then 'failed' else p_outcome end,
 next_attempt_at=now()+make_interval(mins=>least(15,1<<least(c.attempts,4))),lease_token=null,lease_until=null
 where id=c.id;
 if p_outcome='sent' then
 update koteka_relay_private.push_outbox set sent_at=coalesce(sent_at,now()) where id=c.event_id;
 end if;
 return true;
end $$;
revoke all on function public.koteka_authorize_push_worker(text),public.koteka_claim_push_deliveries(),public.koteka_validate_push_delivery(uuid,uuid),public.koteka_finish_push_delivery(uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.koteka_authorize_push_worker(text),public.koteka_claim_push_deliveries(),public.koteka_validate_push_delivery(uuid,uuid),public.koteka_finish_push_delivery(uuid,uuid,text) to service_role;
