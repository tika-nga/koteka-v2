-- Apply only after relay reservation, cash fee and calendar preparation.
-- No actual location, staff or personal identifiers in this public repository.
begin;
alter table koteka_relay_private.relay_points
 add column buyer_fee_cdf integer not null default 3000 check(buyer_fee_cdf between 0 and 1000000),
 add column seller_fee_cdf integer not null default 3000 check(seller_fee_cdf between 0 and 1000000);
alter table koteka_relay_private.reservations
 drop constraint reservations_buyer_fee_cdf_check,
 drop constraint reservations_seller_fee_cdf_check,
 alter column buyer_fee_cdf drop default,
 alter column seller_fee_cdf drop default,
 add column booked_slot_minutes integer not null default 30,
 add column buyer_cash_received_cdf integer,
 add column seller_cash_received_cdf integer,
 add column closed_by uuid references auth.users(id) on delete set null,
 add constraint buyer_cash_valid check(buyer_cash_received_cdf between 0 and buyer_fee_cdf),
 add constraint seller_cash_valid check(seller_cash_received_cdf between 0 and seller_fee_cdf),
 drop constraint reservations_status_check,
 add constraint reservations_status_check check(status in ('requested','accepted','scheduled','completed','cancelled','rejected','disputed','attended','no_show')),
 add constraint reservations_buyer_fee_cdf_check check(buyer_fee_cdf between 0 and 1000000),
 add constraint reservations_seller_fee_cdf_check check(seller_fee_cdf between 0 and 1000000);
create table koteka_relay_private.admins(
 user_id uuid primary key references auth.users(id) on delete cascade
);
create table koteka_relay_private.settings_audit(
 id uuid primary key default gen_random_uuid(),
 actor_id uuid references auth.users(id) on delete set null,
 relay_id uuid not null references koteka_relay_private.relay_points(id),
 previous jsonb, updated jsonb not null, created_at timestamptz not null default now()
);
alter table koteka_relay_private.admins enable row level security;
alter table koteka_relay_private.settings_audit enable row level security;
revoke all on koteka_relay_private.admins,koteka_relay_private.settings_audit from public,anon,authenticated;
create function koteka_relay_private.is_admin() returns boolean language plpgsql stable security definer set search_path='' as $$
declare u uuid:=koteka_relay_private.actor();
begin
 return koteka_relay_private.participants_allowed(u,u) and exists(select 1 from koteka_relay_private.admins a where a.user_id=u);
end $$;
create function koteka_relay_private.admin_points() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not koteka_relay_private.is_admin() then raise exception 'Forbidden' using errcode='42501';end if;
 return coalesce((select jsonb_agg(to_jsonb(p) order by p.label) from koteka_relay_private.relay_points p),'[]'::jsonb);
end $$;
create function koteka_relay_private.admin_save_point(p_id uuid,p_settings jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=koteka_relay_private.actor(); old_row koteka_relay_private.relay_points%rowtype; new_row koteka_relay_private.relay_points%rowtype;
begin
 if not koteka_relay_private.is_admin() then raise exception 'Forbidden' using errcode='42501';end if;
 select * into old_row from koteka_relay_private.relay_points where id=p_id for update;
 if not found then raise exception 'Unknown relay' using errcode='22023';end if;
 new_row:=jsonb_populate_record(old_row,p_settings);
 -- No changes to the immutable ID. Keep already confirmed appointments valid.
 if new_row.id is distinct from old_row.id then raise exception 'Immutable ID' using errcode='22023';end if;
 if exists(select 1 from koteka_relay_private.reservations r where r.relay_id=p_id and r.status in ('requested','scheduled','disputed') and r.scheduled_for>now()) and
   (new_row.opens_at,new_row.closes_at,new_row.slot_minutes,new_row.open_days,new_row.private_address,new_row.is_active) is distinct from
   (old_row.opens_at,old_row.closes_at,old_row.slot_minutes,old_row.open_days,old_row.private_address,old_row.is_active) then
   raise exception 'Future reservations must be handled before changing hours/address/status' using errcode='22023';
 end if;
 if new_row.is_active and not koteka_relay_private.staff_available(p_id) then raise exception 'Assign a staff member first' using errcode='22023';end if;
 update koteka_relay_private.relay_points set label=new_row.label,commune=new_row.commune,private_address=new_row.private_address,
 is_active=new_row.is_active,opens_at=new_row.opens_at,closes_at=new_row.closes_at,slot_minutes=new_row.slot_minutes,
 open_days=new_row.open_days,buyer_fee_cdf=new_row.buyer_fee_cdf,seller_fee_cdf=new_row.seller_fee_cdf where id=p_id returning * into new_row;
 insert into koteka_relay_private.settings_audit(actor_id,relay_id,previous,updated) values(u,p_id,to_jsonb(old_row),to_jsonb(new_row));
 return to_jsonb(new_row);
end $$;
create or replace function koteka_relay_private.available_relays() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not koteka_relay_private.participants_allowed(koteka_relay_private.actor(),koteka_relay_private.actor()) then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id',p.id,'label',p.label,'commune',p.commune,
      'buyer_fee_cdf',p.buyer_fee_cdf,'seller_fee_cdf',p.seller_fee_cdf,'calendar_enabled',true,'opens_at',p.opens_at,'closes_at',p.closes_at,'slot_minutes',p.slot_minutes,'open_days',p.open_days) order by p.label)
    from koteka_relay_private.relay_points p
    where p.is_active and koteka_relay_private.staff_available(p.id)
  ),'[]'::jsonb);
