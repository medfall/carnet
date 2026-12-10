-- =====================================================================
-- carnet-credit · 0005
-- Formules payantes : Gratuit, Pro, Commerçant.
-- - formules : ce que chaque formule permet (lu par tous, synchronisé).
-- - abonnements : la formule de chaque boutique et sa date de fin.
--   Lu par l'équipe, jamais écrit depuis l'appli : seul activer_code()
--   le modifie.
-- - private.codes_activation : codes vendus hors de l'appli (Bankily,
--   Masrvi, Sedad, agents). Seule leur empreinte SHA-256 est gardée.
-- - Limites vérifiées par le serveur : nombre de clients et nombre de
--   téléphones. L'appli bloque à la limite exacte ; le serveur laisse
--   une marge de 5 clients, pour ne pas perdre des crédits notés hors
--   ligne sur deux téléphones en même temps.
-- - Lancement gratuit (table parametres) : actif par défaut, il lève
--   toutes les limites jusqu'à ce qu'on le coupe.
-- - Délai de grâce de 7 jours après la date de fin, identique dans
--   l'appli (lib/abonnement.dart).
-- Rien n'est jamais effacé ni bloqué en lecture quand une formule
-- expire : on ne peut simplement plus ajouter au-delà des limites.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Formules
-- ---------------------------------------------------------------------
create table public.formules (
  id                 text primary key,
  ordre              integer not null,
  max_clients        integer check (max_clients is null or max_clients > 0), -- null : illimité
  max_telephones     integer not null check (max_telephones > 0),
  rappels_auto_mois  integer not null default 0 check (rappels_auto_mois >= 0),
  export_pdf         boolean not null default false,
  multi_boutiques    boolean not null default false
);

insert into public.formules
  (id, ordre, max_clients, max_telephones, rappels_auto_mois, export_pdf, multi_boutiques)
values
  ('gratuit',    0, 30,   1, 0,   false, false),
  ('pro',        1, null, 2, 60,  true,  false),
  ('commercant', 2, null, 5, 200, true,  true);

-- ---------------------------------------------------------------------
-- Lancement gratuit : tant qu'il est actif, toutes les boutiques ont les
-- droits de Commerçant, sans code. Une seule ligne (id = 'carnet').
-- Pour y mettre fin, dans SQL Editor :
--   update public.parametres set lancement_gratuit = false;
-- ou pour une fin à date fixe :
--   update public.parametres set fin_lancement = '2027-03-01';
-- Les téléphones le reçoivent à la synchro suivante, sans mise à jour de l'appli.
-- ---------------------------------------------------------------------
create table public.parametres (
  id                 text primary key check (id = 'carnet'),
  lancement_gratuit  boolean not null default true,
  fin_lancement      timestamptz -- null : jusqu'à ce qu'on le coupe
);

insert into public.parametres (id) values ('carnet');

create or replace function private.lancement_en_cours()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select coalesce((
    select p.lancement_gratuit and (p.fin_lancement is null or p.fin_lancement > now())
    from public.parametres p where p.id = 'carnet'
  ), false);
$$;

revoke all on function private.lancement_en_cours() from public;
grant execute on function private.lancement_en_cours() to authenticated;

-- ---------------------------------------------------------------------
-- Abonnements (une ligne par boutique)
-- ---------------------------------------------------------------------
create table public.abonnements (
  id            uuid primary key default gen_random_uuid(),
  boutique_id   uuid not null unique references public.boutiques (id) on delete cascade,
  formule       text not null default 'gratuit' references public.formules (id),
  expire_le     timestamptz, -- null : sans fin (formule gratuite, ou offerte)
  sms_restants  integer not null default 0 check (sms_restants >= 0),
  modifie_le    timestamptz not null default now()
);

insert into public.abonnements (boutique_id)
select id from public.boutiques
on conflict (boutique_id) do nothing;

-- Chaque nouvelle boutique démarre en Gratuit
create or replace function private.abonnement_initial()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.abonnements (boutique_id) values (new.id)
  on conflict (boutique_id) do nothing;
  return new;
end;
$$;

revoke all on function private.abonnement_initial() from public;

create trigger abonnement_initial
  after insert on public.boutiques
  for each row execute function private.abonnement_initial();

-- Formule en vigueur : Commerçant pendant le lancement gratuit ; sinon
-- la formule payée tant que la date de fin plus 7 jours de grâce n'est
-- pas passée ; sinon Gratuit.
create or replace function private.formule_en_vigueur(p_boutique uuid)
returns public.formules
language sql stable security definer set search_path = ''
as $$
  select f.*
  from public.formules f
  where f.id = case when private.lancement_en_cours() then 'commercant' else coalesce((
    select case
      when a.expire_le is null or a.expire_le + interval '7 days' > now() then a.formule
      else 'gratuit'
    end
    from public.abonnements a
    where a.boutique_id = p_boutique
  ), 'gratuit') end;
