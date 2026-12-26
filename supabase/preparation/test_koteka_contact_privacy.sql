begin;
do $test$
begin
 if not koteka_moderation.contains_contact('Écrivez au 081 234 56 78') or not koteka_moderation.contains_contact('WhatsApp +243 81 234 56 78') or not koteka_moderation.contains_contact('test@example.invalid') or not koteka_moderation.contains_contact('https://wa.me/123') then raise exception 'Missed contact';end if;
 if koteka_moderation.contains_contact('Prix 200 000 FC, terrain 10 x 20 m, ref 123456789') then raise exception 'False match for price, dimensions or reference';end if;
end $test$;
create temp table contact_fixture(text text,read_at timestamptz);
create trigger check_contact before insert or update on contact_fixture for each row execute function koteka_moderation.reject_contact('text');
grant select,insert,update on contact_fixture to authenticated;
set local role authenticated;
insert into contact_fixture values('Bonjour, disponible ?',null);
do $test$ begin
 begin insert into contact_fixture values('test@example.invalid',null);raise exception 'Contact accepted'; exception when invalid_parameter_value then null;end;
 begin update contact_fixture set text='0812345678';raise exception 'Contact update accepted';exception when invalid_parameter_value then null;end;
end $test$;
update contact_fixture set read_at=now();
reset role;
select 'PASS: phone/email/link detection, harmless price and dimensions, write-boundary protection and read marker' as result;
rollback;
