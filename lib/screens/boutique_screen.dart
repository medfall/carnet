import 'package:flutter/material.dart';

import '../db/database.dart';
import '../i18n.dart';
import '../widgets/bouton_langue.dart';
import '../widgets/erreurs_sync.dart';

/// Premier lancement : le patron crée sa boutique.
/// Un employé voit un message lui demandant de se faire ajouter.
class BoutiqueScreen extends StatefulWidget {
  const BoutiqueScreen({super.key, required this.onVoirDettes});

  /// La personne est cliente, pas boutiquière : ouvre l'espace client.
  final VoidCallback onVoirDettes;

  @override
  State<BoutiqueScreen> createState() => _BoutiqueScreenState();
}

class _BoutiqueScreenState extends State<BoutiqueScreen> {
  final _nom = TextEditingController();
  bool _occupe = false;

  /// Le message pour les assistants reste replié : la plupart des gens sont patrons.
  bool _voirAssistant = false;

  @override
  void dispose() {
    _nom.dispose();
    super.dispose();
  }

  Future<void> _creer() async {
    final nom = _nom.text.trim();
    if (nom.isEmpty) return;
    setState(() => _occupe = true);
    // Le serveur ajoute automatiquement le créateur comme patron (déclencheur).
    await db.execute(
      'INSERT INTO boutiques (id, nom, quartier, langue_defaut, plan, cree_par, creee_le) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [
        nouvelId(),
        nom,
        null, // quartier : plus demandé au démarrage
        langue.value,
        'gratuit',
        utilisateurId,
        maintenant(),
      ],
    );
    // L'écran d'accueil s'affiche tout seul (requête surveillée dans main.dart).
  }

  Future<void> _actualiser() async {
    setState(() => _occupe = true);
    await rejoindreBoutiques();
    if (mounted) setState(() => _occupe = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('creer_boutique')),
        actions: [
          const BoutonLangue(),
          IconButton(
            tooltip: t('deconnexion'),
            icon: const Icon(Icons.logout),
            onPressed: seDeconnecter,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            // Un assistant désactivé arrive ici : il doit voir ce qui a été refusé.
            const BandeauErreursSync(),
            TextField(
              controller: _nom,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: t('nom_boutique')),
              onSubmitted: (_) => _creer(),
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _occupe ? null : _creer, child: Text(t('creer'))),
            const SizedBox(height: 32),
            OutlinedButton.icon(
              onPressed: widget.onVoirDettes,
              icon: const Icon(Icons.receipt_long_outlined),
              label: Text(t('je_suis_client')),
            ),
            const SizedBox(height: 16),
            if (!_voirAssistant)
              TextButton(
                onPressed: () => setState(() => _voirAssistant = true),
                child: Text(t('je_suis_assistant')),
              )
            else ...[
              const Divider(),
              const SizedBox(height: 16),
              Text(t('employe_info'), textAlign: TextAlign.center),
              const SizedBox(height: 8),
              OutlinedButton(
                  onPressed: _occupe ? null : _actualiser, child: Text(t('actualiser'))),
            ],
          ],
        ),
      ),
    );
  }
}
