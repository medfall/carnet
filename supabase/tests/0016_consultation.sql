-- Tests de la migration 0016 (historique dans le tableau de bord). Base jetable,
-- préparée comme dans l'en-tête de 0007_espace_client.sql. Une erreur = un test raté.
begin;
insert into auth.users (id, phone, phone_confirmed_at) values
  ('00000000-0000-0000-0016-0000000000ad', null, null),
  ('00000000-0000-0000-0016-0000000000a1', '22246000001', now()),
  ('00000000-0000-0000-0016-0000000000a2', '22246000002', now()), -- compte supprimé
  ('00000000-0000-0000-0016-0000000000a3', '22246000003', now());
insert into private.admins (user_id) values ('00000000-0000-0000-0016-0000000000ad');
insert into public.boutiques (id, nom, quartier, cree_par) values
  ('00000000-0000-0000-0016-00000000b0a1', 'Épicerie Zed', 'Ksar', '00000000-0000-0000-0016-0000000000a1'),
  ('00000000-0000-0000-0016-00000000b0a2', 'Zed supprimée', null, '00000000-0000-0000-0016-0000000000a2'),
  ('00000000-0000-0000-0016-00000000b0a3', 'Autre', null, '00000000-0000-0000-0016-0000000000a3');
update public.membres set telephone = '22246000001' where boutique_id = '00000000-0000-0000-0016-00000000b0a1';
insert into public.clients (id, boutique_id, nom, telephone, note) values
  ('00000000-0000-0000-0016-0000000000f1', '00000000-0000-0000-0016-00000000b0a1', 'Mariem Zedou', '22236000001', 'note privée'),
  ('00000000-0000-0000-0016-0000000000f2', '00000000-0000-0000-0016-00000000b0a2', 'Zed cachée', '22236000001', null),
  ('00000000-0000-0000-0016-0000000000f3', '00000000-0000-0000-0016-00000000b0a3', 'Mariem', '22236000001', null);
insert into public.operations (id, boutique_id, client_id, type, montant_mru, description, saisi_par, saisi_le, annule_operation_id) values
  ('00000000-0000-0000-0016-000000000001', '00000000-0000-0000-0016-00000000b0a1', '00000000-0000-0000-0016-0000000000f1', 'credit', 1000, 'riz', '00000000-0000-0000-0016-0000000000a1', '2026-12-01 10:00Z', null),
  ('00000000-0000-0000-0016-000000000002', '00000000-0000-0000-0016-00000000b0a1', '00000000-0000-0000-0016-0000000000f1', 'paiement', 300, null, '00000000-0000-0000-0016-0000000000a1', '2026-12-02 10:00Z', null),
  ('00000000-0000-0000-0016-000000000003', '00000000-0000-0000-0016-00000000b0a1', '00000000-0000-0000-0016-0000000000f1', 'annulation', 300, null, '00000000-0000-0000-0016-0000000000a1', '2026-12-03 10:00Z', '00000000-0000-0000-0016-000000000002');
insert into public.operations (boutique_id, client_id, type, montant_mru, saisi_par, saisi_le)
  select '00000000-0000-0000-0016-00000000b0a3', '00000000-0000-0000-0016-0000000000f3', 'credit', 1,
    '00000000-0000-0000-0016-0000000000a3', '2026-11-01'::timestamptz + n * interval '1 minute' from generate_series(1, 130) n;
select private.supprimer_compte('00000000-0000-0000-0016-0000000000a2');

create function pg_temp.verifier(ok boolean, quoi text) returns void language plpgsql as $$
begin
  if ok is not true then raise exception 'ÉCHEC : %', quoi; end if;
  raise notice 'ok : %', quoi;
