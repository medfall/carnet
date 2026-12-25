import 'db/database.dart';

/// Compte supprimé, encore récupérable pendant 30 jours (migration 0011).

/// Date à partir de laquelle le compte connecté sera effacé pour de bon,
/// ou null s'il n'est pas supprimé.
Future<DateTime?> effacementPrevuLe() async {
  final r = await supabase.rpc('effacement_prevu_le').timeout(const Duration(seconds: 20));
  return r == null ? null : DateTime.parse(r as String);
}

/// Annule la suppression. Renvoie vrai si la personne retrouve une boutique.
Future<bool> recupererMonCompte() async =>
    await supabase.rpc('recuperer_mon_compte').timeout(const Duration(seconds: 20)) as bool;
