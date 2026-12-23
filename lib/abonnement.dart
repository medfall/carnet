import 'package:supabase_flutter/supabase_flutter.dart';

import 'db/database.dart';

/// Après la date de fin, la formule payée reste valable encore 7 jours,
/// le temps de racheter un code. Même délai côté serveur (migration 0005).
const delaiGrace = Duration(days: 7);

/// Apple (règle 3.1.1) et Google Play (règle Paiements) interdisent de débloquer
/// une formule avec un code acheté hors de l'appli : l'écran Mon abonnement, la
/// saisie de code et toute invitation à changer de formule sont cachés partout.
/// À revoir avant la fin du lancement gratuit (achat intégré des stores).
bool get abonnementVisible => false;

/// Ce que permet une formule. Les valeurs viennent de la table `formules`,
/// synchronisée par PowerSync ; [formulesParDefaut] sert tant qu'elle est vide.
class Formule {
  const Formule({
    required this.id,
    required this.maxClients,
    required this.maxTelephones,
    required this.rappelsAutoMois,
    required this.exportPdf,
    required this.multiBoutiques,
    this.ordre = 0,
  });

  final String id;
  final int ordre;

  /// null : clients illimités.
  final int? maxClients;
  final int maxTelephones;
  final int rappelsAutoMois;
  final bool exportPdf;
  final bool multiBoutiques;

  factory Formule.depuisLigne(Map ligne) => Formule(
        id: ligne['id'] as String,
        ordre: ligne['ordre'] as int? ?? 0,
        maxClients: ligne['max_clients'] as int?,
        maxTelephones: ligne['max_telephones'] as int? ?? 1,
        rappelsAutoMois: ligne['rappels_auto_mois'] as int? ?? 0,
        exportPdf: (ligne['export_pdf'] as int? ?? 0) == 1,
        multiBoutiques: (ligne['multi_boutiques'] as int? ?? 0) == 1,
      );
}

const formulesParDefaut = <String, Formule>{
  'gratuit': Formule(
      id: 'gratuit', ordre: 0, maxClients: 30, maxTelephones: 1,
      rappelsAutoMois: 0, exportPdf: false, multiBoutiques: false),
  'pro': Formule(
      id: 'pro', ordre: 1, maxClients: null, maxTelephones: 2,
      rappelsAutoMois: 60, exportPdf: true, multiBoutiques: false),
  'commercant': Formule(
      id: 'commercant', ordre: 2, maxClients: null, maxTelephones: 5,
      rappelsAutoMois: 200, exportPdf: true, multiBoutiques: true),
};

enum EtatAbonnement {
  /// Formule gratuite.
  gratuit,

  /// Formule payée, valable.
  actif,

  /// Date de fin passée, mais encore dans le délai de grâce.
  grace,

  /// Délai de grâce passé : la boutique est revenue à Gratuit.
  expire,
}

/// Droits de la boutique à un instant donné.
class Droits {
  const Droits({
    required this.formulePayee,
    required this.formule,
    required this.etat,
    required this.expireLe,
    required this.smsRestants,
    required this.formules,
    this.lancement = false,
    this.finLancement,
  });

  /// Lancement gratuit en cours : toutes les limites sont levées.
  final bool lancement;
  final DateTime? finLancement;

  /// Formule inscrite dans l'abonnement (même expirée).
  final String formulePayee;

  /// Formule en vigueur, celle dont les limites s'appliquent.
  final Formule formule;
  final EtatAbonnement etat;
  final DateTime? expireLe;
  final int smsRestants;

  /// Toutes les formules, dans l'ordre (Gratuit, Pro, Commerçant).
  final List<Formule> formules;

  bool peutAjouterClient(int clientsActifs) =>
      formule.maxClients == null || clientsActifs < formule.maxClients!;

  bool peutAjouterTelephone(int telephonesActifs) => telephonesActifs < formule.maxTelephones;

  /// Jours avant la date de fin (négatif si elle est passée), null sans date de fin.
  int? joursRestants(DateTime maintenant) {
    final fin = expireLe;
    if (fin == null) return null;
    return (fin.difference(maintenant).inHours / 24).ceil();
  }

  /// Jours de grâce restants (0 hors délai de grâce).
  int joursGrace(DateTime maintenant) {
    final fin = expireLe;
    if (fin == null || etat != EtatAbonnement.grace) return 0;
    return (fin.add(delaiGrace).difference(maintenant).inHours / 24).ceil();
  }
}

