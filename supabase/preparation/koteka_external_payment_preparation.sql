-- Financial preparation only. No public payment API, no provider and no real money.
-- All writes are server-only. Never call these routines from a mobile client.
begin;
create table koteka_relay_private.external_bookings(
 id uuid primary key default gen_random_uuid(),
 buyer_id uuid not null references auth.users(id),
 seller_id uuid not null references auth.users(id),
 accepted_at timestamptz not null default now(),
 scheduled_for timestamptz not null,
 payment_deadline timestamptz not null,
 buyer_fee_cdf integer not null check(buyer_fee_cdf>0),
 seller_fee_cdf integer not null check(seller_fee_cdf>0),
 status text not null default 'pending' check(status in ('pending','confirmed','cancelled')),
 check(buyer_id<>seller_id),
 check(payment_deadline>accepted_at and payment_deadline<=scheduled_for and payment_deadline<=accepted_at+interval '24 hours')
);
create table koteka_relay_private.external_payments(
 id uuid primary key default gen_random_uuid(),
 booking_id uuid not null references koteka_relay_private.external_bookings(id),
 user_id uuid not null references auth.users(id),
 amount_cdf integer not null check(amount_cdf>0),
 source text not null check(source in ('provider','credit')),
 reference text not null unique check(length(reference) between 1 and 200),
 status text not null check(status in ('pending','earned','credited')),
 created_at timestamptz not null default now()
);
create unique index external_one_paid_participant on koteka_relay_private.external_payments(booking_id,user_id) where status in ('pending','earned');
create table koteka_relay_private.external_credit_ledger(
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id),
 payment_id uuid not null references koteka_relay_private.external_payments(id),
 kind text not null check(kind in ('credit','use')),
 amount_cdf integer not null check(amount_cdf<>0),
 created_at timestamptz not null default now(),
 unique(payment_id,kind),
 check((kind='credit' and amount_cdf>0) or (kind='use' and amount_cdf<0))
);
alter table koteka_relay_private.external_bookings enable row level security;
alter table koteka_relay_private.external_payments enable row level security;
alter table koteka_relay_private.external_credit_ledger enable row level security;
revoke all on koteka_relay_private.external_bookings,koteka_relay_private.external_payments,koteka_relay_private.external_credit_ledger from public,anon,authenticated;
create index external_credit_balance on koteka_relay_private.external_credit_ledger(user_id);
create index external_pending_deadline on koteka_relay_private.external_bookings(payment_deadline) where status='pending';
-- All bookings in this preparation are created by trusted server code after
-- double acceptance, with the schedule boundary calculated on the server.
create function koteka_relay_private.external_create(p_buyer uuid,p_seller uuid,p_schedule timestamptz,p_buyer_fee integer default 2000,p_seller_fee integer default 2000) returns uuid
language plpgsql security invoker set search_path='' as $$
declare at_time timestamptz:=clock_timestamp(); rid uuid;
begin
 if p_schedule is null or p_schedule<=at_time then raise exception 'Past appointment' using errcode='22023';end if;
 if not koteka_relay_private.participants_allowed(p_buyer,p_seller) then raise exception 'Participant not allowed' using errcode='42501';end if;
 insert into koteka_relay_private.external_bookings(buyer_id,seller_id,accepted_at,scheduled_for,payment_deadline,buyer_fee_cdf,seller_fee_cdf)
 values(p_buyer,p_seller,at_time,p_schedule,least(p_schedule,at_time+interval '24 hours'),p_buyer_fee,p_seller_fee) returning id into rid;
 return rid;