end $$;
create function pg_temp.connecter(p text, p_aal text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0016-0000000000' || p, 'aal', p_aal)::text, false);
$$;
create function pg_temp.essai(q text) returns text language plpgsql as $$
begin
  execute q;
  return 'ok';
exception when others then return sqlstate;
end $$;
-- Les trois portes, toutes refusées ?
create function pg_temp.tout_refuse() returns boolean language sql as $$
  select pg_temp.essai('select public.admin_rechercher(''zed'')') = '42501'
    and pg_temp.essai('select public.admin_boutique(''00000000-0000-0000-0016-00000000b0a1'')') = '42501'
    and pg_temp.essai('select public.admin_client(''00000000-0000-0000-0016-0000000000f1'')') = '42501';
$$;

set role anon;
select pg_temp.verifier(pg_temp.tout_refuse(), 'visiteur refusé');
set role authenticated;
select pg_temp.connecter('a1', 'aal2');
select pg_temp.verifier(pg_temp.tout_refuse(), 'boutiquier refusé, même avec second facteur');
select pg_temp.connecter('ad', 'aal1');
select pg_temp.verifier(pg_temp.tout_refuse(), 'administrateur sans second facteur refusé');
select pg_temp.connecter('ad', 'aal2');
select pg_temp.verifier(pg_temp.essai('select private.operations_admin(null, null, 0)') = '42501'
  and pg_temp.essai('select * from private.journal_admin') = '42501', 'fonctions internes et journal fermés');

-- Recherche
select pg_temp.verifier(pg_temp.essai('select public.admin_rechercher(''z'')') = '22023', 'deux caractères au moins'),
  pg_temp.verifier(pg_temp.essai('select public.admin_rechercher(''%%'')') = 'ok'
    and public.admin_rechercher('%%') = '{"boutiques": [], "clients": []}', 'pas de joker qui liste tout');
select pg_temp.verifier(r -> 'boutiques' -> 0 ->> 'nom' = 'Épicerie Zed' and jsonb_array_length(r -> 'boutiques') = 1, 'boutique trouvée, pas la supprimée'),
  pg_temp.verifier(r -> 'clients' -> 0 ->> 'nom' = 'Mariem Zedou' and jsonb_array_length(r -> 'clients') = 1, 'client trouvé, pas celui de la boutique supprimée')
from (select public.admin_rechercher(' ZED ') r) t;
select pg_temp.verifier(jsonb_array_length(public.admin_rechercher('36 00 00 01') -> 'clients') = 2, 'recherche par numéro, avec des espaces');

-- Fiches
select pg_temp.verifier(c ->> 'solde_mru' = '1000' and c ->> 'total' = '3', 'solde et nombre d''opérations'),
  pg_temp.verifier(c #>> '{operations,0,type}' = 'annulation' and c #>> '{operations,0,reste_mru}' = '1000'
    and c #>> '{operations,1,reste_mru}' = '700' and (c #>> '{operations,1,annulee}')::boolean
    and c #>> '{operations,2,description}' = 'riz', 'historique dans l''ordre, avec le reste dû'),
  pg_temp.verifier(jsonb_array_length(c -> 'autres') = 1, 'même numéro dans une autre boutique, pas la supprimée'),
  pg_temp.verifier(c::text not like '%privée%', 'note du boutiquier non montrée')
from (select public.admin_client('00000000-0000-0000-0016-0000000000f1') c) t;
select pg_temp.verifier(b ->> 'nom' = 'Autre' and b ->> 'total' = '130' and jsonb_array_length(b -> 'operations') = 100, 'boutique : 100 premières opérations')
from (select public.admin_boutique('00000000-0000-0000-0016-00000000b0a3') b) t;
select pg_temp.verifier(jsonb_array_length(b -> 'operations') = 30 and b #>> '{operations,29,reste_mru}' = '1' and not b ? 'clients', 'boutique : la suite')
from (select public.admin_boutique('00000000-0000-0000-0016-00000000b0a3', 100) b) t;
select pg_temp.verifier(pg_temp.essai('select public.admin_boutique(''00000000-0000-0000-0016-00000000b0a2'')') = 'P0002'
  and pg_temp.essai('select public.admin_client(''00000000-0000-0000-0016-0000000000f2'')') = 'P0002', 'compte supprimé introuvable');
reset role;
select pg_temp.verifier((select count(*) from private.journal_admin where action = 'client' and cible = '00000000-0000-0000-0016-0000000000f1') = 1
  and (select count(*) from private.journal_admin where action = 'boutique') = 2
  and (select count(*) from private.journal_admin where action = 'recherche') >= 3
  and not exists (select 1 from private.journal_admin where admin_id <> '00000000-0000-0000-0016-0000000000ad'), 'chaque consultation est notée');
rollback;
