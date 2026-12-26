begin;
do $test$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); d uuid:=gen_random_uuid(); ids uuid[]:=array[gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid()]; now_at timestamptz:=clock_timestamp(); k text:=gen_random_uuid()::text;
begin
 insert into auth.users(id) values(a),(b),(c),(d);
 perform koteka_relay_private.external_create(c,d,now_at+interval '48 hours');
 if not exists(select 1 from koteka_relay_private.external_bookings where buyer_id=c and payment_deadline=accepted_at+interval '24 hours') then raise exception 'Deadline not capped';end if;
 perform koteka_relay_private.external_create(c,d,now_at+interval '2 hours');
 if not exists(select 1 from koteka_relay_private.external_bookings where buyer_id=c and payment_deadline=scheduled_for) then raise exception 'Schedule boundary ignored';end if;
 insert into koteka_relay_private.external_bookings(id,buyer_id,seller_id,accepted_at,scheduled_for,payment_deadline,buyer_fee_cdf,seller_fee_cdf)
 select i,a,b,now_at,now_at+interval '2 hours',now_at+interval '2 hours',2000,2000 from unnest(ids) i;
 if koteka_relay_private.external_record(ids[1],a,k||'1a',2000,'provider')<>'pending' then raise exception 'First payment';end if;
 if koteka_relay_private.external_record(ids[1],b,k||'1b',2000,'provider')<>'confirmed' then raise exception 'Second payment';end if;
 perform koteka_relay_private.external_record(ids[1],b,k||'1b',2000,'provider');
 if (select sum(amount_cdf) from koteka_relay_private.external_payments where booking_id=ids[1] and status='earned')<>4000 then raise exception 'Duplicate revenue';end if;
 perform koteka_relay_private.external_record(ids[2],a,k||'2a',2000,'provider');
 perform koteka_relay_private.external_record(ids[3],b,k||'3b',2000,'provider');
 update koteka_relay_private.external_bookings set accepted_at=now_at-interval '2 hours',payment_deadline=now_at-interval '1 second' where id in(ids[2],ids[3],ids[4]);
 if koteka_relay_private.external_expire(ids[2])<>'cancelled' or koteka_relay_private.external_expire(ids[3])<>'cancelled' or koteka_relay_private.external_expire(ids[4])<>'cancelled' then raise exception 'Expiration failed';end if;
 perform koteka_relay_private.external_expire(ids[2]);
 if (select sum(amount_cdf) from koteka_relay_private.external_credit_ledger where user_id=a)<>2000 or (select sum(amount_cdf) from koteka_relay_private.external_credit_ledger where user_id=b)<>2000 then raise exception 'Credit incorrect';end if;
 if koteka_relay_private.external_record(ids[5],a,k||'5a',2000,'credit')<>'pending' or koteka_relay_private.external_record(ids[5],b,k||'5b',2000,'credit')<>'confirmed' then raise exception 'Credit reuse failed';end if;
 if (select sum(amount_cdf) from koteka_relay_private.external_credit_ledger where user_id in(a,b))<>0 then raise exception 'Credit not consumed';end if;
 perform koteka_relay_private.external_record(ids[4],a,k||'late',2000,'provider');
 if (select sum(amount_cdf) from koteka_relay_private.external_credit_ledger where user_id=a)<>2000 then raise exception 'Late receipt lost';end if;
 execute 'set local role authenticated';
 begin perform koteka_relay_private.external_record(ids[4],a,k||'illegal',2000,'provider');raise exception 'Client can fake a payment';exception when insufficient_privilege then null;end;
 execute 'reset role';
end $test$;
select 'PASS: double payment, single buyer/seller, no payment, expiry, credits, reuse, duplicate and late receipts, client denial' as result;
rollback;
