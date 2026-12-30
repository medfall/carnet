-- Tests de la migration 0013 (tableau de bord d'administration). Base jetable,
-- préparée comme dans l'en-tête de 0007_espace_client.sql. Une erreur = un test raté.
begin;
insert into auth.users (id, phone, phone_confirmed_at) values
  ('00000000-0000-0000-0013-0000000000ad', null, null),           -- administrateur
  ('00000000-0000-0000-0013-0000000000a1', '22243000001', now()), -- patron A
  ('00000000-0000-0000-0013-0000000000a2', '22243000002', now()), -- patron B, supprimé
  ('00000000-0000-0000-0013-0000000000c1', '22243000003', now()); -- client connecté
insert into private.admins (user_id) values ('00000000-0000-0000-0013-0000000000ad');
insert into public.boutiques (id, nom, quartier, cree_par) values
  ('00000000-0000-0000-0013-00000000b0a1', 'NomSecretA', 'QuartierSecret', '00000000-0000-0000-0013-0000000000a1'),
  ('00000000-0000-0000-0013-00000000b0a2', 'NomSecretB', 'QuartierSecret', '00000000-0000-0000-0013-0000000000a2');
insert into public.clients (id, boutique_id, nom, telephone) values
  ('00000000-0000-0000-0013-0000000000f1', '00000000-0000-0000-0013-00000000b0a1', 'ClientSecret', '22243000003'),
  ('00000000-0000-0000-0013-0000000000f2', '00000000-0000-0000-0013-00000000b0a2', 'ClientSecret2', null);
insert into public.operations (id, boutique_id, client_id, type, montant_mru, moyen, saisi_par, saisi_le, annule_operation_id) values
  ('00000000-0000-0000-0013-000000000001', '00000000-0000-0000-0013-00000000b0a1', '00000000-0000-0000-0013-0000000000f1', 'credit', 1000, null, '00000000-0000-0000-0013-0000000000a1', now(), null),
  ('00000000-0000-0000-0013-000000000002', '00000000-0000-0000-0013-00000000b0a1', '00000000-0000-0000-0013-0000000000f1', 'paiement', 300, 'bankily', '00000000-0000-0000-0013-0000000000a1', now(), null),
  ('00000000-0000-0000-0013-000000000003', '00000000-0000-0000-0013-00000000b0a1', '00000000-0000-0000-0013-0000000000f1', 'credit', 50000, null, '00000000-0000-0000-0013-0000000000a1', now(), null),
  ('00000000-0000-0000-0013-000000000004', '00000000-0000-0000-0013-00000000b0a1', '00000000-0000-0000-0013-0000000000f1', 'annulation', 50000, null, '00000000-0000-0000-0013-0000000000a1', now(), '00000000-0000-0000-0013-000000000003'),
  ('00000000-0000-0000-0013-000000000005', '00000000-0000-0000-0013-00000000b0a2', '00000000-0000-0000-0013-0000000000f2', 'credit', 20, null, '00000000-0000-0000-0013-0000000000a2', now(), null);
select private.supprimer_compte('00000000-0000-0000-0013-0000000000a2');
insert into private.statistiques values
  (current_date, 'credit', 7, 3), (current_date, 'annulation_credit', 7, 1), (current_date - 400, 'credit', 9, 1);

create function pg_temp.verifier(ok boolean, quoi text) returns void language plpgsql as $$
begin
  if ok is not true then raise exception 'ÉCHEC : %', quoi; end if;
  raise notice 'ok : %', quoi;
end $$;
create function pg_temp.connecter(p text, p_aal text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0013-0000000000' || p, 'aal', p_aal)::text, false);
$$;
create function pg_temp.essai(p text default '30j') returns text language plpgsql as $$
begin
  perform public.admin_statistiques(p);
  return 'ok';
exception when others then return sqlstate;
end $$;

-- Qui passe, qui ne passe pas
set role anon;
select pg_temp.verifier(pg_temp.essai() = '42501', 'visiteur refusé');
set role authenticated;
select set_config('request.jwt.claims', '', false);
select pg_temp.verifier(pg_temp.essai() = '42501', 'sans connexion refusé');
select pg_temp.connecter('a1', 'aal1');
select pg_temp.verifier(pg_temp.essai() = '42501', 'boutiquier refusé');
select pg_temp.connecter('a1', 'aal2');
select pg_temp.verifier(pg_temp.essai() = '42501', 'boutiquier avec second facteur refusé');
select pg_temp.connecter('ad', 'aal1');
select pg_temp.verifier(pg_temp.essai() = '42501', 'administrateur sans second facteur refusé');
select pg_temp.connecter('ad', 'aal2');
select pg_temp.verifier(pg_temp.essai() = 'ok' and pg_temp.essai('13s') = 'ok' and pg_temp.essai('12m') = 'ok', 'administrateur accepté');
select pg_temp.verifier(pg_temp.essai('x') = '22023', 'période inconnue refusée');
do $$ begin
  insert into private.admins (user_id) values ('00000000-0000-0000-0013-0000000000a1');
  raise exception 'ÉCHEC : on peut se nommer administrateur';
exception when insufficient_privilege then raise notice 'ok : personne ne se nomme administrateur';
end $$;

-- Les chiffres
select pg_temp.verifier(s #>> '{maintenant,boutiques}' = '1', 'boutique supprimée non comptée'),
  pg_temp.verifier(s #>> '{maintenant,encours_mru}' = '700', 'dettes sans annulation ni boutique supprimée'),
  pg_temp.verifier(s #>> '{maintenant,comptes_clients}' = '1', 'un compte client'),
  pg_temp.verifier(s #>> '{periode,credits_mru}' = '1034', 'crédits : 1000 + 20 + anonymes 14'),
  pg_temp.verifier(s #>> '{periode,credits_nb}' = '4', 'nombre de crédits'),
  pg_temp.verifier(s #>> '{periode,paiements_mru}' = '300', 'paiements'),
  pg_temp.verifier(jsonb_array_length(s -> 'serie') = 30, '30 jours'),
  pg_temp.verifier((select sum((x ->> 'credits_mru')::int) from jsonb_array_elements(s -> 'serie') x) = 1034, 'la série donne le même total'),
  pg_temp.verifier(s::text !~ 'Secret|22243|b0a1', 'ni nom, ni numéro, ni quartier isolé')
from (select admin_statistiques('30j') as s) t;
select pg_temp.verifier(jsonb_array_length(admin_statistiques('13s') -> 'serie') = 13, '13 semaines'),
  pg_temp.verifier(jsonb_array_length(admin_statistiques('12m') -> 'serie') = 12, '12 mois');
reset role;
select pg_temp.verifier(private.moment_saisie('019b7000-0000-7000-8000-000000000000', null)
  = to_timestamp(x'019b70000000'::bigint / 1000.0), 'heure lue dans un UUID v7');
rollback;
