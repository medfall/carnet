import 'dart:convert';

import 'package:flutter/material.dart';

import '../abonnement.dart';
import '../db/database.dart';
import '../format.dart';
import '../i18n.dart';
import '../theme.dart';

/// Bandeau visible tant que le serveur a refusé des envois (droits, données invalides).
/// Le refus fait disparaître la ligne du téléphone à la synchro suivante :
/// le bandeau reste affiché jusqu'à ce que le boutiquier ait lu le détail.
class BandeauErreursSync extends StatelessWidget {
  const BandeauErreursSync({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: db.watch('SELECT COUNT(*) AS n FROM erreurs_sync'),
      builder: (context, snap) {
        final lignes = (snap.data as List?) ?? const [];
        final n = lignes.isEmpty ? 0 : (lignes.first['n'] as int? ?? 0);
        if (n == 0) return const SizedBox.shrink();
        return MaterialBanner(
          backgroundColor: rouge.withValues(alpha: 0.08),
          leading: const Icon(Icons.error_outline, color: rouge),
          content: Text(tn('erreurs_sync', n)),
          actions: [
            TextButton(
              onPressed: () => afficherErreursSync(context),
              child: Text(t('erreurs_voir')),
            ),
          ],
        );
      },
    );
  }
}

/// Liste des envois refusés, avec ce qu'il faut ressaisir.
Future<void> afficherErreursSync(BuildContext context) async {
  final lignes = await db.getAll('SELECT * FROM erreurs_sync ORDER BY cree_le');
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text(t('erreurs_titre'), style: Theme.of(ctx).textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(t('erreurs_explication')),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: lignes.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final l = lignes[i];
                  return ListTile(
                    leading: const Icon(Icons.report_outlined, color: rouge),
                    title: Text(descriptionErreur(l)),
                    subtitle: Text('${dateCourte(l['cree_le'] as String?)} · ${raisonErreur(l)}'),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(
                onPressed: () async {
                  await db.execute('DELETE FROM erreurs_sync');
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(t('erreurs_compris')),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Ce qui a été refusé, par exemple « Crédit · 500 MRU · Ahmed · riz ».
String descriptionErreur(Map l) {
  Map d = const {};
  try {
    final v = jsonDecode(l['donnees'] as String? ?? 'null');
    if (v is Map) d = v;
  } catch (_) {}
  final client = l['client_nom'] as String? ?? '?';
  switch (l['table_nom']) {
    case 'operations':
      final montant = d['montant_mru'];
      final description = d['description'];
      return [
        t(d['type'] as String? ?? 'operation'),
        if (montant is int) isoler(mru(montant)),
        client,
        if (description is String && description.isNotEmpty) description,
      ].join(' · ');
    case 'clients':
      final archivage = d['archive'] == 1 || d['archive'] == true;
      if (archivage) return '${t('archiver')} · $client';
      return '${t(l['type_op'] == 'put' ? 'nouveau_client' : 'modifier_client')} · $client';
    case 'rappels':
      return '${t('rappel_whatsapp')} · $client';
    default:
      return '${l['table_nom']} · ${l['type_op'] ?? ''}';
  }
}

/// Raison du refus en mots simples.
String raisonErreur(Map l) {
  final code = l['code'] as String? ?? '';
  if (code == '42501') return t('raison_droits');
  if (code == 'P0001') {
    final message = l['message'] as String?;
    if (message != null && message.startsWith('Limite')) {
      return t(abonnementVisible ? 'raison_limite' : 'limite_titre');
    }
    // Le serveur compte en MRU : « (500 MRU) » s'affiche dans la monnaie choisie.
    return message?.replaceAllMapped(
            RegExp(r'(-?\d+) MRU'), (m) => mru(int.parse(m[1]!))) ??
        t('raison_donnee');
  }
  if (code.startsWith('23')) return t('raison_conflit');
  return t('raison_donnee');
}
