-- Tests des migrations 0008 à 0010 (prévenir le client). Base jetable, préparée comme
-- dans l'en-tête de 0007_espace_client.sql. Une erreur = un test raté.

insert into auth.users (id, phone, phone_confirmed_at) values
  ('00000000-0000-0000-0008-0000000000a1', '22240000001', now()), -- boutiquier
  ('00000000-0000-0000-0008-0000000000a2', '22240000002', now()), -- autre boutiquier
  ('00000000-0000-0000-0008-0000000000c1', '33612345679', now()), -- cliente avec Carnet, numéro d'un autre pays
  ('00000000-0000-0000-0008-0000000000c2', '22240000012', null);  -- numéro jamais vérifié

insert into public.boutiques (id, nom, cree_par) values
  ('00000000-0000-0000-0008-00000000b0a1', 'Boutique A', '00000000-0000-0000-0008-0000000000a1');
insert into public.clients (id, boutique_id, nom, telephone) values
  ('00000000-0000-0000-0008-0000000000f1', '00000000-0000-0000-0008-00000000b0a1', 'Cliente', '33612345679'),
  ('00000000-0000-0000-0008-0000000000f2', '00000000-0000-0000-0008-00000000b0a1', 'Non vérifié', '22240000012'),
  ('00000000-0000-0000-0008-0000000000f3', '00000000-0000-0000-0008-00000000b0a1', 'Sans numéro', null),
  ('00000000-0000-0000-0008-0000000000f4', '00000000-0000-0000-0008-00000000b0a1', 'Le boutiquier', '22240000001');

create function pg_temp.verifier(ok boolean, quoi text) returns void language plpgsql as $$
begin
  if ok is not true then raise exception 'ÉCHEC : %', quoi; end if;
  raise notice 'ok : %', quoi;
end $$;
create function pg_temp.connecter(p uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p)::text, false);
$$;
-- Note une opération comme le fait l'appli, avec la RLS du boutiquier.
create function pg_temp.noter(p_id int, p_client text, p_type text, p_le timestamptz default now()) returns uuid
language plpgsql as $$
declare i uuid := ('20000000-0000-0000-0008-' || lpad(p_id::text, 12, '0'))::uuid;
begin
  perform pg_temp.connecter('00000000-0000-0000-0008-0000000000a1');
  set local role authenticated;
  insert into public.operations (id, boutique_id, client_id, type, montant_mru, description, saisi_le)
  values (i, '00000000-0000-0000-0008-00000000b0a1', ('00000000-0000-0000-0008-0000000000' || p_client)::uuid, p_type, 500, 'Riz 5 kg', p_le);
  reset role;
  return i;
end $$;
create function pg_temp.appels() returns bigint language sql as $$ select count(*) from net.appels $$;

-- Personne n'a Carnet
select pg_temp.noter(1, 'f1', 'credit');
select pg_temp.verifier(pg_temp.appels() = 0, 'aucun appel si le client n''a pas Carnet');

-- Inscriptions
set role authenticated;
select pg_temp.connecter('00000000-0000-0000-0008-0000000000c1');
select enregistrer_appareil('fid-c1', 'ar');
select enregistrer_appareil('fid-c1', 'fr');
select pg_temp.connecter('00000000-0000-0000-0008-0000000000c2');
select enregistrer_appareil('fid-c2', 'fr');
select pg_temp.connecter('00000000-0000-0000-0008-0000000000a1');
select enregistrer_appareil('fid-a1', 'fr');
select oublier_appareil('fid-c1');

select pg_temp.verifier(notif_client('00000000-0000-0000-0008-0000000000f1') = 'prevenu', 'cliente inscrite : reconnue, et un autre compte ne peut pas l''effacer');
select pg_temp.verifier(notif_client('00000000-0000-0000-0008-0000000000f2') = 'inconnu', 'numéro non vérifié : non');
select pg_temp.verifier(notif_client('00000000-0000-0000-0008-0000000000f3') = 'inconnu', 'sans numéro : non');
select pg_temp.verifier(notif_client('00000000-0000-0000-0008-0000000000f4') = 'inconnu', 'sa propre fiche : non');
select pg_temp.connecter('00000000-0000-0000-0008-0000000000a2');
select pg_temp.verifier(notif_client('00000000-0000-0000-0008-0000000000f1') = 'inconnu', 'interdit à une autre boutique');

