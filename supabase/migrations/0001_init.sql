-- =====================================================================
-- carnet-credit · 0001_init
-- Modèle de données V1 (cf. « Architecture technique – Carnet de crédit
-- numérique ») : 6 tables, sécurité par ligne (RLS) par boutique,
-- opérations en ajout seul, solde calculé par la vue soldes_clients.
-- Montants en nombres entiers de MRU.
-- =====================================================================

-- Schéma privé (non exposé par l'API) pour les fonctions d'aide RLS
create schema if not exists private;
grant usage on schema private to authenticated;

-- ---------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------
create table public.boutiques (
  id               uuid primary key default gen_random_uuid(),
  nom              text not null check (length(trim(nom)) > 0),
  quartier         text,
  langue_defaut    text not null default 'ar' check (langue_defaut in ('ar', 'fr')),
  plan             text not null default 'gratuit' check (plan in ('gratuit', 'premium')),
  cree_par         uuid not null default auth.uid() references auth.users (id),
  creee_le         timestamptz not null default now()
);

create table public.membres (
  id           uuid primary key default gen_random_uuid(),
  boutique_id  uuid not null references public.boutiques (id) on delete cascade,
  user_id      uuid references auth.users (id) on delete set null,
  telephone    text not null,
  nom          text,
  role         text not null default 'employe' check (role in ('patron', 'employe')),
  actif        boolean not null default true,
  cree_le      timestamptz not null default now(),
  unique (boutique_id, telephone),
  unique (boutique_id, user_id)
);

create table public.clients (
  id                    uuid primary key default gen_random_uuid(),
  boutique_id           uuid not null references public.boutiques (id) on delete cascade,
  nom                   text not null check (length(trim(nom)) > 0),
  telephone             text,
  plafond_credit_mru    bigint check (plafond_credit_mru is null or plafond_credit_mru >= 0),
  note                  text,
  archive               boolean not null default false,
  cree_le               timestamptz not null default now(),
  modifie_le            timestamptz not null default now(),
  unique (id, boutique_id)
);

-- Le cœur : une ligne par crédit, paiement ou annulation. Jamais modifiée.
-- L'id (UUID v7) est généré sur le téléphone : un renvoi après coupure
-- est rejeté par la clé primaire, donc compté une seule fois.
create table public.operations (
  id                   uuid primary key default gen_random_uuid(),
  boutique_id          uuid not null references public.boutiques (id) on delete cascade,
  client_id            uuid not null,
  type                 text not null check (type in ('credit', 'paiement', 'annulation')),
  montant_mru          bigint not null check (montant_mru > 0),
  description          text,
  moyen                text check (moyen in ('especes', 'bankily', 'masrvi', 'sedad')),
  saisi_par            uuid not null default auth.uid() references auth.users (id),
  saisi_le             timestamptz not null default now(),
  annule_operation_id  uuid unique,
  unique (id, boutique_id),
  foreign key (client_id, boutique_id) references public.clients (id, boutique_id),
  foreign key (annule_operation_id, boutique_id) references public.operations (id, boutique_id),
  check ((type = 'annulation') = (annule_operation_id is not null))
);

create table public.rappels (
  id              uuid primary key default gen_random_uuid(),
  boutique_id     uuid not null references public.boutiques (id) on delete cascade,
  client_id       uuid not null,
  canal           text not null default 'whatsapp' check (canal in ('whatsapp', 'sms')),
  langue          text not null default 'ar' check (langue in ('ar', 'fr')),
  montant_du_mru  bigint not null check (montant_du_mru >= 0),
  lien_paiement   text,
  programme_le    timestamptz,
  envoye_le       timestamptz,
  cree_le         timestamptz not null default now(),
  foreign key (client_id, boutique_id) references public.clients (id, boutique_id) on delete cascade
);

create table public.paiements_entrants (
  id            uuid primary key default gen_random_uuid(),
  boutique_id   uuid not null references public.boutiques (id) on delete cascade,
  portefeuille  text not null check (portefeuille in ('bankily', 'masrvi', 'sedad')),
  reference     text not null,
  montant_mru   bigint not null check (montant_mru > 0),
  recu_le       timestamptz not null default now(),
  operation_id  uuid,
  unique (portefeuille, reference),
  foreign key (operation_id, boutique_id) references public.operations (id, boutique_id)
);

-- Index sur les clés étrangères et les accès fréquents
create index on public.membres (user_id);
create index on public.clients (boutique_id);
create index on public.operations (boutique_id, saisi_le);
create index on public.operations (client_id, boutique_id);
create index on public.operations (saisi_par);
create index on public.operations (annule_operation_id, boutique_id);
create index on public.rappels (boutique_id);
create index on public.rappels (client_id, boutique_id);
create index on public.paiements_entrants (boutique_id);
create index on public.paiements_entrants (operation_id, boutique_id);
create index on public.boutiques (cree_par);

-- ---------------------------------------------------------------------
-- Fonctions d'aide RLS (security definer, hors API)
-- ---------------------------------------------------------------------
create or replace function private.est_membre(p_boutique uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.membres m
    where m.boutique_id = p_boutique
      and m.user_id = (select auth.uid())
      and m.actif
  );
$$;

create or replace function private.est_patron(p_boutique uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.membres m
    where m.boutique_id = p_boutique
      and m.user_id = (select auth.uid())
      and m.actif
      and m.role = 'patron'
  );
$$;

revoke all on function private.est_membre(uuid), private.est_patron(uuid) from public;
grant execute on function private.est_membre(uuid), private.est_patron(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- Déclencheurs
-- ---------------------------------------------------------------------

-- Le créateur d'une boutique en devient automatiquement le patron
create or replace function private.boutique_creee()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.membres (boutique_id, user_id, telephone, role)
  values (new.id, new.cree_par, coalesce(auth.jwt() ->> 'phone', ''), 'patron');
  return new;
end;
$$;

create trigger boutique_creee
  after insert on public.boutiques
  for each row execute function private.boutique_creee();

-- Opérations en ajout seul : ni modification ni suppression
create or replace function private.operations_immuables()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  raise exception 'Les opérations ne se modifient pas : ajoutez une annulation.';
end;
$$;

create trigger operations_immuables
  before update or delete on public.operations
  for each row execute function private.operations_immuables();

-- Une annulation reprend le client et le montant de l'opération annulée,
-- et on ne peut pas annuler une annulation
create or replace function private.verifier_annulation()
returns trigger
language plpgsql set search_path = ''
as $$
declare
  orig public.operations%rowtype;
begin
  if new.type = 'annulation' then
    select * into orig from public.operations
    where id = new.annule_operation_id and boutique_id = new.boutique_id;
    if not found then
      raise exception 'Opération à annuler introuvable dans cette boutique.';
    end if;
    if orig.type = 'annulation' then
      raise exception 'Une annulation ne peut pas être annulée.';
    end if;
    new.client_id   := orig.client_id;
    new.montant_mru := orig.montant_mru;
  end if;
  return new;
end;
$$;

create trigger verifier_annulation
  before insert on public.operations
  for each row execute function private.verifier_annulation();

-- Date de modification des fiches clients (la dernière modification gagne)
create or replace function private.maj_modifie_le()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  new.modifie_le := now();
  return new;
end;
$$;

create trigger clients_modifie_le
  before update on public.clients
  for each row execute function private.maj_modifie_le();

-- ---------------------------------------------------------------------
-- Sécurité par ligne (RLS)
-- ---------------------------------------------------------------------
alter table public.boutiques          enable row level security;
alter table public.membres            enable row level security;
alter table public.clients            enable row level security;
alter table public.operations         enable row level security;
alter table public.rappels            enable row level security;
alter table public.paiements_entrants enable row level security;

-- boutiques
create policy "boutiques_lecture" on public.boutiques for select to authenticated
  using (private.est_membre(id) or cree_par = (select auth.uid()));
create policy "boutiques_creation" on public.boutiques for insert to authenticated
  with check (cree_par = (select auth.uid()));
create policy "boutiques_modif_patron" on public.boutiques for update to authenticated
  using (private.est_patron(id)) with check (private.est_patron(id));

-- membres : visibles par l'équipe, gérés par le patron
create policy "membres_lecture" on public.membres for select to authenticated
  using (private.est_membre(boutique_id));
create policy "membres_ajout_patron" on public.membres for insert to authenticated
  with check (private.est_patron(boutique_id));
create policy "membres_modif_patron" on public.membres for update to authenticated
  using (private.est_patron(boutique_id)) with check (private.est_patron(boutique_id));
create policy "membres_suppr_patron" on public.membres for delete to authenticated
  using (private.est_patron(boutique_id));

-- clients : toute l'équipe ; pas de suppression (on archive)
create policy "clients_lecture" on public.clients for select to authenticated
  using (private.est_membre(boutique_id));
create policy "clients_ajout" on public.clients for insert to authenticated
  with check (private.est_membre(boutique_id));
create policy "clients_modif" on public.clients for update to authenticated
  using (private.est_membre(boutique_id)) with check (private.est_membre(boutique_id));

-- operations : l'équipe lit et ajoute crédits/paiements ; seul le patron annule
create policy "operations_lecture" on public.operations for select to authenticated
  using (private.est_membre(boutique_id));
create policy "operations_ajout" on public.operations for insert to authenticated
  with check (
    saisi_par = (select auth.uid())
    and private.est_membre(boutique_id)
    and (type <> 'annulation' or private.est_patron(boutique_id))
  );

-- rappels
create policy "rappels_lecture" on public.rappels for select to authenticated
  using (private.est_membre(boutique_id));
create policy "rappels_ajout" on public.rappels for insert to authenticated
  with check (private.est_membre(boutique_id));
create policy "rappels_modif" on public.rappels for update to authenticated
  using (private.est_membre(boutique_id)) with check (private.est_membre(boutique_id));

-- paiements_entrants : écrits par le serveur (Edge Function, clé service),
-- lus et rapprochés par l'équipe
create policy "paiements_lecture" on public.paiements_entrants for select to authenticated
  using (private.est_membre(boutique_id));
create policy "paiements_rapprochement" on public.paiements_entrants for update to authenticated
  using (private.est_membre(boutique_id)) with check (private.est_membre(boutique_id));

-- Rien pour les visiteurs non connectés
revoke all on all tables in schema public from anon;

-- ---------------------------------------------------------------------
-- Vue des soldes (respecte la RLS de l'utilisateur qui la lit)
-- solde = crédits − paiements ; une annulation inverse l'opération annulée
-- ---------------------------------------------------------------------
create view public.soldes_clients
with (security_invoker = true)
as
select
  c.id           as client_id,
  c.boutique_id,
  c.nom,
  c.telephone,
  c.plafond_credit_mru,
  c.archive,
  coalesce(sum(
    case
      when o.type = 'credit'   then  o.montant_mru
      when o.type = 'paiement' then -o.montant_mru
      when o.type = 'annulation' and a.type = 'credit'   then -o.montant_mru
      when o.type = 'annulation' and a.type = 'paiement' then  o.montant_mru
      else 0
    end), 0)::bigint as solde_mru,
  max(o.saisi_le) filter (where o.type = 'credit')   as dernier_credit_le,
  max(o.saisi_le) filter (where o.type = 'paiement') as dernier_paiement_le,
  max(o.saisi_le) as derniere_operation_le
from public.clients c
left join public.operations o
  on o.client_id = c.id and o.boutique_id = c.boutique_id
left join public.operations a
  on a.id = o.annule_operation_id and a.boutique_id = o.boutique_id
group by c.id, c.boutique_id, c.nom, c.telephone, c.plafond_credit_mru, c.archive;

revoke all on public.soldes_clients from anon;
grant select on public.soldes_clients to authenticated;

-- ---------------------------------------------------------------------
-- Publication pour PowerSync (réplication logique)
-- ---------------------------------------------------------------------
create publication powersync for table
  public.boutiques, public.membres, public.clients,
  public.operations, public.rappels, public.paiements_entrants;
