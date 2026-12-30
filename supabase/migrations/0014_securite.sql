-- =====================================================================
-- carnet-credit · 0014
-- Durcissement côté serveur, sans changement dans l'appli.
--
-- 1. Un compte avec un numéro n'a jamais de mot de passe : on y entre
--    seulement par le code reçu. (Le compte d'administration, par e-mail,
--    n'est pas concerné.)
-- 2. Une fiche archivée dont le solde n'est plus à zéro revient dans la liste.
-- 3. Le créateur d'une boutique ne se change pas depuis l'appli.
-- 4. Montant maximum par opération (le même que dans l'appli) et longueur
--    maximum des textes.
--
-- Revenir en arrière :
--   drop trigger telephone_sans_mot_de_passe on auth.users;
--   drop trigger rouvrir_fiche_archivee on public.operations;
--   drop trigger proteger_createur on public.boutiques;
--   alter table … drop constraint … (noms ci-dessous).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Pas de mot de passe sur un compte avec un numéro
-- ---------------------------------------------------------------------
create or replace function private.telephone_sans_mot_de_passe()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if coalesce(new.phone, '') <> '' then
    new.encrypted_password := null;
  end if;
  return new;
end;
$$;

create trigger telephone_sans_mot_de_passe
  before insert or update on auth.users
  for each row execute function private.telephone_sans_mot_de_passe();

-- Supabase en avait tiré un au hasard pour chaque compte ; personne ne s'en sert.
update auth.users set encrypted_password = null
where coalesce(phone, '') <> '' and encrypted_password is not null;

-- ---------------------------------------------------------------------
-- 2. Pas de dette cachée sur une fiche archivée
-- ---------------------------------------------------------------------
-- security definer : la limite de clients (0005) ne doit pas bloquer ce retour.
create or replace function private.rouvrir_fiche_archivee()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  archivee boolean;
begin
  -- Le verrou fait attendre un archivage en cours sur un autre téléphone.
  select c.archive into archivee from public.clients c
   where c.id = new.client_id for no key update;
  if archivee and (select s.solde_mru from public.soldes_clients s
                   where s.client_id = new.client_id) <> 0 then
    update public.clients set archive = false where id = new.client_id;
  end if;
  return null;
end;
$$;
revoke all on function private.rouvrir_fiche_archivee() from public;

create trigger rouvrir_fiche_archivee
  after insert on public.operations
  for each row execute function private.rouvrir_fiche_archivee();

-- ---------------------------------------------------------------------
-- 3. Le créateur d'une boutique ne change pas
-- ---------------------------------------------------------------------
create or replace function private.proteger_createur()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if current_user in ('authenticated', 'anon') then
    raise exception 'Le créateur de la boutique ne se change pas.';
  end if;
  return new; -- serveur, SQL Editor : pas de restriction
end;
$$;

create trigger proteger_createur
  before update on public.boutiques
  for each row when (new.cree_par is distinct from old.cree_par)
  execute function private.proteger_createur();

-- ---------------------------------------------------------------------
-- 4. Limites de taille
-- ---------------------------------------------------------------------
alter table public.operations
  add constraint operations_montant_max check (montant_mru <= 999999999),
  add constraint operations_description_max check (length(description) <= 2000);
alter table public.clients
  add constraint clients_textes_max check (
    length(nom) <= 200 and coalesce(length(telephone), 0) <= 30 and coalesce(length(note), 0) <= 2000);
alter table public.boutiques
  add constraint boutiques_textes_max check (
    length(nom) <= 200 and coalesce(length(quartier), 0) <= 200);
alter table public.membres
  add constraint membres_textes_max check (
    length(telephone) <= 30 and coalesce(length(nom), 0) <= 200);
