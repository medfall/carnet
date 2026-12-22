-- =====================================================================
-- carnet-credit · 0007
-- Espace client : une personne qui doit de l'argent se connecte avec
-- son numéro (code WhatsApp) et voit ce qu'elle doit dans chaque
-- boutique, avec l'historique daté des crédits et des paiements.
--
-- mes_dettes() est la seule porte d'entrée, en lecture seule :
-- - le numéro vient du compte vérifié par code, jamais d'un paramètre :
--   on ne peut pas demander les dettes de quelqu'un d'autre ;
-- - la RLS des tables ne change pas : un client n'a toujours aucun accès
--   direct à clients, operations ou boutiques ;
-- - ne sont pas renvoyés : le nom écrit par le boutiquier, sa note, le
--   plafond, et qui a saisi l'opération.
-- Solde : même calcul que la vue soldes_clients. Deux fiches avec le même
-- numéro dans une boutique sont additionnées ; les fiches archivées
-- (solde à zéro) restent visibles dans l'historique.
-- =====================================================================

create index if not exists clients_telephone_idx
  on public.clients (telephone) where telephone is not null;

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
  ),
  fiches as (
    select c.id, c.boutique_id
    from public.clients c
    join moi on c.telephone = moi.tel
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

revoke all on function public.mes_dettes() from public, anon;
grant execute on function public.mes_dettes() to authenticated;
