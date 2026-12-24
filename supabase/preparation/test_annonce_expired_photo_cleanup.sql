-- ONLY in empty isolated test database. No Storage object is created/deleted.
begin;
do $test$
<<fixture>>
declare
  owner_id uuid:=gen_random_uuid(); other_id uuid:=gen_random_uuid();
  leased_id uuid:=gen_random_uuid(); lease uuid:=gen_random_uuid();
  p text; u text; alternate text; ad bigint:=-900000000000000031;
  origin text:='https://fixture.supabase.co';
begin
  if exists(select 1 from public.annonces) or exists(select 1 from auth.users) then
    raise exception 'Empty isolated project required';
  end if;
  p:=owner_id::text||'/123456_0.jpg';
  u:=origin||'/storage/v1/object/public/annonces/'||p;
  alternate:=origin||'/storage/v1/render/image/public/annonces/'||p||'?width=200';
  if koteka_moderation.annonce_photo_path(u) is distinct from p or
     koteka_moderation.annonce_photo_path(alternate) is distinct from p or
     koteka_moderation.annonce_photo_path(origin||'/storage/v1/object/public/annonces/'||owner_id::text||'/../x.jpg') is not null or
     koteka_moderation.annonce_photo_path(origin||'/storage/v1/object/public/annonces/'||owner_id::text||'%2F123.jpg') is not null then
    raise exception 'Unsafe path parsing';
  end if;
  if has_function_privilege('authenticated','public.koteka_claim_expired_photos(text)','EXECUTE') or
     has_function_privilege('anon','public.koteka_finish_expired_photo(uuid,uuid)','EXECUTE') or
     not has_function_privilege('service_role','public.koteka_claim_expired_photos(text)','EXECUTE') then
    raise exception 'RPC privileges wrong';
  end if;
  insert into auth.users(id,email,aud,role) values
    (owner_id,owner_id::text||'@fixture.invalid','authenticated','authenticated'),
    (other_id,other_id::text||'@fixture.invalid','authenticated','authenticated');
  insert into public.annonces(id,city,title,user_id,is_active,family,photo_urls,"imageUrl")
    values(ad,'Kinshasa','Fixture photo referenced',owner_id,false,'Autres',array[alternate],alternate);
  if not koteka_moderation.annonce_photo_has_reference(p) then
    raise exception 'Inactive ad with render alias not protected';
  end if;
  -- Remove only fixture listing; never create or modify any storage record.
  delete from public.annonces where id=ad;
  if koteka_moderation.annonce_photo_has_reference(p) then
    raise exception 'Reference remains after fixture deletion';
  end if;
  if not exists(select 1 from koteka_moderation.annonce_expired_photo_candidates
    where annonce_id=ad and photo_url=alternate) then
    raise exception 'Manual deletion failed to enqueue its photo';
  end if;
  insert into koteka_moderation.annonce_expired_photo_candidates(
    annonce_id,owner_id,photo_url,candidate_id,object_path,state,lease_token,lease_until)
    values(ad,owner_id,u,leased_id,p,'leased',lease,now()+interval '10 minutes');
  insert into koteka_moderation.annonce_retired_photo_paths(path_digest,candidate_id)
    values(koteka_moderation.annonce_photo_digest(p),leased_id);
  perform set_config('request.jwt.claim.sub',owner_id::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  begin
    insert into public.annonces(id,city,title,user_id,family,photo_urls,"imageUrl")
      values(ad-1,'Kinshasa','Must fail',fixture.owner_id,'Autres',array[u],u);
    raise exception 'Retired path reattached';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.koteka_claim_expired_photos(origin);
    raise exception 'Client can claim photos';
  exception when insufficient_privilege then null;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claim.sub','',true);
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  execute 'set local role service_role';
  if public.koteka_finish_expired_photo(leased_id,gen_random_uuid()) then
    raise exception 'Invalid lease accepted';
  end if;
  if not public.koteka_finish_expired_photo(leased_id,lease) then
    raise exception 'Missing synthetic path not confirmed';
  end if;
  execute 'reset role';
  perform set_config('request.jwt.claims','{}',true);
  if not exists(select 1 from koteka_moderation.annonce_expired_photo_candidates
      where candidate_id=leased_id and state='done' and completed_at is not null and result_code='confirmed_absent')
    or not exists(select 1 from koteka_moderation.annonce_retired_photo_paths where path_digest=koteka_moderation.annonce_photo_digest(p)) then
    raise exception 'Reservation or confirmed state lost';
  end if;
end $test$;
select 'PASS: manual queue, strict path parsing, inactive and aliased references protected, retired path reuse blocked, client RPC denied, lease token and confirmed absences checked' as result;
rollback;
