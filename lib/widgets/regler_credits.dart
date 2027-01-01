import 'package:flutter/material.dart';

import '../format.dart';
import '../i18n.dart';
import '../monnaie.dart';
import 'choix_date.dart';
import 'choix_moyen.dart';

/// Comment et quand le client a payé les crédits cochés.
typedef Reglement = ({String moyen, String saisiLe});

/// Confirme le paiement des crédits cochés. Renvoie null si on ferme sans valider.
Future<Reglement?> demanderReglement(
  BuildContext context, {
  required int nombre,
  required int total,
}) {
  var moyen = 'especes';
  DateTime? jour;
  return showModalBottomSheet<Reglement>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => StatefulBuilder(
      builder: (context, setState) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tn('regler_titre', nombre)
                    .replaceAll('{montant}', mru(total)),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              // Bankily, Masrvi… affichent des MRU : le boutiquier compare.
              if (monnaie.value != Monnaie.mru)
                Text('= ${montantEn(Monnaie.mru, total)}',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 16, color: Colors.black54)),
              const SizedBox(height: 16),
              ChoixMoyen(moyen: moyen, onChange: (m) => setState(() => moyen = m)),
              const SizedBox(height: 8),
              ChoixDate(jour: jour, onChange: (j) => setState(() => jour = j)),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(context, (moyen: moyen, saisiLe: saisiLePour(jour))),
                child: Text(t('marquer_paye')),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
