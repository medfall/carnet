-- =====================================================================
-- carnet-credit · 0016
-- Tableau de bord d'administration : historique d'une boutique ou d'un client,
-- en lecture seule, pour aider un utilisateur ou vérifier une erreur.
--
-- À la différence de 0013, ces fonctions montrent des noms, des numéros et des
-- dettes. Donc :
--   - mêmes conditions d'accès (private.admins et second facteur) ;
--   - il faut chercher : aucune liste complète des boutiques ou des clients ;
--   - chaque recherche et chaque fiche ouverte est notée dans
--     private.journal_admin, gardé un an (sans le texte cherché) ;
--   - les comptes supprimés restent cachés, même pendant les 30 jours ;
--   - les notes personnelles du boutiquier sur un client ne sont pas montrées.
--
-- À appliquer APRÈS la publication de la page de confidentialité qui l'annonce.
-- Lire le journal (SQL Editor) :
--   select * from private.journal_admin order by fait_le desc limit 100;
-- =====================================================================

create table private.journal_admin (
  id        bigint generated always as identity primary key,
  admin_id  uuid not null,
  action    text not null check (action in ('recherche', 'boutique', 'client')),
  cible     uuid, -- boutique ou fiche client ; vide pour une recherche
  fait_le   timestamptz not null default now()
);
alter table private.journal_admin enable row level security;
revoke all on private.journal_admin from public, anon, authenticated;

select cron.schedule('oublier-journal-admin', '37 3 * * *',
  $$delete from private.journal_admin where fait_le < now() - interval '1 year'$$);

-- Refuse tout autre compte, et note la consultation.
create or replace function private.consulter(p_action text, p_cible uuid default null)
returns void
language plpgsql set search_path = ''
as $$
begin
  if auth.uid() is null
    or coalesce(auth.jwt() ->> 'aal', '') <> 'aal2'
    or not exists (select 1 from private.admins a where a.user_id = auth.uid())
  then
    raise exception 'Accès refusé.' using errcode = '42501';
  end if;
  insert into private.journal_admin (admin_id, action, cible) values (auth.uid(), p_action, p_cible);
end;
$$;
revoke all on function private.consulter(text, uuid) from public;

-- Une page d'opérations, la plus récente d'abord, avec le reste dû du client
-- juste après chacune. p_client vide : toute la boutique.
create or replace function private.operations_admin(p_boutique uuid, p_client uuid, p_decalage integer)
returns jsonb
language sql stable set search_path = ''
as $$
  with lignes as (
    select o.id, o.client_id, o.type, a.type as type_annule, o.montant_mru, o.description, o.moyen,
      o.saisi_le, o.saisi_par,
      exists (select 1 from public.operations x where x.annule_operation_id = o.id) as annulee,
      sum(case
        when o.type = 'credit' or a.type = 'paiement' then o.montant_mru
        else -o.montant_mru
      end) over (partition by o.client_id order by o.saisi_le, o.id
                 rows between unbounded preceding and current row) as reste
    from public.operations o
    left join public.operations a on a.id = o.annule_operation_id
    where o.boutique_id = p_boutique and (p_client is null or o.client_id = p_client)
  ),
  page as (
    select * from lignes order by saisi_le desc, id desc limit 100 offset greatest(p_decalage, 0)
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'type', p.type,
    'type_annule', p.type_annule,
    'annulee', p.annulee,
    'montant_mru', p.montant_mru,
    'description', p.description,
    'moyen', p.moyen,
    'saisi_le', p.saisi_le,
    'reste_mru', p.reste,
    'client', c.nom,
    'par', coalesce(nullif(m.nom, ''), m.telephone)
  ) order by p.saisi_le desc, p.id desc), '[]')
  from page p
  join public.clients c on c.id = p.client_id
  left join public.membres m on m.boutique_id = p_boutique and m.user_id = p.saisi_par;
$$;
revoke all on function private.operations_admin(uuid, uuid, integer) from public;

-- Cherche dans les noms, et dans les numéros à partir de 4 chiffres.
create or replace function public.admin_rechercher(p_texte text)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  mot text := lower(trim(coalesce(p_texte, '')));
  tel text := regexp_replace(mot, '\D', '', 'g');
