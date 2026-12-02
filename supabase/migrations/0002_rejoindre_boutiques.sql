-- =====================================================================
-- carnet-credit · 0002
-- Relie un employé à son compte : le patron l'ajoute par son numéro
-- (membres.user_id vide) ; à sa première connexion par SMS, l'appli
-- appelle rejoindre_boutiques() qui remplit user_id.
-- =====================================================================

create or replace function public.rejoindre_boutiques()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  tel text := regexp_replace(coalesce(auth.jwt() ->> 'phone', ''), '\D', '', 'g');
  n integer;
begin
  if auth.uid() is null or tel = '' then
    return 0;
  end if;

  update public.membres m
     set user_id = auth.uid()
   where m.telephone = tel
     and m.user_id is null
     and m.actif
     and not exists (
       select 1 from public.membres x
        where x.boutique_id = m.boutique_id and x.user_id = auth.uid()
     );

  get diagnostics n = row_count;
  return n;
end;
$$;

revoke all on function public.rejoindre_boutiques() from public, anon;
grant execute on function public.rejoindre_boutiques() to authenticated;
