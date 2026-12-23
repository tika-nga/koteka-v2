begin;
do $test$
<<fixture>>
declare
  admin_id uuid:=gen_random_uuid();
  buyer_id uuid:=gen_random_uuid();
  seller_id uuid:=gen_random_uuid();
  factor_id uuid:=gen_random_uuid();
  session_id uuid:=gen_random_uuid();
  chat_id uuid:=gen_random_uuid();
  ad_id bigint:=-900000000000000003;
  result jsonb;
  args jsonb;
begin
  insert into auth.users(id,email,aud,role,email_confirmed_at)
  values(admin_id,admin_id::text||'@fixture.invalid','authenticated','authenticated',now()),
  (buyer_id,buyer_id::text||'@fixture.invalid','authenticated','authenticated',now()),
  (seller_id,seller_id::text||'@fixture.invalid','authenticated','authenticated',now());
  insert into koteka_moderation.admins(user_id) values(admin_id);
  insert into auth.mfa_factors(id,user_id,factor_type,status,created_at,updated_at)
  values(factor_id,admin_id,'totp','verified',now(),now());
  insert into auth.sessions(id,user_id,created_at,updated_at,factor_id,aal)
  values(session_id,admin_id,now(),now(),factor_id,'aal2');
  insert into public.annonces(id,city,title,user_id,is_active) values(ad_id,'Kinshasa','Fixture',seller_id,true);
  insert into public.conversations(id,annonce_id,buyer_id,seller_id) values(chat_id,ad_id,buyer_id,seller_id);
  insert into public.messages(id,conversation_id,sender_id,text) values
    (gen_random_uuid(),chat_id,buyer_id,'Ancien message'),(gen_random_uuid(),chat_id,seller_id,'Réponse');
  insert into public.koteka_account_deletion_requests(user_id,request_confirmation,status)
  values(buyer_id,true,'processing');
  perform set_config('request.jwt.claim.sub',admin_id::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',admin_id,'role','authenticated','aal','aal2','session_id',session_id)::text,true);
  execute 'set local role authenticated';
  result:=public.koteka_admin_v1('deletion_check',jsonb_build_object('id',buyer_id));
  if (result->>'deletion_eligible')::boolean is distinct from true then raise exception 'Linked buyer unexpectedly not eligible: %',result->'deletion_blockers'; end if;
  args:=jsonb_build_object('id',buyer_id,'reason','Fixture admin deletion verification','confirm','OUI');
  perform public.koteka_admin_v1('prepare_empty_deletion',args);
  args:=args||jsonb_build_object('confirm_target',buyer_id,'final_phrase','SUPPRIMER');
  begin
    perform public.koteka_admin_v1('finalize_empty_deletion',args);
    raise exception '24h safeguard bypassed';
  exception when invalid_parameter_value then null;
  end;
  execute 'reset role';
  -- Simulate elapsed time exclusively in this rollback-only test.
  update koteka_moderation.deletion_intents set ready_at=now()-interval '1 second' where user_id=buyer_id;
  execute 'set local role authenticated';
  perform public.koteka_admin_v1('finalize_empty_deletion',args);
  execute 'reset role';
  if exists(select 1 from auth.users where id=buyer_id) then raise exception 'Account not deleted'; end if;
  if (select count(*) from public.messages where conversation_id=chat_id)<>2 then raise exception 'Messages lost after admin deletion'; end if;
  if not exists(select 1 from public.conversations c where c.id=chat_id and c.buyer_id is null and c.seller_id=fixture.seller_id) then raise exception 'Conversation lost after admin deletion'; end if;
end $test$;
select 'PASS: existing protected admin workflow permits a conversation-only account, retains 24h confirmation, preserves both messages' as result;
rollback;