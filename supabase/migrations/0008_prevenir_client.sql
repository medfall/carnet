-- =====================================================================
-- carnet-credit · 0008
-- Prévenir le client quand un boutiquier note un crédit sur son numéro.
--
-- 1. Le téléphone d'une personne connectée s'inscrit avec
--    enregistrer_appareil() : son identifiant Firebase et sa langue.
-- 2. Un crédit arrive sur le serveur : le déclencheur appelle la fonction
--    Edge « notifier-credit » (par pg_net, après la validation, sans
--    jamais bloquer ni refuser le crédit).
-- 3. La fonction lit quoi envoyer avec credit_a_notifier(), réservée au
--    serveur, puis envoie la notification par Firebase.
--
-- Le destinataire est trouvé comme dans mes_dettes() : seulement un compte
-- dont le numéro a été vérifié par code.
--
-- Mise en service (voir readme.md) : tant que l'adresse de la fonction
-- n'est pas dans Vault, le déclencheur ne fait rien.
-- =====================================================================

create extension if not exists pg_net;

-- Hors de l'API : personne ne lit ces tables depuis l'appli.
create table private.appareils (
  fid         text primary key check (length(fid) between 1 and 512),
  user_id     uuid not null references auth.users (id) on delete cascade,
  langue      text not null default 'ar' check (langue in ('ar', 'fr')),
  modifie_le  timestamptz not null default now()
);
create index on private.appareils (user_id);
alter table private.appareils enable row level security;

-- Un crédit n'est annoncé qu'une fois, et le nombre par jour est limité.
create table private.credits_notifies (
  operation_id  uuid primary key references public.operations (id) on delete cascade,
  user_id       uuid not null references auth.users (id) on delete cascade,
  cree_le       timestamptz not null default now()
);
create index on private.credits_notifies (user_id, cree_le);
alter table private.credits_notifies enable row level security;

-- Compte du client d'une fiche : son numéro, vérifié par code.
create or replace function private.compte_du_client(p_client uuid)
returns uuid
language sql stable security definer set search_path = ''
as $$
  select u.id
  from public.clients c
  join auth.users u on u.phone = c.telephone
  where c.id = p_client
    and c.telephone <> ''
    and u.phone_confirmed_at is not null;
$$;
revoke all on function private.compte_du_client(uuid) from public;

-- ---------------------------------------------------------------------
-- Appelées par l'appli
-- ---------------------------------------------------------------------

-- Un téléphone n'est inscrit que pour le dernier compte qui s'y connecte.
create or replace function public.enregistrer_appareil(p_fid text, p_langue text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  moi uuid := auth.uid();
begin
  if moi is null then
    raise exception 'Connexion requise.';
  end if;
  insert into private.appareils (fid, user_id, langue)
  values (p_fid, moi, p_langue)
  on conflict (fid) do update
    set user_id = excluded.user_id, langue = excluded.langue, modifie_le = now();
end;
$$;

create or replace function public.oublier_appareil(p_fid text)
returns void
language sql security definer set search_path = ''
as $$
  delete from private.appareils where fid = p_fid and user_id = auth.uid();
$$;

-- Le client de cette fiche recevra-t-il la notification ? Sinon, l'appli
-- propose WhatsApp. Réservé à l'équipe de la boutique.
create or replace function public.client_a_carnet(p_client uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.clients c
    join private.appareils a on a.user_id = private.compte_du_client(c.id)
    where c.id = p_client
      and a.user_id <> auth.uid()
      and private.est_membre(c.boutique_id)
  );
$$;

revoke all on function public.enregistrer_appareil(text, text),
  public.oublier_appareil(text), public.client_a_carnet(uuid) from public, anon;
grant execute on function public.enregistrer_appareil(text, text),
  public.oublier_appareil(text), public.client_a_carnet(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- Appelées par la fonction Edge (clé secrète du serveur)
-- ---------------------------------------------------------------------

-- Quoi envoyer, et à quels téléphones. Null s'il n'y a rien à envoyer.
-- Chaque crédit ne sort qu'une fois : un second appel renvoie null.
create or replace function public.credit_a_notifier(p_operation uuid)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  op      public.operations%rowtype;
  compte  uuid;
begin
  select * into op from public.operations where id = p_operation and type = 'credit';
  -- Un carnet resté longtemps hors ligne n'envoie pas une rafale de vieux crédits.
  if not found or op.saisi_le < now() - interval '7 days' then
    return null;
  end if;

  compte := private.compte_du_client(op.client_id);
  if compte is null
     or compte is not distinct from op.saisi_par
     or not exists (select 1 from private.appareils where user_id = compte) then
    return null;
  end if;

  -- 30 par jour et par personne : au-delà, c'est une erreur ou un abus.
  if (select count(*) from private.credits_notifies
      where user_id = compte and cree_le > now() - interval '1 day') >= 30 then
    return null;
  end if;

  insert into private.credits_notifies (operation_id, user_id)
  values (op.id, compte)
  on conflict do nothing;
  if not found then
    return null;
  end if;

  return jsonb_build_object(
    'boutique', (select nom from public.boutiques where id = op.boutique_id),
    'montant_mru', op.montant_mru,
    'saisi_le', op.saisi_le,
    'appareils', (
      select jsonb_agg(jsonb_build_object('fid', a.fid, 'langue', a.langue))
      from private.appareils a where a.user_id = compte
    )
  );
end;
$$;

-- Firebase ne connaît plus ce téléphone (appli désinstallée).
create or replace function public.appareil_perdu(p_fid text)
returns void
language sql security definer set search_path = ''
as $$
  delete from private.appareils where fid = p_fid;
$$;

-- Le secret que le déclencheur envoie est-il le bon ?
create or replace function public.secret_notifier_valide(p_secret text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from vault.decrypted_secrets
    where name = 'notifier_credit_secret' and decrypted_secret = p_secret
  );
$$;

revoke all on function public.credit_a_notifier(uuid), public.appareil_perdu(text),
  public.secret_notifier_valide(text) from public, anon, authenticated;
grant execute on function public.credit_a_notifier(uuid), public.appareil_perdu(text),
  public.secret_notifier_valide(text) to service_role;

-- ---------------------------------------------------------------------
-- Déclencheur
-- ---------------------------------------------------------------------
create or replace function private.annoncer_credit()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  adresse text;
  secret  text;
begin
  if not exists (
    select 1 from private.appareils
    where user_id = private.compte_du_client(new.client_id)
  ) then
    return null;
  end if;

  select decrypted_secret into adresse
    from vault.decrypted_secrets where name = 'notifier_credit_url';
  select decrypted_secret into secret
    from vault.decrypted_secrets where name = 'notifier_credit_secret';
  if adresse is null or secret is null then
    return null;
  end if;

  perform net.http_post(
    url := adresse,
    body := jsonb_build_object('operation_id', new.id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-carnet-secret', secret),
    timeout_milliseconds := 10000
  );
  return null;
exception when others then
  -- Prévenir le client est un plus : le crédit doit être enregistré quoi qu'il arrive.
  raise warning 'annoncer_credit : %', sqlerrm;
  return null;
end;
$$;
revoke all on function private.annoncer_credit() from public;

create trigger annoncer_credit
  after insert on public.operations
  for each row when (new.type = 'credit')
  execute function private.annoncer_credit();
