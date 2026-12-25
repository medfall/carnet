import 'package:flutter/material.dart';

import '../db/database.dart';
import '../widgets/etat_sync.dart';
import '../i18n.dart';
import '../theme.dart';

/// Demande confirmation, puis déconnecte. Beaucoup de gens se déconnectent en
/// croyant fermer l'appli : on leur dit qu'il suffit de la fermer, et que revenir
/// après une déconnexion demande un nouveau code WhatsApp.
Future<void> confirmerDeconnexion(
  BuildContext context, {
  Future<int> Function() enAttente = operationsEnAttente,
  Future<void> Function() deconnecter = seDeconnecter,
}) async {
  final attente = await enAttente();
  if (!context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t('deconnexion_titre')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t('deconnexion_info')),
          if (attente > 0) ...[
            const SizedBox(height: 12),
            Text(t('deconnexion_attente'), style: const TextStyle(color: rouge)),
          ],
        ],
      ),
      scrollable: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(t('deconnecter_quand_meme'), style: const TextStyle(color: rouge)),
        ),
        FilledButton(
          // Le thème étire les boutons pleins sur toute la largeur.
          style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(t('rester_connecte')),
        ),
      ],
    ),
  );
  if (ok == true) await deconnecter();
}

/// Menu des écrans d'avant l'accueil : « Se déconnecter » y est rangé plutôt
/// qu'en icône, trop facile à toucher par erreur à côté du choix de la langue.
class MenuDeconnexion extends StatelessWidget {
  const MenuDeconnexion({super.key});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<void>(
      itemBuilder: (_) => [
        PopupMenuItem(
          onTap: () => confirmerDeconnexion(context),
          child: Text(t('deconnexion')),
        ),
      ],
    );
  }
}
