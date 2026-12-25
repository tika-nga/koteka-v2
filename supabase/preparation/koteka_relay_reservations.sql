-- PREPARATION ONLY. Requires annonces lifecycle columns. No real relay,
-- address, staff, reservation, payment or production data is seeded.
begin;

create schema koteka_relay_private;
revoke all on schema koteka_relay_private from public, anon, authenticated;
grant usage on schema koteka_relay_private to authenticated;

create table koteka_relay_private.relay_points (
  id uuid primary key default gen_random_uuid(),
  label text not null check (length(btrim(label)) between 1 and 120),
  commune text not null check (length(btrim(commune)) between 1 and 120),
  private_address text,
  is_active boolean not null default false,
  check (not is_active or nullif(btrim(private_address), '') is not null)
);

create table koteka_relay_private.staff (
  user_id uuid not null references auth.users(id) on delete cascade,
  relay_id uuid not null references koteka_relay_private.relay_points(id),
  primary key (user_id, relay_id)
);

create table koteka_relay_private.reservations (
  id uuid primary key default gen_random_uuid(),
  request_key uuid not null,
  listing_id bigint not null check (listing_id > 0),
  buyer_id uuid references auth.users(id) on delete set null,
  seller_id uuid references auth.users(id) on delete set null,
  relay_id uuid not null references koteka_relay_private.relay_points(id),
  price_cdf bigint not null check (price_cdf > 0),
  status text not null default 'requested' check (
    status in ('requested','accepted','scheduled','completed','cancelled','rejected','disputed')
  ),
  scheduled_for timestamptz,
  buyer_confirmed_at timestamptz,
  seller_confirmed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (buyer_id, request_key),
  check (buyer_id is distinct from seller_id or buyer_id is null),
  check (status not in ('scheduled','completed') or scheduled_for is not null),
  check (status <> 'completed' or
    (buyer_confirmed_at is not null and seller_confirmed_at is not null))
);

-- One open request per buyer/listing, one accepted booking per listing.
-- Pending alternatives may be declined/cancelled; payment is NOT collected.
create unique index relay_one_pending_per_buyer
  on koteka_relay_private.reservations (buyer_id, listing_id)
  where status in ('requested','accepted','scheduled','disputed');
create unique index relay_one_accepted_per_listing
  on koteka_relay_private.reservations (listing_id)
  where status in ('accepted','scheduled','disputed','completed');
create index relay_reservations_buyer on koteka_relay_private.reservations (buyer_id, created_at desc);
create index relay_reservations_seller on koteka_relay_private.reservations (seller_id, created_at desc);
create index relay_reservations_staff on koteka_relay_private.reservations (relay_id, created_at desc);

alter table koteka_relay_private.relay_points enable row level security;
alter table koteka_relay_private.staff enable row level security;
alter table koteka_relay_private.reservations enable row level security;
revoke all on all tables in schema koteka_relay_private from public, anon, authenticated;
-- No direct table policy or grant. All access is through scoped functions.

create function koteka_relay_private.actor() returns uuid
language plpgsql stable security invoker set search_path = '' as $$
declare u uuid := auth.uid();
begin
  if u is null or coalesce(auth.jwt()->>'is_anonymous','false') = 'true' then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  return u;
end;
$$;

-- Prevent blocked or suspended accounts from initiating or advancing pickups.
create function koteka_relay_private.participants_allowed(a uuid,b uuid)
returns boolean language sql stable security definer set search_path='' as $$
  select a is not null and b is not null
   and not exists(select 1 from public.koteka_user_blocks x
      where (x.blocker_id=a and x.blocked_id=b) or (x.blocker_id=b and x.blocked_id=a))
   and not exists(select 1 from koteka_moderation.suspensions s
      where s.user_id in(a,b) and (s.until_at is null or s.until_at>now()))
$$;

-- An active relay also requires at least one authorized, non-suspended agent.
create function koteka_relay_private.staff_available(p_id uuid)
returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from koteka_relay_private.staff s
    where s.relay_id=p_id and koteka_relay_private.participants_allowed(s.user_id,s.user_id))
$$;

-- Private SECURITY DEFINER functions deliberately mediate table access.
-- Each uses a validated authenticated identity, fixed search_path and no dynamic SQL.
create function koteka_relay_private.available_relays() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not koteka_relay_private.participants_allowed(koteka_relay_private.actor(),koteka_relay_private.actor()) then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id',p.id,'label',p.label,'commune',p.commune) order by p.label)
    from koteka_relay_private.relay_points p where p.is_active and koteka_relay_private.staff_available(p.id)
  ),'[]'::jsonb);
end;
$$;

