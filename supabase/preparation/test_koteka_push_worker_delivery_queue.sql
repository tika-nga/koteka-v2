begin;
do $test$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
 mid uuid:=gen_random_uuid(); mid2 uuid:=gen_random_uuid(); tok1 text:='fixture-'||gen_random_uuid()::text; tok2 text:='fixture-'||gen_random_uuid()::text;
 claims jsonb; rec jsonb; event uuid; denied boolean:=false;
begin
 if exists(select 1 from koteka_relay_private.push_outbox) then raise exception 'Isolated empty queue required';end if;
 insert into auth.users(id) values(a),(b);
 insert into public.annonces(id,user_id,is_active,family,price,city,expires_at) values(910000502,b,true,'Autres','20000','Kinshasa',now()+interval '1 month');
 insert into public.conversations(id,buyer_id,seller_id,annonce_id) values(c,a,b,910000502);
 insert into public.user_devices(user_id,token,platform) values(b,tok1,'android'),(b,tok2,'android');
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated')::text,true);
 execute 'set local role authenticated';
 begin perform public.koteka_claim_push_deliveries(); exception when insufficient_privilege then denied:=true;end;
 if not denied then raise exception 'Authenticated claim allowed';end if;
 execute 'reset role';
 insert into public.messages(id,conversation_id,sender_id,text) values(mid,c,a,'Message fictif');
 select id into event from koteka_relay_private.push_outbox where source_id=mid;
 claims:=public.koteka_claim_push_deliveries();
 if jsonb_array_length(claims)<>2 then raise exception 'Expected two devices';end if;
 if jsonb_array_length(public.koteka_claim_push_deliveries())<>0 then raise exception 'Duplicate leases';end if;
 for rec in select value from jsonb_array_elements(claims) loop
 if rec->>'source'<>'chat' or not public.koteka_validate_push_delivery((rec->>'id')::uuid,(rec->>'lease')::uuid) then raise exception 'Invalid claim';end if;
 if rec->>'token'=tok1 then
  if not public.koteka_finish_push_delivery((rec->>'id')::uuid,(rec->>'lease')::uuid,'sent') then raise exception 'Finish failed';end if;
 else
  update public.user_devices set user_id=a where token=tok2;
  if public.koteka_validate_push_delivery((rec->>'id')::uuid,(rec->>'lease')::uuid) then raise exception 'Transferred token incorrectly valid';end if;
  perform public.koteka_finish_push_delivery((rec->>'id')::uuid,(rec->>'lease')::uuid,'skipped');
 end if;
 end loop;
 if not exists(select 1 from koteka_relay_private.push_outbox where id=event and sent_at is not null) then raise exception 'Missing completed state';end if;
 insert into public.messages(id,conversation_id,sender_id,text,read_at) values(mid2,c,a,'Déjà lu',now());
 if jsonb_array_length(public.koteka_claim_push_deliveries())<>0 then raise exception 'Read message incorrectly notified';end if;
end $test$;
select 'PASS: access, per-device delivery, no double claim, shared-device safety and read suppression' as result;
rollback;
