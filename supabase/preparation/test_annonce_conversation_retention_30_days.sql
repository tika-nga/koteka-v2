-- ONLY on empty isolated moderation test project. Transaction rolls back.
begin;
do $test$
<<fixture>>
declare
  b uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); b_deleted uuid:=gen_random_uuid();
  c_active uuid:=gen_random_uuid(); c_deleted_account uuid:=gen_random_uuid();
  c_expired uuid:=gen_random_uuid(); c_report uuid:=gen_random_uuid();
  msg uuid:=gen_random_uuid(); evidence uuid:=gen_random_uuid(); report_id uuid:=gen_random_uuid();
  ad_active bigint:=-900000000000000011; ad_removed bigint:=-900000000000000012;
  ad_report bigint:=-900000000000000013; deadline timestamptz;
  n integer;
begin
  if exists(select 1 from public.conversations) or exists(select 1 from auth.users) then
    raise exception 'This test requires the empty isolated project';
  end if;
  insert into auth.users(id,email,aud,role) values
    (b,b::text||'@fixture.invalid','authenticated','authenticated'),
    (s,s::text||'@fixture.invalid','authenticated','authenticated'),
    (b_deleted,b_deleted::text||'@fixture.invalid','authenticated','authenticated');
  insert into public.annonces(id,city,title,user_id,is_active) values
    (ad_active,'Kinshasa','Fixture active',s,true),
    (ad_removed,'Kinshasa','Fixture removed',s,true),
    (ad_report,'Kinshasa','Fixture report',s,true);
  insert into public.conversations(id,annonce_id,buyer_id,seller_id,annonce_archive_until) values
    (c_active,ad_active,b,s,now()-interval '1 day'),
    (c_deleted_account,ad_active,b_deleted,s,null),
    (c_expired,ad_removed,b,s,null),
    (c_report,ad_report,b,s,null);
  if exists(select 1 from public.conversations where annonce_archive_until is not null) then
    raise exception 'A conversation with an active listing cannot have a deadline';
  end if;
  insert into public.messages(id,conversation_id,sender_id,text) values
    (msg,c_expired,b,'Fixture message'),(evidence,c_report,b,'Fixture evidence');
  delete from auth.users where id=b_deleted;
  if not exists(select 1 from public.conversations where id=c_deleted_account
    and buyer_id is null and annonce_id=ad_active and annonce_archive_until is null) then
    raise exception 'Deleting a buyer must not start listing retention';
  end if;
  delete from public.annonces where id in (ad_removed,ad_report);
  select annonce_archive_until into deadline from public.conversations where id=c_expired;
  if deadline is null or deadline<now()+interval '719 hours 59 minutes'
    or deadline>clock_timestamp()+interval '720 hours' then raise exception 'Wrong deadline'; end if;
  if (select count(*) from public.messages where id in (msg,evidence))<>2 then raise exception 'History lost prematurely'; end if;
  insert into public.koteka_reports(id,reporter_id,target_user_id,target_kind,message_id,reason,status)
    values(report_id,s,b,'message',evidence,'Autre','pending');
  perform set_config('request.jwt.claim.sub',b::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',b,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  if not exists(select 1 from public.messages where id=msg) then raise exception 'History hidden before expiration'; end if;
  begin
    perform koteka_moderation.purge_expired_annonce_conversations(now()+interval '31 days');
    raise exception 'Client can call cleanup';
  exception when insufficient_privilege then null;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claim.sub','',true);
  perform set_config('request.jwt.claims','{}',true);
  n:=koteka_moderation.purge_expired_annonce_conversations(deadline-interval '1 second');
  if n<>0 then raise exception 'Premature cleanup'; end if;
  -- Backdate only synthetic test rows, as database owner, to exercise RLS.
  update public.conversations set annonce_archive_until=now()-interval '1 second'
    where id in(c_expired,c_report);
  perform set_config('request.jwt.claim.sub',b::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',b,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  if exists(select 1 from public.conversations where id in(c_expired,c_report)) or
     exists(select 1 from public.messages where id in(msg,evidence)) then raise exception 'Expired history still accessible'; end if;
  begin
    insert into public.messages(id,conversation_id,sender_id,text) values(gen_random_uuid(),c_expired,b,'Must fail');
    raise exception 'Send after expiration allowed';
  exception when insufficient_privilege then null;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claim.sub','',true);
  perform set_config('request.jwt.claims','{}',true);
  n:=koteka_moderation.purge_expired_annonce_conversations();
  if n<>1 or exists(select 1 from public.messages where id=msg)
   or not exists(select 1 from public.messages where id=evidence) then raise exception 'Cleanup or evidence protection failed'; end if;
  update public.koteka_reports set status='resolved',reviewed_at=now()-interval '8 days',retention_purged_at=now()
    where id=report_id;
  n:=koteka_moderation.purge_expired_annonce_conversations();
  if n<>1 or exists(select 1 from public.messages where id=evidence) then raise exception 'Closed evidence not cleaned'; end if;
  if (select count(*) from public.conversations where id in(c_active,c_deleted_account))<>2 then
    raise exception 'Nonexpired conversation removed';
  end if;
end $test$;
select 'PASS: listing deletion starts 30 days, buyer deletion alone does not, history preserved until expiry, expired access/send blocked, reports protected, other conversations unaffected' as result;
rollback;
