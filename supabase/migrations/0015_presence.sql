-- =====================================================================
-- carnet-credit · 0015
-- Tableau de bord d'administration : boutiquiers et clients en ligne.
--
-- L'appli ouverte appelle signaler_presence() toutes les 4 minutes, sans passer
-- par PowerSync (la table n'est pas dans sa publication : aucun coût de synchro).
-- Une seule ligne par compte, remplacée à chaque fois, effacée après une heure :
-- aucun historique. admin_en_ligne() ne renvoie que deux nombres.
--
-- Les anciennes versions de l'appli n'envoient rien et ne sont pas comptées.
-- =====================================================================

create table private.presences (
  user_id  uuid primary key references auth.users (id) on delete cascade,
  vu_le    timestamptz not null default now()
);
alter table private.presences enable row level security;
revoke all on private.presences from public, anon, authenticated;

create or replace function public.signaler_presence()
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Connexion requise.' using errcode = '42501';
  end if;
  if private.compte_supprime(auth.uid()) then
    return;
  end if;
  insert into private.presences as p (user_id) values (auth.uid())
  on conflict (user_id) do update set vu_le = now()
    where p.vu_le < now() - interval '30 seconds';
end;
$$;
revoke all on function public.signaler_presence() from public, anon;
grant execute on function public.signaler_presence() to authenticated;

select cron.schedule('oublier-presences', '7 * * * *',
  $$delete from private.presences where vu_le < now() - interval '1 hour'$$);

-- Vus dans les 5 dernières minutes. Un boutiquier qui est aussi client d'une
-- autre boutique compte comme boutiquier. Mêmes conditions d'accès que
-- admin_statistiques() (0013).
create or replace function public.admin_en_ligne()
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if auth.uid() is null
    or coalesce(auth.jwt() ->> 'aal', '') <> 'aal2'
    or not exists (select 1 from private.admins a where a.user_id = auth.uid())
  then
    raise exception 'Accès refusé.' using errcode = '42501';
  end if;

  return (
    select jsonb_build_object(
      'boutiquiers', count(*) filter (where t.boutiquier),
      'clients', count(*) filter (where not t.boutiquier))
    from (
      select exists (select 1 from public.membres m where m.user_id = p.user_id and m.actif)
          or exists (select 1 from public.boutiques b where b.cree_par = p.user_id) as boutiquier
      from private.presences p
      where p.vu_le > now() - interval '5 minutes'
        and not private.compte_supprime(p.user_id)
    ) t
  );
end;
$$;
revoke all on function public.admin_en_ligne() from public, anon;
grant execute on function public.admin_en_ligne() to authenticated;
