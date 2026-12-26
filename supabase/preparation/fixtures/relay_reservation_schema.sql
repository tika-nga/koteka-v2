-- Test fixture ONLY: standalone disposable PG17, never apply to Supabase.
create role anon nologin;
create role authenticated nologin;
create schema auth;
create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz);
create function auth.uid() returns uuid language sql stable as $$
 select nullif(nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub','')::uuid
$$;
create function auth.jwt() returns jsonb language sql stable as $$
 select coalesce(nullif(current_setting('request.jwt.claims',true),'')::jsonb,'{}'::jsonb)
$$;
grant usage on schema auth to anon,authenticated;
grant execute on function auth.uid(),auth.jwt() to anon,authenticated;
create table public.annonces (
 id bigint primary key,
 user_id uuid references auth.users(id),
 price text,
 family text,
 is_active boolean not null,
 expires_at timestamptz not null
);

create table public.koteka_user_blocks(blocker_id uuid,blocked_id uuid);
create schema koteka_moderation;
create table koteka_moderation.suspensions(user_id uuid,until_at timestamptz);

-- Minimal fixture for privacy triggers only.
create table public.conversations(id uuid primary key, buyer_id uuid,seller_id uuid,annonce_id bigint);
create table public.messages(id uuid primary key default gen_random_uuid(),conversation_id uuid,sender_id uuid,text text,read_at timestamptz);
create table public.users(id uuid primary key,nickname text,email text);
grant usage on schema koteka_moderation to authenticated;

-- Test-only stand-in for the private Supabase Vault interface.
create role service_role nologin;
create schema vault;
create table vault.decrypted_secrets(name text,decrypted_secret text);
alter table public.annonces add column city text;
