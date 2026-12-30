import 'package:flutter/material.dart';

import '../format.dart';
import '../i18n.dart';

/// En haut des Paramètres : le numéro du compte ouvert sur ce téléphone.
/// Simple information, rien ne se passe au toucher.
class CompteConnecte extends StatelessWidget {
  const CompteConnecte({super.key, required this.telephone});

  /// Chiffres sans « + », comme auth.users.phone.
  final String telephone;

  @override
  Widget build(BuildContext context) {
    final couleurs = Theme.of(context).colorScheme;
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
