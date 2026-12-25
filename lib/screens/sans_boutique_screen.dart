import 'package:flutter/material.dart';

import '../compte_supprime.dart';
import '../mes_dettes.dart';
import '../notifications.dart';
import '../profil.dart';
import 'boutique_screen.dart';
import 'choix_profil_screen.dart';
import 'compte_supprime_screen.dart';
import 'mes_dettes_screen.dart';

enum _Vue { recherche, choix, client, boutique, supprime }

/// Une personne connectée sans boutique. Si son numéro a un historique chez un
/// boutiquier, l'espace client s'ouvre directement ; sinon on lui demande si
/// elle est boutiquier ou client.
/// Un compte supprimé arrive toujours ici : le serveur lui a retiré ses boutiques.
/// On lui propose alors de le récupérer.
class SansBoutiqueScreen extends StatefulWidget {
  const SansBoutiqueScreen({
    super.key,
    this.charger = chargerMesDettes,
    this.lireLocales = lireMesDettesLocales,
    this.lireEffacement = effacementPrevuLe,
    this.recuperer = recupererMonCompte,
  });

  final Future<MesDettes> Function() charger;
  final Future<MesDettes?> Function() lireLocales;
  final Future<DateTime?> Function() lireEffacement;
  final Future<bool> Function() recuperer;

  @override
  State<SansBoutiqueScreen> createState() => _SansBoutiqueScreenState();
}

class _SansBoutiqueScreenState extends State<SansBoutiqueScreen> {
  MesDettes? _dettes;
  _Vue _vue = _Vue.recherche;

  /// Où ramène la flèche de l'écran « Créer ma boutique ».
  _Vue _accueil = _Vue.choix;

  /// Date d'effacement, si le compte est supprimé.
  DateTime? _effacement;

  @override
  void initState() {
    super.initState();
    // Plus de boutique sur ce téléphone (supprimée, ou assistant désactivé) :
    // le rappel quotidien ne doit plus sonner.
    annulerRappel();
    _chercher();
  }

  Future<void> _chercher() async {
    final effacement = _verifierEffacement();
    final client = await estProfilClient();
    var d = await widget.lireLocales();
    if (!client && (d == null || d.boutiques.isEmpty)) {
      if (await effacement) return;
      try {
        d = await widget.charger();
      } catch (e) {
        // Hors ligne : on pose la question, l'espace client réessaiera.
        debugPrint('mes_dettes : $e');
      }
    }
    if (!mounted || _vue == _Vue.supprime) return;
    setState(() {
      _dettes = d;
      _accueil = client || (d != null && d.boutiques.isNotEmpty) ? _Vue.client : _Vue.choix;
      _vue = _accueil;
    });
  }

  /// Vrai si le compte est supprimé : l'écran de récupération s'affiche.
  Future<bool> _verifierEffacement() async {
    try {
      final date = await widget.lireEffacement();
      if (date == null || !mounted) return false;
      setState(() {
        _effacement = date;
        _vue = _Vue.supprime;
      });
      return true;
    } catch (e) {
      // Hors ligne : le serveur refusera de toute façon une nouvelle boutique.
      debugPrint('effacement_prevu_le : $e');
      return false;
    }
  }

  Future<void> _recuperer() async {
    final aUneBoutique = await widget.recuperer();
    if (!mounted) return;
    setState(() => _vue = _Vue.recherche);
    // La boutique revient par la synchro : main.dart ouvre alors l'accueil tout seul.
    if (aUneBoutique) await Future<void>.delayed(const Duration(seconds: 20));
    if (mounted) await _chercher();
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
      _Vue.supprime => CompteSupprimeScreen(effacement: _effacement!, onRecuperer: _recuperer),
      _Vue.boutique => BoutiqueScreen(onRetour: () => setState(() => _vue = _accueil)),
    };
  }
}
