-- =====================================================================
-- carnet-credit · 0010
-- La notification dit aussi ce que le client a pris, si le boutiquier l'a
-- écrit. Seul changement dans credit_a_notifier() (0008) : 'description'.
-- Le client voyait déjà ce texte dans « Ce que je dois » (0007).
-- =====================================================================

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
    'description', op.description,
    'appareils', (
      select jsonb_agg(jsonb_build_object('fid', a.fid, 'langue', a.langue))
      from private.appareils a where a.user_id = compte
    )
  );
end;
$$;
