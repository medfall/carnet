-- =====================================================================
-- carnet-credit · 0003
-- Protège l'équipe d'une boutique :
-- - le créateur de la boutique reste toujours patron et actif ;
-- - depuis l'appli, on ne choisit pas le compte relié à un membre
--   (seule la fonction rejoindre_boutiques() le fait, par le numéro).
-- =====================================================================

create or replace function private.proteger_membres()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  createur uuid;
begin
  if current_user not in ('authenticated', 'anon') then
    return coalesce(new, old); -- serveur, fonctions internes : pas de restriction
  end if;

  select b.cree_par into createur from public.boutiques b
   where b.id = coalesce(new.boutique_id, old.boutique_id);

  if tg_op = 'INSERT' then
    if new.user_id is not null then
      raise exception 'Un assistant est ajouté par son numéro ; son compte est relié à sa première connexion.';
    end if;
    return new;
  end if;

  if old.user_id is not distinct from createur then
    if tg_op = 'DELETE' or not new.actif or new.role <> 'patron' then
      raise exception 'Le créateur de la boutique reste toujours patron et actif.';
    end if;
  end if;

  if tg_op = 'UPDATE' then
    if new.user_id is distinct from old.user_id or new.boutique_id <> old.boutique_id then
      raise exception 'Le compte relié à un membre ne se change pas depuis l''appli.';
    end if;
    return new;
  end if;

  return old;
end;
$$;

create trigger proteger_membres
  before insert or update or delete on public.membres
  for each row execute function private.proteger_membres();
