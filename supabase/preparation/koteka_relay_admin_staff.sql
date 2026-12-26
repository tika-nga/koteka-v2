-- Administration of future relay locations and staff. No real address or
-- email is stored in this source file.
begin;
create function koteka_relay_private.admin_create_point(p_label text,p_commune text,p_address text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=koteka_relay_private.actor(); p koteka_relay_private.relay_points%rowtype;
begin
 if not koteka_relay_private.is_admin() then raise exception 'Forbidden' using errcode='42501';end if;
 if nullif(btrim(p_address),'') is null then raise exception 'Address required' using errcode='22023';end if;
 insert into koteka_relay_private.relay_points(label,commune,private_address,is_active) values(btrim(p_label),btrim(p_commune),btrim(p_address),false) returning * into p;
 insert into koteka_relay_private.staff values(u,p.id);
 insert into koteka_relay_private.settings_audit(actor_id,relay_id,updated) values(u,p.id,to_jsonb(p));
 return to_jsonb(p);
end $$;
create function koteka_relay_private.admin_staff(p_relay_id uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if not koteka_relay_private.is_admin() then raise exception 'Forbidden' using errcode='42501';end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id',u.id,'email',u.email) order by u.email) from koteka_relay_private.staff s join auth.users u on u.id=s.user_id where s.relay_id=p_relay_id),'[]'::jsonb);
end $$;
create function koteka_relay_private.admin_assign_staff(p_relay_id uuid,p_email text) returns boolean
language plpgsql security definer set search_path='' as $$
declare actor_id uuid:=koteka_relay_private.actor(); target_id uuid;
begin
 if not koteka_relay_private.is_admin() then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from koteka_relay_private.relay_points where id=p_relay_id for update;
 if not found then raise exception 'Unknown relay' using errcode='22023';end if;
 select id into target_id from auth.users where lower(email)=lower(btrim(p_email)) and email_confirmed_at is not null;
 if target_id is null or not koteka_relay_private.participants_allowed(target_id,target_id) then raise exception 'Verified account required' using errcode='22023';end if;
 insert into koteka_relay_private.staff values(target_id,p_relay_id) on conflict do nothing;
 insert into koteka_relay_private.settings_audit(actor_id,relay_id,updated) values(actor_id,p_relay_id,jsonb_build_object('action','assign_staff','user_id',target_id));
 return true;
end $$;
create function koteka_relay_private.admin_remove_staff(p_relay_id uuid,p_user_id uuid) returns boolean
language plpgsql security definer set search_path='' as $$
declare u uuid:=koteka_relay_private.actor(); p koteka_relay_private.relay_points%rowtype;
begin
 if not koteka_relay_private.is_admin() then raise exception 'Forbidden' using errcode='42501';end if;
 select * into p from koteka_relay_private.relay_points where id=p_relay_id for update;
 if not found then raise exception 'Unknown relay' using errcode='22023';end if;
 if p.is_active and not exists(select 1 from koteka_relay_private.staff s where s.relay_id=p.id and s.user_id<>p_user_id and koteka_relay_private.participants_allowed(s.user_id,s.user_id)) then
   raise exception 'Keep at least one authorized staff member for an active relay' using errcode='22023';end if;
 delete from koteka_relay_private.staff where relay_id=p_relay_id and user_id=p_user_id;
 if found then
  insert into koteka_relay_private.settings_audit(actor_id,relay_id,updated) values(u,p_relay_id,jsonb_build_object('action','remove_staff','user_id',p_user_id));
  return true;
 end if;
 return false;
end $$;
revoke all on function koteka_relay_private.admin_create_point(text,text,text),koteka_relay_private.admin_staff(uuid),koteka_relay_private.admin_assign_staff(uuid,text),koteka_relay_private.admin_remove_staff(uuid,uuid) from public,anon,authenticated;
grant execute on function koteka_relay_private.admin_create_point(text,text,text),koteka_relay_private.admin_staff(uuid),koteka_relay_private.admin_assign_staff(uuid,text),koteka_relay_private.admin_remove_staff(uuid,uuid) to authenticated;
create function public.koteka_admin_create_relay(p_label text,p_commune text,p_address text) returns jsonb language sql security invoker set search_path='' as $$select koteka_relay_private.admin_create_point(p_label,p_commune,p_address)$$;
create function public.koteka_admin_relay_staff(p_relay_id uuid) returns jsonb language sql stable security invoker set search_path='' as $$select koteka_relay_private.admin_staff(p_relay_id)$$;
create function public.koteka_admin_assign_relay_staff(p_relay_id uuid,p_email text) returns boolean language sql security invoker set search_path='' as $$select koteka_relay_private.admin_assign_staff(p_relay_id,p_email)$$;
create function public.koteka_admin_remove_relay_staff(p_relay_id uuid,p_user_id uuid) returns boolean language sql security invoker set search_path='' as $$select koteka_relay_private.admin_remove_staff(p_relay_id,p_user_id)$$;
revoke all on function public.koteka_admin_create_relay(text,text,text),public.koteka_admin_relay_staff(uuid),public.koteka_admin_assign_relay_staff(uuid,text),public.koteka_admin_remove_relay_staff(uuid,uuid) from public,anon,authenticated;
grant execute on function public.koteka_admin_create_relay(text,text,text),public.koteka_admin_relay_staff(uuid),public.koteka_admin_assign_relay_staff(uuid,text),public.koteka_admin_remove_relay_staff(uuid,uuid) to authenticated;
commit;