end $$;
create function koteka_relay_private.external_expire(p_booking uuid) returns text
language plpgsql security invoker set search_path='' as $$
declare b koteka_relay_private.external_bookings%rowtype;
begin
 select * into strict b from koteka_relay_private.external_bookings where id=p_booking for update;
 if b.status='pending' and b.payment_deadline<=clock_timestamp() then
   -- Lock accounts consistently before touching credit balances.
   perform 1 from auth.users where id in (b.buyer_id,b.seller_id) order by id for update;
   update koteka_relay_private.external_bookings set status='cancelled' where id=b.id;
   with credited as (update koteka_relay_private.external_payments set status='credited' where booking_id=b.id and status='pending' returning *)
   insert into koteka_relay_private.external_credit_ledger(user_id,payment_id,kind,amount_cdf)
     select user_id,id,'credit',amount_cdf from credited;
   return 'cancelled';
 end if;
 return b.status;
end $$;
create function koteka_relay_private.external_record(p_booking uuid,p_user uuid,p_reference text,p_amount integer,p_source text) returns text
language plpgsql security invoker set search_path='' as $$
declare b koteka_relay_private.external_bookings%rowtype; p koteka_relay_private.external_payments%rowtype; fee integer; state text; balance bigint;
begin
 -- Serialize all events for a booking, including deadline expiration.
 perform koteka_relay_private.external_expire(p_booking);
 select * into strict b from koteka_relay_private.external_bookings where id=p_booking for update;
 if p_user=b.buyer_id then fee:=b.buyer_fee_cdf; elsif p_user=b.seller_id then fee:=b.seller_fee_cdf; else raise exception 'Wrong participant' using errcode='42501';end if;
 if p_amount is distinct from fee or p_source not in ('provider','credit') or p_source is null then raise exception 'Invalid payment' using errcode='22023';end if;
 select * into p from koteka_relay_private.external_payments where reference=p_reference;
 if found then
   if (p.booking_id,p.user_id,p.amount_cdf,p.source) is distinct from (p_booking,p_user,p_amount,p_source) then raise exception 'Reference reused' using errcode='22023';end if;
   return b.status;
 end if;
 perform 1 from auth.users where id in (b.buyer_id,b.seller_id) order by id for update;
 -- Check deadline again after waiting for account locks.
 perform koteka_relay_private.external_expire(p_booking);
 select * into strict b from koteka_relay_private.external_bookings where id=p_booking for update;
 state:=case when b.status<>'pending' or exists(select 1 from koteka_relay_private.external_payments where booking_id=b.id and user_id=p_user and status in ('pending','earned')) then 'credited' else 'pending' end;
 if p_source='credit' then
   if state<>'pending' then raise exception 'Booking not payable' using errcode='22023';end if;
   select coalesce(sum(amount_cdf),0) into balance from koteka_relay_private.external_credit_ledger where user_id=p_user;
   if balance<fee then raise exception 'Insufficient credit' using errcode='22023';end if;
 end if;
 insert into koteka_relay_private.external_payments(booking_id,user_id,amount_cdf,source,reference,status) values(b.id,p_user,p_amount,p_source,p_reference,state) returning * into p;
 if p_source='credit' then insert into koteka_relay_private.external_credit_ledger(user_id,payment_id,kind,amount_cdf) values(p_user,p.id,'use',-fee);end if;
 if state='credited' then insert into koteka_relay_private.external_credit_ledger(user_id,payment_id,kind,amount_cdf) values(p_user,p.id,'credit',fee);end if;
 if b.status='pending' and (select count(*) from koteka_relay_private.external_payments where booking_id=b.id and status='pending')=2 then
   update koteka_relay_private.external_bookings set status='confirmed' where id=b.id;
   update koteka_relay_private.external_payments set status='earned' where booking_id=b.id and status='pending';
   return 'confirmed';
 end if;
 return b.status;
end $$;
-- These are NOT client-facing RPCs. The future verified provider adapter must
-- handle unmatched/wrong amounts, reconciliation, refunds and callback auth.
revoke all on function koteka_relay_private.external_create(uuid,uuid,timestamptz,integer,integer),koteka_relay_private.external_expire(uuid),koteka_relay_private.external_record(uuid,uuid,text,integer,text) from public,anon,authenticated;
commit;
