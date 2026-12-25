-- Buyer proposes a slot, seller confirms. Pilot: Monday-Saturday,
-- 08:30–18:00 Kinshasa, one appointment per 30-minute slot.
-- No actual location, staff or accounts are seeded.
begin;
do $guard$ begin
  if exists(select 1 from koteka_relay_private.reservations) then
    raise exception 'Review existing bookings before calendar migration';
  end if;
end $guard$;
alter table koteka_relay_private.relay_points
  add column opens_at time not null default '08:30',
  add column closes_at time not null default '18:00',
  add column slot_minutes integer not null default 30 check(slot_minutes in (15,30,60)),
  add column open_days smallint[] not null default array[1,2,3,4,5,6]::smallint[]
    check(cardinality(open_days)>0 and open_days <@ array[1,2,3,4,5,6,7]::smallint[]),
  add constraint relay_open_hours_valid check(closes_at>opens_at and extract(epoch from closes_at-opens_at)>=slot_minutes*60);
alter table koteka_relay_private.reservations add column request_expires_at timestamptz;
create index relay_booking_slot_lookup on koteka_relay_private.reservations(relay_id,scheduled_for,status);
create function koteka_relay_private.slot_in_hours(p_relay_id uuid,p_slot timestamptz)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from koteka_relay_private.relay_points p
   where p.id=p_relay_id and p.is_active and koteka_relay_private.staff_available(p.id)
     and extract(isodow from p_slot at time zone 'Africa/Kinshasa')::smallint=any(p.open_days)
     and (p_slot at time zone 'Africa/Kinshasa')::time>=p.opens_at
     and (p_slot at time zone 'Africa/Kinshasa')::time + make_interval(mins=>p.slot_minutes)<=p.closes_at
     and mod(extract(epoch from ((p_slot at time zone 'Africa/Kinshasa')::time-p.opens_at)),p.slot_minutes*60)=0)
$$;
create function koteka_relay_private.open_slots(p_relay_id uuid,p_day date)
returns table(slot timestamptz) language sql stable security definer set search_path='' as $$
 select t.slot from koteka_relay_private.relay_points p
 cross join lateral generate_series(
   (p_day+p.opens_at) at time zone 'Africa/Kinshasa',
   ((p_day+p.closes_at) at time zone 'Africa/Kinshasa')-make_interval(mins=>p.slot_minutes),
   make_interval(mins=>p.slot_minutes)
 ) t(slot)
 where p.id=p_relay_id and p.is_active and koteka_relay_private.staff_available(p.id)
   and p_day between (now() at time zone 'Africa/Kinshasa')::date and (now() at time zone 'Africa/Kinshasa')::date+30
   and extract(isodow from p_day)::smallint=any(p.open_days)
   and t.slot>=now()+interval '30 minutes'
   and not exists(select 1 from koteka_relay_private.reservations r where r.relay_id=p.id
     and r.scheduled_for=t.slot and (r.status in ('scheduled','disputed')
       or (r.status='requested' and r.request_expires_at>now())))
 order by t.slot
$$;
create function koteka_relay_private.calendar_slots(p_relay_id uuid,p_day date)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare u uuid:=koteka_relay_private.actor();
begin
 if not koteka_relay_private.participants_allowed(u,u) then return '[]'::jsonb;end if;
 return coalesce((select jsonb_agg(jsonb_build_object('slot',t.slot) order by t.slot)
   from koteka_relay_private.open_slots(p_relay_id,p_day) t),'[]'::jsonb);
end $$;

create or replace function koteka_relay_private.available_relays() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not koteka_relay_private.participants_allowed(koteka_relay_private.actor(),koteka_relay_private.actor()) then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id',p.id,'label',p.label,'commune',p.commune,
      'buyer_fee_cdf',2000,'seller_fee_cdf',2000,'calendar_enabled',true,'opens_at',p.opens_at,'closes_at',p.closes_at,'slot_minutes',p.slot_minutes,'open_days',p.open_days) order by p.label)
    from koteka_relay_private.relay_points p
    where p.is_active and koteka_relay_private.staff_available(p.id)
  ),'[]'::jsonb);
