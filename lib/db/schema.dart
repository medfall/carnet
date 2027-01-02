import 'package:powersync_sqlcipher/powersync.dart';

/// Schéma de la base locale (SQLite sur le téléphone).
/// Il reprend les tables Supabase ; la colonne `id` est implicite.
/// Les booléens sont stockés en entiers (0 / 1), les dates en texte ISO 8601.
const schema = Schema([
  Table('boutiques', [
    Column.text('nom'),
    Column.text('quartier'),
    Column.text('langue_defaut'),
    Column.text('plan'),
    Column.text('cree_par'),
    Column.text('creee_le'),
  ]),
  Table('membres', [
    Column.text('boutique_id'),
    Column.text('user_id'),
    Column.text('telephone'),
    Column.text('nom'),
    Column.text('role'),
    Column.integer('actif'),
    Column.text('cree_le'),
  ], indexes: [
    Index('membres_boutique', [IndexedColumn('boutique_id')]),
    Index('membres_user', [IndexedColumn('user_id')]),
  ]),
  Table('clients', [
    Column.text('boutique_id'),
    Column.text('nom'),
    Column.text('telephone'),
    Column.integer('plafond_credit_mru'),
    Column.text('note'),
    Column.integer('archive'),
    Column.text('cree_le'),
    Column.text('modifie_le'),
  ], indexes: [
    Index('clients_boutique', [IndexedColumn('boutique_id')]),
  ]),
  Table('operations', [
    Column.text('boutique_id'),
    Column.text('client_id'),
    Column.text('type'),
    Column.integer('montant_mru'),
    Column.text('description'),
    Column.text('moyen'),
    Column.text('saisi_par'),
    Column.text('saisi_le'),
    Column.text('annule_operation_id'),
    Column.text('regle_operation_id'),
  ], indexes: [
    Index('operations_client', [IndexedColumn('client_id')]),
    Index('operations_boutique', [IndexedColumn('boutique_id'), IndexedColumn('saisi_le')]),
    Index('operations_annule', [IndexedColumn('annule_operation_id')]),
  ]),
  Table('rappels', [
    Column.text('boutique_id'),
    Column.text('client_id'),
    Column.text('canal'),
    Column.text('langue'),
    Column.integer('montant_du_mru'),
    Column.text('lien_paiement'),
    Column.text('programme_le'),
    Column.text('envoye_le'),
    Column.text('cree_le'),
  ], indexes: [
    Index('rappels_client', [IndexedColumn('client_id')]),
  ]),
  Table('paiements_entrants', [
    Column.text('boutique_id'),
    Column.text('portefeuille'),
    Column.text('reference'),
    Column.integer('montant_mru'),
    Column.text('recu_le'),
    Column.text('operation_id'),
  ]),
  // Formules et abonnements : lus seulement, jamais écrits depuis le téléphone
  // (le serveur les refuserait). Seul activer_code() les modifie.
  Table('parametres', [
    Column.integer('lancement_gratuit'),
    Column.text('fin_lancement'),
  ]),
  Table('formules', [
    Column.integer('ordre'),
    Column.integer('max_clients'),
    Column.integer('max_telephones'),
    Column.integer('rappels_auto_mois'),
    Column.integer('export_pdf'),
    Column.integer('multi_boutiques'),
  ]),
  Table('abonnements', [
    Column.text('boutique_id'),
    Column.text('formule'),
    Column.text('expire_le'),
    Column.integer('sms_restants'),
    Column.text('modifie_le'),
  ], indexes: [
    Index('abonnements_boutique', [IndexedColumn('boutique_id')]),
  ]),
  // Table locale uniquement : dernière réponse de mes_dettes() (espace client),
  // une ligne par compte (id = utilisateur), pour la relire hors ligne.
  Table.localOnly('cache_dettes', [
    Column.text('contenu'),
    Column.text('recu_le'),
  ]),
  // Table locale uniquement : lignes de « Reprendre mon cahier » pas encore validées.
  // choix : si le nom existe déjà, id du client ou « nouveau » (voir cahier.dart).
  Table.localOnly('lignes_cahier', [
    Column.text('boutique_id'),
    Column.text('nom'),
    Column.integer('montant_mru'),
    Column.text('choix'),
    Column.text('entendu'), // nom écrit par la dictée, null si tapé au clavier
  ]),
  // Table locale uniquement : noms dictés puis validés, pour que Carnet apprenne
  // (voir apprentissage.dart). Jamais envoyée ; effacée avec le reste de la base.
  Table.localOnly('noms_appris', [
    Column.text('boutique_id'),
    Column.text('entendu'),
    Column.text('valide'),
  ]),
  // Table locale uniquement : envois refusés par le serveur, à montrer au patron.
  Table.localOnly('erreurs_sync', [
    Column.text('table_nom'),
    Column.text('ligne_id'),
    Column.text('type_op'),
    Column.text('client_nom'),
    Column.text('code'),
    Column.text('message'),
    Column.text('donnees'),
    Column.text('cree_le'),
  ]),
]);
