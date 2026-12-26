-- Vault stays private: no plaintext credential in source, SQL output or app.
-- A trusted operator creates koteka_photo_worker_secret in Vault; deleting it disables delivery.
create function public.koteka_authorize_photo_worker(p_digest text)
returns boolean language sql stable security definer set search_path='' as $$
 select coalesce(p_digest ~ '^[0-9a-f]{64}$' and exists(
 select 1 from vault.decrypted_secrets s where s.name='koteka_photo_worker_secret'
 and length(s.decrypted_secret)=64
 and encode(sha256(convert_to(s.decrypted_secret,'UTF8')),'hex')=p_digest),false)
$$;
revoke all on function public.koteka_authorize_photo_worker(text) from public,anon,authenticated,service_role;
grant execute on function public.koteka_authorize_photo_worker(text) to service_role;

-- RUN ONLY after isolated worker and lifecycle validation, with explicit launch authorization.
-- pg_net must be enabled. Store the public legacy anon JWT in Vault under koteka_photo_worker_gateway.
-- Generate the unique 64-character worker secret inside Vault, never in the app or Git.
-- The SQL below contains no live project URL or credentials; configure the actual origin securely.
-- To stop the worker, unschedule the cron job and remove koteka_photo_worker_secret from Vault.
-- The cron should POST to /functions/v1/koteka-expired-photo-cleanup with anon JWT and the Vault worker secret.
-- See annonce_photo_cleanup_README.md for safety checks; do not activate any external message delivery.
