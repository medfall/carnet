import 'dart:math';

/// Une ligne de l'historique : crédit, paiement ou annulation.
/// Commune à la fiche client du boutiquier et à l'espace client.
class LigneDette {
  const LigneDette({
    required this.id,
    required this.type,
    required this.montant,
    required this.saisiLe,
    this.typeAnnule,
    this.annulee = false,
    this.description,
    this.moyen,
    this.regleId,
    this.fiche = '',
    this.par = '',
  });

  /// Une opération renvoyée par mes_dettes() (espace client).
  factory LigneDette.depuisJson(Map<String, dynamic> j) => LigneDette(
        id: j['id'] as String,
        type: j['type'] as String,
        typeAnnule: j['type_annule'] as String?,
        annulee: j['annulee'] as bool? ?? false,
        montant: (j['montant_mru'] as num).toInt(),
        description: j['description'] as String?,
        moyen: j['moyen'] as String?,
        saisiLe: j['saisi_le'] as String,
        // Absents des réponses d'avant la migration 0012 (copie hors ligne).
        regleId: j['regle_operation_id'] as String?,
        fiche: j['fiche'] as String? ?? '',
      );

  final String id;
  final String type; // credit, paiement, annulation
  final String? typeAnnule;
  final bool annulee;
  final int montant;
  final String? description;
  final String? moyen;
  final String saisiLe;

  /// Pour un paiement : le crédit que le boutiquier a coché, ou null si le client
  /// a donné une somme sans viser un crédit.
  final String? regleId;

  /// Fiche client : une boutique peut en avoir deux avec le même numéro.
  final String fiche;

  /// Qui a noté l'opération (vide dans l'espace client).
  final String par;
}

/// Une ligne à afficher, avec l'état du crédit.
class LigneSuivie {
  LigneSuivie(this.ligne) : reste = ligne.montant;

  final LigneDette ligne;

  /// Pour un crédit : ce qu'il reste à payer dessus.
  int reste;

  /// Date ISO du dernier paiement reçu pour ce crédit.
  String? payeLe;

  /// Moyens de paiement utilisés pour ce crédit.
  final moyens = <String>{};

  /// Paiements faits en cochant ce crédit. Ils n'ont pas leur propre ligne :
  /// c'est le crédit qui affiche « payé ».
  final reglements = <LigneDette>[];

  bool get estCredit => ligne.type == 'credit' && !ligne.annulee;
  bool get aRegler => estCredit && reste > 0;
  bool get paye => estCredit && reste == 0;

  void _recevoir(LigneDette paiement, int montant) {
    reste -= montant;
    if (paiement.moyen != null) moyens.add(paiement.moyen!);
    if (payeLe == null || _date(paiement.saisiLe).isAfter(_date(payeLe!))) {
      payeLe = paiement.saisiLe;
    }
  }

  static DateTime _date(String iso) => DateTime.tryParse(iso) ?? DateTime(0);
}

/// Calcule ce qu'il reste à payer sur chaque crédit et renvoie les lignes à
/// afficher, dans l'ordre reçu.
///
/// - Un paiement fait en cochant un crédit va d'abord sur ce crédit.
/// - Les autres sommes (et ce qui dépasse) vont sur les crédits les plus anciens.
///
/// Une opération annulée tient sur une seule ligne, barrée. L'annulation reste
/// enregistrée ; elle ne s'affiche que si l'opération d'origine est introuvable.
///
/// La somme des restes, moins l'avance éventuelle, est toujours égale au solde.
/// « Ancien » suit l'ordre de saisie (id UUID v7) et non la date affichée : un crédit
/// noté aujourd'hui avec une date passée ne doit pas rouvrir un crédit déjà payé.
List<LigneSuivie> suivreCredits(List<LigneDette> lignes) {
  final suivies = {for (final l in lignes) l.id: LigneSuivie(l)};
  int parSaisie(LigneDette a, LigneDette b) => a.id.compareTo(b.id);
  List<LigneDette> actives(String type) =>
      lignes.where((l) => l.type == type && !l.annulee).toList()..sort(parSaisie);

  final caches = <String>{};
  final libres = <String, List<(LigneDette, int)>>{};
  for (final p in actives('paiement')) {
    var montant = p.montant;
    final credit = suivies[p.regleId];
    if (credit != null && credit.aRegler) {
      final verse = min(credit.reste, montant);
      credit._recevoir(p, verse);
      montant -= verse;
      if (montant == 0) {
        credit.reglements.add(p);
        caches.add(p.id);
      }
    }
    if (montant > 0) (libres[p.fiche] ??= []).add((p, montant));
  }

  for (final c in actives('credit')) {
    final credit = suivies[c.id]!;
    final file = libres[c.fiche];
    while (credit.reste > 0 && file != null && file.isNotEmpty) {
      final (paiement, disponible) = file.removeAt(0);
      final verse = min(credit.reste, disponible);
      credit._recevoir(paiement, verse);
      if (disponible > verse) file.insert(0, (paiement, disponible - verse));
    }
  }

  return [
    for (final l in lignes)
      // L'opération annulée est déjà barrée : sa ligne d'annulation la répéterait.
      if (!caches.contains(l.id) && (l.type != 'annulation' || l.typeAnnule == null))
        suivies[l.id]!,
  ];
}
