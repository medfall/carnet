import 'package:flutter/material.dart';

import '../format.dart';
import '../historique.dart';
import '../i18n.dart';
import '../theme.dart';

enum _Filtre { tout, aRegler, paye }

/// L'historique d'un client, avec les filtres Tout / À régler / Payé.
/// Un crédit payé est barré et suivi de 0. Côté boutiquier, une case permet de
/// choisir les crédits à régler ; côté client, tout est en lecture seule.
class HistoriqueOperations extends StatefulWidget {
  const HistoriqueOperations({
    super.key,
    required this.lignes,
    this.entete = const [],
    this.pied = const [],
    this.coches = const {},
    this.onCocher,
    this.onAnnuler,
  });

  final List<LigneSuivie> lignes;

  /// Affichés avant et après l'historique, dans la même page qui défile.
  final List<Widget> entete;
  final List<Widget> pied;

  /// Identifiants des crédits cochés.
  final Set<String> coches;

  /// Null : pas de cases à cocher (espace client).
  final void Function(LigneSuivie ligne)? onCocher;
  final void Function(LigneSuivie ligne)? onAnnuler;

  @override
  State<HistoriqueOperations> createState() => _HistoriqueOperationsState();
}

class _HistoriqueOperationsState extends State<HistoriqueOperations> {
  _Filtre _filtre = _Filtre.tout;

  bool _visible(LigneSuivie l) => switch (_filtre) {
        _Filtre.tout => true,
        _Filtre.aRegler => l.aRegler,
        _Filtre.paye => l.paye || (l.ligne.type == 'paiement' && !l.ligne.annulee),
      };

  @override
  Widget build(BuildContext context) {
    final visibles = widget.lignes.where(_visible).toList();
    final aCocher = widget.onCocher != null && widget.lignes.any((l) => l.aRegler);
    return CustomScrollView(
      slivers: [
        SliverList.list(children: [
          ...widget.entete,
          if (aCocher)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(t('cochez_credits'), style: const TextStyle(color: Colors.black54)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(t('historique'), style: Theme.of(context).textTheme.titleMedium),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Wrap(
              spacing: 8,
              children: [
                for (final (filtre, cle) in const [
                  (_Filtre.tout, 'filtre_tout'),
                  (_Filtre.aRegler, 'filtre_a_regler'),
                  (_Filtre.paye, 'filtre_paye'),
                ])
                  ChoiceChip(
                    showCheckmark: false,
                    label: Text(t(cle)),
                    selected: _filtre == filtre,
                    onSelected: (_) => setState(() => _filtre = filtre),
                  ),
              ],
            ),
          ),
          if (visibles.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                t(widget.lignes.isEmpty ? 'aucune_operation' : 'filtre_vide'),
                textAlign: TextAlign.center,
              ),
            ),
        ]),
        SliverList.separated(
          itemCount: visibles.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (_, i) => _Ligne(
            suivie: visibles[i],
            coche: widget.coches.contains(visibles[i].ligne.id),
            onCocher: widget.onCocher,
            onAnnuler: widget.onAnnuler,
          ),
        ),
        SliverList.list(children: [...widget.pied, const SizedBox(height: 32)]),
      ],
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne({
    required this.suivie,
    required this.coche,
    required this.onCocher,
    required this.onAnnuler,
  });

  final LigneSuivie suivie;
  final bool coche;
  final void Function(LigneSuivie)? onCocher;
  final void Function(LigneSuivie)? onAnnuler;

  @override
  Widget build(BuildContext context) {
    final l = suivie.ligne;
    final (icone, couleur, signe) = switch (l.type) {
      'credit' => (Icons.arrow_upward, rouge, '+'),
      'paiement' => (Icons.arrow_downward, vert, '−'),
      _ => (Icons.undo, Colors.black54, l.typeAnnule == 'credit' ? '−' : '+'),
    };
    final barre = l.annulee ? TextDecoration.lineThrough : null;
    final description = l.description ?? '';
    final paye = suivie.paye;
    final entame = suivie.aRegler && suivie.reste < l.montant;
    final cochable = suivie.aRegler && onCocher != null;

    final details = [
      dateJour(l.saisiLe),
      if (l.moyen != null) t(l.moyen!),
      if (l.par.isNotEmpty) l.par,
      if (l.annulee) t('annulee'),
      if (paye) ...[
        t('paye_le').replaceAll('{date}', dateJour(suivie.payeLe)),
        for (final m in suivie.moyens) t(m),
      ],
    ].join(' · ');

    const gras = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);
    const ancien = TextStyle(
        fontSize: 14, color: Colors.black45, decoration: TextDecoration.lineThrough);

    return InkWell(
      onTap: cochable ? () => onCocher!(suivie) : null,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(8, 10, 16, 10),
        child: Row(
          children: [
            SizedBox(
              width: 48,
              child: cochable
                  ? Checkbox(value: coche, onChanged: (_) => onCocher!(suivie))
                  : Icon(paye ? Icons.check_circle : icone, color: paye ? vert : couleur),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        [t(l.type), if (description.isNotEmpty) description].join(' · '),
                        style: TextStyle(fontSize: 16, decoration: barre),
                      ),
                      if (paye) const _BadgePaye(),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(details, style: const TextStyle(fontSize: 13, color: Colors.black54)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (paye)
                  Row(
                    textDirection: TextDirection.ltr,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('+${mru(l.montant)}', textDirection: TextDirection.ltr, style: ancien),
                      const SizedBox(width: 8),
                      const Text('0', style: gras),
                    ],
                  )
                else ...[
                  Text(
                    '$signe${mru(l.montant)}',
                    textDirection: TextDirection.ltr,
                    style: entame
                        ? ancien
                        : gras.copyWith(
                            color: l.annulee ? Colors.black38 : couleur, decoration: barre),
                  ),
                  if (entame)
                    Text(t('reste_montant').replaceAll('{montant}', mru(suivie.reste)),
                        style: gras.copyWith(color: rouge)),
                ],
                if (onAnnuler != null && l.type != 'annulation' && !l.annulee)
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.black54,
                      padding: const EdgeInsetsDirectional.only(start: 16),
                    ),
                    onPressed: () => onAnnuler!(suivie),
                    child: Text(t('annuler'),
                        style: const TextStyle(decoration: TextDecoration.underline)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BadgePaye extends StatelessWidget {
  const _BadgePaye();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        border: Border.all(color: vert),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(t('badge_paye'),
          style: const TextStyle(color: vert, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}
