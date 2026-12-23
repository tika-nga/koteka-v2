-- ONLY on empty isolated project, after retention and lifecycle preparation.
begin;
do $test$
<<fixture>>
declare
  b uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  m uuid:=gen_random_uuid(); rep uuid:=gen_random_uuid();
  ad6 bigint:=-900000000000000021; ad7 bigint:=-900000000000000022;
  ad8 bigint:=-900000000000000023; ad_exp bigint:=-900000000000000024;
  ad_report bigint:=-900000000000000025; ad_long bigint:=-900000000000000026;
  expiry_before timestamptz; counts jsonb; img text:='https://fixture.invalid/test.jpg';
begin
  if exists(select 1 from public.conversations) or exists(select 1 from auth.users) then
    raise exception 'Empty isolated project required';
  end if;
  insert into auth.users(id,email,aud,role) values
    (b,b::text||'@fixture.invalid','authenticated','authenticated'),
    (s,s::text||'@fixture.invalid','authenticated','authenticated');
  insert into public.annonces(id,city,title,user_id,family,is_active,expires_at,photo_urls,"imageUrl") values
    (ad6,'Kinshasa','Fixture 6',s,'Électronique',true,now()+interval '20 years','{}',null),
    (ad7,'Kinshasa','Fixture 7',s,'Maison / Ndaku',true,null,'{}',null),
    (ad8,'Kinshasa','Fixture 8',s,'Véhicules',true,null,'{}',null),
    (ad_exp,'Kinshasa','Fixture expiration',s,'Autres',true,null,array[img],img),
    (ad_report,'Kinshasa','Fixture report',s,'Matériel chantier',true,null,'{}',null),
    (ad_long,'Kinshasa','Fixture long',s,'Prestations de services',true,null,'{}',null);
  if not exists(select 1 from public.annonces where id=ad6 and expires_at=((created_at at time zone 'UTC')+interval '6 months') at time zone 'UTC') or
     not exists(select 1 from public.annonces where id=ad7 and expires_at=((created_at at time zone 'UTC')+interval '7 months') at time zone 'UTC') or
     not exists(select 1 from public.annonces where id=ad8 and expires_at=((created_at at time zone 'UTC')+interval '8 months') at time zone 'UTC') then
    raise exception 'Wrong category durations or client override';
  end if;
  update public.annonces set expires_at=now()+interval '6 days' where id=ad8;
  update public.annonces set expires_at=now()-interval '1 second' where id in(ad_exp,ad_report);
  select expires_at into expiry_before from public.annonces where id=ad8;
  insert into public.conversations(id,annonce_id,buyer_id,seller_id) values(c,ad_exp,b,s);
  insert into public.messages(id,conversation_id,sender_id,text) values(m,c,b,'Fixture message');
  insert into public.koteka_reports(id,reporter_id,target_user_id,target_kind,annonce_id,reason,status)
    values(rep,b,s,'annonce',ad_report,'Autre','pending');
  counts:=koteka_moderation.process_annonce_lifecycle();
  if (counts->>'reminders')::integer<>1 or (counts->>'expired')::integer<>2
      or (counts->>'removed')::integer<>1 or (counts->>'held_for_report')::integer<>1 then
    raise exception 'Unexpected lifecycle counts: %',counts;
  end if;
  if exists(select 1 from public.annonces where id=ad_exp)
      or not exists(select 1 from public.conversations where id=c and annonce_id is null and annonce_archive_until>now()+interval '719 hours')
      or not exists(select 1 from public.messages where id=m)
      or not exists(select 1 from public.annonces where id=ad_report and not is_active) then
    raise exception 'Cleanup, archive or report preservation failed';
  end if;
  if (select count(*) from koteka_moderation.annonce_whatsapp_outbox)<>2 or
     (select count(*) from koteka_moderation.annonce_expired_photo_candidates where annonce_id=ad_exp and photo_url=img)<>1 then
     raise exception 'Outbox / photo candidate missing';
  end if;
  counts:=koteka_moderation.process_annonce_lifecycle();
  if (counts->>'reminders')::integer<>0 or (counts->>'expired')::integer<>0 then
    raise exception 'Duplicate notification';
  end if;
  perform set_config('request.jwt.claim.sub',b::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',b,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  if exists(select 1 from public.koteka_annonce_notifications) or exists(select 1 from public.annonces where id=ad_report) then
    raise exception 'Other account can read notice / expired ad';
  end if;
  begin
    perform public.renew_annonce(ad8);
    raise exception 'Other account can renew';
  exception when insufficient_privilege then null;
  end;
  begin
    perform koteka_moderation.process_annonce_lifecycle(now()+interval '1 year');
    raise exception 'Client can call lifecycle job';
  exception when insufficient_privilege then null;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claim.sub',s::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',s,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  if (select count(*) from public.koteka_annonce_notifications)<>3 then raise exception 'Owner cannot see notifications'; end if;
  begin
    perform public.renew_annonce(ad_long);
    raise exception 'Early renewal allowed';
  exception when invalid_parameter_value then null;
  end;
  perform public.renew_annonce(ad8);
  if not exists(select 1 from public.annonces where id=ad8 and
     expires_at=((expiry_before at time zone 'UTC')+interval '8 months') at time zone 'UTC' and renewal_count=1) then
    raise exception 'Renewal lost remaining days';
  end if;
  begin
    perform public.renew_annonce(ad8);
    raise exception 'Repeated premature renewal allowed';
  exception when invalid_parameter_value then null;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claim.sub','',true);
  perform set_config('request.jwt.claims','{}',true);
  update public.koteka_reports set status='resolved',reviewed_at=now()-interval '8 days',retention_purged_at=now() where id=rep;
  counts:=koteka_moderation.process_annonce_lifecycle();
  if (counts->>'removed')::integer<>1 or (counts->>'expired')::integer<>0 then
    raise exception 'Delayed evidence cleanup failed or generated duplicate messages';
  end if;
end $test$;
select 'PASS: 6/7/8 months, secure renewal, 7-day reminders, no duplicates, expiration & 30-day archive, report hold, photo and WhatsApp queues, RLS' as result;
rollback;
