import 'package:flutter/material.dart';

import '../i18n.dart';
import '../theme.dart';
import '../widgets/signature_beltech.dart';

/// Premier lancement : le boutiquier choisit sa langue avant tout.
/// Les deux langues sont écrites dans leur propre alphabet, pour être lues
/// sans savoir lire l'autre. On peut toujours changer ensuite (bouton langue).
class ChoixLangueScreen extends StatelessWidget {
  const ChoixLangueScreen({super.key, required this.onChoix});

  final VoidCallback onChoix;

  @override
  Widget build(BuildContext context) {
    Widget bouton(String code, String texte) => SizedBox(
          width: double.infinity,
          height: 64,
          child: FilledButton(
            onPressed: () async {
              await choisirLangue(code);
              onChoix();
            },
            child: Text(texte, style: const TextStyle(fontSize: 24)),
          ),
        );

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              const Icon(Icons.menu_book_rounded, size: 72, color: vert),
              const SizedBox(height: 16),
              const Text('اختر اللغة', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              const Text('Choisissez la langue', style: TextStyle(fontSize: 20)),
              const SizedBox(height: 40),
              bouton('ar', 'العربية'),
              const SizedBox(height: 16),
              bouton('fr', 'Français'),
              const Spacer(),
              const SignatureBelTech(),
            ],
          ),
        ),
      ),
    );
  }
}
