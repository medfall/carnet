import 'dart:convert';
import 'dart:io';

import 'package:carnet_credit/db/database.dart';
import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/main.dart';
import 'package:carnet_credit/screens/connexion_screen.dart';
import 'package:carnet_credit/screens/pin_screen.dart';
import 'package:carnet_credit/securite.dart';
import 'package:carnet_credit/widgets/deconnexion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:powersync_sqlcipher/powersync.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Base locale factice : l'écran du code s'affiche avant toute lecture.
class _FausseBase implements PowerSyncDatabase {
  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

/// Session gardée par le téléphone, comme supabase_flutter la relit au lancement.
class _SessionGardee extends LocalStorage {
  _SessionGardee(this.session);
  String? session;

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async => session != null;
  @override
  Future<String?> accessToken() async => session;
  @override
  Future<void> persistSession(String s) async => session = s;
  @override
  Future<void> removePersistedSession() async => session = null;
}

/// Une session dont le jeton a expiré il y a longtemps (appli fermée depuis des jours).
String _sessionExpiree() {
  String b64(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  final jeton = '${b64({'alg': 'HS256', 'typ': 'JWT'})}.${b64({'sub': 'u1', 'exp': 1700000000})}.c2ln';
  return jsonEncode({
    'access_token': jeton,
    'refresh_token': 'r1',
    'token_type': 'bearer',
    'expires_in': 3600,
    'user': {
      'id': 'u1',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
      'aud': 'authenticated',
      'created_at': '2026-12-01T00:00:00Z',
    },
  });
}

void main() {
  group('réouverture après fermeture de l\'appli, sans réseau', () {
    setUpAll(() => db = _FausseBase());

    Future<_SessionGardee> lancer(WidgetTester tester, String? session) async {
      // Taille d'un téléphone : l'écran du code est fait pour être en hauteur.
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'langue': 'fr'});
      FlutterSecureStorage.setMockInitialValues({});
      final stock = _SessionGardee(session);
      await tester.runAsync(() async {
        await chargerLangue();
        await definirPin('2580');
        await Supabase.initialize(
          url: 'http://localhost',
          anonKey: 'cle',
          httpClient: MockClient((_) async => throw const SocketException('hors ligne')),
          authOptions: FlutterAuthClientOptions(localStorage: stock, detectSessionInUri: false),
        );
      });
      await tester.pumpWidget(const CarnetApp());
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      return stock;
    }

    Future<void> fermer(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Supabase.instance.dispose());
      await tester.pump(const Duration(minutes: 1));
    }

    testWidgets('la session est gardée : seul le code à 4 chiffres est demandé', (tester) async {
      final stock = await lancer(tester, _sessionExpiree());
      expect(find.byType(PinScreen), findsOneWidget);
      expect(find.text(t('pin_entrer')), findsOneWidget);
      expect(find.byType(ConnexionScreen), findsNothing);
      expect(stock.session, isNotNull);
      await fermer(tester);
    });

    testWidgets('sans session (vraie déconnexion) : le code WhatsApp est demandé', (tester) async {
      await lancer(tester, null);
      expect(find.byType(ConnexionScreen), findsOneWidget);
      expect(find.byType(PinScreen), findsNothing);
      await fermer(tester);
    });
  });

  group('confirmation', () {
    Future<List<String>> ouvrir(WidgetTester tester, {int attente = 0}) async {
      final appels = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => confirmerDeconnexion(
              context,
              enAttente: () async => attente,
              deconnecter: () async => appels.add('deconnecte'),
            ),
            child: const Text('ouvrir'),
          ),
        ),
      ));
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      return appels;
    }

    for (final code in ['fr', 'ar']) {
      testWidgets('$code : prévient du code WhatsApp, et « rester » ne déconnecte pas',
          (tester) async {
        langue.value = code;
        final appels = await ouvrir(tester);
        expect(find.text(t('deconnexion_info')), findsOneWidget);
        expect(find.text(t('deconnexion_attente')), findsNothing);
        await tester.tap(find.text(t('rester_connecte')));
        await tester.pumpAndSettle();
        expect(appels, isEmpty);
      });
    }

    testWidgets('toucher à côté ne déconnecte pas', (tester) async {
      langue.value = 'fr';
      final appels = await ouvrir(tester);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(appels, isEmpty);
    });

    testWidgets('opérations non envoyées signalées, puis déconnexion confirmée', (tester) async {
      langue.value = 'fr';
      final appels = await ouvrir(tester, attente: 2);
      expect(find.text(t('deconnexion_attente')), findsOneWidget);
      await tester.tap(find.text(t('deconnecter_quand_meme')));
      await tester.pumpAndSettle();
      expect(appels, ['deconnecte']);
    });
  });
}