$$;

revoke all on function private.formule_en_vigueur(uuid) from public;
grant execute on function private.formule_en_vigueur(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- Limites côté serveur
-- ---------------------------------------------------------------------
-- Pas de security definer : current_user doit rester celui de l'appelant
-- (comme dans 0003). Les lectures passent par la RLS de l'équipe.
create or replace function private.limite_clients()
returns trigger
language plpgsql set search_path = ''
as $$
declare
  f public.formules;
  n integer;
begin
  if current_user not in ('authenticated', 'anon') then
    return new; -- SQL Editor, clé service, fonctions internes : pas de limite
  end if;
  if new.archive then
    return new;
  end if;
  if tg_op = 'UPDATE' and not old.archive then
    return new; -- simple modification d'un client déjà actif
  end if;

  f := private.formule_en_vigueur(new.boutique_id);
  if f.max_clients is null then
    return new;
  end if;

  select count(*) into n from public.clients c
   where c.boutique_id = new.boutique_id and not c.archive and c.id <> new.id;

  -- Marge de 5 : deux téléphones hors ligne peuvent dépasser un peu la limite.
  if n >= f.max_clients + 5 then
    raise exception 'Limite de % clients atteinte pour la formule Gratuit. Passez à Pro pour en ajouter.',
      f.max_clients;
  end if;
  return new;
end;
$$;

revoke all on function private.limite_clients() from public;

create trigger clients_limite
  before insert or update of archive on public.clients
  for each row execute function private.limite_clients();

create or replace function private.limite_telephones()
returns trigger
language plpgsql set search_path = ''
as $$
declare
  f public.formules;
  n integer;
begin
  if current_user not in ('authenticated', 'anon') then
    return new;
  end if;
  if not new.actif or (tg_op = 'UPDATE' and old.actif) then
    return new;
  end if;

  f := private.formule_en_vigueur(new.boutique_id);
  select count(*) into n from public.membres m
   where m.boutique_id = new.boutique_id and m.actif and m.id <> new.id;

  if n >= f.max_telephones then
    raise exception 'Limite de % téléphone(s) atteinte pour cette formule.', f.max_telephones;
  end if;
  return new;
end;
$$;

revoke all on function private.limite_telephones() from public;

create trigger membres_limite
  before insert or update of actif on public.membres
  for each row execute function private.limite_telephones();

-- ---------------------------------------------------------------------
-- Codes d'activation (schéma privé : invisibles depuis l'API)
-- ---------------------------------------------------------------------
create table private.codes_activation (
  empreinte     text primary key,              -- SHA-256 du code normalisé
  type          text not null check (type in ('formule', 'sms')),
  formule       text references public.formules (id),
  duree_mois    integer check (duree_mois > 0),
  nb_sms        integer check (nb_sms > 0),
  note          text,                          -- lot, agent, référence du paiement
  cree_le       timestamptz not null default now(),
  utilise_le    timestamptz,
  boutique_id   uuid references public.boutiques (id) on delete set null,
  utilise_par   uuid references auth.users (id) on delete set null,
  check (
    (type = 'formule' and formule in ('pro', 'commercant') and duree_mois is not null and nb_sms is null)
    or (type = 'sms' and nb_sms is not null and formule is null and duree_mois is null)
  )
);

create table private.essais_code (
  id        bigint generated always as identity primary key,
  user_id   uuid not null,
  reussi    boolean not null,
  essaye_le timestamptz not null default now()
);

create index on private.essais_code (user_id, essaye_le);

-- « abcde-23 fgh » -> « ABCDE23FGH »
create or replace function private.normaliser_code(p_code text)
returns text
language sql immutable set search_path = ''
as $$
  select upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
$$;

create or replace function private.empreinte_code(p_code text)
returns text
language sql immutable set search_path = ''
as $$
  select encode(sha256(convert_to(private.normaliser_code(p_code), 'UTF8')), 'hex');
$$;

-- Crée des codes et les renvoie en clair, une seule fois.
-- À lancer dans SQL Editor, par exemple :
--   select * from private.creer_codes('formule', 10, 'pro', 1, null, 'Lot agent Tevragh Zeina');
--   select * from private.creer_codes('formule', 5, 'pro', 12, null, 'Pro annuel');
--   select * from private.creer_codes('sms', 5, null, null, 10, 'Recharges 10 SMS');
create or replace function private.creer_codes(
  p_type text,
  p_nombre integer,
  p_formule text default null,
  p_duree_mois integer default null,
  p_nb_sms integer default null,
  p_note text default null
)
returns table (code text)
language plpgsql set search_path = ''
as $$
declare
  -- Sans 0, O, 1, I ni L, pour éviter les confusions à la saisie.
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  brut text;
  octets bytea;
  i integer;
