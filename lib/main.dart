import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'db/database.dart';
import 'i18n.dart';
import 'monnaie.dart';
import 'notifications.dart';
import 'presence.dart';
import 'push.dart';
import 'reglages.dart';
import 'screens/accueil_screen.dart';
import 'screens/choix_langue_screen.dart';
import 'screens/connexion_screen.dart';
import 'screens/sans_boutique_screen.dart';
import 'suivi_erreurs.dart';
import 'screens/pin_screen.dart';
import 'securite.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await lancerAvecSuivi(() async {
    await chargerLangue();
    await chargerReglages();
    await chargerMonnaie();
    if (!Config.estComplete) {
      runApp(const _ConfigManquante());
      return;
    }
    await Supabase.initialize(url: Config.supabaseUrl, anonKey: Config.supabaseAnonKey);
    await ouvrirBase();
    await initialiserNotifications();
    await initialiserPush();
    runApp(const CarnetApp());
  });
}

class CarnetApp extends StatefulWidget {
  const CarnetApp({super.key});

  @override
  State<CarnetApp> createState() => _CarnetAppState();
}

class _CarnetAppState extends State<CarnetApp> {
  @override
  void initState() {
    super.initState();
    langue.addListener(_surChangementLangue);
    monnaie.addListener(_surChangementLangue);
  }

  @override
  void dispose() {
    langue.removeListener(_surChangementLangue);
    monnaie.removeListener(_surChangementLangue);
    super.dispose();
  }

  /// Les textes viennent de t(), qui lit la langue sans que les écrans en
  /// dépendent : un écran qui ne se reconstruit pas garde l'ancienne langue
  /// (accueil à moitié arabe, à moitié français). On reconstruit donc tous
  /// les écrans ouverts, en gardant leur état (navigation, saisie, code PIN).
  /// Pareil pour la monnaie des montants.
  void _surChangementLangue() {
    if (!mounted) return;
    setState(() {});
    reconstruireTout(context);
  }

  @override
  Widget build(BuildContext context) {
    final code = langue.value;
    return MaterialApp(
      title: t('app'),
      debugShowCheckedModeBanner: false,
      theme: theme(),
      locale: Locale(code),
      supportedLocales: const [Locale('ar'), Locale('fr')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const _Aiguillage(),
    );
  }
}

/// Au-delà de ce délai en arrière-plan, l'appli redemande le code.
@visibleForTesting
Duration delaiVerrou = const Duration(minutes: 5);

/// Choisit l'écran : connexion, chargement, accueil du boutiquier, ou espace client
/// et création de boutique pour qui n'en a pas.
class _Aiguillage extends StatefulWidget {
  const _Aiguillage();

  @override
  State<_Aiguillage> createState() => _AiguillageState();
}

class _AiguillageState extends State<_Aiguillage> with WidgetsBindingObserver {
  late final StreamSubscription<AuthState> _auth;
  bool _connecte = supabase.auth.currentSession != null;
  bool _pret = false;

  /// null : pas encore vérifié ; false : aucun code (à créer) ; true : code défini.
  bool? _pinDefini;
  bool _deverrouille = false;
  DateTime? _miseEnFond;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    demandeVerrou.addListener(_verrouiller);
    if (_connecte) {
      _preparer();
      _lirePin();
    }
    _auth = supabase.auth.onAuthStateChange.listen((etat) {
      final connecte = etat.session != null;
      if (connecte && !_connecte) {
        setState(() {
          _connecte = true;
          _pret = false;
          _pinDefini = null;
          _deverrouille = false;
        });
        _preparer();
        _lirePin();
      } else if (!connecte && _connecte) {
        presence.arreter();
        _fermerEcransOuverts();
        setState(() {
          _connecte = false;
          _pret = false;
          _pinDefini = null;
          _deverrouille = false;
        });
      }
    });
  }