end;
$$;


create function koteka_relay_private.request_quoted_pickup(
  p_listing_id bigint, p_relay_id uuid, p_request_key uuid, p_slot timestamptz, p_buyer_fee integer, p_seller_fee integer
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  u uuid := koteka_relay_private.actor();
  listing public.annonces%rowtype;
  r koteka_relay_private.reservations%rowtype;
  price_text text;
  point koteka_relay_private.relay_points%rowtype;
begin
  if p_listing_id is null or p_relay_id is null or p_request_key is null or p_slot is null then
    raise exception 'Invalid request' using errcode='22023';
  end if;
  select * into r from koteka_relay_private.reservations
    where buyer_id=u and request_key=p_request_key;
  if found then
    if r.listing_id<>p_listing_id or r.relay_id<>p_relay_id or r.scheduled_for is distinct from p_slot or r.buyer_fee_cdf is distinct from p_buyer_fee or r.seller_fee_cdf is distinct from p_seller_fee then
      raise exception 'Request key reused' using errcode='22023';
    end if;
    return to_jsonb(r)-'request_key';
  end if;
  -- Serialize slot reservations for this relay; the UI is only advisory.
  select * into point from koteka_relay_private.relay_points where id=p_relay_id for update;
  if not found then raise exception 'Relay unavailable' using errcode='22023'; end if;
  -- Recheck after the lock for retries of the same network request.
  select * into r from koteka_relay_private.reservations where buyer_id=u and request_key=p_request_key;
  if found then
    if r.listing_id<>p_listing_id or r.relay_id<>p_relay_id or r.scheduled_for is distinct from p_slot or r.buyer_fee_cdf is distinct from p_buyer_fee or r.seller_fee_cdf is distinct from p_seller_fee then
      raise exception 'Request key reused' using errcode='22023'; end if;
    return to_jsonb(r)-'request_key';
  end if;
  if point.buyer_fee_cdf is distinct from p_buyer_fee or point.seller_fee_cdf is distinct from p_seller_fee then raise exception 'Tarif modifié, actualisez' using errcode='22023'; end if;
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
      (request_key,listing_id,buyer_id,seller_id,relay_id,price_cdf,scheduled_for,request_expires_at,buyer_fee_cdf,seller_fee_cdf,booked_slot_minutes)
    values (p_request_key,p_listing_id,u,listing.user_id,p_relay_id,price_text::bigint,p_slot,least(now()+interval '24 hours',p_slot),p_buyer_fee,p_seller_fee,point.slot_minutes)
    on conflict (buyer_id,request_key) do nothing returning * into r;
  if not found then
    select * into strict r from koteka_relay_private.reservations
      where buyer_id=u and request_key=p_request_key;
    if r.listing_id<>p_listing_id or r.relay_id<>p_relay_id or r.scheduled_for is distinct from p_slot or r.buyer_fee_cdf is distinct from p_buyer_fee or r.seller_fee_cdf is distinct from p_seller_fee then
      raise exception 'Request key reused' using errcode='22023';
    end if;
  end if;
  return to_jsonb(r)-'request_key';
end;
$$;


-- Close outdated client entry points: a quote must match the server.
revoke all on function public.koteka_request_cash_pickup(bigint,uuid,uuid,timestamptz),koteka_relay_private.request_cash_pickup(bigint,uuid,uuid,timestamptz) from public,anon,authenticated;
revoke all on function koteka_relay_private.is_admin(),koteka_relay_private.admin_points(),koteka_relay_private.admin_save_point(uuid,jsonb),koteka_relay_private.request_quoted_pickup(bigint,uuid,uuid,timestamptz,integer,integer) from public,anon,authenticated;
grant execute on function koteka_relay_private.is_admin(),koteka_relay_private.admin_points(),koteka_relay_private.admin_save_point(uuid,jsonb),koteka_relay_private.request_quoted_pickup(bigint,uuid,uuid,timestamptz,integer,integer) to authenticated;
create function public.koteka_relay_is_admin() returns boolean language sql stable security invoker set search_path='' as $$select koteka_relay_private.is_admin()$$;
create function public.koteka_admin_relay_points() returns jsonb language sql stable security invoker set search_path='' as $$select koteka_relay_private.admin_points()$$;
create function public.koteka_admin_save_relay(p_id uuid,p_settings jsonb) returns jsonb language sql security invoker set search_path='' as $$select koteka_relay_private.admin_save_point(p_id,p_settings)$$;
create function public.koteka_request_quoted_pickup(p_listing_id bigint,p_relay_id uuid,p_request_key uuid,p_slot timestamptz,p_buyer_fee integer,p_seller_fee integer) returns jsonb language sql security invoker set search_path='' as $$select koteka_relay_private.request_quoted_pickup(p_listing_id,p_relay_id,p_request_key,p_slot,p_buyer_fee,p_seller_fee)$$;
revoke all on function public.koteka_relay_is_admin(),public.koteka_admin_relay_points(),public.koteka_admin_save_relay(uuid,jsonb),public.koteka_request_quoted_pickup(bigint,uuid,uuid,timestamptz,integer,integer) from public,anon,authenticated;
grant execute on function public.koteka_relay_is_admin(),public.koteka_admin_relay_points(),public.koteka_admin_save_relay(uuid,jsonb),public.koteka_request_quoted_pickup(bigint,uuid,uuid,timestamptz,integer,integer) to authenticated;
alter table koteka_relay_private.notifications drop constraint notifications_kind_check, add constraint notifications_kind_check check(kind in ('requested','scheduled','cancelled','rejected','disputed','completed','attended','no_show'));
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
  if p_action in ('accept','schedule','confirm_buyer','confirm_seller','complete','close_without_sale','close_no_show') and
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
    -- Staff attest receipt of both service fees; the price is paid directly to seller.
    update koteka_relay_private.reservations set status='completed',buyer_cash_received_cdf=buyer_fee_cdf,seller_cash_received_cdf=seller_fee_cdf,closed_by=u,updated_at=now()
      where id=r.id returning * into r;
  when 'close_without_sale' then
    if not agent or buyer or seller or r.status<>'scheduled' or r.scheduled_for>now() then
      raise exception 'Action not allowed' using errcode='42501';
    end if;
    -- Staff attest that both people attended and both fees were actually received.
    update koteka_relay_private.reservations set status='attended',buyer_cash_received_cdf=buyer_fee_cdf,seller_cash_received_cdf=seller_fee_cdf,closed_by=u,updated_at=now() where id=r.id returning * into r;
  when 'close_no_show' then
    if not agent or buyer or seller or r.status<>'scheduled' or r.scheduled_for+make_interval(mins=>r.booked_slot_minutes)>now() then
      raise exception 'Action not allowed' using errcode='42501';
    end if;
    update koteka_relay_private.reservations set status='no_show',buyer_cash_received_cdf=0,seller_cash_received_cdf=0,closed_by=u,updated_at=now() where id=r.id returning * into r;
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


create or replace function koteka_relay_private.notify_booking() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if (tg_op='UPDATE' and old.status=new.status) or new.status not in ('requested','scheduled','cancelled','rejected','disputed','completed','attended','no_show') then return new; end if;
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

commit;
