-- Reject obvious contact details at the write boundary, not just in Flutter.
-- Best-effort detection: no OCR, no claim of preventing every workaround.
begin;
create function koteka_moderation.contains_contact(value text) returns boolean
language sql immutable security invoker set search_path='' as $$
 select coalesce(value,'') ~* '([[:alnum:]._%+-]+@[[:alnum:].-]+[.][[:alpha:]]{2,}|(wa[.]me|api[.]whatsapp[.]com|chat[.]whatsapp[.]com|t[.]me)/|(^|[^0-9])((([+]243|00243|243)[[:space:].()-]*[789])|(0[[:space:].()-]*[789]))([[:space:].()-]*[0-9]){8}([^0-9]|$)|(^|[^0-9])[+][1-9]([[:space:].()-]*[0-9]){8,14}([^0-9]|$))'
$$;
create function koteka_moderation.reject_contact() returns trigger
language plpgsql security invoker set search_path='' as $$
declare field_name text; value text; old_value text;
begin
 foreach field_name in array tg_argv loop
   value:=to_jsonb(new)->>field_name;
   if tg_op='UPDATE' then old_value:=to_jsonb(old)->>field_name;else old_value:=null;end if;
   if value is distinct from old_value and koteka_moderation.contains_contact(value) then
     raise exception 'Le partage de coordonnées personnelles est interdit. Utilisez la messagerie et les rendez-vous Koteka.' using errcode='22023';
   end if;
 end loop;
 return new;
end $$;
revoke all on function koteka_moderation.reject_contact(),koteka_moderation.contains_contact(text) from public,anon,authenticated;
-- Trigger executes as the caller, so allow the pure predicate to authenticated.
grant execute on function koteka_moderation.contains_contact(text) to authenticated;
create trigger koteka_no_contact_message before insert or update on public.messages
 for each row execute function koteka_moderation.reject_contact('text');
create trigger koteka_no_contact_listing before insert or update on public.annonces
 for each row execute function koteka_moderation.reject_contact('title','description','address','district','neighborhood','brand','model');
create trigger koteka_no_contact_nickname before insert or update on public.users
 for each row execute function koteka_moderation.reject_contact('nickname');
commit;
