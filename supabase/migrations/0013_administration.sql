-- =====================================================================
-- carnet-credit · 0013
-- Tableau de bord d'administration (dossier admin/, site séparé de l'appli).
--
-- Une seule porte : admin_statistiques(). Elle ne renvoie que des totaux,
-- jamais un nom, un numéro, une boutique ou un client. Elle exige :
--   1. un compte inscrit dans private.admins ;
--   2. une connexion avec un second facteur (code à 6 chiffres, « aal2 »).
-- Rien d'autre ne change : ni les tables de l'appli, ni leurs droits.
--
-- Ajouter un administrateur (SQL Editor), une fois son compte créé dans
-- Authentication > Users :
--   insert into private.admins (user_id)
--   select id from auth.users where email = '…' and email_confirmed_at is not null;
-- =====================================================================

create table private.admins (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  ajoute_le  timestamptz not null default now()
);
alter table private.admins enable row level security;
revoke all on private.admins from public, anon, authenticated;

-- Moment de la saisie, lu dans l'identifiant UUID v7 créé par le téléphone :
-- saisi_le peut être une date passée choisie par le boutiquier.
create or replace function private.moment_saisie(p_id uuid, p_sinon timestamptz)
returns timestamptz
language sql immutable set search_path = ''
as $$
  select case when substr(p_id::text, 15, 1) = '7'
    then to_timestamp(('x' || substr(replace(p_id::text, '-', ''), 1, 12))::bit(48)::bigint / 1000.0)
    else p_sinon end;
$$;
revoke all on function private.moment_saisie(uuid, timestamptz) from public;

-- p_periode : '30j' (par jour), '13s' (par semaine), '12m' (par mois).
-- Nouakchott est à l'heure UTC toute l'année.
--
-- Boutiques, clients et dettes : sans les comptes supprimés, même récupérables.
-- Crédits et paiements notés : toute l'activité, y compris les totaux anonymes
-- des comptes effacés, pour que l'historique ne baisse pas après un effacement.
create or replace function public.admin_statistiques(p_periode text default '30j')
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  auj    date := (now() at time zone 'UTC')::date;
  debut  date;
  avant  date; -- début de la période précédente, de même durée
  pas    interval;
  res    jsonb;
