-- =====================================================================
-- carnet-credit · 0006
-- Suppression de compte depuis l'appli (exigé par Google Play).
-- supprimer_mon_compte() efface :
-- - les boutiques créées par l'utilisateur, avec tout leur contenu
--   (clients, opérations, rappels, abonnement, équipe) ;
-- - ses places d'assistant dans les autres boutiques ;
-- - son compte de connexion.
-- Les opérations qu'un assistant a notées dans la boutique d'un autre
-- restent (elles appartiennent à cette boutique), sans son identifiant.
-- =====================================================================

-- saisi_par devient vide quand le compte de l'auteur est supprimé
alter table public.operations alter column saisi_par drop not null;
alter table public.operations drop constraint operations_saisi_par_fkey;
alter table public.operations
  add constraint operations_saisi_par_fkey
  foreign key (saisi_par) references auth.users (id) on delete set null;

-- Les opérations restent immuables depuis l'appli. Seul le serveur
-- (fonctions internes, comme la suppression de compte) peut y toucher.
create or replace function private.operations_immuables()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if current_user not in ('authenticated', 'anon') then
    return coalesce(new, old);
  end if;
  raise exception 'Les opérations ne se modifient pas : ajoutez une annulation.';
end;
$$;

create or replace function public.supprimer_mon_compte()
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  moi uuid := auth.uid();
begin
  if moi is null then
    raise exception 'Connexion requise.';
  end if;
  delete from public.boutiques where cree_par = moi;
  delete from public.membres where user_id = moi;
  delete from private.essais_code where user_id = moi;
  delete from auth.users where id = moi;
end;
$$;

revoke all on function public.supprimer_mon_compte() from public, anon;
grant execute on function public.supprimer_mon_compte() to authenticated;
