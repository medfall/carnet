import 'package:flutter/material.dart';

import '../i18n.dart';

/// Petite signature « par BelTech » en bas des écrans d'ouverture.
/// Volontairement discrète : le boutiquier doit d'abord voir Carnet.
class SignatureBelTech extends StatelessWidget {
  const SignatureBelTech({super.key});

  @override
  Widget build(BuildContext context) {
    final gris = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset('assets/beltech.png', width: 18, height: 18),
          const SizedBox(width: 6),
          Text(t('par_beltech'), style: TextStyle(fontSize: 12, color: gris)),
        ],
      ),
    );
  }
}

/// Fenêtre « À propos » : Carnet est une application BelTech.
void afficherAPropos(BuildContext context) {
  showAboutDialog(
    context: context,
    applicationName: t('app'),
    applicationIcon: Image.asset('assets/beltech.png', width: 48, height: 48),
    applicationLegalese: '© ${DateTime.now().year} BelTech',
    children: [
      const SizedBox(height: 16),
      Text(t('a_propos_info')),
    ],
  );
}
