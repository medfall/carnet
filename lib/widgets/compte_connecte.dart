import 'package:flutter/material.dart';

import '../format.dart';
import '../i18n.dart';

/// En haut du menu ⋮ : le numéro du compte ouvert sur ce téléphone.
/// Simple information, rien ne se passe au toucher.
class CompteConnecte extends StatelessWidget {
  const CompteConnecte({super.key, required this.telephone});

  /// Chiffres sans « + », comme auth.users.phone.
  final String telephone;

  /// Les lignes à placer en tête du menu ; aucune si le numéro n'est pas connu.
  static List<PopupMenuEntry<String>> pourMenu(String? telephone) => [
        if (telephone != null && telephone.isNotEmpty) ...[
          PopupMenuItem(
            enabled: false,
            child: CompteConnecte(telephone: telephone),
          ),
          const PopupMenuDivider(),
        ],
      ];

  @override
  Widget build(BuildContext context) {
    final couleurs = Theme.of(context).colorScheme;
    // Couleurs fixées ici : une entrée inactive serait sinon trop pâle à lire.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(t('mon_numero'),
            style: TextStyle(fontSize: 12, color: couleurs.onSurfaceVariant)),
        Text(afficherTelephone(telephone),
            textDirection: TextDirection.ltr,
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: couleurs.onSurface)),
      ],
    );
  }
}
