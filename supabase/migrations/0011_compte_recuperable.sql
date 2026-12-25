-- =====================================================================
-- carnet-credit · 0011
-- Un compte supprimé reste récupérable 30 jours, puis il est effacé.
--
-- 1. supprimer_mon_compte() marque le compte (private.comptes_supprimes).
--    Rien n'est effacé, mais tout est caché : une boutique est supprimée
--    quand le compte de son créateur l'est.
-- 2. recuperer_mon_compte() enlève la marque et remet tout en place.
-- 3. Après 30 jours, une tâche quotidienne (pg_cron) efface pour de bon le
--    compte, ses boutiques et tout leur contenu. Il ne reste que des totaux
--    dans private.statistiques : jour, type, montant, nombre d'opérations.
--
-- Comment les données sont cachées : les places dans les équipes sortent de
-- public.membres et attendent dans private.membres_retires. La RLS et les
-- règles PowerSync passent toutes par public.membres : l'accès et la synchro
-- s'arrêtent donc d'eux-mêmes, sans redéployer les règles PowerSync.
-- =====================================================================

create extension if not exists pg_cron;

create table private.comptes_supprimes (
  user_id      uuid primary key references auth.users (id) on delete cascade,
  supprime_le  timestamptz not null default now()
);
alter table private.comptes_supprimes enable row level security;

-- Mêmes colonnes que public.membres : si l'une change, changer l'autre.
create table private.membres_retires (
  like public.membres,
  primary key (id),
  foreign key (boutique_id) references public.boutiques (id) on delete cascade,
  foreign key (user_id) references auth.users (id) on delete cascade
);
create index on private.membres_retires (boutique_id);
create index on private.membres_retires (user_id);
alter table private.membres_retires enable row level security;

-- Des totaux, sans aucun identifiant ni heure : rien ne dit de quelle
-- boutique ou de quel client vient une ligne.
create table private.statistiques (
  jour         date not null,
  type         text not null check (type in
                 ('credit', 'paiement', 'annulation_credit', 'annulation_paiement')),
  montant_mru  bigint not null,
  nombre       bigint not null
);
alter table private.statistiques enable row level security;

