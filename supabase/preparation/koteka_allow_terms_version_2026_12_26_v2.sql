-- Allow the terms version displayed by Koteka 1.0.0 build 10.
-- Keep earlier acceptances intact; leave RLS and column-level grants unchanged.
alter table public.koteka_terms_acceptances
  drop constraint koteka_terms_acceptances_terms_version_check,
  add constraint koteka_terms_acceptances_terms_version_check
    check (terms_version in ('2026-12-21-v1','2026-12-26-v2'));

-- Applied to production after isolated transaction test: authenticated
-- acceptance v1/v2 succeeds, arbitrary version rejected, accounts isolated.
-- Before a future terms version is released, extend the allowed versions
-- on the server and verify the actual authenticated client insertion.
