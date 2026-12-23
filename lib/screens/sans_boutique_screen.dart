import 'package:flutter/material.dart';

import '../mes_dettes.dart';
import '../profil.dart';
import 'boutique_screen.dart';
import 'choix_profil_screen.dart';
import 'mes_dettes_screen.dart';

enum _Vue { recherche, choix, client, boutique }

/// Une personne connectée sans boutique. Si son numéro a un historique chez un
/// boutiquier, l'espace client s'ouvre directement ; sinon on lui demande si
/// elle est boutiquier ou client.
class SansBoutiqueScreen extends StatefulWidget {
  const SansBoutiqueScreen({
    super.key,
    this.charger = chargerMesDettes,
    this.lireLocales = lireMesDettesLocales,
  });

  final Future<MesDettes> Function() charger;
  final Future<MesDettes?> Function() lireLocales;

  @override
  State<SansBoutiqueScreen> createState() => _SansBoutiqueScreenState();
}

class _SansBoutiqueScreenState extends State<SansBoutiqueScreen> {
  MesDettes? _dettes;
  _Vue _vue = _Vue.recherche;

  /// Où ramène la flèche de l'écran « Créer ma boutique ».
  _Vue _accueil = _Vue.choix;

  @override
  void initState() {
    super.initState();
    _chercher();
  }

  Future<void> _chercher() async {
    final client = await estProfilClient();
    var d = await widget.lireLocales();
    if (!client && (d == null || d.boutiques.isEmpty)) {
      try {
        d = await widget.charger();
      } catch (e) {
        // Hors ligne : on pose la question, l'espace client réessaiera.
        debugPrint('mes_dettes : $e');
      }
    }
    if (!mounted) return;
    setState(() {
      _dettes = d;
      _accueil = client || (d != null && d.boutiques.isNotEmpty) ? _Vue.client : _Vue.choix;
      _vue = _accueil;
    });
  }

  void _choisirClient() {
    retenirProfilClient();
    setState(() => _vue = _accueil = _Vue.client);
  }

  @override
  Widget build(BuildContext context) {
    return switch (_vue) {
      _Vue.recherche => const Scaffold(body: Center(child: CircularProgressIndicator())),
      _Vue.choix => ChoixProfilScreen(
          onBoutiquier: () => setState(() => _vue = _Vue.boutique),
          onClient: _choisirClient,
        ),
      _Vue.client => MesDettesScreen(
          initiales: _dettes,
          onOuvrirBoutique: () => setState(() => _vue = _Vue.boutique),
          charger: widget.charger,
          lireLocales: widget.lireLocales,
        ),
      _Vue.boutique => BoutiqueScreen(onRetour: () => setState(() => _vue = _accueil)),
    };
  }
}
