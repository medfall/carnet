import 'package:flutter/material.dart';

import '../format.dart';
import '../historique.dart';
import '../i18n.dart';
import '../monnaie.dart';
import '../theme.dart';

enum _Filtre { tout, aRegler, paye }

/// L'historique d'un client, avec les filtres Tout / À régler / Payé.
/// Un crédit payé est barré et suivi de 0. Côté boutiquier, toucher une ligne
/// montre le bouton pour l'annuler ; côté client, tout est en lecture seule.
/// Avec [onCocher], seuls les crédits à régler s'affichent, avec une case.
class HistoriqueOperations extends StatefulWidget {
  const HistoriqueOperations({
    super.key,
    required this.lignes,
    this.entete = const [],
    this.pied = const [],
    this.coches = const {},
    this.onCocher,
    this.onAnnuler,
    this.deuxMonnaies = false,
  });

  final List<LigneSuivie> lignes;

  /// Espace client : montants en MRO, et en MRU dessous.
  final bool deuxMonnaies;

  /// Affichés avant et après l'historique, dans la même page qui défile.
  final List<Widget> entete;
  final List<Widget> pied;

  /// Identifiants des crédits cochés.
  final Set<String> coches;

  /// Null : pas de cases à cocher, l'historique complet s'affiche.
  final void Function(LigneSuivie ligne)? onCocher;
  final void Function(LigneSuivie ligne)? onAnnuler;

  @override
  State<HistoriqueOperations> createState() => _HistoriqueOperationsState();
}

class _HistoriqueOperationsState extends State<HistoriqueOperations> {
  _Filtre _filtre = _Filtre.tout;

  /// Ligne touchée, dont le bouton d'annulation est affiché.
  String? _ouverte;

  bool _visible(LigneSuivie l) => switch (_filtre) {
        _Filtre.tout => true,
        _Filtre.aRegler => l.aRegler,
        _Filtre.paye => _estPaye(l),
      };

  static bool _estPaye(LigneSuivie l) =>
      l.paye || (l.ligne.type == 'paiement' && !l.ligne.annulee);

  @override
  Widget build(BuildContext context) {
    final choix = widget.onCocher != null;
    // Les filtres n'apparaissent que s'il y a quelque chose à séparer.
    final filtres =
        !choix && widget.lignes.any((l) => l.aRegler) && widget.lignes.any(_estPaye);
    final visibles = [
      for (final l in widget.lignes)
        if (choix ? l.aRegler : !filtres || _visible(l)) l,
    ];
    return CustomScrollView(
      slivers: [
        SliverList.list(children: [
          ...widget.entete,
          if (choix)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(t('cochez_credits'), style: const TextStyle(color: Colors.black54)),
            )
          else if (widget.lignes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(t('historique'), style: Theme.of(context).textTheme.titleMedium),
            ),
          if (filtres)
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
            ouverte: _ouverte == visibles[i].ligne.id,
            onToucher: () => setState(() {
              final id = visibles[i].ligne.id;
              _ouverte = _ouverte == id ? null : id;
            }),
            onAnnuler: widget.onAnnuler,
            deuxMonnaies: widget.deuxMonnaies,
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
    required this.ouverte,
    required this.onToucher,
    required this.onAnnuler,
    required this.deuxMonnaies,
  });

  final LigneSuivie suivie;
  final bool deuxMonnaies;
  final bool coche;
  final void Function(LigneSuivie)? onCocher;

  /// Vrai : le bouton d'annulation est affiché sous la ligne.
  final bool ouverte;
  final VoidCallback onToucher;
  final void Function(LigneSuivie)? onAnnuler;

  @override
  Widget build(BuildContext context) {
    final l = suivie.ligne;
    String somme(int n) => deuxMonnaies ? montantEn(Monnaie.mro, n) : mru(n);
    final (icone, couleur, signe) = switch (l.type) {
      'credit' => (Icons.arrow_upward, rouge, '+'),
      'paiement' => (Icons.arrow_downward, vert, '−'),
      _ => (Icons.undo, Colors.black54, l.typeAnnule == 'credit' ? '−' : '+'),
    };
    final barre = l.annulee ? TextDecoration.lineThrough : null;
    final description = descriptionAffichee(l.description);
    // Un numéro ne tient pas après la date : il a sa propre ligne. Un nom, si.
    final parNumero = RegExp(r'^\+?\d').hasMatch(l.par);
    final paye = suivie.paye;
    final entame = suivie.aRegler && suivie.reste < l.montant;
    final cochable = suivie.aRegler && onCocher != null;
    final annulable =
        !cochable && onAnnuler != null && l.type != 'annulation' && !l.annulee;

    final details = [
      dateJour(l.saisiLe),
      if (l.moyen != null) t(l.moyen!),
      if (l.par.isNotEmpty && !parNumero) l.par,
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
      onTap: cochable
          ? () => onCocher!(suivie)
          : annulable
              ? onToucher
              : null,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(8, 10, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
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
                      Text(parNumero ? '$details\n${isoler(l.par)}' : details,
                          style: const TextStyle(fontSize: 13, color: Colors.black54)),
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
                          Text('+${somme(l.montant)}', textDirection: TextDirection.ltr, style: ancien),
                          const SizedBox(width: 8),
                          const Text('0', style: gras),
                        ],
                      )
                    else ...[
                      Text(
                        '$signe${somme(l.montant)}',
                        textDirection: TextDirection.ltr,
                        style: entame
                            ? ancien
                            : gras.copyWith(
                                color: l.annulee ? Colors.black38 : couleur, decoration: barre),
                      ),
                      if (entame)
                        Text(t('reste_montant').replaceAll('{montant}', somme(suivie.reste)),
                            style: gras.copyWith(color: rouge)),
                    ],
                    if (deuxMonnaies)
                      Text(montantEn(Monnaie.mru, entame ? suivie.reste : l.montant),
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ],
                ),
                // Même largeur sur toutes les lignes : les montants restent alignés.
                if (onAnnuler != null)
                  SizedBox(
                    width: 28,
                    child: annulable
                        ? Icon(ouverte ? Icons.expand_less : Icons.expand_more,
                            size: 20, color: Colors.black38)
                        : null,
                  ),
              ],
            ),
            if (annulable && ouverte)
              _BoutonAnnuler(
                // Un crédit réglé en le cochant : c'est d'abord son paiement qu'on annule.
                cle: l.type == 'paiement' || suivie.reglements.isNotEmpty
                    ? 'annuler_ce_paiement'
                    : 'annuler_ce_credit',
                onPressed: () {
                  onToucher(); // referme la ligne
                  onAnnuler!(suivie);
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Apparaît sous la ligne touchée. Fait défiler la page si la ligne est tout en bas,
/// sinon le bouton s'ouvrirait hors de l'écran.
class _BoutonAnnuler extends StatefulWidget {
  const _BoutonAnnuler({required this.cle, required this.onPressed});

  final String cle;
  final VoidCallback onPressed;

  @override
  State<_BoutonAnnuler> createState() => _BoutonAnnulerState();
}

class _BoutonAnnulerState extends State<_BoutonAnnuler> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 200),
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      style: TextButton.styleFrom(foregroundColor: rouge),
      onPressed: widget.onPressed,
      icon: const Icon(Icons.undo),
      label: Text(t(widget.cle)),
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