-- Le client coupe ses notifications, puis les remet
select pg_temp.connecter('00000000-0000-0000-0008-0000000000c1');
select regler_notifications(false);
select oublier_appareil('fid-c1');
select pg_temp.connecter('00000000-0000-0000-0008-0000000000a2');
select pg_temp.verifier(notif_client('00000000-0000-0000-0008-0000000000f1') = 'inconnu', 'refus caché à une autre boutique');
select pg_temp.connecter('00000000-0000-0000-0008-0000000000a1');
select pg_temp.verifier(notif_client('00000000-0000-0000-0008-0000000000f1') = 'refuse', 'notifications coupées : refus');
select pg_temp.connecter('00000000-0000-0000-0008-0000000000c1');
select regler_notifications(true);
select pg_temp.connecter('00000000-0000-0000-0008-0000000000a1');
select pg_temp.verifier(notif_client('00000000-0000-0000-0008-0000000000f1') = 'inconnu', 'refus levé');
select pg_temp.connecter('00000000-0000-0000-0008-0000000000c1');
select enregistrer_appareil('fid-c1', 'fr');
reset role;

-- Pas encore mis en service
select pg_temp.noter(2, 'f1', 'credit');
select pg_temp.verifier(pg_temp.appels() = 0, 'sans adresse dans Vault : rien ne part');
insert into vault.decrypted_secrets values ('notifier_credit_url', 'https://exemple/notifier-credit'), ('notifier_credit_secret', 's3cret');

select pg_temp.noter(3, 'f1', 'credit');
select pg_temp.verifier((select count(*) = 1 and bool_and(body ->> 'operation_id' = '20000000-0000-0000-0008-000000000003' and headers ->> 'x-carnet-secret' = 's3cret') from net.appels), 'un crédit : un appel avec le secret');
select pg_temp.noter(4, 'f1', 'paiement');
select pg_temp.noter(5, 'f2', 'credit');
select pg_temp.noter(6, 'f3', 'credit');
select pg_temp.verifier(pg_temp.appels() = 1, 'ni paiement, ni numéro non vérifié, ni fiche sans numéro');

-- Ce que lit la fonction Edge
set role service_role;
select pg_temp.verifier(r - 'saisi_le' = '{"boutique": "Boutique A", "montant_mru": 500, "description": "Riz 5 kg", "appareils": [{"fid": "fid-c1", "langue": "fr"}]}', 'boutique, montant, détail, téléphone et dernière langue')
  from credit_a_notifier('20000000-0000-0000-0008-000000000003') r;
select pg_temp.verifier(credit_a_notifier('20000000-0000-0000-0008-000000000003') is null, 'une seule fois par crédit');
select pg_temp.verifier(credit_a_notifier('20000000-0000-0000-0008-000000000004') is null, 'pas pour un paiement');
select pg_temp.verifier(secret_notifier_valide('s3cret') and not secret_notifier_valide('autre'), 'secret vérifié');
reset role;

select pg_temp.noter(7, 'f4', 'credit');
select pg_temp.verifier(credit_a_notifier('20000000-0000-0000-0008-000000000007') is null, 'pas pour un crédit noté par soi-même');
select pg_temp.noter(8, 'f1', 'credit', now() - interval '8 days');
select pg_temp.verifier(credit_a_notifier('20000000-0000-0000-0008-000000000008') is null, 'pas pour un vieux crédit envoyé tard');
select pg_temp.verifier((select count(credit_a_notifier(pg_temp.noter(n, 'f1', 'credit'))) from generate_series(100, 139) n) = 29, '30 par jour au plus');

-- Une panne de l'envoi ne bloque pas le crédit
alter function net.http_post(text, jsonb, jsonb, jsonb, int) rename to http_post_en_panne;
select pg_temp.noter(9, 'f1', 'credit');
select pg_temp.verifier(exists (select 1 from operations where id = '20000000-0000-0000-0008-000000000009'), 'crédit gardé même si l''envoi échoue');
alter function net.http_post_en_panne(text, jsonb, jsonb, jsonb, int) rename to http_post;

-- Le téléphone change de compte, puis le compte est supprimé
set role authenticated;
select pg_temp.connecter('00000000-0000-0000-0008-0000000000a2');
select enregistrer_appareil('fid-c1', 'fr');
select pg_temp.connecter('00000000-0000-0000-0008-0000000000a1');
select pg_temp.verifier(notif_client('00000000-0000-0000-0008-0000000000f1') = 'inconnu', 'téléphone passé à un autre compte');
select pg_temp.connecter('00000000-0000-0000-0008-0000000000c1');
select enregistrer_appareil('fid-c1', 'fr');
select supprimer_mon_compte();
reset role;
select pg_temp.verifier(not exists (select 1 from private.appareils where fid = 'fid-c1'), 'compte supprimé : téléphone oublié');

select pg_temp.verifier(
  not has_function_privilege('authenticated', 'public.credit_a_notifier(uuid)', 'execute')
  and not has_function_privilege('authenticated', 'public.appareil_perdu(text)', 'execute')
  and not has_function_privilege('authenticated', 'public.secret_notifier_valide(text)', 'execute')
  and not has_function_privilege('anon', 'public.enregistrer_appareil(text, text)', 'execute')
  and not has_function_privilege('anon', 'public.notif_client(uuid)', 'execute')
  and not has_table_privilege('authenticated', 'private.appareils', 'select'),
  'fonctions et tables fermées à qui n''y a pas droit');
