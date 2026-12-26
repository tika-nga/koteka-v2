begin;
do $test$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); mid uuid:=gen_random_uuid(); token_value text:='fixture-'||gen_random_uuid()::text;
begin
 insert into auth.users(id) values(a),(b);
 insert into public.annonces(id,user_id,is_active,family,price,expires_at) values(910000501,b,true,'Autres','20000',now()+interval '1 month');
 insert into public.conversations(id,buyer_id,seller_id,annonce_id) values(c,a,b,910000501);
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated')::text,true);
 execute 'set local role authenticated';
 if not public.koteka_register_device(token_value,'android') then raise exception 'Registration failed';end if;
 if not exists(select 1 from public.user_devices where token=token_value) then raise exception 'Own device missing';end if;
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',b,'role','authenticated')::text,true);
 if exists(select 1 from public.user_devices where token=token_value) then raise exception 'Other device visible';end if;
 if not public.koteka_register_device(token_value,'android') then raise exception 'Shared device transfer failed';end if;
 if not exists(select 1 from public.user_devices where token=token_value and user_id=b) then raise exception 'Shared device not transferred';end if;
 begin perform * from koteka_relay_private.push_outbox;raise exception 'Queue visible to client';exception when insufficient_privilege then null;end;
 execute 'reset role';
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated')::text,true);
 insert into public.messages(id,conversation_id,sender_id,text) values(mid,c,a,'Message fictif');
 if not exists(select 1 from koteka_relay_private.push_outbox where source='chat' and source_id=mid and recipient_id=b) then raise exception 'Missing recipient queue';end if;
 if exists(select 1 from koteka_relay_private.push_outbox where source_id=mid and recipient_id=a) then raise exception 'Sender incorrectly notified';end if;
end $test$;
select 'PASS: device ownership, private queue, shared-device transfer and correct message recipient' as result;
rollback;
