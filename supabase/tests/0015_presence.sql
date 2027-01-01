-- Tests de la migration 0015 (présence). Base jetable, préparée comme dans
-- l'en-tête de 0007_espace_client.sql. Une erreur = un test raté.
begin;
insert into auth.users (id, phone, phone_confirmed_at) values
  ('00000000-0000-0000-0015-0000000000ad', null, null),
  ('00000000-0000-0000-0015-0000000000a1', '22245000001', now()), -- patron
  ('00000000-0000-0000-0015-0000000000a2', '22245000002', now()), -- assistant
  ('00000000-0000-0000-0015-0000000000c1', '22245000003', now()), -- client
  ('00000000-0000-0000-0015-0000000000c2', '22245000004', now()), -- client, parti
  ('00000000-0000-0000-0015-0000000000c3', '22245000005', now()); -- client, compte supprimé
insert into private.admins (user_id) values ('00000000-0000-0000-0015-0000000000ad');
insert into public.boutiques (id, nom, cree_par) values
  ('00000000-0000-0000-0015-00000000b0a1', 'B', '00000000-0000-0000-0015-0000000000a1');
insert into public.membres (boutique_id, user_id, telephone) values
  ('00000000-0000-0000-0015-00000000b0a1', '00000000-0000-0000-0015-0000000000a2', '22245000002');

create function pg_temp.verifier(ok boolean, quoi text) returns void language plpgsql as $$
begin
  if ok is not true then raise exception 'ÉCHEC : %', quoi; end if;
  raise notice 'ok : %', quoi;
end $$;
create function pg_temp.connecter(p text, p_aal text default 'aal1') returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0015-0000000000' || p, 'aal', p_aal)::text, false);
$$;
create function pg_temp.essai(q text) returns text language plpgsql as $$
begin
  execute q;
  return 'ok';
exception when others then return sqlstate;
end $$;

set role anon;
select pg_temp.verifier(pg_temp.essai('select signaler_presence()') = '42501', 'visiteur : pas de signal');
select pg_temp.verifier(pg_temp.essai('select admin_en_ligne()') = '42501', 'visiteur : pas de chiffres');
set role authenticated;
select pg_temp.connecter('a1'), signaler_presence();
select signaler_presence(); -- deux fois : une seule ligne
select pg_temp.connecter('a2'), signaler_presence();
select pg_temp.connecter('c1'), signaler_presence();
select pg_temp.connecter('c2'), signaler_presence();
select pg_temp.connecter('c3'), signaler_presence();
select public.supprimer_mon_compte();
select pg_temp.verifier(pg_temp.essai('select signaler_presence()') = 'ok', 'compte supprimé : ignoré sans erreur');
select pg_temp.verifier(pg_temp.essai('select * from private.presences') = '42501', 'table invisible depuis l''appli');
select pg_temp.connecter('a1', 'aal2');
select pg_temp.verifier(pg_temp.essai('select admin_en_ligne()') = '42501', 'boutiquier refusé');
select pg_temp.connecter('ad');
select pg_temp.verifier(pg_temp.essai('select admin_en_ligne()') = '42501', 'administrateur sans second facteur refusé');
reset role;
update private.presences set vu_le = now() - interval '6 minutes' where user_id = '00000000-0000-0000-0015-0000000000c2';
set role authenticated;
select pg_temp.connecter('ad', 'aal2');
select pg_temp.verifier(admin_en_ligne() = '{"boutiquiers": 2, "clients": 1}', 'patron et assistant, un client');
reset role;
update private.presences set vu_le = now() - interval '2 hours';
do $$ begin execute (select command from cron.job where jobname = 'oublier-presences'); end $$;
select pg_temp.verifier((select count(*) from private.presences) = 0, 'rien n''est gardé après une heure');
rollback;
