import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Pourquoi la dictée n'a rien donné.
enum ErreurDictee {
  /// Micro refusé par l'utilisateur.
  micro,

  /// Le téléphone n'a pas de dictée, ou pas dans cette langue.
  indisponible,

  /// La dictée de ce téléphone demande Internet.
  reseau,

  /// Rien entendu ou rien compris.
  rien,
}

/// Dictée du téléphone, une phrase à la fois. Carnet ne garde ni n'envoie le son :
/// c'est le service vocal du téléphone (Google, Apple) qui l'écoute.
abstract class Dictee {
  /// Écoute une phrase en [langue] (« fr » ou « ar »).
  /// [onTexte] reçoit les écritures possibles, la plus probable d'abord ;
  /// `fini` est vrai pour la dernière. [onFin] est appelé une fois, quand
  /// l'écoute s'arrête, avec l'erreur s'il y en a une.
  Future<void> ecouter({
    required String langue,
    required void Function(List<String> textes, bool fini) onTexte,
    required void Function(ErreurDictee? erreur) onFin,
  });

  /// Fin de la phrase : le dernier texte arrive encore.
  Future<void> terminer();

  /// Abandonne : plus aucun texte n'arrive.
  Future<void> annuler();
}

/// Dictée utilisée par l'appli (remplacée dans les tests).
Dictee dictee = DicteeTelephone();

class DicteeTelephone implements Dictee {
  final _voix = SpeechToText();

  /// Le hassaniya n'existe pas dans la dictée des téléphones : on prend l'arabe
  /// le plus proche proposé. Si le téléphone refuse l'un, on essaie le suivant.
  static final _regions = {
    'fr': ['fr-FR'],
    'ar': Platform.isIOS ? ['ar-SA'] : ['ar-MA', 'ar-SA', 'ar-EG'],
  };

  /// Région qui marche sur ce téléphone, par langue.
  final _region = <String, int>{};

  String _langue = 'fr';
  void Function(List<String>, bool)? _onTexte;
  void Function(ErreurDictee?)? _onFin;
  List<String>? _dernierTexte;
  Timer? _limite;
  static const _dureeMax = Duration(seconds: 30);

  @override
  Future<void> ecouter({
    required String langue,
    required void Function(List<String> textes, bool fini) onTexte,
    required void Function(ErreurDictee? erreur) onFin,
  }) async {
    _langue = langue;
    _onTexte = onTexte;
    _onFin = onFin;
    try {
      // Demande l'autorisation du micro la première fois. Sans l'option
      // Bluetooth, Android demanderait aussi l'accès aux appareils à proximité.
      final pret = await _voix.initialize(
        onError: (e) => _surErreur(e.errorMsg),
        onStatus: (s) {
          // L'écoute est finie, mais le dernier texte ou l'erreur arrivent
          // souvent juste après : on leur laisse le temps.
          if (s != SpeechToText.listeningStatus) _limiter(const Duration(seconds: 3));
        },
        options: [SpeechToText.androidNoBluetooth, SpeechToText.iosNoBluetooth],
      );
      if (!pret) return _finir(ErreurDictee.micro);
      await _demarrer();
    } on PlatformException catch (e) {
      debugPrint('dictée : ${e.code}');
      _finir(ErreurDictee.indisponible);
    } on ListenFailedException catch (e) {
      debugPrint('dictée : ${e.message}');
      _finir(ErreurDictee.indisponible);
    }
  }

  Future<void> _demarrer() async {
    // Abandonné pendant la demande d'autorisation.
    if (_onFin == null) return;
    _dernierTexte = null;
    _limiter(_dureeMax + const Duration(seconds: 5));
    await _voix.listen(
      onResult: (r) {
        final textes = [for (final a in r.alternates) a.recognizedWords];
        _dernierTexte = r.finalResult ? null : textes;
        _onTexte?.call(textes, r.finalResult);
        if (r.finalResult) _finir(null);
      },
      listenOptions: SpeechListenOptions(
        localeId: _regions[_langue]![_region[_langue] ?? 0],
        listenFor: _dureeMax,
        // Android s'arrête tout seul à la fin de la phrase, pas l'iPhone.
        pauseFor: Platform.isIOS ? const Duration(seconds: 3) : null,
      ),
    );
  }

  /// Termine quoi qu'il arrive après [delai], pour ne jamais rester bloqué sur
  /// « J'écoute ». Un texte resté provisoire est alors gardé.
  void _limiter(Duration delai) {
    if (_onFin == null) return;
    _limite?.cancel();
    _limite = Timer(delai, () {
      final texte = _dernierTexte;
      if (texte != null) _onTexte?.call(texte, true);
      _finir(texte == null ? ErreurDictee.rien : null);
    });
  }

  void _surErreur(String code) {
    if (_onFin == null) return;
    debugPrint('dictée : $code');
    if (code.startsWith('error_language')) {
      final suivante = (_region[_langue] ?? 0) + 1;
      if (suivante < _regions[_langue]!.length) {
        _region[_langue] = suivante;
        unawaited(_demarrer().catchError((Object e) => _finir(ErreurDictee.indisponible)));
        return;
      }
      _region.remove(_langue);
    }
    _finir(erreurDepuisCode(code));
  }

  void _finir(ErreurDictee? erreur) {
    final fin = _onFin;
    _oublier();
    fin?.call(erreur);
  }

  @override
  Future<void> terminer() => _voix.stop();

  @override
  Future<void> annuler() async {
    _oublier();
    await _voix.cancel();
  }

  void _oublier() {
    _limite?.cancel();
    _onFin = null;
    _onTexte = null;
    _dernierTexte = null;
  }
}

/// Codes d'erreur de speech_to_text.
@visibleForTesting
ErreurDictee erreurDepuisCode(String code) {
  if (code == 'error_permission' || code.endsWith('not_authorized')) return ErreurDictee.micro;
  if (code.startsWith('error_network') || code.startsWith('error_server')) {
    return ErreurDictee.reseau;
  }
  if (code.startsWith('error_language') ||
      code == 'error_assets_not_installed' ||
      code == 'error_speech_recognizer_disabled') {
    return ErreurDictee.indisponible;
  }
  return ErreurDictee.rien;
}
