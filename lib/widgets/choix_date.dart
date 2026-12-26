import 'package:flutter/material.dart';

import '../format.dart';
import '../i18n.dart';

/// Date de l'opération : aujourd'hui par défaut, modifiable vers un jour passé
/// (le boutiquier recopie son cahier, ou note le soir ce qui a été pris la veille).
class ChoixDate extends StatelessWidget {
  const ChoixDate({super.key, required this.jour, required this.onChange});

  /// Null : aujourd'hui.
  final DateTime? jour;
  final void Function(DateTime? jour) onChange;

  Future<void> _choisir(BuildContext context) async {
    final maintenant = DateTime.now();
    final aujourdhui = DateTime(maintenant.year, maintenant.month, maintenant.day);
    final choisi = await showDatePicker(
      context: context,
      initialDate: jour ?? aujourdhui,
      firstDate: DateTime(aujourdhui.year - 10),
      lastDate: aujourdhui,
    );
    if (choisi != null) onChange(choisi == aujourdhui ? null : choisi);
  }

  @override
  Widget build(BuildContext context) {
    final texte = jour == null ? t('aujourdhui') : dateJour(jour!.toIso8601String());
    return ActionChip(
      avatar: const Icon(Icons.edit_calendar_outlined, size: 20),
      label: Text('${t('date')} : $texte'),
      onPressed: () => _choisir(context),
    );
  }
}
