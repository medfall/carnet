import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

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

/// Pages publiques demandées par Google Play (aussi indiquées dans la fiche).
const pageConfidentialite = 'https://medfall.github.io/carnet/confidentialite.html';
const pageSuppressionCompte = 'https://medfall.github.io/carnet/suppression-compte.html';

class _Lien extends StatelessWidget {
  const _Lien({required this.texte, required this.adresse});

  final String texte;
  final String adresse;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton(
        style: TextButton.styleFrom(padding: EdgeInsets.zero),
        onPressed: () => launchUrl(Uri.parse(adresse), mode: LaunchMode.externalApplication),
        child: Text(texte),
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
      const SizedBox(height: 8),
      _Lien(texte: t('confidentialite'), adresse: pageConfidentialite),
      _Lien(texte: t('suppression_compte'), adresse: pageSuppressionCompte),
    ],
  );
}
