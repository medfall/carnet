import 'package:flutter/material.dart';

import '../db/database.dart';
import '../i18n.dart';
import '../theme.dart';
import '../widgets/bouton_langue.dart';
import '../widgets/signature_beltech.dart';

/// Nouveau compte, numéro inconnu des boutiquiers : boutiquier ou client ?
/// Le choix n'enferme pas : chaque écran permet de passer à l'autre.
class ChoixProfilScreen extends StatelessWidget {
  const ChoixProfilScreen({super.key, required this.onBoutiquier, required this.onClient});

  final VoidCallback onBoutiquier;
  final VoidCallback onClient;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('app')),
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
            const SizedBox(height: 16),
            Text(t('choix_titre'),
                textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 24),
            _Choix(
              icone: Icons.storefront_outlined,
              titre: t('choix_boutiquier'),
              detail: t('choix_boutiquier_detail'),
              onTap: onBoutiquier,
            ),
            const SizedBox(height: 16),
            _Choix(
              icone: Icons.receipt_long_outlined,
              titre: t('choix_client'),
              detail: t('choix_client_detail'),
              onTap: onClient,
            ),
            const SizedBox(height: 24),
            Text(t('choix_info'),
                textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 24),
            const SignatureBelTech(),
          ],
        ),
      ),
    );
  }
}

class _Choix extends StatelessWidget {
  const _Choix({
    required this.icone,
    required this.titre,
    required this.detail,
    required this.onTap,
  });

  final IconData icone;
  final String titre;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: vert, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Icon(icone, size: 44, color: vert),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titre,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(detail),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
