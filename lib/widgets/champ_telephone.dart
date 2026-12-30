import 'package:flutter/material.dart';

import '../i18n.dart';
import '../pays.dart';
import 'choix_pays.dart';

/// Drapeau, indicatif et numéro local (connexion et fiche client).
/// Un numéro collé ou tapé avec son indicatif (« +33 6… ») change le drapeau,
/// et l'indicatif, déjà affiché à côté, est retiré du champ.
class ChampTelephone extends StatelessWidget {
  const ChampTelephone({
    super.key,
    required this.controller,
    required this.pays,
    required this.onPays,
    this.label,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final Pays pays;
  final void Function(Pays pays) onPays;
  final String? label;
  final VoidCallback? onChanged;
  final VoidCallback? onSubmitted;

  void _surSaisie(String saisie) {
    onChanged?.call();
    final trouve = paysDeLaSaisie(saisie, actuel: pays);
    if (trouve == null) return;
    final reste = sansIndicatif(saisie, trouve);
    controller.value = TextEditingValue(
      text: reste,
      selection: TextSelection.collapsed(offset: reste.length),
    );
    onPays(trouve);
  }

  @override
  Widget build(BuildContext context) {
    // De gauche à droite, aussi en arabe.
    return Row(
      textDirection: TextDirection.ltr,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChoixPays(pays: pays, onChange: onPays),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: controller,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 20, letterSpacing: 1),
            decoration: InputDecoration(labelText: label ?? t('telephone')),
            onChanged: _surSaisie,
            onSubmitted: (_) => onSubmitted?.call(),
          ),
        ),
      ],
    );
  }
}