end;
$$;

create function koteka_relay_private.request_cash_pickup(
  p_listing_id bigint, p_relay_id uuid, p_request_key uuid, p_slot timestamptz
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  u uuid := koteka_relay_private.actor();
  listing public.annonces%rowtype;
  r koteka_relay_private.reservations%rowtype;
  price_text text;
begin
  if p_listing_id is null or p_relay_id is null or p_request_key is null or p_slot is null then
    raise exception 'Invalid request' using errcode='22023';
  end if;
  select * into r from koteka_relay_private.reservations
    where buyer_id=u and request_key=p_request_key;
  if found then
    if r.listing_id<>p_listing_id or r.relay_id<>p_relay_id or r.scheduled_for is distinct from p_slot then
      raise exception 'Request key reused' using errcode='22023';
    end if;
    return to_jsonb(r)-'request_key';
  end if;
  -- Serialize slot reservations for this relay; the UI is only advisory.
  perform 1 from koteka_relay_private.relay_points where id=p_relay_id for update;
  if not found then raise exception 'Relay unavailable' using errcode='22023'; end if;
  -- Recheck after the lock for retries of the same network request.
  select * into r from koteka_relay_private.reservations where buyer_id=u and request_key=p_request_key;
  if found then
    if r.listing_id<>p_listing_id or r.relay_id<>p_relay_id or r.scheduled_for is distinct from p_slot then
      raise exception 'Request key reused' using errcode='22023'; end if;
    return to_jsonb(r)-'request_key';
  end if;
  update koteka_relay_private.reservations set status='cancelled',updated_at=now()
    where buyer_id=u and status='requested' and request_expires_at<=now();
  if (select count(*) from koteka_relay_private.reservations where buyer_id=u and status in ('requested','scheduled'))>=3 then
    raise exception 'Too many open bookings' using errcode='22023'; end if;
  select * into listing from public.annonces a where a.id=p_listing_id for share;
  if not found or listing.user_id is null or listing.user_id=u or
     not coalesce(listing.is_active,false) or not koteka_relay_private.participants_allowed(u,listing.user_id) or listing.expires_at is null or
     listing.expires_at <= now() or nullif(btrim(listing.family),'') is null or
     lower(btrim(listing.family)) in ('prestations de services','immobilier') then
    raise exception 'Listing unavailable' using errcode='22023';
  end if;
  if exists (select 1 from koteka_relay_private.reservations r0
    where r0.listing_id=p_listing_id and r0.status='completed') then
    raise exception 'Listing already exchanged' using errcode='22023';
  end if;
  price_text := btrim(listing.price::text);
  if price_text is null or price_text !~ '^[0-9]{1,14}$' then
    raise exception 'Invalid listing price' using errcode='22023';
  end if;
  if price_text::bigint <= 0 then
    raise exception 'Invalid listing price' using errcode='22023';
  end if;
  if not exists (select 1 from koteka_relay_private.relay_points p
    where p.id=p_relay_id and p.is_active and koteka_relay_private.staff_available(p.id)) then
    raise exception 'Relay unavailable' using errcode='22023';
  end if;
  if not exists(select 1 from koteka_relay_private.open_slots(p_relay_id,(p_slot at time zone 'Africa/Kinshasa')::date) t where t.slot=p_slot) then
    raise exception 'Time slot unavailable' using errcode='22023';
  end if;
  insert into koteka_relay_private.reservations
      (request_key,listing_id,buyer_id,seller_id,relay_id,price_cdf,scheduled_for,request_expires_at)
    values (p_request_key,p_listing_id,u,listing.user_id,p_relay_id,price_text::bigint,p_slot,least(now()+interval '24 hours',p_slot))
    on conflict (buyer_id,request_key) do nothing returning * into r;
  if not found then
    select * into strict r from koteka_relay_private.reservations
      where buyer_id=u and request_key=p_request_key;
    if r.listing_id<>p_listing_id or r.relay_id<>p_relay_id or r.scheduled_for is distinct from p_slot then
      raise exception 'Request key reused' using errcode='22023';
    end if;
  end if;
  return to_jsonb(r)-'request_key';
end;
$$;

create or replace function koteka_relay_private.list_reservations(p_limit integer, p_offset integer)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u uuid := koteka_relay_private.actor();
begin
  return coalesce((
    select jsonb_agg(x.row_data order by x.created_at desc,x.id)
    from (
      select (to_jsonb(r)-'request_key') || case when r.status='requested' and r.request_expires_at<=now() then jsonb_build_object('status','expired') else '{}'::jsonb end as row_data,r.created_at,r.id
      from koteka_relay_private.reservations r
      where r.buyer_id=u or r.seller_id=u or exists (
        select 1 from koteka_relay_private.staff s
        where s.user_id=u and s.relay_id=r.relay_id)
      order by r.created_at desc,r.id
      limit least(100,greatest(1,coalesce(p_limit,50)))
      offset greatest(0,coalesce(p_offset,0))
    ) x
  ),'[]'::jsonb);
end;
$$;

create or replace function koteka_relay_private.perform_action(
  p_reservation_id uuid, p_action text, p_slot timestamptz
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  u uuid := koteka_relay_private.actor();
  r koteka_relay_private.reservations%rowtype;
  listing public.annonces%rowtype;
  agent boolean;
  buyer boolean;
  seller boolean;
begin
  select * into r from koteka_relay_private.reservations
    where id=p_reservation_id for update;
  if not found then
    raise exception 'Reservation unavailable' using errcode='42501';
  end if;
  buyer := coalesce(r.buyer_id=u,false);
  seller := coalesce(r.seller_id=u,false);
  agent := exists(select 1 from koteka_relay_private.staff s
    where s.user_id=u and s.relay_id=r.relay_id);
  if not (buyer or seller or agent) then
    raise exception 'Reservation unavailable' using errcode='42501';
  end if;
  if p_action in ('accept','schedule','confirm_buyer','confirm_seller','complete') and
     (not koteka_relay_private.participants_allowed(r.buyer_id,r.seller_id) or
      not koteka_relay_private.participants_allowed(u,u)) then
    raise exception 'Action not allowed' using errcode='42501';
  end if;
  -- Agents cannot impersonate buyer/seller, and neither party can
  -- self-authorize as an agent. Roles stay assigned by a trusted administrator.
  case p_action
  when 'accept' then
    if not seller or r.status<>'requested' or r.buyer_id is null or r.scheduled_for is null or r.request_expires_at is null or r.request_expires_at<=now() or r.scheduled_for<=now() or not koteka_relay_private.slot_in_hours(r.relay_id,r.scheduled_for) then
      raise exception 'Action not allowed' using errcode='42501';
    end if;
    select * into listing from public.annonces a where a.id=r.listing_id for share;
    if not found or listing.user_id is distinct from r.seller_id or
       not coalesce(listing.is_active,false) or listing.expires_at is null or
       listing.expires_at<=now() or
       lower(btrim(coalesce(listing.family,''))) in ('prestations de services','immobilier') or
       (case when btrim(listing.price::text) ~ '^[0-9]{1,14}$'
         then btrim(listing.price::text)::bigint is distinct from r.price_cdf
         else true end) then
      raise exception 'Listing changed' using errcode='22023';
    end if;
    update koteka_relay_private.reservations set status='scheduled',updated_at=now()
      where id=r.id returning * into r;
  when 'reject' then
    if not seller or r.status<>'requested' then
      raise exception 'Action not allowed' using errcode='42501';
    end if;
    update koteka_relay_private.reservations set status='rejected',updated_at=now()
      where id=r.id returning * into r;
  when 'schedule' then
    raise exception 'Seller must confirm the proposed slot' using errcode='42501';
  when 'confirm_buyer' then
    if not buyer or r.status<>'scheduled' or r.scheduled_for>now() then
      raise exception 'Action not allowed' using errcode='42501';
    end if;
    update koteka_relay_private.reservations
      set buyer_confirmed_at=coalesce(buyer_confirmed_at,now()),updated_at=now()
      where id=r.id returning * into r;
  when 'confirm_seller' then
    if not seller or r.status<>'scheduled' or r.scheduled_for>now() then
      raise exception 'Action not allowed' using errcode='42501';
    end if;
    update koteka_relay_private.reservations
      set seller_confirmed_at=coalesce(seller_confirmed_at,now()),updated_at=now()
      where id=r.id returning * into r;
  when 'complete' then
    if not agent or buyer or seller or r.status<>'scheduled' or
       r.buyer_confirmed_at is null or r.seller_confirmed_at is null then
      raise exception 'Action not allowed' using errcode='42501';
    end if;
    -- This records handoff attestations, NOT verified receipt of money.
    update koteka_relay_private.reservations set status='completed',updated_at=now()
      where id=r.id returning * into r;
  when 'cancel' then
    if r.status not in ('requested','accepted','scheduled') or
       r.buyer_confirmed_at is not null or r.seller_confirmed_at is not null then
      raise exception 'Action not allowed' using errcode='42501';
    end if;
    update koteka_relay_private.reservations set status='cancelled',updated_at=now()
      where id=r.id returning * into r;
  when 'dispute' then
    if not (buyer or seller) or r.status<>'scheduled' then
      raise exception 'Action not allowed' using errcode='42501';
    end if;
    update koteka_relay_private.reservations set status='disputed',updated_at=now()
      where id=r.id returning * into r;
  else
    raise exception 'Unknown action' using errcode='22023';
  end case;
  return to_jsonb(r)-'request_key';
end;
$$;

create or replace function koteka_relay_private.relay_address(p_reservation_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  u uuid := koteka_relay_private.actor();
  value jsonb;
begin
  -- Exact address is only returned for an accepted/scheduled relay pickup to
  -- a participant or assigned staff. Never expose it in the generic list.
  select jsonb_build_object('label',p.label,'commune',p.commune,'address',p.private_address)
    into value
    from koteka_relay_private.reservations r
    join koteka_relay_private.relay_points p on p.id=r.relay_id
    where r.id=p_reservation_id and p.is_active
      and r.status='scheduled'
      and koteka_relay_private.participants_allowed(r.buyer_id,r.seller_id)
      and koteka_relay_private.participants_allowed(u,u)
      and r.buyer_id is not null and r.seller_id is not null
      and (r.buyer_id=u or r.seller_id=u or exists (
        select 1 from koteka_relay_private.staff s
        where s.user_id=u and s.relay_id=r.relay_id));
  if value is null then
    raise exception 'Address unavailable' using errcode='42501';
  end if;
  return value;
end;
$$;

-- Persistent, private in-app messages for the buyer, seller and assigned staff.
create table koteka_relay_private.notifications(
 id uuid primary key default gen_random_uuid(),
 recipient_id uuid not null references auth.users(id) on delete cascade,
 reservation_id uuid not null references koteka_relay_private.reservations(id) on delete cascade,
 listing_id bigint not null,
 kind text not null check(kind in ('requested','scheduled','cancelled','rejected','disputed','completed')),
 appointment_at timestamptz,
 created_at timestamptz not null default now(),
 read_at timestamptz,
 unique(recipient_id,reservation_id,kind)
);
alter table koteka_relay_private.notifications enable row level security;
revoke all on koteka_relay_private.notifications from public,anon,authenticated;
create index relay_notification_recipient on koteka_relay_private.notifications(recipient_id,created_at desc);
create function koteka_relay_private.notify_booking() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if (tg_op='UPDATE' and old.status=new.status) or new.status not in ('requested','scheduled','cancelled','rejected','disputed','completed') then return new; end if;
 insert into koteka_relay_private.notifications(recipient_id,reservation_id,listing_id,kind,appointment_at)
 select distinct recipient,new.id,new.listing_id,new.status,new.scheduled_for
 from (
   select new.seller_id as recipient
   union select new.buyer_id where new.status<>'requested'
   union select user_id from koteka_relay_private.staff where relay_id=new.relay_id
 ) recipients
 where recipient is not null
 on conflict(recipient_id,reservation_id,kind) do nothing;
 return new;
end $$;
create trigger relay_notify_booking after insert or update of status on koteka_relay_private.reservations
 for each row execute function koteka_relay_private.notify_booking();
create function koteka_relay_private.list_notifications()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare u uuid:=koteka_relay_private.actor();
begin
 return coalesce((select jsonb_agg(to_jsonb(n)-'recipient_id' order by n.created_at desc)
 from (select * from koteka_relay_private.notifications where recipient_id=u order by created_at desc limit 50) n),'[]'::jsonb);
end $$;
create function koteka_relay_private.mark_notification(p_id uuid) returns boolean
language plpgsql security definer set search_path='' as $$
declare u uuid:=koteka_relay_private.actor();
begin
 update koteka_relay_private.notifications set read_at=coalesce(read_at,now()) where id=p_id and recipient_id=u;
 return found;
end $$;

-- Old no-calendar request must be unusable, even for an older app.
revoke all on function public.koteka_request_cash_pickup(bigint,uuid,uuid),
 koteka_relay_private.request_cash_pickup(bigint,uuid,uuid) from public,anon,authenticated;
revoke all on function koteka_relay_private.slot_in_hours(uuid,timestamptz),
 koteka_relay_private.open_slots(uuid,date),koteka_relay_private.calendar_slots(uuid,date),
 koteka_relay_private.request_cash_pickup(bigint,uuid,uuid,timestamptz),
 koteka_relay_private.notify_booking(),koteka_relay_private.list_notifications(),
 koteka_relay_private.mark_notification(uuid) from public,anon,authenticated;
grant execute on function koteka_relay_private.calendar_slots(uuid,date),
 koteka_relay_private.request_cash_pickup(bigint,uuid,uuid,timestamptz),
 koteka_relay_private.list_notifications(),koteka_relay_private.mark_notification(uuid) to authenticated;
create function public.koteka_relay_slots(p_relay_id uuid,p_day date) returns jsonb
language sql stable security invoker set search_path='' as $$ select koteka_relay_private.calendar_slots(p_relay_id,p_day) $$;
create function public.koteka_request_cash_pickup(p_listing_id bigint,p_relay_id uuid,p_request_key uuid,p_slot timestamptz) returns jsonb
language sql security invoker set search_path='' as $$ select koteka_relay_private.request_cash_pickup(p_listing_id,p_relay_id,p_request_key,p_slot) $$;
create function public.koteka_relay_notifications() returns jsonb
language sql stable security invoker set search_path='' as $$ select koteka_relay_private.list_notifications() $$;
create function public.koteka_relay_mark_notification(p_id uuid) returns boolean
language sql security invoker set search_path='' as $$ select koteka_relay_private.mark_notification(p_id) $$;
revoke all on function public.koteka_relay_slots(uuid,date),public.koteka_request_cash_pickup(bigint,uuid,uuid,timestamptz),
 public.koteka_relay_notifications(),public.koteka_relay_mark_notification(uuid) from public,anon,authenticated;
grant execute on function public.koteka_relay_slots(uuid,date),public.koteka_request_cash_pickup(bigint,uuid,uuid,timestamptz),
 public.koteka_relay_notifications(),public.koteka_relay_mark_notification(uuid) to authenticated;
commit;