create or replace function private.compte_supprime(p_user uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from private.comptes_supprimes where user_id = p_user);
$$;
revoke all on function private.compte_supprime(uuid) from public;
grant execute on function private.compte_supprime(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 1. Supprimer
-- ---------------------------------------------------------------------

-- Aussi pour une demande reçue par e-mail, dans SQL Editor :
--   select private.supprimer_compte(id) from auth.users where phone = '222XXXXXXXX';
create or replace function private.supprimer_compte(p_user uuid)
returns void
language plpgsql set search_path = ''
as $$
begin
  -- Une deuxième demande ne repousse pas la date.
  insert into private.comptes_supprimes (user_id) values (p_user) on conflict do nothing;

  -- Ses places dans les équipes, et toute l'équipe des boutiques qu'il a créées.
  with retires as (
    delete from public.membres m
    using public.boutiques b
    where b.id = m.boutique_id and (m.user_id = p_user or b.cree_par = p_user)
    returning m.*
  )
  insert into private.membres_retires select * from retires;

  delete from private.appareils where user_id = p_user;
  delete from auth.sessions where user_id = p_user; -- déconnecte ses autres téléphones
end;
$$;
revoke all on function private.supprimer_compte(uuid) from public;

create or replace function public.supprimer_mon_compte()
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Connexion requise.';
  end if;
  perform private.supprimer_compte(auth.uid());
end;
$$;

-- ---------------------------------------------------------------------
-- 2. Récupérer
-- ---------------------------------------------------------------------

-- Date d'effacement du compte connecté ; null s'il n'est pas supprimé.
create or replace function public.effacement_prevu_le()
returns timestamptz
language sql stable security definer set search_path = ''
as $$
  select supprime_le + interval '30 days'
  from private.comptes_supprimes where user_id = auth.uid();
$$;

-- Renvoie vrai si la personne retrouve une boutique.
create or replace function public.recuperer_mon_compte()
returns boolean
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Connexion requise.';
  end if;
  delete from private.comptes_supprimes where user_id = auth.uid();

  -- Une place revient quand ni la boutique ni la personne ne sont supprimées.
  -- Si le patron a rajouté le même numéro entre-temps, sa nouvelle ligne gagne.
  with retrouves as (
    delete from private.membres_retires m
    using public.boutiques b
    where b.id = m.boutique_id
      and (m.user_id = auth.uid() or b.cree_par = auth.uid())
      and not private.compte_supprime(b.cree_par)
      and not private.compte_supprime(m.user_id)
    returning m.*
  )
  insert into public.membres select * from retrouves on conflict do nothing;

  perform public.rejoindre_boutiques();
  return exists (select 1 from public.membres where user_id = auth.uid() and actif);
end;
$$;

revoke all on function public.effacement_prevu_le(), public.recuperer_mon_compte() from public, anon;
grant execute on function public.effacement_prevu_le(), public.recuperer_mon_compte() to authenticated;

-- ---------------------------------------------------------------------
-- 3. Effacer après 30 jours
-- ---------------------------------------------------------------------
create or replace function private.effacer_comptes_expires()
returns integer
language plpgsql set search_path = ''
as $$
declare
  comptes uuid[];
begin
  -- Retirer la marque d'abord : une récupération en même temps attend, puis
  -- ne trouve plus rien.
  with expires as (
    delete from private.comptes_supprimes
    where supprime_le < now() - interval '30 days'
    returning user_id
  )
  select array_agg(user_id) into comptes from expires;
  if comptes is null then
    return 0;
  end if;

  -- Toutes les lignes sont réécrites, mélangées : même l'ordre de rangement
  -- ne dit pas lesquelles viennent d'être ajoutées ensemble.
  with anciennes as (
    delete from private.statistiques returning *
  ),
  toutes as (
    select * from anciennes
    union all
    select (o.saisi_le at time zone 'UTC')::date,
      case when o.type = 'annulation' then 'annulation_' || a.type else o.type end,
      o.montant_mru, 1
    from public.operations o
    join public.boutiques b on b.id = o.boutique_id
    left join public.operations a on a.id = o.annule_operation_id
    where b.cree_par = any (comptes)
  )
  insert into private.statistiques (jour, type, montant_mru, nombre)
  select jour, type, montant_mru, sum(nombre)
  from toutes group by jour, type, montant_mru
  order by random();

  -- La note d'un code d'activation peut contenir la référence d'un paiement.
  update private.codes_activation c set note = null
  where c.utilise_par = any (comptes)
     or c.boutique_id in (select id from public.boutiques where cree_par = any (comptes));

  delete from public.boutiques where cree_par = any (comptes);
  delete from private.essais_code where user_id = any (comptes);
  delete from auth.users where id = any (comptes);
  return cardinality(comptes);
end;
$$;
revoke all on function private.effacer_comptes_expires() from public;

-- Tous les jours à 3 h 15 (heure de Nouakchott = UTC).
select cron.schedule('effacer-comptes-expires', '15 3 * * *',
  'select private.effacer_comptes_expires()');

-- ---------------------------------------------------------------------
-- Pendant les 30 jours, rien ne se voit et rien ne part
-- ---------------------------------------------------------------------

-- Le créateur lisait sa boutique même sans en être membre.
alter policy "boutiques_lecture" on public.boutiques
  using (private.est_membre(id)
    or (cree_par = (select auth.uid()) and not private.compte_supprime(cree_par)));
-- Une boutique créée par un compte supprimé serait effacée avec lui.
alter policy "boutiques_creation" on public.boutiques
  with check (cree_par = (select auth.uid()) and not private.compte_supprime(cree_par));

-- Ni notification à un compte supprimé, ni notification d'une boutique supprimée.
create or replace function private.compte_du_client(p_client uuid)
returns uuid
language sql stable security definer set search_path = ''
as $$
  select u.id
  from public.clients c
  join public.boutiques b on b.id = c.boutique_id
  join auth.users u on u.phone = c.telephone
  where c.id = p_client
    and c.telephone <> ''
    and u.phone_confirmed_at is not null
    and not private.compte_supprime(u.id)
    and not private.compte_supprime(b.cree_par);
$$;

-- Comme en 0002, sauf pour un compte supprimé.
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
  if auth.uid() is null or tel = '' or private.compte_supprime(auth.uid()) then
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

-- Comme en 0007, sans les comptes ni les boutiques supprimés.
create or replace function public.mes_dettes()
returns jsonb
language sql stable security definer set search_path = ''
as $$
  with moi as (
    select u.phone as tel
    from auth.users u
    where u.id = auth.uid()
      and u.phone_confirmed_at is not null
      and u.phone <> ''
      and not private.compte_supprime(u.id)
  ),
  fiches as (
    select c.id, c.boutique_id
    from public.clients c
    join moi on c.telephone = moi.tel
    join public.boutiques b on b.id = c.boutique_id
    where not private.compte_supprime(b.cree_par)
  ),
  lignes as (
    select
      o.id, o.boutique_id, o.type, o.montant_mru, o.description, o.moyen, o.saisi_le,
      a.type as type_annule,
      exists (
        select 1 from public.operations x
        where x.annule_operation_id = o.id and x.boutique_id = o.boutique_id
      ) as annulee,
      case
        when o.type = 'credit'   then  o.montant_mru
        when o.type = 'paiement' then -o.montant_mru
        when o.type = 'annulation' and a.type = 'credit'   then -o.montant_mru
        when o.type = 'annulation' and a.type = 'paiement' then  o.montant_mru
        else 0
      end as effet
    from fiches f
    join public.operations o
      on o.client_id = f.id and o.boutique_id = f.boutique_id
    left join public.operations a
      on a.id = o.annule_operation_id and a.boutique_id = o.boutique_id
  ),
  -- Ce qui restait dû juste après chaque opération
  cumul as (
    select l.*,
      sum(l.effet) over (
        partition by l.boutique_id order by l.saisi_le, l.id
        rows between unbounded preceding and current row
      ) as reste
    from lignes l
  ),
  par_boutique as (
    select b.id, b.nom, b.quartier,
      sum(c.effet)::bigint as solde,
      max(c.saisi_le) as derniere,
      jsonb_agg(jsonb_build_object(
        'id', c.id,
        'type', c.type,
        'type_annule', c.type_annule,
        'annulee', c.annulee,
        'montant_mru', c.montant_mru,
        'description', c.description,
        'moyen', c.moyen,
        'saisi_le', c.saisi_le,
        'reste_mru', c.reste::bigint
      ) order by c.saisi_le desc, c.id desc) as operations
    from cumul c
    join public.boutiques b on b.id = c.boutique_id
    group by b.id, b.nom, b.quartier
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'boutique_id', p.id,
    'nom', p.nom,
    'quartier', p.quartier,
    'solde_mru', p.solde,
    'operations', p.operations
  ) order by p.solde desc, p.derniere desc), '[]'::jsonb)
  from par_boutique p;
$$;
