-- Synthetic transaction tests; run in standalone disposable PG17 fixture.
begin;
insert into auth.users(id) values
 ('10000000-0000-0000-0000-000000000001'),
 ('10000000-0000-0000-0000-000000000002'),
 ('10000000-0000-0000-0000-000000000003'),
 ('10000000-0000-0000-0000-000000000004'),
 ('10000000-0000-0000-0000-000000000005');
-- Seller=...001, buyer=...002, other buyer=...003, agent=...004,
-- other relay agent=...005.
insert into public.annonces values
 (11,'10000000-0000-0000-0000-000000000001','20000','Électronique',true,now()+interval '1 month'),
 (12,'10000000-0000-0000-0000-000000000001','20000','Prestations de services',true,now()+interval '1 month'),
 (13,'10000000-0000-0000-0000-000000000001','20000','Maison',true,now()+interval '1 month'),
 (14,'10000000-0000-0000-0000-000000000001','20000','Maison',false,now()+interval '1 month'),
 (15,'10000000-0000-0000-0000-000000000001','20000','Immobilier',true,now()+interval '1 month');
insert into koteka_relay_private.relay_points(id,label,commune,private_address,is_active) values
 ('20000000-0000-0000-0000-000000000001','Relais A fictif','Commune test','ADRESSE FICTIVE A',true),
 ('20000000-0000-0000-0000-000000000002','Relais B fictif','Commune test','ADRESSE FICTIVE B',true),
 ('20000000-0000-0000-0000-000000000003','Relais fermé','Commune test',null,false);
insert into koteka_relay_private.staff values
 ('10000000-0000-0000-0000-000000000004','20000000-0000-0000-0000-000000000001'),
 ('10000000-0000-0000-0000-000000000005','20000000-0000-0000-0000-000000000002');

set local role anon;
do $$ begin
  begin
    perform public.koteka_available_relays();
    raise exception 'Anonymous RPC should fail';
  exception when insufficient_privilege then null; end;
end $$;
reset role;

set local role authenticated;
select set_config('request.jwt.claims','{"sub":"10000000-0000-0000-0000-000000000002","is_anonymous":true}',true);
do $$ begin
  begin
    perform public.koteka_available_relays();
    raise exception 'Anonymous auth session should fail';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claims','{"sub":"10000000-0000-0000-0000-000000000002","is_anonymous":false}',true);
do $$ declare list jsonb; begin
  list:=public.koteka_available_relays();
  if jsonb_array_length(list)<>2 or list::text like '%ADRESSE FICTIVE%' or list->0->>'buyer_fee_cdf'<>'2000' or list->0->>'seller_fee_cdf'<>'2000' then
    raise exception 'Public relay list exposed address or inactive relay';
  end if;
  begin
    perform private_address from koteka_relay_private.relay_points;
    raise exception 'Direct table read should fail';
  exception when insufficient_privilege then null; end;
  begin
    insert into koteka_relay_private.staff values
    ('10000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000001');
    raise exception 'Direct staff escalation should fail';
  exception when insufficient_privilege then null; end;
  begin
    perform public.koteka_request_cash_pickup(12,'20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000012');
    raise exception 'Service purchase should fail';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.koteka_request_cash_pickup(15,'20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000015');
    raise exception 'Real estate must not use relay pickup';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.koteka_request_cash_pickup(14,'20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000014');
    raise exception 'Inactive listing should fail';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.koteka_request_cash_pickup(11,'20000000-0000-0000-0000-000000000003','30000000-0000-0000-0000-000000000013');
    raise exception 'Inactive relay should fail';
  exception when invalid_parameter_value then null; end;
end $$;
-- Blocked users cannot request a pickup, even if they can call the RPC.
reset role;
insert into public.koteka_user_blocks values
 ('10000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000002');
set local role authenticated;
do $$ begin
  begin
    perform public.koteka_request_cash_pickup(11,'20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000021');
    raise exception 'Blocked buyer should fail';
  exception when invalid_parameter_value then null; end;
end $$;
reset role;
-- Remove test block only; this fixture is a disposable database.
delete from public.koteka_user_blocks;
insert into koteka_moderation.suspensions values ('10000000-0000-0000-0000-000000000004',now()+interval '1 hour');
set local role authenticated;
do $$ begin
 if jsonb_array_length(public.koteka_available_relays())<>1 then
   raise exception 'Relay with suspended sole agent must not be offered';
 end if;
