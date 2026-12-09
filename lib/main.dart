import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'db/database.dart';
import 'i18n.dart';
import 'screens/accueil_screen.dart';
import 'screens/boutique_screen.dart';
import 'screens/connexion_screen.dart';
import 'suivi_erreurs.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await lancerAvecSuivi(() async {
    await chargerLangue();
    if (!Config.estComplete) {
      runApp(const _ConfigManquante());
      return;
    }
    await Supabase.initialize(url: Config.supabaseUrl, anonKey: Config.supabaseAnonKey);
    await ouvrirBase();
    runApp(const CarnetApp());
  });
}

class CarnetApp extends StatelessWidget {
  const CarnetApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: langue,
      builder: (context, code, _) => MaterialApp(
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
      ),
    );
  }
}

/// Choisit l'écran : connexion, chargement, création de boutique ou accueil.
class _Aiguillage extends StatefulWidget {
  const _Aiguillage();

  @override
  State<_Aiguillage> createState() => _AiguillageState();
}

class _AiguillageState extends State<_Aiguillage> {
  late final StreamSubscription<AuthState> _auth;
  bool _connecte = supabase.auth.currentSession != null;
  bool _pret = false;

  @override
  void initState() {
    super.initState();
    if (_connecte) _preparer();
    _auth = supabase.auth.onAuthStateChange.listen((etat) {
      final connecte = etat.session != null;
      if (connecte && !_connecte) {
        setState(() {
          _connecte = true;
          _pret = false;
        });
        _preparer();
      } else if (!connecte && _connecte) {
        setState(() {
          _connecte = false;
          _pret = false;
        });
      }
    });
  }

  /// Après connexion : rattache le compte à ses boutiques, lance la synchro
  /// et attend le premier téléchargement (sans bloquer si le réseau manque).
  Future<void> _preparer() async {
    await rejoindreBoutiques();
    await demarrerSync();
    try {
      await db.waitForFirstSync().timeout(const Duration(seconds: 20));
    } catch (_) {
      // Hors ligne : on travaille avec ce qui est déjà sur le téléphone.
    }
    if (mounted) setState(() => _pret = true);
  }

  @override
  void dispose() {
    _auth.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_connecte) return const ConnexionScreen();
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
        if (lignes.isEmpty) return const BoutiqueScreen();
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
