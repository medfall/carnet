import 'dart:async';

import 'package:flutter/foundation.dart';

import 'db/database.dart';

/// Dit au serveur que l'appli est ouverte, pour compter les boutiquiers et les
/// clients en ligne sur le site d'administration (migration 0015).
///
/// Appel direct au serveur, sans PowerSync, donc hors de son quota. Sans réseau,
/// le signal est perdu : le suivant suffit.
class Presence {
  Presence(this._envoyer);

  /// Moins que les 5 minutes comptées par le serveur.
  static const periode = Duration(minutes: 4);

  final Future<void> Function() _envoyer;
  Timer? _minuterie;

  /// Compte connecté et appli à l'écran. Sans effet si c'est déjà en marche.
  void demarrer() {
    if (_minuterie != null) return;
    _minuterie = Timer.periodic(periode, (_) => _signaler());
    _signaler();
  }

  /// Appli en arrière-plan, ou compte déconnecté.
  void arreter() {
    _minuterie?.cancel();
    _minuterie = null;
  }

  Future<void> _signaler() async {
    try {
      await _envoyer();
    } catch (e) {
      debugPrint('signaler_presence : $e');
    }
  }
}

final presence = Presence(() async {
  if (utilisateurId == null) return;
  await supabase.rpc('signaler_presence').timeout(const Duration(seconds: 10));
});