begin
  if auth.uid() is null
    or coalesce(auth.jwt() ->> 'aal', '') <> 'aal2'
    or not exists (select 1 from private.admins a where a.user_id = auth.uid())
  then
    raise exception 'Accès refusé.' using errcode = '42501';
  end if;

  case p_periode
    when '30j' then pas := '1 day';   debut := auj - 29;
    when '13s' then pas := '7 days';  debut := date_trunc('week', auj)::date - 84;
    when '12m' then pas := '1 month'; debut := (date_trunc('month', auj) - interval '11 months')::date;
    else raise exception 'Période inconnue.' using errcode = '22023';
  end case;
  avant := debut - (auj - debut + 1);

  with
  bout as materialized (
    select b.id, b.quartier, (b.creee_le at time zone 'UTC')::date as jour
    from public.boutiques b
    where not exists (select 1 from private.comptes_supprimes s where s.user_id = b.cree_par)
  ),
  ops as materialized (
    select o.id, o.boutique_id, o.client_id, o.type, o.montant_mru, o.moyen,
      (o.saisi_le at time zone 'UTC')::date as jour,
      (private.moment_saisie(o.id, o.saisi_le) at time zone 'UTC')::date as saisi,
      exists (select 1 from public.operations x where x.annule_operation_id = o.id) as annulee
    from public.operations o
  ),
  -- Montants nets des annulations
  mouvements as materialized (
    select jour, type, montant_mru, 1::bigint as nombre
    from ops where type <> 'annulation' and not annulee
    union all
    select jour, replace(type, 'annulation_', ''),
      case when type like 'annulation%' then -montant_mru else montant_mru end * nombre,
      case when type like 'annulation%' then -nombre else nombre end
    from private.statistiques
  ),
  soldes as (
    select o.client_id,
      sum(case o.type when 'credit' then o.montant_mru else -o.montant_mru end) as solde
    from ops o join bout b on b.id = o.boutique_id
    where o.type <> 'annulation' and not o.annulee
    group by o.client_id
  ),
  bornes as (
    select g::date as d, least((g + pas)::date, auj + 1) as f
    from generate_series(debut::timestamp, auj::timestamp, pas) g
  ),
  serie as (
    select jsonb_agg(jsonb_build_object(
      'debut', s.d,
      'nouvelles_boutiques', (select count(*) from bout where jour >= s.d and jour < s.f),
      'boutiques_actives', (select count(distinct o.boutique_id) from ops o join bout b on b.id = o.boutique_id
                            where o.saisi >= s.d and o.saisi < s.f),
      'credits_nb', m.cn, 'credits_mru', m.cm, 'paiements_nb', m.pn, 'paiements_mru', m.pm
    ) order by s.d) as j
    from bornes s
    cross join lateral (
      select
        greatest(coalesce(sum(nombre) filter (where type = 'credit'), 0), 0) as cn,
        greatest(coalesce(sum(montant_mru) filter (where type = 'credit'), 0), 0) as cm,
        greatest(coalesce(sum(nombre) filter (where type = 'paiement'), 0), 0) as pn,
        greatest(coalesce(sum(montant_mru) filter (where type = 'paiement'), 0), 0) as pm
      from mouvements where jour >= s.d and jour < s.f
    ) m
  ),
  periodes (nom, d, f) as (
    values ('periode', debut, auj + 1), ('precedente', avant, debut)
  ),
  totaux as (
    select jsonb_object_agg(p.nom, jsonb_build_object(
      'nouvelles_boutiques', (select count(*) from bout where jour >= p.d and jour < p.f),
      'boutiques_actives', (select count(distinct o.boutique_id) from ops o join bout b on b.id = o.boutique_id
                            where o.saisi >= p.d and o.saisi < p.f),
      'credits_nb', (select coalesce(sum(nombre), 0) from mouvements where type = 'credit' and jour >= p.d and jour < p.f),
      'credits_mru', (select coalesce(sum(montant_mru), 0) from mouvements where type = 'credit' and jour >= p.d and jour < p.f),
      'paiements_nb', (select coalesce(sum(nombre), 0) from mouvements where type = 'paiement' and jour >= p.d and jour < p.f),
      'paiements_mru', (select coalesce(sum(montant_mru), 0) from mouvements where type = 'paiement' and jour >= p.d and jour < p.f)
    )) as j
    from periodes p
  ),
  moyens as (
    select coalesce(jsonb_agg(jsonb_build_object('nom', nom, 'nombre', n) order by n desc, nom), '[]') as j
    from (
      select coalesce(moyen, 'non_precise') as nom, count(*) as n
      from ops where type = 'paiement' and not annulee and jour >= debut and jour <= auj
      group by 1
    ) t
  ),
  -- Un quartier n'apparaît qu'à partir de 3 boutiques, pour n'en désigner aucune.
  quartiers as (
    select coalesce(jsonb_agg(jsonb_build_object('nom', nom, 'nombre', n) order by autres, n desc, nom), '[]') as j
    from (
      select case when rang <= 8 and n >= 3 then nom end as nom,
             not (rang <= 8 and n >= 3) as autres, sum(n) as n
      from (
        select nom, count(*) as n, row_number() over (order by count(*) desc, nom) as rang
        from (select coalesce(initcap(nullif(trim(quartier), '')), '') as nom from bout) q
        group by nom
      ) r
      group by 1, 2
    ) t
  )
  select jsonb_build_object(
    'calcule_le', now(),
    'debut', debut,
    'fin', auj,
    'maintenant', jsonb_build_object(
      'boutiques', (select count(*) from bout),
      'actives_7j', (select count(distinct o.boutique_id) from ops o join bout b on b.id = o.boutique_id where o.saisi > auj - 7),
      'actives_30j', (select count(distinct o.boutique_id) from ops o join bout b on b.id = o.boutique_id where o.saisi > auj - 30),
      'jamais_utilisees', (select count(*) from bout b where not exists (select 1 from ops o where o.boutique_id = b.id)),
      'avec_equipe', (select count(*) from (
        select m.boutique_id from public.membres m join bout b on b.id = m.boutique_id
        where m.actif group by m.boutique_id having count(*) > 1) t),
      'clients', (select count(*) from public.clients c join bout b on b.id = c.boutique_id where not c.archive),
      'clients_debiteurs', (select count(*) from soldes where solde > 0),
      'encours_mru', (select coalesce(sum(solde), 0) from soldes where solde > 0),
      'comptes_clients', (select count(*) from auth.users u
        where u.phone_confirmed_at is not null
          and not exists (select 1 from public.membres m where m.user_id = u.id)
          and not exists (select 1 from public.boutiques b where b.cree_par = u.id)
          and not exists (select 1 from private.comptes_supprimes s where s.user_id = u.id)),
      'formules_payantes', (select count(*) from public.abonnements a join bout b on b.id = a.boutique_id
        where a.formule <> 'gratuit' and (a.expire_le is null or a.expire_le > now())),
      'suppressions_en_attente', (select count(*) from private.comptes_supprimes),
      'lancement_gratuit', private.lancement_en_cours()
    ),
    'periode', totaux.j -> 'periode',
    'precedente', totaux.j -> 'precedente',
    'serie', serie.j,
    'moyens', moyens.j,
    'quartiers', quartiers.j
  ) into res
  from serie, totaux, moyens, quartiers;
  return res;
end;
$$;

revoke all on function public.admin_statistiques(text) from public, anon;
grant execute on function public.admin_statistiques(text) to authenticated;
