begin;
do $test$
declare
  buyer uuid := gen_random_uuid();
  seller uuid := gen_random_uuid();
  outsider uuid := gen_random_uuid();
  seller2 uuid := gen_random_uuid();
  c1 uuid := gen_random_uuid();
  c2 uuid := gen_random_uuid();
  c3 uuid := gen_random_uuid();
  m1 uuid := gen_random_uuid();
  m2 uuid := gen_random_uuid();
  m3 uuid := gen_random_uuid();
  m4 uuid := gen_random_uuid();
  ad1 bigint := -900000000000000001;
  ad2 bigint := -900000000000000002;
  ct integer;
begin
  insert into auth.users(id,email,aud,role)
  values (buyer,buyer::text||'@fixture.invalid','authenticated','authenticated'),
  (seller,seller::text||'@fixture.invalid','authenticated','authenticated'),
  (seller2,seller2::text||'@fixture.invalid','authenticated','authenticated'),
  (outsider,outsider::text||'@fixture.invalid','authenticated','authenticated');
  insert into public.annonces(id,city,title,user_id,is_active) values
    (ad1,'Kinshasa','Fixture A',seller,true),(ad2,'Kinshasa','Fixture B',seller2,true);
  insert into public.conversations(id,annonce_id,buyer_id,seller_id) values
    (c1,ad1,buyer,seller),(c2,ad1,outsider,seller),(c3,ad2,outsider,seller2);
  insert into public.messages(id,conversation_id,sender_id,text) values
    (m1,c1,buyer,'Message acheteur'),(m2,c1,seller,'Message vendeur'),
    (m3,c2,outsider,'Message acheteur 2'),(m4,c2,seller,'Message vendeur 2');
  -- Ordinary sender: active chat may still send.
  perform set_config('request.jwt.claim.sub',outsider::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',outsider,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  insert into public.messages(id,conversation_id,sender_id,text) values(gen_random_uuid(),c3,outsider,'Actif');
  if (select count(*) from public.conversations where id=c1)<>0 then raise exception 'Outsider can read'; end if;
  execute 'reset role';
  perform set_config('request.jwt.claim.sub','',true);
  perform set_config('request.jwt.claims','{}',true);
  -- Buyer deletion. Both original messages must remain.
  delete from auth.users where id=buyer;
  if not exists(select 1 from public.conversations where id=c1 and buyer_id is null and seller_id=seller) then raise exception 'Buyer deletion removed conversation'; end if;
  if (select count(*) from public.messages where conversation_id=c1)<>2 then raise exception 'Messages lost'; end if;
  if not exists(select 1 from public.messages where id=m1 and sender_id is null and text='Message acheteur') then raise exception 'Sender not detached'; end if;
  if not exists(select 1 from public.messages where id=m2 and sender_id=seller and text='Message vendeur') then raise exception 'Survivor message modified'; end if;
  perform set_config('request.jwt.claim.sub',seller::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',seller,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  if (select count(*) from public.messages where conversation_id=c1)<>2 then raise exception 'Survivor cannot read'; end if;
  begin
    insert into public.messages(id,conversation_id,sender_id,text) values(gen_random_uuid(),c1,seller,'Must fail');
    raise exception 'Archived send allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.messages set text='Must fail' where id=m1;
    raise exception 'Client can edit message text';
  exception when insufficient_privilege then null;
  end;
  update public.messages set read_at=now() where id=m1;
  get diagnostics ct=row_count;
  if ct<>0 then raise exception 'Archived receipt modified'; end if;
  execute 'reset role';
  -- A deleted user's still-valid old JWT cannot read archived messages.
  perform set_config('request.jwt.claim.sub',buyer::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',buyer,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  if exists(select 1 from public.messages where conversation_id=c1) then raise exception 'Deleted account can read'; end if;
  execute 'reset role';
  perform set_config('request.jwt.claim.sub','',true);
  perform set_config('request.jwt.claims','{}',true);
  -- Seller and listing deletion. The other buyer still has all messages.
  delete from public.annonces where id=ad1;
  delete from auth.users where id=seller;
  if not exists(select 1 from public.conversations where id=c2 and seller_id is null and buyer_id=outsider and annonce_id is null) then raise exception 'Seller/ad deletion lost conversation'; end if;
  if (select count(*) from public.messages where conversation_id=c2)<>2 then raise exception 'Seller messages lost'; end if;
  perform set_config('request.jwt.claim.sub',outsider::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',outsider,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  if (select count(*) from public.messages where conversation_id=c2)<>2 then raise exception 'Remaining buyer cannot read'; end if;
  if exists(select 1 from public.messages where conversation_id=c1) then raise exception 'Orphan conversation accessible'; end if;
  begin
    insert into public.messages(id,conversation_id,sender_id,text) values(gen_random_uuid(),c2,outsider,'Must fail');
    raise exception 'Seller-deleted send allowed';
  exception when insufficient_privilege then null;
  end;
  insert into public.messages(id,conversation_id,sender_id,text) values(gen_random_uuid(),c3,outsider,'Still active');
  execute 'reset role';
end $test$;
select 'PASS: history preserved, author detached, survivor reads, archived send and edit blocked, outsiders and deleted JWT denied, active send works' as result;
rollback;