/// Calcule les droits à partir de la ligne `abonnements` (ou null) et des formules.
Droits calculerDroits({
  required Map? abonnement,
  required Iterable<Map> lignesFormules,
  required DateTime maintenant,
  Map? parametres,
}) {
  // Lancement gratuit : réglé dans la table `parametres` du serveur.
  // Sans elle (pas encore synchronisée), pas de lancement.
  final finLancement = DateTime.tryParse(parametres?['fin_lancement'] as String? ?? '');
  final lancement = (parametres?['lancement_gratuit'] as int? ?? 0) == 1 &&
      (finLancement == null || maintenant.isBefore(finLancement));

  final formules = <String, Formule>{...formulesParDefaut};
  for (final l in lignesFormules) {
    final f = Formule.depuisLigne(l);
    formules[f.id] = f;
  }
  final payee = abonnement?['formule'] as String? ?? 'gratuit';
  final fin = DateTime.tryParse(abonnement?['expire_le'] as String? ?? '');
  final sms = abonnement?['sms_restants'] as int? ?? 0;

  EtatAbonnement etat;
  if (payee == 'gratuit' || !formules.containsKey(payee)) {
    etat = EtatAbonnement.gratuit;
  } else if (fin == null || maintenant.isBefore(fin)) {
    etat = EtatAbonnement.actif;
  } else if (maintenant.isBefore(fin.add(delaiGrace))) {
    etat = EtatAbonnement.grace;
  } else {
    etat = EtatAbonnement.expire;
  }
  final enVigueur = lancement ? formules['commercant']! : switch (etat) {
    EtatAbonnement.actif || EtatAbonnement.grace => formules[payee]!,
    _ => formules['gratuit']!,
  };
  final liste = formules.values.toList()..sort((a, b) => a.ordre.compareTo(b.ordre));
  return Droits(
    formulePayee: payee,
    formule: enVigueur,
    etat: etat,
    expireLe: fin,
    smsRestants: sms,
    formules: liste,
    lancement: lancement,
    finLancement: finLancement,
  );
}

/// Droits actuels de la boutique, lus sur le téléphone (marche hors ligne).
Future<Droits> lireDroits(String boutiqueId) async {
  final a = await db.getOptional(
      'SELECT formule, expire_le, sms_restants FROM abonnements WHERE boutique_id = ?',
      [boutiqueId]);
  final f = await db.getAll('SELECT * FROM formules');
  final p = await db.getOptional("SELECT * FROM parametres WHERE id = 'carnet'");
  return calculerDroits(
      abonnement: a, lignesFormules: f, parametres: p, maintenant: DateTime.now());
}

/// Droits de la boutique, mis à jour à chaque synchro de l'abonnement.
Stream<Droits> suivreDroits(String boutiqueId) => db
    .watch('SELECT 1', triggerOnTables: const ['abonnements', 'formules', 'parametres'])
    .asyncMap((_) => lireDroits(boutiqueId));

Future<int> nbClientsActifs(String boutiqueId) async {
  final r = await db.get(
      'SELECT COUNT(*) AS n FROM clients WHERE boutique_id = ? AND archive = 0', [boutiqueId]);
  return r['n'] as int? ?? 0;
}

Future<int> nbTelephonesActifs(String boutiqueId) async {
  final r = await db.get(
      'SELECT COUNT(*) AS n FROM membres WHERE boutique_id = ? AND actif = 1', [boutiqueId]);
  return r['n'] as int? ?? 0;
}

/// Réponse du serveur à la saisie d'un code d'activation.
class ResultatCode {
  const ResultatCode({
    required this.ok,
    this.raison,
    this.type,
    this.formule,
    this.expireLe,
    this.smsAjoutes,
  });

  final bool ok;

  /// code_invalide, deja_utilise, trop_essais, reserve_patron ou reseau.
  final String? raison;

  /// formule ou sms.
  final String? type;
  final String? formule;
  final DateTime? expireLe;
  final int? smsAjoutes;

  factory ResultatCode.depuisJson(Object? json) {
    if (json is! Map) return const ResultatCode(ok: false, raison: 'reseau');
    return ResultatCode(
      ok: json['ok'] == true,
      raison: json['raison'] as String?,
      type: json['type'] as String?,
      formule: json['formule'] as String?,
      expireLe: DateTime.tryParse(json['expire_le'] as String? ?? ''),
      smsAjoutes: json['sms_ajoutes'] as int?,
    );
  }
}

/// « abcde-23 fgh » -> « ABCDE23FGH », comme le serveur.
String normaliserCode(String saisie) =>
    saisie.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

/// Envoie le code au serveur (connexion nécessaire). L'abonnement arrive
/// ensuite sur le téléphone par la synchro.
Future<ResultatCode> activerCode(String boutiqueId, String code) async {
  try {
    final r = await supabase.rpc('activer_code', params: {
      'p_boutique': boutiqueId,
      'p_code': normaliserCode(code),
    });
    return ResultatCode.depuisJson(r);
  } on PostgrestException {
    return const ResultatCode(ok: false, raison: 'reseau');
  } catch (_) {
    return const ResultatCode(ok: false, raison: 'reseau');
  }
}
