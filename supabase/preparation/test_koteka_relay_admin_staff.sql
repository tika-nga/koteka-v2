begin;
do $test$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); rid uuid; r jsonb; e text:=gen_random_uuid()::text||'@example.invalid';
begin
 insert into auth.users(id,email,email_confirmed_at) values(a,gen_random_uuid()::text||'@example.invalid',now()),(b,e,now()),(c,gen_random_uuid()::text||'@example.invalid',null);
 insert into koteka_relay_private.admins values(a);
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated')::text,true);
 execute 'set local role authenticated';
 r:=public.koteka_admin_create_relay('Relais fictif','Commune test','ADRESSE FICTIVE');
 rid:=(r->>'id')::uuid;
 if r->>'is_active'<>'false' or jsonb_array_length(public.koteka_admin_relay_staff(rid))<>1 then raise exception 'New relay must be inactive and assigned to admin';end if;
 if not public.koteka_admin_assign_relay_staff(rid,e) then raise exception 'Staff add failed';end if;
 if jsonb_array_length(public.koteka_admin_relay_staff(rid))<>2 then raise exception 'Staff list failed';end if;
 perform public.koteka_admin_save_relay(rid,'{"is_active":true}');
 if not public.koteka_admin_remove_relay_staff(rid,b) then raise exception 'Staff remove failed';end if;
 begin perform public.koteka_admin_remove_relay_staff(rid,a);raise exception 'Last active staff removed';exception when invalid_parameter_value then null;end;
 perform set_config('request.jwt.claim.sub',b::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',b,'role','authenticated')::text,true);
 begin perform public.koteka_admin_assign_relay_staff(rid,e);raise exception 'Nonadmin escalated';exception when insufficient_privilege then null;end;
 begin perform public.koteka_admin_relay_staff(rid);raise exception 'Private staff contacts visible';exception when insufficient_privilege then null;end;
 execute 'reset role';
end $test$;
select 'PASS: new relay inactive, verified agent assignment, removal guard, role denial and private contacts' as result;
rollback;
