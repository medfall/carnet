import 'dart:convert';

import 'db/database.dart';

/// Espace client : ce que la personne connectée doit, boutique par boutique.
/// Les données viennent de la fonction serveur mes_dettes() (migration 0007),
/// qui les retrouve avec le numéro vérifié du compte. Une copie est gardée
/// dans la base chiffrée du téléphone pour rester lisible hors ligne.

/// Une ligne de l'historique : crédit, paiement ou annulation.
class LigneDette {
  const LigneDette({
    required this.id,
    required this.type,
    required this.montant,
    required this.reste,
    required this.saisiLe,
    this.typeAnnule,
    this.annulee = false,
    this.description,
    this.moyen,
  });

  factory LigneDette.depuisJson(Map<String, dynamic> j) => LigneDette(
        id: j['id'] as String,
        type: j['type'] as String,
        typeAnnule: j['type_annule'] as String?,
        annulee: j['annulee'] as bool? ?? false,
        montant: (j['montant_mru'] as num).toInt(),
        reste: (j['reste_mru'] as num).toInt(),
        description: j['description'] as String?,
        moyen: j['moyen'] as String?,
        saisiLe: j['saisi_le'] as String,
      );

  final String id;
  final String type; // credit, paiement, annulation
  final String? typeAnnule;
  final bool annulee;
  final int montant;

  /// Ce qui restait dû dans cette boutique juste après l'opération.
  final int reste;
  final String? description;
  final String? moyen;
  final String saisiLe;
}

class DetteBoutique {
  const DetteBoutique({
    required this.boutiqueId,
    required this.nom,
    required this.solde,
    required this.lignes,
    this.quartier,
  });

  factory DetteBoutique.depuisJson(Map<String, dynamic> j) => DetteBoutique(
        boutiqueId: j['boutique_id'] as String,
        nom: j['nom'] as String? ?? '',
        quartier: j['quartier'] as String?,
        solde: (j['solde_mru'] as num).toInt(),
        lignes: [
          for (final l in j['operations'] as List)
            LigneDette.depuisJson(Map<String, dynamic>.from(l as Map)),
        ],
      );

  final String boutiqueId;
  final String nom;
  final String? quartier;

  /// Positif : le client doit ; négatif : la boutique lui doit.
  final int solde;

  /// De la plus récente à la plus ancienne.
  final List<LigneDette> lignes;

  int _total(String type) => lignes
      .where((l) => l.type == type && !l.annulee)
      .fold(0, (s, l) => s + l.montant);

  int get totalCredits => _total('credit');
  int get totalPaye => _total('paiement');

  String? get dernierPaiementLe {
    for (final l in lignes) {
      if (l.type == 'paiement' && !l.annulee) return l.saisiLe;
    }
    return null;
  }
}

class MesDettes {
  const MesDettes(this.boutiques, this.recuLe);

  factory MesDettes.depuisJson(List<dynamic> json, String recuLe) => MesDettes([
        for (final b in json)
          DetteBoutique.depuisJson(Map<String, dynamic>.from(b as Map)),
      ], recuLe);

  final List<DetteBoutique> boutiques;

  /// Date ISO de la dernière réponse du serveur.
  final String recuLe;

  /// Total dû. Une avance chez un boutiquier ne réduit pas la dette chez un autre.
  int get total => boutiques.fold(0, (s, b) => b.solde > 0 ? s + b.solde : s);

  int get nbBoutiquesDues => boutiques.where((b) => b.solde > 0).length;
}

/// Demande les dettes au serveur et garde une copie sur le téléphone.
Future<MesDettes> chargerMesDettes() async {
  final uid = utilisateurId!;
  final reponse =
      await supabase.rpc('mes_dettes').timeout(const Duration(seconds: 20)) as List;
  final dettes = MesDettes.depuisJson(reponse, maintenant());
  // Déconnecté pendant l'appel : ne rien réécrire dans la base qu'on vient de vider.
  if (utilisateurId == uid) {
    await db.writeTransaction((tx) async {
      await tx.execute('DELETE FROM cache_dettes');
      await tx.execute(
        'INSERT INTO cache_dettes (id, contenu, recu_le) VALUES (?, ?, ?)',
        [uid, jsonEncode(reponse), dettes.recuLe],
      );
    });
  }
  return dettes;
}

/// Dernière copie gardée sur le téléphone, ou null.
Future<MesDettes?> lireMesDettesLocales() async {
  final r = await db.getOptional(
      'SELECT contenu, recu_le FROM cache_dettes WHERE id = ?', [utilisateurId]);
  if (r == null) return null;
  return MesDettes.depuisJson(
      jsonDecode(r['contenu'] as String) as List, r['recu_le'] as String);
}
