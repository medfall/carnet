-- =====================================================================
-- carnet-credit · 0012
-- Cocher les crédits que le client rembourse : un paiement peut dire quel
-- crédit il règle. Les opérations restent en ajout seul, et les soldes ne
-- changent pas : un crédit est « payé » quand des paiements le couvrent.
-- Un paiement sans crédit précis (regle_operation_id vide) couvre les
-- crédits les plus anciens ; ce calcul est fait par l'appli
-- (lib/historique.dart), pour le boutiquier comme pour le client.
--
-- À appliquer AVANT de distribuer l'appli qui coche les crédits : sans cette
-- colonne, le serveur refuse ses paiements. Les anciennes versions de
-- l'appli continuent de marcher. PowerSync : rien à redéployer (SELECT *).
-- =====================================================================

alter table public.operations
  add column regle_operation_id uuid,
  add constraint operations_regle_fkey
    foreign key (regle_operation_id, boutique_id) references public.operations (id, boutique_id),
  add constraint operations_regle_paiement
    check (regle_operation_id is null or type = 'paiement');

create index operations_regle_idx
  on public.operations (regle_operation_id, boutique_id) where regle_operation_id is not null;

-- Un paiement ne règle qu'un crédit du même client.
create or replace function private.verifier_reglement()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.operations o
    where o.id = new.regle_operation_id
      and o.boutique_id = new.boutique_id
      and o.client_id = new.client_id
      and o.type = 'credit'
  ) then
    raise exception 'Crédit à régler introuvable pour ce client.';
  end if;
  return new;
end;
$$;

create trigger verifier_reglement
  before insert on public.operations
  for each row when (new.regle_operation_id is not null)
  execute function private.verifier_reglement();

-- Comme en 0011, avec en plus « regle_operation_id » et « fiche ».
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
      o.id, o.boutique_id, o.client_id, o.regle_operation_id, o.type, o.montant_mru, o.description, o.moyen, o.saisi_le,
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
        'reste_mru', c.reste::bigint,
        'regle_operation_id', c.regle_operation_id,
        'fiche', c.client_id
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
