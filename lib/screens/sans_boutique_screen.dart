import 'package:flutter/material.dart';

import '../mes_dettes.dart';
import 'boutique_screen.dart';
import 'mes_dettes_screen.dart';

/// Une personne connectée sans boutique : un client qui vient voir ses dettes,
/// ou un boutiquier qui démarre. Si son numéro a un historique chez un
/// boutiquier, on ouvre l'espace client ; sinon, la création de boutique.
/// Chacun des deux écrans permet de passer à l'autre.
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

  /// null : on cherche encore.
  bool? _espaceClient;

  @override
  void initState() {
    super.initState();
    _chercher();
  }

  Future<void> _chercher() async {
    var d = await widget.lireLocales();
    if (d == null || d.boutiques.isEmpty) {
      try {
        d = await widget.charger();
      } catch (e) {
        // Hors ligne : la création de boutique reste possible, avec le lien
        // « Voir ce que je dois ».
        debugPrint('mes_dettes : $e');
      }
    }
    if (!mounted) return;
    setState(() {
      _dettes = d;
      _espaceClient = d != null && d.boutiques.isNotEmpty;
    });
  }

  @override
  Widget build(BuildContext context) {
    return switch (_espaceClient) {
      null => const Scaffold(body: Center(child: CircularProgressIndicator())),
      true => MesDettesScreen(
          initiales: _dettes,
          onOuvrirBoutique: () => setState(() => _espaceClient = false),
          charger: widget.charger,
          lireLocales: widget.lireLocales,
        ),
      false => BoutiqueScreen(onVoirDettes: () => setState(() => _espaceClient = true)),
    };
  }
}
