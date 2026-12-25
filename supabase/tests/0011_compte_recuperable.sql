-- Tests de la migration 0011 (compte supprimé, récupérable 30 jours). Base jetable,
-- préparée comme dans l'en-tête de 0007_espace_client.sql. Une erreur = un test raté.

insert into auth.users (id, phone, phone_confirmed_at) values
  ('00000000-0000-0000-0011-0000000000a1', '22241000001', now()), -- patron A
  ('00000000-0000-0000-0011-0000000000a2', '22241000002', now()), -- patron B, reste
  ('00000000-0000-0000-0011-0000000000e1', '22241000003', now()), -- assistant chez A et B
  ('00000000-0000-0000-0011-0000000000c1', '22241000004', now()); -- cliente chez A et B
insert into public.boutiques (id, nom, quartier, cree_par) values
  ('00000000-0000-0000-0011-00000000b0a1', 'BOUTIQUE_A', 'QUARTIER_A', '00000000-0000-0000-0011-0000000000a1'),
  ('00000000-0000-0000-0011-00000000b0a2', 'BOUTIQUE_B', null, '00000000-0000-0000-0011-0000000000a2');
insert into public.membres (boutique_id, user_id, telephone, nom, actif) values
  ('00000000-0000-0000-0011-00000000b0a1', '00000000-0000-0000-0011-0000000000e1', '22241000003', 'ASSISTANT', true),
  ('00000000-0000-0000-0011-00000000b0a1', null, '22241000009', 'DESACTIVE', false),
  ('00000000-0000-0000-0011-00000000b0a2', '00000000-0000-0000-0011-0000000000e1', '22241000003', 'ASSISTANT', true);
insert into public.clients (id, boutique_id, nom, telephone, note) values
  ('00000000-0000-0000-0011-0000000000f1', '00000000-0000-0000-0011-00000000b0a1', 'CLIENTE', '22241000004', 'NOTE_A'),
  ('00000000-0000-0000-0011-0000000000f2', '00000000-0000-0000-0011-00000000b0a2', 'CLIENTE', '22241000004', null);
insert into public.operations (id, boutique_id, client_id, type, montant_mru, description, saisi_par, saisi_le, annule_operation_id) values
  ('00000000-0000-0000-0011-000000000001', '00000000-0000-0000-0011-00000000b0a1', '00000000-0000-0000-0011-0000000000f1', 'credit', 1000, 'DETAIL_A', '00000000-0000-0000-0011-0000000000a1', '2026-12-01 10:00Z', null),
  ('00000000-0000-0000-0011-000000000002', '00000000-0000-0000-0011-00000000b0a1', '00000000-0000-0000-0011-0000000000f1', 'credit', 1000, null, '00000000-0000-0000-0011-0000000000e1', '2026-12-01 23:59Z', null),
  ('00000000-0000-0000-0011-000000000003', '00000000-0000-0000-0011-00000000b0a1', '00000000-0000-0000-0011-0000000000f1', 'annulation', 1000, null, '00000000-0000-0000-0011-0000000000a1', '2026-12-02 10:00Z', '00000000-0000-0000-0011-000000000002'),
  ('00000000-0000-0000-0011-000000000004', '00000000-0000-0000-0011-00000000b0a1', '00000000-0000-0000-0011-0000000000f1', 'paiement', 300, null, '00000000-0000-0000-0011-0000000000a1', '2026-12-03 10:00Z', null),
  ('00000000-0000-0000-0011-000000000005', '00000000-0000-0000-0011-00000000b0a2', '00000000-0000-0000-0011-0000000000f2', 'credit', 50, null, '00000000-0000-0000-0011-0000000000e1', now(), null);
insert into private.codes_activation (empreinte, type, formule, duree_mois, note, utilise_le, utilise_par, boutique_id) values
  ('test-0011', 'formule', 'pro', 1, 'REF_PAIEMENT', now(), '00000000-0000-0000-0011-0000000000a1', '00000000-0000-0000-0011-00000000b0a1');
insert into private.appareils (fid, user_id) values ('fid-11', '00000000-0000-0000-0011-0000000000c1');
insert into auth.sessions (user_id) values ('00000000-0000-0000-0011-0000000000a1'), ('00000000-0000-0000-0011-0000000000a2');

create function pg_temp.verifier(ok boolean, quoi text) returns void language plpgsql as $$
begin
  if ok is not true then raise exception 'ÉCHEC : %', quoi; end if;
  raise notice 'ok : %', quoi;
