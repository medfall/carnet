import 'package:flutter/material.dart';

import '../i18n.dart';
import '../pays.dart';

/// Drapeau et indicatif, à gauche d'un champ de numéro. Toucher ouvre la liste.
class ChoixPays extends StatelessWidget {
  const ChoixPays({super.key, required this.pays, required this.onChange});

  final Pays pays;
  final void Function(Pays pays) onChange;

  Future<void> _ouvrir(BuildContext context) async {
    final choisi = await showModalBottomSheet<Pays>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ListePays(actuel: pays),
    );
    if (choisi != null) onChange(choisi);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${t('choisir_pays')} : ${pays.nom(langue.value)} +${pays.indicatif}',
      excludeSemantics: true,
      onTap: () => _ouvrir(context),
      child: InkWell(
        onTap: () => _ouvrir(context),
        // Même cadre et même taille de texte que le champ du numéro : même hauteur.
        child: IntrinsicWidth(
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: t('pays'),
              contentPadding: const EdgeInsets.fromLTRB(12, 16, 4, 16),
            ),
            child: Row(
              textDirection: TextDirection.ltr,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(pays.drapeau, style: const TextStyle(fontSize: 20)),
                const SizedBox(width: 6),
                Text('+${pays.indicatif}',
                    textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 18)),
                const Icon(Icons.arrow_drop_down, size: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ListePays extends StatefulWidget {
  const _ListePays({required this.actuel});

  final Pays actuel;

  @override
  State<_ListePays> createState() => _ListePaysState();
}

class _ListePaysState extends State<_ListePays> {
  String _recherche = '';

  Widget _ligne(Pays p) => ListTile(
        leading: Text(p.drapeau, style: const TextStyle(fontSize: 26)),
        title: Text(p.nom(langue.value)),
        trailing: Text('+${p.indicatif}',
            textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.bodyLarge),
        selected: p.code == widget.actuel.code,
        onTap: () => Navigator.of(context).pop(p),
      );

  @override
  Widget build(BuildContext context) {
    final trouves = chercherPays(_recherche, langue.value);
    final frequents = _recherche.trim().isEmpty
        ? [for (final code in paysFrequents) tousLesPays.firstWhere((p) => p.code == code)]
        : const <Pays>[];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: FractionallySizedBox(
        heightFactor: 0.9,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Text(t('choisir_pays'), style: Theme.of(context).textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                decoration: InputDecoration(
                  labelText: t('chercher_pays'),
                  prefixIcon: const Icon(Icons.search),
                ),
                onChanged: (v) => setState(() => _recherche = v),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: trouves.isEmpty
                  ? Padding(padding: const EdgeInsets.all(24), child: Text(t('aucun_pays')))
                  : ListView.builder(
                      // Recherche modifiée : on repart du haut de la liste.
                      key: ValueKey(_recherche),
                      itemCount: frequents.length + 1 + trouves.length,
                      itemBuilder: (_, i) {
                        if (i < frequents.length) return _ligne(frequents[i]);
                        if (i == frequents.length) {
                          return frequents.isEmpty ? const SizedBox.shrink() : const Divider();
                        }
                        return _ligne(trouves[i - frequents.length - 1]);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