begin
  if p_nombre is null or p_nombre < 1 or p_nombre > 1000 then
    raise exception 'Nombre de codes entre 1 et 1000.';
  end if;
  for k in 1 .. p_nombre loop
    loop
      octets := uuid_send(gen_random_uuid()) || uuid_send(gen_random_uuid());
      brut := '';
      for i in 0 .. 9 loop
        brut := brut || substr(alphabet, (get_byte(octets, i) % length(alphabet)) + 1, 1);
      end loop;
      begin
        insert into private.codes_activation (empreinte, type, formule, duree_mois, nb_sms, note)
        values (private.empreinte_code(brut), p_type, p_formule, p_duree_mois, p_nb_sms, p_note);
        exit;
      exception when unique_violation then
        -- très improbable : on tire un autre code
      end;
    end loop;
    code := substr(brut, 1, 5) || '-' || substr(brut, 6, 5);
    return next;
  end loop;
end;
$$;

revoke all on function private.creer_codes(text, integer, text, integer, integer, text) from public;

-- Le boutiquier saisit un code dans l'appli (connexion nécessaire).
-- Ne lève pas d'erreur pour un mauvais code : l'essai doit rester
-- enregistré pour limiter les tentatives (5 échecs par heure).
create or replace function public.activer_code(p_boutique uuid, p_code text)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  c private.codes_activation;
  a public.abonnements;
  echecs integer;
  debut timestamptz;
begin
  if uid is null or not private.est_patron(p_boutique) then
    return jsonb_build_object('ok', false, 'raison', 'reserve_patron');
  end if;

  select count(*) into echecs from private.essais_code e
   where e.user_id = uid and not e.reussi and e.essaye_le > now() - interval '1 hour';
  if echecs >= 5 then
    return jsonb_build_object('ok', false, 'raison', 'trop_essais');
  end if;

  select * into c from private.codes_activation
   where empreinte = private.empreinte_code(p_code)
   for update;

  if c.empreinte is null or c.utilise_le is not null then
    insert into private.essais_code (user_id, reussi) values (uid, false);
    return jsonb_build_object('ok', false,
      'raison', case when c.empreinte is null then 'code_invalide' else 'deja_utilise' end);
  end if;

  insert into public.abonnements (boutique_id) values (p_boutique)
  on conflict (boutique_id) do nothing;
  select * into a from public.abonnements where boutique_id = p_boutique for update;

  if c.type = 'formule' then
    -- Même formule encore valable : on prolonge. Sinon : on part d'aujourd'hui.
    if a.formule = c.formule and a.expire_le is not null and a.expire_le > now() then
      debut := a.expire_le;
    else
      debut := now();
    end if;
    update public.abonnements
       set formule = c.formule,
           expire_le = debut + make_interval(months => c.duree_mois),
           modifie_le = now()
     where id = a.id
    returning * into a;
  else
    update public.abonnements
       set sms_restants = sms_restants + c.nb_sms,
           modifie_le = now()
     where id = a.id
    returning * into a;
  end if;

  update private.codes_activation
     set utilise_le = now(), boutique_id = p_boutique, utilise_par = uid
   where empreinte = c.empreinte;
  insert into private.essais_code (user_id, reussi) values (uid, true);

  return jsonb_build_object(
    'ok', true,
    'type', c.type,
    'formule', a.formule,
    'expire_le', a.expire_le,
    'sms_ajoutes', c.nb_sms,
    'sms_restants', a.sms_restants
  );
end;
$$;

revoke all on function public.activer_code(uuid, text) from public, anon;
grant execute on function public.activer_code(uuid, text) to authenticated;

-- ---------------------------------------------------------------------
-- Sécurité par ligne : lecture seule depuis l'appli
-- ---------------------------------------------------------------------
alter table public.parametres  enable row level security;
alter table public.formules    enable row level security;
alter table public.abonnements enable row level security;

create policy "parametres_lecture" on public.parametres for select to authenticated
  using (true);
create policy "formules_lecture" on public.formules for select to authenticated
  using (true);
create policy "abonnements_lecture" on public.abonnements for select to authenticated
  using (private.est_membre(boutique_id));

revoke all on public.parametres, public.formules, public.abonnements from anon;
revoke insert, update, delete on public.parametres, public.formules, public.abonnements from authenticated;

-- ---------------------------------------------------------------------
-- PowerSync
-- ---------------------------------------------------------------------
alter publication powersync add table public.parametres, public.formules, public.abonnements;
