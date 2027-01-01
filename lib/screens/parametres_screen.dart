import 'package:flutter/material.dart';

import '../abonnement.dart';
import '../i18n.dart';
import '../monnaie.dart';
import '../securite.dart';
import '../theme.dart';
import '../widgets/compte_connecte.dart';
import '../widgets/signature_beltech.dart';
import 'abonnement_screen.dart';
import 'reglages_screen.dart';
import 'supprimer_compte.dart';

/// Menu ⋮ › Paramètres : le compte et ce qui sert rarement.
/// Le menu ne garde que les actions de la boutique.
class ParametresScreen extends StatelessWidget {
  const ParametresScreen({
    super.key,
    required this.boutiqueId,
    required this.estPatron,
    required this.telephone,
  });

  final String boutiqueId;
  final bool estPatron;

  /// Numéro du compte connecté, sans « + ». Null ou vide : rien n'est affiché.
  final String? telephone;

  @override
  Widget build(BuildContext context) {
    final tel = telephone ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(t('parametres'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          if (tel.isNotEmpty) ...[
            ListTile(
              leading: const Icon(Icons.phone_android),
              title: CompteConnecte(telephone: tel),
            ),
            const Divider(height: 1),
          ],
          if (abonnementVisible)
            ListTile(
              leading: const Icon(Icons.workspace_premium_outlined),
              title: Text(t('abonnement')),
              onTap: () =>
                  ouvrirAbonnement(context, boutiqueId: boutiqueId, estPatron: estPatron),
            ),
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: Text(t('notifications')),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const ReglagesScreen(),
            )),
          ),
          ListTile(
            leading: const Icon(Icons.payments_outlined),
            title: Text(t('monnaie')),
            subtitle: Text(t('monnaie_info')),
            trailing: ValueListenableBuilder(
              valueListenable: monnaie,
              builder: (_, actuelle, __) => SegmentedButton<Monnaie>(
                segments: [
                  for (final m in Monnaie.values) ButtonSegment(value: m, label: Text(m.code)),
                ],
                selected: {actuelle},
                showSelectedIcon: false,
                onSelectionChanged: (s) => changerMonnaie(s.first),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(t('a_propos')),
            onTap: () => afficherAPropos(context),
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(t('deconnexion')),
            onTap: quitterAppli,
          ),
          // À part, tout en bas : on ne doit pas y toucher par erreur.
          const Divider(height: 48),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            textColor: rouge,
            title: Text(t('supprimer_compte')),
            onTap: () => supprimerMonCompte(context,
                cleTexte: estPatron ? 'supprimer_compte_patron' : 'supprimer_compte_assistant'),
          ),
        ],
      ),
    );
  }
}
