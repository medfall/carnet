-- Tests de la migration 0007 (espace client), sur une base jetable :
--   createdb carnet_test
--   psql -v ON_ERROR_STOP=1 -d carnet_test -f supabase/tests/base_locale.sql
--   for f in supabase/migrations/*.sql; do grep -vE 'extension if not exists (pg_net|pg_cron)' "$f" | psql -v ON_ERROR_STOP=1 -d carnet_test; done
--   psql -v ON_ERROR_STOP=1 -d carnet_test -f supabase/tests/0007_espace_client.sql
-- Ne jamais lancer sur la vraie base. Une erreur = un test raté.

insert into auth.users (id, phone, phone_confirmed_at) values
  ('00000000-0000-0000-0000-0000000000a1', '22220000001', now()), -- boutiquier A
  ('00000000-0000-0000-0000-0000000000a2', '22220000002', now()), -- boutiquier B
  ('00000000-0000-0000-0000-0000000000c1', '22230000001', now()), -- cliente chez A et B
  ('00000000-0000-0000-0000-0000000000c2', '33612345678', now()), -- client chez A, numéro d'un autre pays
  ('00000000-0000-0000-0000-0000000000c3', '22230000001x', null), -- numéro jamais vérifié
  ('00000000-0000-0000-0000-0000000000c4', null, null);           -- compte sans numéro

insert into public.boutiques (id, nom, cree_par) values
  ('00000000-0000-0000-0000-00000000b0a1', 'Boutique A', '00000000-0000-0000-0000-0000000000a1'),
  ('00000000-0000-0000-0000-00000000b0a2', 'Boutique B', '00000000-0000-0000-0000-0000000000a2');

insert into public.clients (id, boutique_id, nom, telephone, note, archive) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-00000000b0a1', 'SURNOM', '22230000001', 'NOTE SECRETE', false),
  ('00000000-0000-0000-0000-0000000000f2', '00000000-0000-0000-0000-00000000b0a2', 'Autre fiche', '22230000001', null, false),
  ('00000000-0000-0000-0000-0000000000f3', '00000000-0000-0000-0000-00000000b0a1', 'Client 2', '33612345678', null, false),
  ('00000000-0000-0000-0000-0000000000f4', '00000000-0000-0000-0000-00000000b0a1', 'Sans numéro', null, null, false),
  ('00000000-0000-0000-0000-0000000000f5', '00000000-0000-0000-0000-00000000b0a1', 'Jamais vérifié', '22230000001x', null, false);

insert into public.operations (id, boutique_id, client_id, type, montant_mru, saisi_le, annule_operation_id, saisi_par) values
  -- Chez A : 1000 pris, 300 payés, 500 pris puis annulés -> 700
  ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000b0a1', '00000000-0000-0000-0000-0000000000f1', 'credit',     1000, '2026-12-01 10:00Z', null, null),
  ('10000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-00000000b0a1', '00000000-0000-0000-0000-0000000000f1', 'paiement',    300, '2026-12-02 10:00Z', null, null),
  ('10000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-00000000b0a1', '00000000-0000-0000-0000-0000000000f1', 'credit',      500, '2026-12-03 10:00Z', null, null),
  ('10000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-00000000b0a1', '00000000-0000-0000-0000-0000000000f1', 'annulation',  500, '2026-12-04 10:00Z', '10000000-0000-0000-0000-000000000003', null),
  -- Chez B : 2000
  ('10000000-0000-0000-0000-000000000005', '00000000-0000-0000-0000-00000000b0a2', '00000000-0000-0000-0000-0000000000f2', 'credit',     2000, '2026-12-05 10:00Z', null, null),
  -- Les autres clients de A
  ('10000000-0000-0000-0000-000000000006', '00000000-0000-0000-0000-00000000b0a1', '00000000-0000-0000-0000-0000000000f3', 'credit',       77, '2026-12-05 10:00Z', null, null),
  ('10000000-0000-0000-0000-000000000007', '00000000-0000-0000-0000-00000000b0a1', '00000000-0000-0000-0000-0000000000f4', 'credit',       88, '2026-12-05 10:00Z', null, null),
  ('10000000-0000-0000-0000-000000000008', '00000000-0000-0000-0000-00000000b0a1', '00000000-0000-0000-0000-0000000000f5', 'credit',       99, '2026-12-05 10:00Z', null, null);

create function pg_temp.verifier(ok boolean, quoi text) returns void language plpgsql as $$
begin
  if ok is not true then raise exception 'ÉCHEC : %', quoi; end if;
  raise notice 'ok : %', quoi;
end $$;

create function pg_temp.connecter(p uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p)::text, false);
$$;

set role authenticated;

select pg_temp.connecter('00000000-0000-0000-0000-0000000000c1');
select pg_temp.verifier(jsonb_array_length(mes_dettes()) = 2, 'la cliente voit ses deux boutiques');
select pg_temp.verifier(mes_dettes() -> 0 ->> 'nom' = 'Boutique B' and (mes_dettes() -> 0 ->> 'solde_mru')::int = 2000, 'la plus grosse dette d''abord');
select pg_temp.verifier((mes_dettes() -> 1 ->> 'solde_mru')::int = 700, 'solde avec paiement et annulation');
select pg_temp.verifier(
  (select array_agg((o ->> 'reste_mru')::int) from jsonb_array_elements(mes_dettes() -> 1 -> 'operations') o)
    = array[700, 1200, 700, 1000], 'reste dû après chaque opération, la plus récente d''abord');
select pg_temp.verifier((mes_dettes() -> 1 -> 'operations' -> 1 ->> 'annulee')::boolean, 'le crédit annulé est marqué');
select pg_temp.verifier(mes_dettes()::text !~ 'SECRETE|SURNOM|saisi_par|22230', 'ni note, ni surnom, ni auteur, ni numéro');
select pg_temp.verifier((select count(*) from clients) = 0 and (select count(*) from operations) = 0
  and (select count(*) from boutiques) = 0, 'aucun accès direct aux tables');

select pg_temp.connecter('00000000-0000-0000-0000-0000000000c2');
select pg_temp.verifier(jsonb_array_length(mes_dettes()) = 1 and (mes_dettes() -> 0 ->> 'solde_mru')::int = 77, 'l''autre client ne voit que sa dette');

select pg_temp.connecter('00000000-0000-0000-0000-0000000000a1');
select pg_temp.verifier(mes_dettes() = '[]', 'un boutiquier sans dette : liste vide');
select pg_temp.connecter('00000000-0000-0000-0000-0000000000c3');
select pg_temp.verifier(mes_dettes() = '[]', 'numéro non vérifié : rien');
select pg_temp.connecter('00000000-0000-0000-0000-0000000000c4');
select pg_temp.verifier(mes_dettes() = '[]', 'compte sans numéro : rien (pas les fiches sans numéro)');

reset role;
select pg_temp.verifier(not has_function_privilege('anon', 'public.mes_dettes()', 'execute'), 'interdit sans connexion');
-- Même solde que la vue du boutiquier
select pg_temp.verifier((select solde_mru from soldes_clients where client_id = '00000000-0000-0000-0000-0000000000f1') = 700, 'identique à soldes_clients');
