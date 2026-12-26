-- Pilot: separate cash service fee, 2,000 CDF each, payable on site.
-- Apply after koteka_relay_reservations.sql, before activating a real relay.
begin;
alter table koteka_relay_private.reservations
 add column buyer_fee_cdf integer not null default 2000 check (buyer_fee_cdf=2000),
 add column seller_fee_cdf integer not null default 2000 check (seller_fee_cdf=2000);
-- Existing request function inserts into explicit price fields and returns
-- the row, so the fee amounts are retained with every booking. No fee is
-- charged, collected, or confirmed by this database migration.
create or replace function koteka_relay_private.available_relays() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not koteka_relay_private.participants_allowed(koteka_relay_private.actor(),koteka_relay_private.actor()) then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id',p.id,'label',p.label,'commune',p.commune,
      'buyer_fee_cdf',2000,'seller_fee_cdf',2000) order by p.label)
    from koteka_relay_private.relay_points p
    where p.is_active and koteka_relay_private.staff_available(p.id)
  ),'[]'::jsonb);
end;
$$;
-- Preserve the existing restricted execution grant; no new public functions.
commit;
