import 'package:flutter/material.dart';

import '../db/database.dart';
import '../i18n.dart';
import '../theme.dart';
import '../widgets/etat_sync.dart';

/// Suppression du compte (exigée par Google Play).
/// Deux confirmations, puis le serveur cache tout ; le téléphone est ensuite
/// vidé et déconnecté. Le compte reste récupérable 30 jours (migration 0011).
/// [cleTexte] : ce qui sera supprimé (boutiquier, assistant ou client).
Future<void> supprimerMonCompte(BuildContext context,
    {required String cleTexte}) async {
  Future<bool> confirmer(String texte, String bouton) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('supprimer_compte')),
        content: Text(texte),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('annuler'))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(bouton, style: const TextStyle(color: rouge)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  if (!await confirmer(
      t(cleTexte),
      t('continuer'))) {
    return;
  }
  // Le téléphone va être vidé : ce qui n'est pas envoyé ne sera pas récupérable.
  final attente = await operationsEnAttente();
  if (!context.mounted) return;
  if (!await confirmer(
      t(attente > 0 ? 'supprimer_compte_attente' : 'supprimer_compte_dernier'), t('supprimer_compte'))) {
    return;
  }

  try {
    await supabase.rpc('supprimer_mon_compte');
  } catch (e) {
    debugPrint('supprimer_mon_compte : $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('supprimer_compte_erreur'))));
    }
    return;
  }
  try {
    await seDeconnecter();
  } catch (e) {
    // Le serveur a déjà fermé la session : la déconnexion peut échouer,
    // les données du téléphone sont déjà effacées.
    debugPrint('seDeconnecter après suppression : $e');
  }
}
