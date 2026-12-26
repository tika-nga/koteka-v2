-- PREPARATION ONLY: after annonce_lifecycle_6_8_months.sql.
-- No scheduled job, Storage API call or file deletion occurs here.
begin;
alter table koteka_moderation.annonce_expired_photo_candidates
  add column candidate_id uuid not null default gen_random_uuid() unique,
  add column object_path text,
  add column state text not null default 'waiting'
    check (state in ('waiting','leased','retry','done','review')),
  add column attempts integer not null default 0,
  add column next_attempt_at timestamptz not null default now(),
  add column lease_token uuid,
  add column lease_until timestamptz,
  add column result_code text,
  add column completed_at timestamptz;
create index koteka_photo_candidate_work_idx
on koteka_moderation.annonce_expired_photo_candidates(state,next_attempt_at);

-- Path reservations remain even after a successful deletion. An app upload
-- always uses a new file name; reattaching a retired path is not permitted.
create table koteka_moderation.annonce_retired_photo_paths(
  path_digest text primary key,
  candidate_id uuid not null,
  created_at timestamptz not null default now()
);
alter table koteka_moderation.annonce_retired_photo_paths enable row level security;
revoke all on koteka_moderation.annonce_retired_photo_paths from public,anon,authenticated;

-- Retain only a SHA-256 digest, not a user's UUID or file URL, to prevent reuse.
create function koteka_moderation.annonce_photo_digest(p_path text)
returns text language sql immutable strict set search_path=''
as $$ select encode(sha256(convert_to(p_path,'UTF8')),'hex') $$;

-- Every authorized ad deletion (manual, admin or expiry) enqueues its
-- existing URLs. No attempt is made to assign an owner to legacy orphan ads.
create function koteka_moderation.queue_deleted_annonce_photos()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
  if old.user_id is not null then
    insert into koteka_moderation.annonce_expired_photo_candidates(annonce_id,owner_id,photo_url)
    select old.id,old.user_id,u from (select distinct unnest(
      coalesce(old.photo_urls,'{}'::text[])||array[old."imageUrl",old."ImageUrl"]) as u) q
    where u is not null and octet_length(u) between 1 and 1500
    on conflict (annonce_id,photo_url) do nothing;
  end if;
  return old;
end
$$;
revoke all on function koteka_moderation.queue_deleted_annonce_photos() from public,anon,authenticated;
create trigger koteka_queue_deleted_annonce_photos
after delete on public.annonces for each row
execute function koteka_moderation.queue_deleted_annonce_photos();

create function koteka_moderation.annonce_photo_path(p_url text)
returns text language sql immutable strict set search_path=''
as $$
  select substring(p_url from '/annonces/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[A-Za-z0-9][A-Za-z0-9._-]{0,180})(?:[?#].*)?$')
$$;

-- Conservative check: inspect every remaining listing including hidden and
-- inactive rows, both legacy columns and the ordered gallery. Unknown
-- storage URL formats require review instead of risking another listing.
create function koteka_moderation.annonce_photo_has_reference(p_path text)
returns boolean language sql stable set search_path=''
as $$
  select exists(
    select 1 from public.annonces a
    cross join lateral unnest(coalesce(a.photo_urls,'{}'::text[])||
      array[a."imageUrl",a."ImageUrl"]) as refs(url)
    where strpos(replace(replace(refs.url,'%2F','/'),'%2f','/'),p_path)>0
       or (strpos(refs.url,'/annonces/')>0 and
           (strpos(refs.url,'%')>0 or koteka_moderation.annonce_photo_path(refs.url) is null))
  )
$$;