end $$;
reset role;
delete from koteka_moderation.suspensions;
set local role authenticated;
-- Idempotency + pending address denied.
do $$ declare r jsonb; r2 jsonb; rid uuid; begin
  r:=public.koteka_request_cash_pickup(11,'20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001');
  r2:=public.koteka_request_cash_pickup(11,'20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001');
  rid:=(r->>'id')::uuid;
  if r<>r2 or r->>'status'<>'requested' or r->>'price_cdf'<>'20000' or r->>'buyer_fee_cdf'<>'2000' or r->>'seller_fee_cdf'<>'2000' then
    raise exception 'Request/idempotency incorrect';
  end if;
  perform set_config('test.reservation',rid::text,true);
  begin
    perform public.koteka_relay_address(rid);
    raise exception 'Address disclosed before acceptance';
  exception when insufficient_privilege then null; end;
  begin
    perform public.koteka_relay_action(rid,'accept');
    raise exception 'Buyer impersonation should fail';
  exception when insufficient_privilege then null; end;
  begin
    perform public.koteka_request_cash_pickup(13,'20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001');
    raise exception 'Request key reuse should fail';
  exception when invalid_parameter_value then null; end;
end $$;

select set_config('request.jwt.claims','{"sub":"10000000-0000-0000-0000-000000000001"}',true);
do $$ begin
  begin
    perform public.koteka_request_cash_pickup(11,'20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000011');
    raise exception 'Own listing should fail';
  exception when invalid_parameter_value then null; end;
  if public.koteka_relay_action(current_setting('test.reservation')::uuid,'accept')->>'status'<>'accepted' then
    raise exception 'Seller acceptance failed';
  end if;
end $$;

select set_config('request.jwt.claims','{"sub":"10000000-0000-0000-0000-000000000003"}',true);
do $$ begin
  if jsonb_array_length(public.koteka_list_relay_reservations())<>0 then
    raise exception 'Outsider received reservation data';
  end if;
  begin
    perform public.koteka_relay_address(current_setting('test.reservation')::uuid);
    raise exception 'Outsider received address';
  exception when insufficient_privilege then null; end;
  begin
    perform public.koteka_relay_action(current_setting('test.reservation')::uuid,'cancel');
    raise exception 'Outsider changed reservation';
  exception when insufficient_privilege then null; end;
end $$;

select set_config('request.jwt.claims','{"sub":"10000000-0000-0000-0000-000000000002"}',true);
do $$ begin
  if public.koteka_relay_address(current_setting('test.reservation')::uuid)->>'address'<>'ADRESSE FICTIVE A' then
    raise exception 'Accepted buyer did not receive correct relay';
  end if;
  if public.koteka_list_relay_reservations()::text like '%ADRESSE FICTIVE%' then
    raise exception 'Generic reservation list exposed address';
  end if;
  begin
    perform public.koteka_relay_action(current_setting('test.reservation')::uuid,'schedule',now()+interval '1 hour');
    raise exception 'Buyer scheduled as agent';
  exception when insufficient_privilege then null; end;
end $$;

select set_config('request.jwt.claims','{"sub":"10000000-0000-0000-0000-000000000005"}',true);
do $$ begin
  begin
    perform public.koteka_relay_action(current_setting('test.reservation')::uuid,'schedule',now()+interval '1 hour');
    raise exception 'Other relay agent scheduled reservation';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claims','{"sub":"10000000-0000-0000-0000-000000000004"}',true);
do $$ begin
  if jsonb_array_length(public.koteka_list_relay_reservations())<>1 then
    raise exception 'Assigned agent could not list reservation';
  end if;
  if public.koteka_relay_action(current_setting('test.reservation')::uuid,'schedule',now()+interval '1 hour')->>'status'<>'scheduled' then
    raise exception 'Agent schedule failed';
  end if;
  begin
    perform public.koteka_relay_action(current_setting('test.reservation')::uuid,'complete');
    raise exception 'Completion without handoff confirmation';
  exception when insufficient_privilege then null; end;
end $$;
-- Test-only time advance, not an exposed operation.
reset role;
update koteka_relay_private.reservations
  set scheduled_for=now()-interval '1 minute'
  where id=current_setting('test.reservation')::uuid;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"10000000-0000-0000-0000-000000000002"}',true);
select public.koteka_relay_action(current_setting('test.reservation')::uuid,'confirm_buyer')->>'status';
select set_config('request.jwt.claims','{"sub":"10000000-0000-0000-0000-000000000001"}',true);
select public.koteka_relay_action(current_setting('test.reservation')::uuid,'confirm_seller')->>'status';
select set_config('request.jwt.claims','{"sub":"10000000-0000-0000-0000-000000000004"}',true);
do $$ begin
  if public.koteka_relay_action(current_setting('test.reservation')::uuid,'complete')->>'status'<>'completed' then
    raise exception 'Completion failed';
  end if;
  begin
    perform public.koteka_relay_address(current_setting('test.reservation')::uuid);
    raise exception 'Address exposed after completion';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claims','{"sub":"10000000-0000-0000-0000-000000000002"}',true);
do $$ declare r jsonb; rid uuid; begin
  r:=public.koteka_request_cash_pickup(13,'20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000002');
  rid:=(r->>'id')::uuid;
  if public.koteka_relay_action(rid,'cancel')->>'status'<>'cancelled' then
    raise exception 'Cancellation failed';
  end if;
  begin
    perform public.koteka_relay_address(rid);
    raise exception 'Cancelled booking exposed address';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
select 'Koteka relay reservation security tests passed' as result;
