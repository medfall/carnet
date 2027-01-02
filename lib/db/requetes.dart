/// Requêtes SQL partagées. Le solde reprend exactement la vue soldes_clients du serveur :
/// crédit +, paiement −, et une annulation inverse l'opération qu'elle annule.
const exprSolde = '''
COALESCE(SUM(CASE
  WHEN o.type = 'credit' THEN o.montant_mru
  WHEN o.type = 'paiement' THEN -o.montant_mru
  WHEN o.type = 'annulation' AND a.type = 'credit' THEN -o.montant_mru
  WHEN o.type = 'annulation' AND a.type = 'paiement' THEN o.montant_mru
  ELSE 0 END), 0)''';

/// Vrai si l'opération « o » a été annulée.
const _estAnnulee = 'EXISTS (SELECT 1 FROM operations x WHERE x.annule_operation_id = o.id)';

/// Clients actifs d'une boutique avec leur solde, les plus endettés d'abord.
/// Une opération annulée ne compte pas dans les dates : elles servent à savoir
/// depuis quand le client est en retard.
/// Paramètres : boutique_id.
const sqlSoldesClients = '''
SELECT c.id, c.nom, c.telephone, c.plafond_credit_mru,
  $exprSolde AS solde,
  MAX(CASE WHEN o.type = 'credit' AND NOT $_estAnnulee THEN o.saisi_le END) AS dernier_credit_le,
  MAX(CASE WHEN o.type = 'paiement' AND NOT $_estAnnulee THEN o.saisi_le END) AS dernier_paiement_le,
  (SELECT MAX(r.envoye_le) FROM rappels r WHERE r.client_id = c.id) AS dernier_rappel_le
FROM clients c
LEFT JOIN operations o ON o.client_id = c.id
LEFT JOIN operations a ON a.id = o.annule_operation_id
WHERE c.boutique_id = ? AND c.archive = 0
GROUP BY c.id
ORDER BY solde DESC, c.nom COLLATE NOCASE''';

/// Solde d'un seul client. Paramètres : client_id.
const sqlSoldeClient = '''
SELECT $exprSolde AS solde
FROM operations o
LEFT JOIN operations a ON a.id = o.annule_operation_id
WHERE o.client_id = ?''';

/// Historique d'un client, avec l'indication « annulée » et le nom de qui a noté.
/// Paramètres : client_id.
const sqlHistorique = '''
SELECT o.id, o.type, o.montant_mru, o.description, o.moyen, o.saisi_le,
  o.annule_operation_id, o.regle_operation_id, a.type AS type_annule,
  $_estAnnulee AS est_annulee,
  m.nom AS saisi_par_nom, m.telephone AS saisi_par_tel
FROM operations o
LEFT JOIN operations a ON a.id = o.annule_operation_id
LEFT JOIN membres m ON m.user_id = o.saisi_par AND m.boutique_id = o.boutique_id
WHERE o.client_id = ?
ORDER BY o.saisi_le DESC, o.id DESC''';