begin
  perform private.consulter('recherche');
  if length(mot) < 2 then
    raise exception 'Au moins 2 caractères.' using errcode = '22023';
  end if;
  -- « Boutique 1234 » est un nom, pas un numéro.
  if length(tel) < 4 or mot ~ '[^0-9+ ().-]' then
    tel := null;
  end if;

  return jsonb_build_object(
    'boutiques', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.nom, t.id), '[]') from (
        select b.id, b.nom, b.quartier, p.telephone,
          (select count(*) from public.clients c where c.boutique_id = b.id and not c.archive) as clients
        from public.boutiques b
        left join lateral (
          select m.telephone from public.membres m
          where m.boutique_id = b.id and m.role = 'patron' order by m.cree_le limit 1
        ) p on true
        where not private.compte_supprime(b.cree_par)
          and (strpos(lower(b.nom), mot) > 0
            or exists (select 1 from public.membres m where m.boutique_id = b.id
                       and (strpos(m.telephone, tel) > 0 or strpos(lower(m.nom), mot) > 0)))
        order by b.nom, b.id limit 30
      ) t),
    'clients', (
      select coalesce(jsonb_agg(to_jsonb(t) order by t.nom, t.id), '[]') from (
        select c.id, c.nom, c.telephone, c.archive, b.nom as boutique, s.solde_mru
        from public.clients c
        join public.boutiques b on b.id = c.boutique_id
        join public.soldes_clients s on s.client_id = c.id
        where not private.compte_supprime(b.cree_par)
          and (strpos(lower(c.nom), mot) > 0 or strpos(c.telephone, tel) > 0)
        order by c.nom, c.id limit 30
      ) t)
  );
end;
$$;

-- p_decalage > 0 : seulement la suite des opérations.
create or replace function public.admin_boutique(p_id uuid, p_decalage integer default 0)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  b public.boutiques;
begin
  perform private.consulter('boutique', p_id);
  select * into b from public.boutiques where id = p_id and not private.compte_supprime(cree_par);
  if b.id is null then
    raise exception 'Boutique introuvable.' using errcode = 'P0002';
  end if;
  if p_decalage > 0 then
    return jsonb_build_object('operations', private.operations_admin(p_id, null, p_decalage));
  end if;

  return jsonb_build_object(
    'nom', b.nom,
    'quartier', b.quartier,
    'creee_le', b.creee_le,
    'total', (select count(*) from public.operations o where o.boutique_id = p_id),
    'equipe', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'nom', m.nom, 'telephone', m.telephone, 'role', m.role, 'actif', m.actif
      ) order by m.role desc, m.cree_le), '[]')
      from public.membres m where m.boutique_id = p_id),
    'clients', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', s.client_id, 'nom', s.nom, 'telephone', s.telephone, 'archive', s.archive,
        'solde_mru', s.solde_mru, 'derniere_le', s.derniere_operation_le
      ) order by s.solde_mru desc, s.nom), '[]')
      from public.soldes_clients s where s.boutique_id = p_id),
    'operations', private.operations_admin(p_id, null, 0)
  );
end;
$$;

create or replace function public.admin_client(p_id uuid, p_decalage integer default 0)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  c public.clients;
begin
  perform private.consulter('client', p_id);
  select f.* into c from public.clients f
  join public.boutiques b on b.id = f.boutique_id
  where f.id = p_id and not private.compte_supprime(b.cree_par);
  if c.id is null then
    raise exception 'Client introuvable.' using errcode = 'P0002';
  end if;
  if p_decalage > 0 then
    return jsonb_build_object('operations', private.operations_admin(c.boutique_id, p_id, p_decalage));
  end if;

  return jsonb_build_object(
    'nom', c.nom,
    'telephone', c.telephone,
    'archive', c.archive,
    'cree_le', c.cree_le,
    'boutique_id', c.boutique_id,
    'boutique', (select b.nom from public.boutiques b where b.id = c.boutique_id),
    'solde_mru', (select s.solde_mru from public.soldes_clients s where s.client_id = p_id),
    'total', (select count(*) from public.operations o where o.client_id = p_id),
    -- Le même numéro dans d'autres boutiques
    'autres', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', f.id, 'nom', f.nom, 'boutique', b.nom, 'solde_mru', s.solde_mru
      ) order by b.nom, f.id), '[]')
      from public.clients f
      join public.boutiques b on b.id = f.boutique_id
      join public.soldes_clients s on s.client_id = f.id
      where f.telephone = c.telephone and f.telephone <> '' and f.id <> p_id
        and not private.compte_supprime(b.cree_par)),
    'operations', private.operations_admin(c.boutique_id, p_id, 0)
  );
end;
$$;

revoke all on function public.admin_rechercher(text), public.admin_boutique(uuid, integer),
  public.admin_client(uuid, integer) from public, anon;
grant execute on function public.admin_rechercher(text), public.admin_boutique(uuid, integer),
  public.admin_client(uuid, integer) to authenticated;