  /// Après connexion : rattache le compte à ses boutiques, lance la synchro
  /// et attend le premier téléchargement (sans bloquer si le réseau manque).
  Future<void> _preparer() async {
    await rejoindreBoutiques();
    await demarrerSync();
    unawaited(inscrireTelephone());
    if (mounted && _connecte && _miseEnFond == null) presence.demarrer();
    try {
      await db.waitForFirstSync().timeout(const Duration(seconds: 20));
    } catch (_) {
      // Hors ligne : on travaille avec ce qui est déjà sur le téléphone.
    }
    if (mounted) setState(() => _pret = true);
  }

  void _verrouiller() {
    _fermerEcransOuverts();
    setState(() => _deverrouille = false);
  }

  /// Fiches, saisies et fenêtres s'ouvrent par-dessus cet écran : sans les fermer,
  /// elles cacheraient l'écran du code ou de connexion, et resteraient lisibles.
  void _fermerEcransOuverts() => Navigator.of(context).popUntil((r) => r.isFirst);

  Future<void> _lirePin() async {
    final defini = await pinDefini();
    if (mounted) setState(() => _pinDefini = defini);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState etat) {
    if (etat == AppLifecycleState.paused || etat == AppLifecycleState.hidden) {
      _miseEnFond ??= DateTime.now();
      presence.arreter();
    } else if (etat == AppLifecycleState.resumed) {
      final depuis = _miseEnFond;
      _miseEnFond = null;
      if (depuis != null &&
          _pinDefini == true &&
          DateTime.now().difference(depuis) >= delaiVerrou) {
        _verrouiller();
      }
      if (_connecte) {
        inscrireTelephone();
        presence.demarrer();
      }
      // Après la reconstruction : si le code est redemandé, l'accueil n'existe plus
      // et lira la demande une fois le code entré.
      WidgetsBinding.instance.addPostFrameCallback((_) => livrerOuverture());
    }
  }

  @override
  void dispose() {
    presence.arreter();
    WidgetsBinding.instance.removeObserver(this);
    demandeVerrou.removeListener(_verrouiller);
    _auth.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!langueChoisie) return ChoixLangueScreen(onChoix: () => setState(() {}));
    if (!_connecte) return const ConnexionScreen();
    if (_pinDefini == null) return const _Chargement();
    if (!_deverrouille) {
      return PinScreen(
        key: ValueKey(_pinDefini),
        creation: _pinDefini == false,
        onValide: () => setState(() {
          _pinDefini = true;
          _deverrouille = true;
        }),
      );
    }
    if (!_pret) return const _Chargement();
    final uid = utilisateurId!;
    return StreamBuilder(
      stream: db.watch(
        'SELECT b.id, b.nom, b.langue_defaut, '
        '  CASE WHEN b.cree_par = ?1 OR EXISTS (SELECT 1 FROM membres m '
        '    WHERE m.boutique_id = b.id AND m.user_id = ?1 AND m.role = \'patron\' AND m.actif = 1) '
        '  THEN 1 ELSE 0 END AS est_patron '
        'FROM boutiques b '
        'WHERE b.cree_par = ?1 OR EXISTS (SELECT 1 FROM membres m '
        '  WHERE m.boutique_id = b.id AND m.user_id = ?1 AND m.actif = 1) '
        'ORDER BY b.creee_le LIMIT 1',
        parameters: [uid],
      ),
      builder: (context, snap) {
        if (!snap.hasData) return const _Chargement();
        final lignes = snap.data!;
        if (lignes.isEmpty) return const SansBoutiqueScreen();
        final b = lignes.first;
        return AccueilScreen(
          boutiqueId: b['id'] as String,
          boutiqueNom: b['nom'] as String? ?? '',
          estPatron: (b['est_patron'] as int? ?? 0) == 1,
        );
      },
    );
  }
}

class _Chargement extends StatelessWidget {
  const _Chargement();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(t('chargement')),
          ],
        ),
      ),
    );
  }
}

class _ConfigManquante extends StatelessWidget {
  const _ConfigManquante();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(t('config_manquante'), textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}
