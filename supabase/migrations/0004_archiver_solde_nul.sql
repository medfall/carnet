-- =====================================================================
-- carnet-credit · 0004
-- On n'archive pas un client dont le solde n'est pas à zéro : sa dette
-- disparaîtrait de la liste et du total dû. L'appli vérifie déjà sur le
-- téléphone ; ce déclencheur couvre le cas où un crédit noté par un
-- assistant arrive sur le serveur après la vérification locale.
-- Le refus (P0001) est montré au boutiquier dans « Envois refusés ».
-- =====================================================================

create or replace function private.archiver_solde_nul()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  solde bigint;
begin
  select coalesce(sum(
    case
      when o.type = 'credit'   then  o.montant_mru
      when o.type = 'paiement' then -o.montant_mru
      when o.type = 'annulation' and a.type = 'credit'   then -o.montant_mru
      when o.type = 'annulation' and a.type = 'paiement' then  o.montant_mru
      else 0
    end), 0)
  into solde
  from public.operations o
  left join public.operations a
    on a.id = o.annule_operation_id and a.boutique_id = o.boutique_id
  where o.client_id = new.id and o.boutique_id = new.boutique_id;

  if solde <> 0 then
    raise exception 'Archivage refusé : le solde de ce client n''est pas à zéro (% MRU).', solde;
  end if;
  return new;
end;
$$;

revoke all on function private.archiver_solde_nul() from public;

create trigger clients_archiver_solde_nul
  before update of archive on public.clients
  for each row
  when (new.archive and not old.archive)
  execute function private.archiver_solde_nul();
