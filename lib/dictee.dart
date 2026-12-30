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
  /// `fini` est vrai pour la dernière. [complet] dit si ces écritures suffisent :
  /// sinon, on laisse plus de temps pour dire la suite. [onFin] est appelé une fois,
  /// quand l'écoute s'arrête, avec l'erreur s'il y en a une.
  Future<void> ecouter({
    required String langue,
    required void Function(List<String> textes, bool fini) onTexte,
    required bool Function(List<String> textes) complet,
    required void Function(ErreurDictee? erreur) onFin,
  });

  /// Fin de la phrase : le dernier texte arrive encore.
  Future<void> terminer();

  /// Abandonne : plus aucun texte n'arrive.
  Future<void> annuler();
}

/// Dictée utilisée par l'appli (remplacée dans les tests).
Dictee dictee = DicteeTelephone();

/// Sur Android, c'est le téléphone qui décide que la phrase est finie, et certains
/// coupent à la moindre pause, ou en pleine phrase (service vocal en panne). On réécoute donc aussitôt et on met les morceaux bout
/// à bout, jusqu'à un vrai silence ou jusqu'à ce que l'utilisateur touche « J'écoute ».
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
  bool Function(List<String>)? _complet;
  void Function(ErreurDictee?)? _onFin;

  /// Morceaux déjà finis, mis bout à bout (écritures possibles), et le même texte
  /// avec le morceau en cours, null si rien n'a encore été entendu dedans.
  List<String> _acquis = const [];
  List<String>? _enCours;

  /// Change à chaque écoute : une réécoute en retard ne touche pas la suivante.
  int _ecoute = 0;
  int _relances = 0;

  /// Pannes du service vocal à la suite, sans aucun texte entre elles.
  int _pannes = 0;
  static const _pannesMax = 2;
  bool _finAnnoncee = false;
  bool _entreDeux = false;
  bool _arret = false;

  Timer? _limite;
  Timer? _silence;
  Timer? _total;
  static const _dureeMax = Duration(seconds: 30);
  static const _dureeTotale = Duration(seconds: 60);
  static const _relancesMax = 12;

  /// Silence qui termine l'écoute, si le nom et le montant sont là ou s'il en manque un.
  static const _silenceComplet = Duration(milliseconds: 2500);
  static const _silenceIncomplet = Duration(seconds: 5);

  /// Android 10 ferme le micro 50 ms après l'arrêt : rouvrir avant le couperait.
  static const _pauseRelance = Duration(milliseconds: 100);

  @override
  Future<void> ecouter({
    required String langue,
    required void Function(List<String> textes, bool fini) onTexte,
    required bool Function(List<String> textes) complet,
    required void Function(ErreurDictee? erreur) onFin,
  }) async {
    _oublier();
    final ecoute = _ecoute;
    _langue = langue;
    _onTexte = onTexte;
    _complet = complet;
    _onFin = onFin;
    try {
      // Demande l'autorisation du micro la première fois. Sans l'option
      // Bluetooth, Android demanderait aussi l'accès aux appareils à proximité.
      final pret = await _voix.initialize(
        onError: (e) => _surErreur(e.errorMsg),
        onStatus: (s) {
          // Le morceau est fini, mais son dernier texte ou l'erreur arrivent
          // souvent juste après : on leur laisse le temps.
          if (s != SpeechToText.listeningStatus && !_entreDeux) {
            _finAnnoncee = true;
            _limiter(const Duration(seconds: 3));
          }
        },
        options: [SpeechToText.androidNoBluetooth, SpeechToText.iosNoBluetooth],
      );
      // Abandonné pendant la demande d'autorisation.
      if (ecoute != _ecoute) return;
      if (!pret) return _finir(ErreurDictee.micro);
      _total = Timer(_dureeTotale, terminer);
      await _demarrer();
    } on PlatformException catch (e) {
      debugPrint('dictée : ${e.code}');
      if (ecoute == _ecoute) _finir(ErreurDictee.indisponible);
    } on ListenFailedException catch (e) {
      debugPrint('dictée : ${e.message}');
      if (ecoute == _ecoute) _finir(ErreurDictee.indisponible);
    }
  }

  /// Écoute un morceau de phrase.
  Future<void> _demarrer() async {
    if (_onFin == null) return;
    final ecoute = _ecoute;
    _entreDeux = false;
    _finAnnoncee = false;
    _enCours = null;
    _limiter(_dureeMax + const Duration(seconds: 5));
    await _voix.listen(
      onResult: (r) {
        if (ecoute != _ecoute || _entreDeux) return;
        final morceaux = [
          for (final a in r.alternates)
            if (a.recognizedWords.trim().isNotEmpty) a.recognizedWords.trim(),
        ];
        if (morceaux.isNotEmpty) {
          // On parle encore : le silence est à recompter après ce morceau.
          _silence?.cancel();
          _pannes = 0;
          // Fin annoncée trop tôt : du texte arrive encore, on ne coupe pas.
          if (_finAnnoncee) _limiter(const Duration(seconds: 3));
          _enCours = assembler(_acquis, morceaux);
          _onTexte?.call(_enCours!, false);
        }
        if (r.finalResult) _morceauFini();
      },
      listenOptions: SpeechListenOptions(
        localeId: _regions[_langue]![_region[_langue] ?? 0],
        listenFor: _dureeMax,
        // Android s'arrête tout seul à la fin de la phrase, pas l'iPhone.
        pauseFor: Platform.isIOS ? const Duration(seconds: 3) : null,
      ),
    );
  }

  /// Le téléphone a arrêté d'écouter : on réécoute, sauf si c'est vraiment fini.
  void _morceauFini() {
    if (_onFin == null || _entreDeux) return;
    if (_enCours case final textes?) {
      _acquis = textes;
      _enCours = null;
      _silence?.cancel();
      _silence =
          Timer(_complet!(textes) ? _silenceComplet : _silenceIncomplet, _conclure);
    }
    if (Platform.isIOS || _arret || _relances >= _relancesMax) return _conclure();
    unawaited(_relancer());
  }

  Future<void> _relancer() async {
    final ecoute = _ecoute;
    _relances++;
    _entreDeux = true;
    _limite?.cancel();
    try {
      await _voix.cancel();
      await Future<void>.delayed(_pauseRelance * (1 + 3 * _pannes));
      if (ecoute != _ecoute) return;
      if (_arret) return _conclure();
      await _demarrer();
    } catch (e) {
      debugPrint('dictée, réécoute : $e');
      if (ecoute == _ecoute) _conclure();
    }
  }

  /// Rend tout ce qui a été entendu.
  void _conclure() {
    if (_onFin == null) return;
    final textes = _enCours ?? _acquis;
    if (textes.isNotEmpty) _onTexte?.call(textes, true);
    _finir(textes.isEmpty ? ErreurDictee.rien : null);
  }

  /// Termine le morceau quoi qu'il arrive après [delai], pour ne jamais rester bloqué
  /// sur « J'écoute ». Un texte resté provisoire est alors gardé.
  void _limiter(Duration delai) {
    if (_onFin == null) return;
    _limite?.cancel();
    _limite = Timer(delai, () {
      if (_enCours == null && _acquis.isEmpty) return _conclure();
      _morceauFini();
    });
  }

  void _surErreur(String code) {
    if (_onFin == null || _entreDeux) return;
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
    final erreur = erreurDepuisCode(code);
    // Un silence après un morceau n'est pas une panne.
    if (code == 'error_speech_timeout') {
      return _enCours != null || _acquis.isNotEmpty ? _morceauFini() : _finir(erreur);
    }
    // Bruit, service occupé ou déconnecté, réseau perdu un instant : on réessaie, même
    // en pleine phrase. Si cela continue, on garde ce qui a déjà été entendu.
    if (erreur != ErreurDictee.micro &&
        erreur != ErreurDictee.indisponible &&
        _pannes < _pannesMax) {
      _pannes++;
      return _morceauFini();
    }
    _enCours != null || _acquis.isNotEmpty ? _conclure() : _finir(erreur);
  }

  /// Ferme le micro, même après une erreur, et le dit à l'écran.
  void _finir(ErreurDictee? erreur) {
    final fin = _onFin;
    _oublier();
    unawaited(_voix.cancel().catchError((Object e) => debugPrint('dictée : $e')));
    fin?.call(erreur);
  }

  @override
  Future<void> terminer() async {
    if (_onFin == null) return;
    _arret = true;
    // Rien de nouveau depuis le dernier morceau : inutile d'attendre.
    if (_enCours == null && _acquis.isNotEmpty) return _conclure();
    await _voix.stop();
  }

  @override
  Future<void> annuler() async {
    _oublier();
    await _voix.cancel();
  }

  void _oublier() {
    _ecoute++;
    _limite?.cancel();
    _silence?.cancel();
    _total?.cancel();
    _onFin = null;
    _onTexte = null;
    _complet = null;
    _acquis = const [];
    _enCours = null;
    _relances = 0;
    _pannes = 0;
    _finAnnoncee = false;
    _entreDeux = false;
    _arret = false;
  }
}

/// Met un nouveau morceau à la suite des écritures déjà entendues. Un morceau redit à
/// l'identique (« Ahmed 500 », puis « 500 ») n'est pas compté deux fois.
@visibleForTesting
List<String> assembler(List<String> acquis, List<String> morceaux) {
  if (acquis.isEmpty) return morceaux;
  final m = morceaux.first;
  if (' ${acquis.first}'.endsWith(' $m')) return acquis;
  return [
    for (final autre in morceaux) '${acquis.first} $autre',
    for (final autre in acquis.skip(1)) '$autre $m',
  ];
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
