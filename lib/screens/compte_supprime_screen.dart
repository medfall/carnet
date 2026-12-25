import 'package:flutter/material.dart';

import '../db/database.dart';
import '../format.dart';
import '../i18n.dart';
import '../widgets/bouton_langue.dart';

/// La personne s'est reconnectée avec un compte supprimé depuis moins de 30 jours :
/// tout récupérer, ou repartir.
class CompteSupprimeScreen extends StatefulWidget {
  const CompteSupprimeScreen({
    super.key,
    required this.effacement,
    required this.onRecuperer,
    this.deconnecter = seDeconnecter,
  });

  /// Date à partir de laquelle le compte sera effacé pour de bon.
  final DateTime effacement;
  final Future<void> Function() onRecuperer;
  final Future<void> Function() deconnecter;

  @override
  State<CompteSupprimeScreen> createState() => _CompteSupprimeScreenState();
}

class _CompteSupprimeScreenState extends State<CompteSupprimeScreen> {
  bool _occupe = false;

  Future<void> _recuperer() async {
    setState(() => _occupe = true);
    try {
      await widget.onRecuperer();
    } catch (e) {
      debugPrint('recuperer_mon_compte : $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('recuperer_compte_erreur'))));
      setState(() => _occupe = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final date = dateCourte(widget.effacement.toIso8601String()).split(' ').first;
    return Scaffold(
      appBar: AppBar(title: Text(t('app')), actions: const [BoutonLangue()]),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 24),
            const Icon(Icons.restore, size: 72),
            const SizedBox(height: 24),
            Text(t('compte_supprime_titre'),
                textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 16),
            Text(t('compte_supprime_info').replaceAll('{date}', date),
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 32),
            FilledButton(
              onPressed: _occupe ? null : _recuperer,
              child: Text(t('recuperer_compte')),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _occupe ? null : widget.deconnecter,
              child: Text(t('laisser_supprime')),
            ),
          ],
        ),
      ),
    );
  }
}
