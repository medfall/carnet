-- Tests de la migration 0012 (cocher les crédits payés). Base jetable, préparée
-- comme dans l'en-tête de 0007_espace_client.sql. Une erreur = un test raté.

insert into auth.users (id, phone, phone_confirmed_at) values
  ('00000000-0000-0000-0012-0000000000a1', '22242000001', now()), -- patron
  ('00000000-0000-0000-0012-0000000000c1', '22242000002', now()); -- cliente
insert into public.boutiques (id, nom, cree_par) values
  ('00000000-0000-0000-0012-00000000b0a1', 'Boutique', '00000000-0000-0000-0012-0000000000a1');
insert into public.clients (id, boutique_id, nom, telephone) values
  ('00000000-0000-0000-0012-0000000000f1', '00000000-0000-0000-0012-00000000b0a1', 'Cliente', '22242000002'),
  ('00000000-0000-0000-0012-0000000000f2', '00000000-0000-0000-0012-00000000b0a1', 'Autre', null);

create function pg_temp.verifier(ok boolean, quoi text) returns void language plpgsql as $$
begin
  if ok is not true then raise exception 'ÉCHEC : %', quoi; end if;
  raise notice 'ok : %', quoi;
end $$;
create function pg_temp.connecter(p text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0012-0000000000' || p)::text, false);
$$;
-- Ajoute une opération comme l'appli ; renvoie l'erreur, ou « ok ».
create function pg_temp.noter(n int, p_client text, p_type text, p_montant int, p_regle int default null, p_annule int default null)
returns text language plpgsql as $$
begin
  insert into public.operations (id, boutique_id, client_id, type, montant_mru, saisi_le, regle_operation_id, annule_operation_id)
  values (('00000000-0000-0000-0012-' || lpad(n::text, 12, '0'))::uuid, '00000000-0000-0000-0012-00000000b0a1',
    ('00000000-0000-0000-0012-0000000000' || p_client)::uuid, p_type, p_montant, '2026-12-20 12:00Z',
    ('00000000-0000-0000-0012-' || lpad(p_regle::text, 12, '0'))::uuid,
    ('00000000-0000-0000-0012-' || lpad(p_annule::text, 12, '0'))::uuid);
  return 'ok';
exception when others then return sqlerrm;
end $$;

set role authenticated;
select pg_temp.connecter('a1');
select pg_temp.verifier(pg_temp.noter(1, 'f1', 'credit', 60) = 'ok' and pg_temp.noter(2, 'f1', 'credit', 5000) = 'ok'
  and pg_temp.noter(3, 'f2', 'credit', 70) = 'ok', 'crédits avec une date passée acceptés');
select pg_temp.verifier(pg_temp.noter(4, 'f1', 'paiement', 5000, 2) = 'ok', 'paiement d''un crédit coché');
select pg_temp.verifier(pg_temp.noter(5, 'f1', 'paiement', 10) = 'ok', 'paiement sans crédit précis, comme avant');
select pg_temp.verifier(pg_temp.noter(6, 'f1', 'paiement', 70, 3) like 'Crédit à régler introuvable%', 'pas le crédit d''un autre client');
select pg_temp.verifier(pg_temp.noter(7, 'f1', 'paiement', 10, 5) like 'Crédit à régler introuvable%', 'pas un paiement');
select pg_temp.verifier(pg_temp.noter(8, 'f1', 'credit', 10, 1) <> 'ok', 'un crédit ne règle rien');
select pg_temp.verifier((select solde_mru from soldes_clients where client_id = '00000000-0000-0000-0012-0000000000f1') = 50, 'solde juste');

select pg_temp.connecter('c1');
select pg_temp.verifier((
  select o ->> 'regle_operation_id' = '00000000-0000-0000-0012-000000000002' and o ->> 'fiche' = '00000000-0000-0000-0012-0000000000f1'
  from jsonb_array_elements(mes_dettes() -> 0 -> 'operations') o where o ->> 'id' = '00000000-0000-0000-0012-000000000004'
), 'la cliente voit quel crédit est payé');
select pg_temp.verifier((mes_dettes() -> 0 ->> 'solde_mru')::int = 50, 'la cliente voit le même solde');

select pg_temp.connecter('a1');
select pg_temp.verifier(pg_temp.noter(9, 'f1', 'annulation', 5000, null, 4) = 'ok', 'le paiement d''un crédit coché s''annule');
reset role;
select pg_temp.verifier((select solde_mru from soldes_clients where client_id = '00000000-0000-0000-0012-0000000000f1') = 5050, 'le crédit est de nouveau dû');