-- Serialize new listing references against the reservation. The trigger
-- only checks photo fields; unchanged older malformed URLs remain readable.
create function koteka_moderation.guard_annonce_photo_reference()
returns trigger language plpgsql security definer set search_path=''
as $$
declare u text; p text;
begin
  if auth.uid() is not null and new.user_id is distinct from auth.uid() then
    raise exception 'Propriétaire non autorisé' using errcode='42501';
  end if;
  for u in select distinct f.url from unnest(coalesce(new.photo_urls,'{}'::text[])||
    array[new."imageUrl",new."ImageUrl"]) f(url) where f.url is not null order by f.url
  loop
    p:=koteka_moderation.annonce_photo_path(u);
    if p is null then
      if strpos(u,'/annonces/')>0 then
        if tg_op='INSERT' then
          raise exception 'Format de photo non pris en charge' using errcode='22023';
        elsif not coalesce(u=any(coalesce(old.photo_urls,'{}'::text[])||
          array[old."imageUrl",old."ImageUrl"]),false) then
          raise exception 'Format de photo non pris en charge' using errcode='22023';
        end if;
      end if;
    else
      perform pg_advisory_xact_lock(hashtextextended('koteka-annonce-photo:'||p,0));
      if exists(select 1 from koteka_moderation.annonce_retired_photo_paths r where r.path_digest=koteka_moderation.annonce_photo_digest(p)) then
        raise exception 'Cette photo n’est plus disponible. Importez-la de nouveau.' using errcode='42501';
      end if;
    end if;
  end loop;
  return new;
end
$$;
revoke all on function koteka_moderation.guard_annonce_photo_reference() from public,anon,authenticated;
create trigger koteka_guard_annonce_photo_reference
before insert or update of photo_urls,"imageUrl","ImageUrl" on public.annonces
for each row execute function koteka_moderation.guard_annonce_photo_reference();

-- Prevent file-path reuse during a lease and after cleanup. No modification
-- of storage.objects records by SQL: this is only an additional RLS policy.
create function koteka_moderation.annonce_storage_path_available(p_path text)
returns boolean language plpgsql security definer set search_path=''
as $$
begin
  if auth.uid() is null or p_path is null then return false; end if;
  perform pg_advisory_xact_lock(hashtextextended('koteka-annonce-photo:'||p_path,0));
  return not exists(select 1 from koteka_moderation.annonce_retired_photo_paths r where r.path_digest=koteka_moderation.annonce_photo_digest(p_path));
end
$$;
revoke all on function koteka_moderation.annonce_storage_path_available(text) from public,anon,authenticated;
grant execute on function koteka_moderation.annonce_storage_path_available(text) to authenticated;
create policy koteka_no_retired_annonce_upload on storage.objects
as restrictive for insert to authenticated
with check (bucket_id<>'annonces' or koteka_moderation.annonce_storage_path_available(name));
create policy koteka_no_retired_annonce_replace on storage.objects
as restrictive for update to authenticated
using (bucket_id<>'annonces' or koteka_moderation.annonce_storage_path_available(name))
with check (bucket_id<>'annonces' or koteka_moderation.annonce_storage_path_available(name));

