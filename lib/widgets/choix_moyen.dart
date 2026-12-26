import 'package:flutter/material.dart';

import '../i18n.dart';

/// Moyen de paiement : espèces, Bankily, Masrvi ou Sedad.
class ChoixMoyen extends StatelessWidget {
  const ChoixMoyen({
    super.key,
    required this.moyen,
    required this.onChange,
    this.suite = const [],
  });

  final String moyen;
  final void Function(String moyen) onChange;

  /// Affiché à la suite des moyens, sur la même ligne s'il y a la place.
  final List<Widget> suite;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final m in const ['especes', 'bankily', 'masrvi', 'sedad'])
          ChoiceChip(
            // Le logo reste visible même sélectionné : la sélection
            // se voit à la couleur et à la bordure.
            showCheckmark: false,
            avatar: _LogoMoyen(m),
            label: Text(t(m)),
            selected: moyen == m,
            side: moyen == m
                ? BorderSide(color: Theme.of(context).colorScheme.primary, width: 2)
                : null,
            onSelected: (_) => onChange(m),
          ),
        ...suite,
      ],
    );
  }
}

/// Logo officiel de l'application de paiement (icône des stores),
/// ou un billet pour les espèces.
class _LogoMoyen extends StatelessWidget {
  const _LogoMoyen(this.moyen);

  final String moyen;

  @override
  Widget build(BuildContext context) {
    if (moyen == 'especes') {
      return const Icon(Icons.payments_outlined, size: 22);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: Image.asset(
        'assets/paiement/$moyen.png',
        width: 24,
        height: 24,
        fit: BoxFit.cover,
        // Si le fichier manque, on garde juste le nom.
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    );
  }
}
