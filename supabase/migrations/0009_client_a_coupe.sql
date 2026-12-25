-- =====================================================================
-- carnet-credit · 0009
-- Un client qui a coupé ses notifications dans Carnet ne veut pas être
-- prévenu : l'appli ne propose plus WhatsApp au boutiquier pour lui.
-- Le serveur retient donc ce refus, et notif_client() remplace
-- client_a_carnet() (0008), qui ne distinguait pas « refuse » de
-- « n'a pas Carnet ». Aucune version publiée n'utilisait client_a_carnet().
-- =====================================================================

create table private.notifs_refusees (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  modifie_le  timestamptz not null default now()
);
alter table private.notifs_refusees enable row level security;

-- Le choix du client, envoyé par la cloche de « Ce que je dois ».
create or replace function public.regler_notifications(p_actives boolean)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  moi uuid := auth.uid();
begin
  if moi is null then
    raise exception 'Connexion requise.';
  end if;
  if p_actives then
    delete from private.notifs_refusees where user_id = moi;
  else
    insert into private.notifs_refusees (user_id) values (moi) on conflict do nothing;
  end if;
end;
$$;

-- 'prevenu' : un de ses téléphones recevra la notification ;
-- 'refuse'  : il l'a coupée dans Carnet ;
-- 'inconnu' : ni l'un ni l'autre, ou fiche hors de la boutique.
create or replace function public.notif_client(p_client uuid)
returns text
language sql stable security definer set search_path = ''
as $$
  select coalesce((
    select case
      when exists (select 1 from private.appareils a where a.user_id = x.compte) then 'prevenu'
      when exists (select 1 from private.notifs_refusees r where r.user_id = x.compte) then 'refuse'
    end
    from (
      select private.compte_du_client(c.id) as compte
      from public.clients c
      where c.id = p_client and private.est_membre(c.boutique_id)
    ) x
    where x.compte <> auth.uid()
  ), 'inconnu');
$$;

revoke all on function public.regler_notifications(boolean), public.notif_client(uuid) from public, anon;
grant execute on function public.regler_notifications(boolean), public.notif_client(uuid) to authenticated;

drop function public.client_a_carnet(uuid);