-- Public RPC wrapper is intentionally accessible only to the backend JWT.
-- The client cannot request a cleanup, choose paths or read the queue.
create function public.koteka_claim_expired_photos(p_origin text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare c koteka_moderation.annonce_expired_photo_candidates%rowtype;
  path text; object_owner text; lease uuid; claimed jsonb:='[]'::jsonb;
begin
  if auth.uid() is not null or coalesce(auth.jwt()->>'role','')<>'service_role' then
    raise exception 'Non autorisé' using errcode='42501';
  end if;
  if p_origin is null or p_origin !~ '^https://[a-z0-9]+[.]supabase[.]co$' then
    raise exception 'Origine non autorisée' using errcode='22023';
  end if;
  if not exists(select 1 from storage.buckets where id='annonces'
    and versioning_status::text='DISABLED') then
    raise exception 'Bucket annonces absent ou avec versioning : revue requise';
  end if;
  -- Successful receipts are short-lived. The digest remains without the URL.
  delete from koteka_moderation.annonce_expired_photo_candidates
  where state='done' and completed_at<now()-interval '30 days';
  for c in select q.* from koteka_moderation.annonce_expired_photo_candidates q
    where q.created_at<=now()-interval '10 minutes'
      and ((q.state in ('waiting','retry') and q.next_attempt_at<=now()) or
           (q.state='leased' and q.lease_until<=now()))
    order by q.created_at,q.candidate_id limit 5 for update of q skip locked
  loop
    path:=koteka_moderation.annonce_photo_path(c.photo_url);
    if path is null or split_part(path,'/',1)<>c.owner_id::text
      or c.photo_url<>p_origin||'/storage/v1/object/public/annonces/'||path then
      update koteka_moderation.annonce_expired_photo_candidates set state='review',result_code='noncanonical_or_wrong_owner'
        where candidate_id=c.candidate_id;
      continue;
    end if;
    if not pg_try_advisory_xact_lock(hashtextextended('koteka-annonce-photo:'||path,0)) then continue; end if;
    if exists(select 1 from public.annonces a where a.id=c.annonce_id)
        or koteka_moderation.annonce_photo_has_reference(path) then
      update koteka_moderation.annonce_expired_photo_candidates set state='retry',
        result_code='still_referenced_or_unknown_reference',next_attempt_at=now()+interval '7 days'
        where candidate_id=c.candidate_id;
      continue;
    end if;
    select coalesce(o.owner_id,o.owner::text) into object_owner
      from storage.objects o where o.bucket_id='annonces' and o.name=path;
    if not found then
      update koteka_moderation.annonce_expired_photo_candidates set state='done',result_code='already_absent',completed_at=now()
        where candidate_id=c.candidate_id;
      continue;
    end if;
    if object_owner is distinct from c.owner_id::text or c.attempts>=8 then
      update koteka_moderation.annonce_expired_photo_candidates set state='review',
        result_code='owner_mismatch_or_attempt_limit' where candidate_id=c.candidate_id;
      continue;
    end if;
    insert into koteka_moderation.annonce_retired_photo_paths(path_digest,candidate_id) values(koteka_moderation.annonce_photo_digest(path),c.candidate_id)
    on conflict (path_digest) do nothing;
    if not exists(select 1 from koteka_moderation.annonce_retired_photo_paths r
        where r.path_digest=koteka_moderation.annonce_photo_digest(path) and r.candidate_id=c.candidate_id) then
      update koteka_moderation.annonce_expired_photo_candidates set state='retry',
        result_code='another_candidate_owns_reservation',next_attempt_at=now()+interval '1 day'
        where candidate_id=c.candidate_id;
      continue;
    end if;
    lease:=gen_random_uuid();
    update koteka_moderation.annonce_expired_photo_candidates set state='leased',
      object_path=path,lease_token=lease,lease_until=now()+interval '10 minutes',
      attempts=attempts+1,result_code='reserved'
      where candidate_id=c.candidate_id;
    claimed:=claimed||jsonb_build_array(jsonb_build_object('id',c.candidate_id,'token',lease,'path',path));
  end loop;
  return claimed;
end
$$;
revoke all on function public.koteka_claim_expired_photos(text) from public,anon,authenticated,service_role;
grant execute on function public.koteka_claim_expired_photos(text) to service_role;

-- Verify removal through read-only metadata after the worker calls Storage.
-- Network failures, interrupted invocations and stale leases are retryable.
create function public.koteka_finish_expired_photo(p_id uuid,p_token uuid)
returns boolean language plpgsql security definer set search_path=''
as $$
declare c koteka_moderation.annonce_expired_photo_candidates%rowtype; gone boolean;
begin
  if auth.uid() is not null or coalesce(auth.jwt()->>'role','')<>'service_role' then
    raise exception 'Non autorisé' using errcode='42501';
  end if;
  select q.* into c from koteka_moderation.annonce_expired_photo_candidates q
    where q.candidate_id=p_id for update;
  if not found or c.state<>'leased' or p_token is null or c.lease_token is distinct from p_token then return false; end if;
  if not exists(select 1 from koteka_moderation.annonce_retired_photo_paths r
    where r.path_digest=koteka_moderation.annonce_photo_digest(c.object_path) and r.candidate_id=p_id) then
    raise exception 'Réservation absente';
  end if;
  gone:=not exists(select 1 from storage.objects o where o.bucket_id='annonces' and o.name=c.object_path);
  update koteka_moderation.annonce_expired_photo_candidates set
    state=case when gone then 'done' when c.attempts>=8 then 'review' else 'retry' end,
    result_code=case when gone then 'confirmed_absent' else 'storage_not_yet_absent' end,
    completed_at=case when gone then now() else null end,
    next_attempt_at=now()+make_interval(mins=>least(1440,5*(1<<least(c.attempts,8)))),
    lease_token=null,lease_until=null
  where candidate_id=p_id;
  return gone;
end
$$;
revoke all on function public.koteka_finish_expired_photo(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.koteka_finish_expired_photo(uuid,uuid) to service_role;
revoke all on function koteka_moderation.annonce_photo_digest(text),koteka_moderation.annonce_photo_path(text),koteka_moderation.annonce_photo_has_reference(text) from public,anon,authenticated;
commit;
