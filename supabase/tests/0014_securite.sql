-- Tests de la migration 0014 (sécurité). Base jetable, préparée comme dans
-- l'en-tête de 0007_espace_client.sql. Une erreur = un test raté.

create function pg_temp.verifier(ok boolean, quoi text) returns void language plpgsql as $$
begin
  if ok is not true then raise exception 'ÉCHEC : %', quoi; end if;
  raise notice 'ok : %', quoi;
end $$;
create function pg_temp.connecter(p text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0014-0000000000' || p)::text, false);
$$;
-- Lance une requête ; renvoie l'erreur, ou « ok ».
create function pg_temp.essayer(q text) returns text language plpgsql as $$
begin
  execute q;
  return 'ok';
exception when others then return sqlerrm;
end $$;

-- 1. Mots de passe
insert into auth.users (id, phone, phone_confirmed_at, email, encrypted_password) values
  ('00000000-0000-0000-0014-0000000000a1', '22244000001', now(), null, 'pirate'), -- créateur
  ('00000000-0000-0000-0014-0000000000a2', '22244000002', now(), null, 'pirate'), -- second patron
  ('00000000-0000-0000-0014-0000000000e1', '22244000003', now(), null, null),     -- assistant
  ('00000000-0000-0000-0014-0000000000d1', null, null, 'admin@exemple.test', 'secret');
select pg_temp.verifier(not exists (select from auth.users where phone like '222440%' and encrypted_password is not null),
  'numéro inscrit avec un mot de passe : mot de passe retiré');
update auth.users set encrypted_password = 'encore' where phone = '22244000001';
select pg_temp.verifier((select encrypted_password from auth.users where phone = '22244000001') is null,
  'mot de passe ajouté ensuite : retiré aussi');
update auth.users set encrypted_password = 'nouveau' where email = 'admin@exemple.test';
select pg_temp.verifier((select encrypted_password from auth.users where email = 'admin@exemple.test') = 'nouveau',
  'compte par e-mail : mot de passe gardé');

insert into public.boutiques (id, nom, cree_par) values
  ('00000000-0000-0000-0014-00000000b0a1', 'Boutique', '00000000-0000-0000-0014-0000000000a1');
insert into public.membres (boutique_id, user_id, telephone, role) values
  ('00000000-0000-0000-0014-00000000b0a1', '00000000-0000-0000-0014-0000000000a2', '22244000002', 'patron'),
  ('00000000-0000-0000-0014-00000000b0a1', '00000000-0000-0000-0014-0000000000e1', '22244000003', 'employe');

-- 2. Fiche archivée, formule Gratuit déjà pleine : la limite ne bloque pas le retour
insert into public.clients (id, boutique_id, nom, archive) values
  ('00000000-0000-0000-0014-0000000000f1', '00000000-0000-0000-0014-00000000b0a1', 'Archivé', true);
insert into public.clients (boutique_id, nom)
  select '00000000-0000-0000-0014-00000000b0a1', 'Client ' || n from generate_series(1, 35) n;
update public.parametres set lancement_gratuit = false;

set role authenticated;
select pg_temp.connecter('e1');
select pg_temp.verifier(pg_temp.essayer($$insert into public.operations (id, boutique_id, client_id, type, montant_mru) values
  ('00000000-0000-0000-0014-000000000001', '00000000-0000-0000-0014-00000000b0a1', '00000000-0000-0000-0014-0000000000f1', 'credit', 500)$$) = 'ok',
  'crédit sur une fiche archivée accepté');
select pg_temp.verifier((select not archive from public.clients where id = '00000000-0000-0000-0014-0000000000f1'), 'la fiche revient dans la liste');
select pg_temp.verifier(pg_temp.essayer($$insert into public.operations (boutique_id, client_id, type, montant_mru) values
  ('00000000-0000-0000-0014-00000000b0a1', '00000000-0000-0000-0014-0000000000f1', 'paiement', 500)$$) = 'ok', 'client remboursé');
select pg_temp.verifier(pg_temp.essayer($$update public.clients set archive = true where id = '00000000-0000-0000-0014-0000000000f1'$$) = 'ok', 'archivage accepté');
select pg_temp.verifier((select archive from public.clients where id = '00000000-0000-0000-0014-0000000000f1'), 'on peut toujours archiver à zéro');

-- 3. Créateur
select pg_temp.connecter('a2');
select pg_temp.verifier(pg_temp.essayer($$update public.boutiques set cree_par = auth.uid()$$) like 'Le créateur de la boutique ne se change pas%', 'créateur protégé');
select pg_temp.verifier(pg_temp.essayer($$update public.boutiques set nom = 'Nouveau nom', cree_par = cree_par$$) = 'ok', 'modification acceptée');
select pg_temp.verifier((select nom from public.boutiques where id = '00000000-0000-0000-0014-00000000b0a1') = 'Nouveau nom', 'renommer la boutique marche toujours');

-- 4. Limites
select pg_temp.verifier(pg_temp.essayer($$insert into public.operations (boutique_id, client_id, type, montant_mru) values
  ('00000000-0000-0000-0014-00000000b0a1', '00000000-0000-0000-0014-0000000000f1', 'credit', 1000000000)$$) like '%operations_montant_max%', 'montant trop grand refusé');
select pg_temp.verifier(pg_temp.essayer($$insert into public.operations (boutique_id, client_id, type, montant_mru) values
  ('00000000-0000-0000-0014-00000000b0a1', '00000000-0000-0000-0014-0000000000f1', 'credit', 999999999)$$) = 'ok', 'montant maximum de l''appli accepté');
select pg_temp.verifier(pg_temp.essayer($$insert into public.operations (boutique_id, client_id, type, montant_mru, description) values
  ('00000000-0000-0000-0014-00000000b0a1', '00000000-0000-0000-0014-0000000000f1', 'credit', 1, repeat('x', 2001))$$) like '%operations_description_max%', 'texte trop long refusé');
select pg_temp.verifier(pg_temp.essayer($$update public.clients set nom = repeat('x', 201) where id = '00000000-0000-0000-0014-0000000000f1'$$) like '%clients_textes_max%', 'nom trop long refusé');
reset role;
update public.parametres set lancement_gratuit = true;