end $$;
create function pg_temp.connecter(p text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', u.id, 'phone', u.phone)::text, false)
  from auth.users u where u.id = ('00000000-0000-0000-0011-0000000000' || p)::uuid;
$$;
grant select on auth.users to authenticated;
-- Contenu visible par l'appli : boutiques, membres, clients, operations.
create function pg_temp.vu() returns text language sql as $$
  select concat_ws('/', (select count(*) from public.boutiques), (select count(*) from public.membres),
    (select count(*) from public.clients), (select count(*) from public.operations));
$$;
create function pg_temp.vieillir(p text) returns void language sql as $$
  update private.comptes_supprimes set supprime_le = now() - interval '30 days 1 minute'
  where user_id = ('00000000-0000-0000-0011-0000000000' || p)::uuid;
$$;
create temp table avant as select * from public.membres where boutique_id::text like '00000000-0000-0000-0011-%';

-- Le patron supprime son compte
set role authenticated;
select pg_temp.connecter('a1');
select pg_temp.verifier(pg_temp.vu() = '1/3/1/4', 'avant : le patron voit tout');
select pg_temp.verifier(effacement_prevu_le() is null, 'compte normal : pas de date');
select supprimer_mon_compte();
select pg_temp.verifier(effacement_prevu_le() between now() + interval '29 days 23 hours' and now() + interval '30 days', 'effacement dans 30 jours');
select pg_temp.verifier(pg_temp.vu() = '0/0/0/0', 'supprimé : le patron ne voit plus rien');
select pg_temp.verifier(rejoindre_boutiques() = 0 and pg_temp.vu() = '0/0/0/0', 'se reconnecter ne rouvre rien');
do $$ begin
  insert into public.boutiques (nom, cree_par) values ('X', auth.uid());
  raise exception 'ÉCHEC : boutique créée par un compte supprimé';
exception when insufficient_privilege then raise notice 'ok : pas de nouvelle boutique'; end $$;
select pg_temp.connecter('e1');
select pg_temp.verifier(pg_temp.vu() = '1/2/1/1', 'l''assistant garde seulement l''autre boutique');
do $$ begin
  insert into public.operations (boutique_id, client_id, type, montant_mru)
  values ('00000000-0000-0000-0011-00000000b0a1', '00000000-0000-0000-0011-0000000000f1', 'credit', 1);
  raise exception 'ÉCHEC : crédit noté dans une boutique supprimée';
exception when insufficient_privilege then raise notice 'ok : crédit refusé'; end $$;
select pg_temp.connecter('c1');
select pg_temp.verifier(jsonb_array_length(mes_dettes()) = 1 and mes_dettes() -> 0 ->> 'nom' = 'BOUTIQUE_B', 'la cliente ne voit plus la boutique supprimée');
reset role;
select pg_temp.verifier((select count(*) from public.operations where boutique_id = '00000000-0000-0000-0011-00000000b0a1') = 4, 'rien n''est effacé');
select pg_temp.verifier(private.compte_du_client('00000000-0000-0000-0011-0000000000f1') is null
  and private.compte_du_client('00000000-0000-0000-0011-0000000000f2') is not null, 'pas de notification de la boutique supprimée');
select pg_temp.verifier((select array_agg(user_id::text) from auth.sessions where user_id::text like '%0011%') = '{00000000-0000-0000-0011-0000000000a2}', 'ses téléphones sont déconnectés, pas les autres');
select pg_temp.verifier(private.effacer_comptes_expires() = 0, 'pas effacé avant 30 jours');

-- L'assistant supprime aussi le sien, puis le patron revient
set role authenticated;
select pg_temp.connecter('e1');
select supprimer_mon_compte();
select pg_temp.connecter('a2');
select pg_temp.verifier(pg_temp.vu() = '1/1/1/1', 'l''autre patron ne voit plus l''assistant, garde ses opérations');
select pg_temp.connecter('a1');
select pg_temp.verifier(recuperer_mon_compte(), 'récupéré, avec sa boutique');
select pg_temp.verifier(effacement_prevu_le() is null and pg_temp.vu() = '1/2/1/4', 'tout est revenu, sauf l''assistant supprimé');
select pg_temp.connecter('e1');
select pg_temp.verifier(recuperer_mon_compte() and pg_temp.vu() = '2/5/2/5', 'l''assistant retrouve ses deux boutiques');
reset role;
select pg_temp.verifier(not exists ((select * from avant except select * from public.membres)) and not exists (select 1 from private.membres_retires), 'équipes identiques, membre désactivé compris');

-- Le patron a rajouté le numéro entre-temps
set role authenticated;
select pg_temp.connecter('e1');
select supprimer_mon_compte();
select pg_temp.connecter('a2');
insert into public.membres (boutique_id, telephone, nom) values ('00000000-0000-0000-0011-00000000b0a2', '22241000003', 'NOUVEAU');
select pg_temp.connecter('e1');
select recuperer_mon_compte();
select pg_temp.verifier((select count(*) = 1 and min(nom) = 'NOUVEAU' from public.membres where user_id = auth.uid() and boutique_id::text like '%b0a2'), 'numéro rajouté : une seule place, reliée');

-- Une cliente supprime son compte, puis revient
select pg_temp.connecter('c1');
select supprimer_mon_compte();
select pg_temp.verifier(mes_dettes() = '[]', 'cliente supprimée : plus de dettes affichées');
select enregistrer_appareil('fid-11', 'fr');
reset role;
select pg_temp.verifier(private.compte_du_client('00000000-0000-0000-0011-0000000000f2') is null, 'plus de notification, même si son téléphone se réinscrit');
set role authenticated;
select pg_temp.verifier(not recuperer_mon_compte(), 'cliente récupérée, sans boutique');
select pg_temp.verifier(jsonb_array_length(mes_dettes()) = 2, 'ses dettes sont de nouveau affichées');

-- 30 jours passent : assistant puis patron
select pg_temp.connecter('e1');
select supprimer_mon_compte();
reset role;
select pg_temp.vieillir('e1');
select pg_temp.verifier(private.effacer_comptes_expires() = 1, 'assistant effacé');
select pg_temp.verifier(not exists (select 1 from auth.users where phone = '22241000003')
  and not exists (select 1 from private.membres_retires)
  and (select saisi_par is null from public.operations where id = '00000000-0000-0000-0011-000000000005')
  and not exists (select 1 from private.statistiques), 'ses opérations restent chez les patrons, sans son nom');
set role authenticated;
select pg_temp.connecter('a1');
select supprimer_mon_compte();
reset role;
insert into private.statistiques values ('2026-12-01', 'credit', 1000, 5);
select pg_temp.vieillir('a1');
set role authenticated;
select supprimer_mon_compte();
reset role;
select pg_temp.verifier(private.effacer_comptes_expires() = 1, 'patron effacé, une 2e demande n''a pas repoussé la date');
select pg_temp.verifier((select array_agg(concat_ws(' ', jour, type, montant_mru, nombre) order by jour, type) from private.statistiques)
  = '{2026-12-01 credit 1000 7,2026-12-02 annulation_credit 1000 1,2026-12-03 paiement 300 1}', 'restent les totaux, ajoutés aux anciens');
select pg_temp.verifier((select count(distinct xmin::text) = 1 from private.statistiques), 'lignes anciennes et nouvelles indiscernables');

-- Plus aucune trace, dans aucune colonne d'aucune table
do $$
declare r record; n bigint;
begin
  for r in select format('%I.%I', schemaname, tablename) as nom from pg_tables
           where schemaname in ('public', 'private', 'auth', 'cron') loop
    execute format('select count(*) from %s x where x::text ~ %L', r.nom,
      'BOUTIQUE_A|QUARTIER_A|DETAIL_A|NOTE_A|REF_PAIEMENT|DESACTIVE|22241000001|22241000003|22241000009|0011-0000000000a1|0011-00000000b0a1|0011-0000000000f1|0011-00000000000[1-4]')
      into n;
    if n > 0 then raise exception 'ÉCHEC : trace dans %', r.nom; end if;
  end loop;
  raise notice 'ok : aucun nom, numéro, note, description ni identifiant';
end $$;
set role authenticated;
select pg_temp.connecter('a2');
select pg_temp.verifier(pg_temp.vu() = '1/1/1/1', 'l''autre boutique est intacte');
reset role;

select pg_temp.verifier((select count(*) = 1 from cron.job where command = 'select private.effacer_comptes_expires()'), 'tâche quotidienne programmée');
select pg_temp.verifier(
  not has_function_privilege('anon', 'public.supprimer_mon_compte()', 'execute')
  and not has_function_privilege('anon', 'public.recuperer_mon_compte()', 'execute')
  and not has_function_privilege('authenticated', 'private.supprimer_compte(uuid)', 'execute')
  and not has_function_privilege('authenticated', 'private.effacer_comptes_expires()', 'execute')
  and not has_table_privilege('authenticated', 'private.statistiques', 'select')
  and not has_table_privilege('authenticated', 'private.membres_retires', 'select'),
  'fonctions et tables fermées à qui n''y a pas droit');
