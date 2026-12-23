begin;
do $test$
declare
  seller uuid := gen_random_uuid();
  a bigint := -900000000000000031;
  b bigint := -900000000000000032;
  c bigint := -900000000000000033;
  d bigint := -900000000000000034;
  e bigint := -900000000000000035;
  f bigint := -900000000000000036;
  p1 text := 'https://example.invalid/1.jpg';
  p2 text := 'https://example.invalid/2.jpg';
  p3 text := 'https://example.invalid/3.jpg';
  p4 text := 'https://example.invalid/4.jpg';
begin
  insert into auth.users(id,email,aud,role)
    values (seller,seller::text||'@fixture.invalid','authenticated','authenticated');
  -- Existing legacy data, including capitalized field, stays readable.
  insert into public.annonces(id,city,title,user_id,is_active,"ImageUrl")
    values(a,'Kinshasa','Fixture legacy',seller,true,p1);
  perform set_config('request.jwt.claim.sub',seller::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',seller,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  insert into public.annonces(id,city,title,user_id,is_active,"imageUrl",photo_urls)
    values(b,'Kinshasa','Fixture one',seller,true,p1,array[p1]),
    (c,'Kinshasa','Fixture three',seller,true,p1,array[p1,p2,p3]),
    (e,'Kinshasa','Fixture two',seller,true,p1,array[p1,p2]);
  insert into public.annonces(id,city,title,user_id,is_active,"imageUrl")
    values(f,'Kinshasa','Fixture old client',seller,true,p1);
  begin
    insert into public.annonces(id,city,title,user_id,is_active,"imageUrl",photo_urls)
      values(d,'Kinshasa','Fixture four',seller,true,p1,array[p1,p2,p3,p4]);
    raise exception 'Four photos were accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.annonces(id,city,title,user_id,is_active,"imageUrl","ImageUrl",photo_urls)
      values(d,'Kinshasa','Fixture alias bypass',seller,true,p1,p4,array[p1,p2,p3]);
    raise exception 'Fourth photo via legacy column was accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.annonces(id,city,title,user_id,is_active,"imageUrl",photo_urls)
      values(d,'Kinshasa','Fixture primary mismatch',seller,true,p4,array[p1,p2,p3]);
    raise exception 'Mismatch was accepted';
  exception when check_violation then null;
  end;
  execute 'reset role';
  -- A privileged or future update path cannot bypass the ceiling either.
  begin
    update public.annonces set photo_urls=array[p1,p2,p3,p4] where id=c;
    raise exception 'Update allowed four photos';
  exception when check_violation then null;
  end;
  update public.annonces set title='Updated fixture' where id=a;
  if (select cardinality(photo_urls) from public.annonces where id=c) <> 3 then
    raise exception 'Three photo record missing';
  end if;
  if (select "ImageUrl" from public.annonces where id=a) <> p1 then
    raise exception 'Legacy photo lost';
  end if;
end
$test$;
rollback;
