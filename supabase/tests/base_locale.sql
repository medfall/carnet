-- Imite le strict nécessaire de Supabase sur un PostgreSQL vide,
-- pour lancer les migrations et les tests. Jamais sur la vraie base.
do $$ begin
  if not exists (select from pg_roles where rolname = 'anon') then create role anon; end if;
  if not exists (select from pg_roles where rolname = 'authenticated') then create role authenticated; end if;
  if not exists (select from pg_roles where rolname = 'service_role') then create role service_role; end if;
end $$;
create schema auth;
grant usage on schema auth to anon, authenticated;
create table auth.users (id uuid primary key, phone text unique, phone_confirmed_at timestamptz,
  email text, encrypted_password text);
create table auth.sessions (id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade);
create function auth.jwt() returns jsonb language sql stable as
  $$ select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb $$;
create function auth.uid() returns uuid language sql stable as
  $$ select (auth.jwt() ->> 'sub')::uuid $$;
-- Comme sur Supabase : l'API a accès aux nouvelles tables et fonctions, la RLS filtre.
alter default privileges in schema public grant all on tables to anon, authenticated;
alter default privileges in schema public grant execute on functions to anon, authenticated;
-- Vault et pg_net, réduits à ce que la migration 0008 utilise : net.http_post note
-- l'appel au lieu de l'envoyer.
create schema vault;
create table vault.decrypted_secrets (name text unique, decrypted_secret text);
create schema net;
create table net.appels (id bigint generated always as identity, url text, body jsonb, headers jsonb);
create function net.http_post(url text, body jsonb default '{}', params jsonb default '{}',
  headers jsonb default '{}', timeout_milliseconds int default 5000)
returns bigint language sql as
  $$ insert into net.appels (url, body, headers) values (url, body, headers) returning id $$;
-- pg_cron, réduit à ce que la migration 0011 utilise.
create schema cron;
create table cron.job (jobname text, schedule text, command text);
create function cron.schedule(text, text, text) returns bigint language sql as
  $$ insert into cron.job values ($1, $2, $3); select 1::bigint $$;