create function koteka_relay_private.request_cash_pickup(
  p_listing_id bigint, p_relay_id uuid, p_request_key uuid
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  u uuid := koteka_relay_private.actor();
  listing public.annonces%rowtype;
  r koteka_relay_private.reservations%rowtype;
  price_text text;
begin
  if p_listing_id is null or p_relay_id is null or p_request_key is null then
    raise exception 'Invalid request' using errcode='22023';
  end if;
  select * into r from koteka_relay_private.reservations
    where buyer_id=u and request_key=p_request_key;
  if found then
    if r.listing_id<>p_listing_id or r.relay_id<>p_relay_id then
      raise exception 'Request key reused' using errcode='22023';
    end if;
    return to_jsonb(r)-'request_key';
  end if;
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
  insert into koteka_relay_private.reservations
      (request_key,listing_id,buyer_id,seller_id,relay_id,price_cdf)
    values (p_request_key,p_listing_id,u,listing.user_id,p_relay_id,price_text::bigint)
    on conflict (buyer_id,request_key) do nothing returning * into r;
  if not found then
    select * into strict r from koteka_relay_private.reservations
      where buyer_id=u and request_key=p_request_key;
    if r.listing_id<>p_listing_id or r.relay_id<>p_relay_id then
      raise exception 'Request key reused' using errcode='22023';
    end if;
  end if;
  return to_jsonb(r)-'request_key';
end;
$$;

create function koteka_relay_private.list_reservations(p_limit integer, p_offset integer)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u uuid := koteka_relay_private.actor();
begin
  return coalesce((
    select jsonb_agg(x.row_data order by x.created_at desc,x.id)
    from (
      select to_jsonb(r)-'request_key' as row_data,r.created_at,r.id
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

create function koteka_relay_private.perform_action(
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
    if not seller or r.status<>'requested' or r.buyer_id is null then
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
    update koteka_relay_private.reservations set status='accepted',updated_at=now()
      where id=r.id returning * into r;
  when 'reject' then
    if not seller or r.status<>'requested' then
      raise exception 'Action not allowed' using errcode='42501';
    end if;
    update koteka_relay_private.reservations set status='rejected',updated_at=now()
      where id=r.id returning * into r;
  when 'schedule' then
    if not agent or buyer or seller or r.status<>'accepted' or
      r.buyer_id is null or r.seller_id is null or p_slot is null or
      p_slot<=now() or not exists(select 1 from koteka_relay_private.relay_points p
        where p.id=r.relay_id and p.is_active) then
      raise exception 'Action not allowed' using errcode='42501';
    end if;
    update koteka_relay_private.reservations
      set status='scheduled',scheduled_for=p_slot,updated_at=now()
      where id=r.id returning * into r;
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

create function koteka_relay_private.relay_address(p_reservation_id uuid)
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
      and r.status in ('accepted','scheduled')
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

-- Revoke default execute grants and selectively grant only reviewed functions.
revoke all on all functions in schema koteka_relay_private from public, anon, authenticated;
grant execute on function
  koteka_relay_private.available_relays(),
  koteka_relay_private.request_cash_pickup(bigint,uuid,uuid),
  koteka_relay_private.list_reservations(integer,integer),
  koteka_relay_private.perform_action(uuid,text,timestamptz),
  koteka_relay_private.relay_address(uuid)
to authenticated;

-- Public RPCs are invokers only; implementation and tables remain in the
-- non-exposed schema. The caller cannot use these wrappers to escalate.
create function public.koteka_available_relays() returns jsonb
language sql stable security invoker set search_path = '' as $$
  select koteka_relay_private.available_relays()
$$;
create function public.koteka_request_cash_pickup(
  p_listing_id bigint,p_relay_id uuid,p_request_key uuid
) returns jsonb language sql security invoker set search_path = '' as $$
  select koteka_relay_private.request_cash_pickup(p_listing_id,p_relay_id,p_request_key)
$$;
create function public.koteka_list_relay_reservations(p_limit integer default 50,p_offset integer default 0)
returns jsonb language sql stable security invoker set search_path = '' as $$
  select koteka_relay_private.list_reservations(p_limit,p_offset)
$$;
create function public.koteka_relay_action(
  p_reservation_id uuid,p_action text,p_slot timestamptz default null
) returns jsonb language sql security invoker set search_path = '' as $$
  select koteka_relay_private.perform_action(p_reservation_id,p_action,p_slot)
$$;
create function public.koteka_relay_address(p_reservation_id uuid) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select koteka_relay_private.relay_address(p_reservation_id)
$$;
revoke all on function
  public.koteka_available_relays(),
  public.koteka_request_cash_pickup(bigint,uuid,uuid),
  public.koteka_list_relay_reservations(integer,integer),
  public.koteka_relay_action(uuid,text,timestamptz),
  public.koteka_relay_address(uuid)
from public, anon, authenticated;
grant execute on function
  public.koteka_available_relays(),
  public.koteka_request_cash_pickup(bigint,uuid,uuid),
  public.koteka_list_relay_reservations(integer,integer),
  public.koteka_relay_action(uuid,text,timestamptz),
  public.koteka_relay_address(uuid)
to authenticated;
commit;
