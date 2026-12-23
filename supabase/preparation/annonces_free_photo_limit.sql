-- Additive, backwards-compatible: old APKs continue to use imageUrl.
-- Paid entitlements are deliberately inactive. Replace this constraint with
-- a server-controlled account entitlement check when pricing is defined.
alter table public.annonces
  add column if not exists photo_urls text[] not null default '{}'::text[];

alter table public.annonces
  add constraint annonces_free_photo_limit check (
    cardinality(photo_urls) <= 3
    and (
      cardinality(photo_urls) = 0
      or (
        array_ndims(photo_urls) = 1
        and array_lower(photo_urls, 1) = 1
        and array_position(photo_urls, null::text) is null
        and array_position(photo_urls, ''::text) is null
        and coalesce("imageUrl" = photo_urls[1], false)
        and (nullif(btrim("ImageUrl"), '') is null or "ImageUrl" = photo_urls[1])
      )
    )
  );

comment on column public.annonces.photo_urls is
  'Ordered listing photos; first URL mirrors imageUrl for older app versions. Empty array means legacy one-photo record.';
