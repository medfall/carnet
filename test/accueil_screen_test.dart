import 'package:carnet_credit/db/database.dart';
import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/notifications.dart';
import 'package:carnet_credit/reglages.dart';
import 'package:carnet_credit/screens/accueil_screen.dart';
import 'package:carnet_credit/screens/reglages_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync_sqlcipher/powersync.dart';
import 'package:powersync_sqlcipher/sqlite3_common.dart' show ResultSet;
import 'package:shared_preferences/shared_preferences.dart';

/// Base factice : seule la liste des clients a un contenu.
class _Base implements PowerSyncDatabase {
  List<List<Object?>> clients = [];

  ResultSet _lire(String sql) => sql.contains('FROM clients')
      ? ResultSet(['id', 'nom', 'solde', 'telephone', 'dernier_credit_le'], null, clients)
      : ResultSet(['n'], null, [[0]]);

  @override
  // ignore: invalid_use_of_internal_member
  SyncStatus get currentStatus => const SyncStatus(connected: true);
  @override
  Stream<SyncStatus> get statusStream => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation i) => switch (i.memberName) {
        #watch => Stream.value(_lire(i.positionalArguments.first as String)),
        #getOptional => Future.value(null),
        #getAll => Future.value(ResultSet([], null, [])),
        _ => super.noSuchMethod(i),
      };
}

void main() {
  final base = _Base();
  setUpAll(() => db = base);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    langue.value = 'fr';
  });

  Future<void> ouvrir(WidgetTester tester, {bool estPatron = true}) async {
    tester.view.physicalSize = const Size(360, 690);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: AccueilScreen(boutiqueId: 'b', boutiqueNom: 'Boutique', estPatron: estPatron),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('carnet vide : deux gros boutons, sans le bouton du bas', (tester) async {
    base.clients = [];
    await ouvrir(tester);
    expect(find.text('Ajouter un client'), findsOneWidget);
    expect(find.text('Reprendre mon cahier'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('avec un client : la liste et le bouton du bas', (tester) async {
    base.clients = [['c', 'Mariem', 500, null, null]];
    await ouvrir(tester);
    expect(find.text('Mariem'), findsOneWidget);
    expect(find.text('Ajouter un client'), findsNothing);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.text('Client'), findsOneWidget);
    // Au milieu : il ne cache pas le montant des clients, écrit au bord.
    expect(tester.getCenter(find.byType(FloatingActionButton)).dx, 180);
    expect(find.byTooltip('Nouveau client'), findsOneWidget);
  });

  testWidgets('le délai a sa propre ligne, sous le numéro', (tester) async {
    langue.value = 'ar';
    final ilYA3Jours = DateTime.now().subtract(const Duration(days: 3)).toIso8601String();
    base.clients = [
      ['c', 'Mariem', 500, '22222123456', ilYA3Jours],
      ['d', 'Sidi', 300, null, ilYA3Jours],
    ];
    await ouvrir(tester);
    expect(find.text('\u2066+222 22 12 34 56\u2069\nمنذ 3 أيام'), findsOneWidget);
    expect(find.text('منذ 3 أيام'), findsOneWidget);
  });

  testWidgets('menu : cinq choix, quatre pour un assistant', (tester) async {
    for (final patron in [true, false]) {
      await ouvrir(tester, estPatron: patron);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      final choix = tester
          .widgetList<PopupMenuItem<String>>(find.byType(PopupMenuItem<String>))
          .map((c) => c.value);
      expect(choix, ['cahier', if (patron) 'equipe', 'mes_dettes', 'langue', 'parametres']);
      // Une icône devant chaque choix.
      expect(
          find.descendant(
              of: find.byType(PopupMenuItem<String>), matching: find.byType(Icon)),
          findsNWidgets(choix.length));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('la langue se change dans le menu', (tester) async {
    await ouvrir(tester);
    expect(find.text('عربي'), findsNothing);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('عربي'));
    await tester.pumpAndSettle();
    expect(langue.value, 'ar');
  });

  testWidgets('changer l\'heure dans Notifications reprogramme le rappel', (tester) async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    final heures = <int, String>{};
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'), (appel) async {
      if (appel.method == 'zonedSchedule') {
        heures[appel.arguments['id'] as int] =
            (appel.arguments['scheduledDateTime'] as String).substring(11, 16);
      }
      return appel.method == 'initialize' ? true : null;
    });
    await tester.runAsync(initialiserNotifications);
    base.clients = [
      ['c', 'Mariem', 500, null, DateTime.now().subtract(const Duration(days: 90)).toIso8601String()],
    ];
    await ouvrir(tester);
    expect(heures.values.toSet(), {'09:00'});

    // L'écran Notifications est ouvert par-dessus l'accueil.
    Navigator.of(tester.element(find.byType(AccueilScreen)))
        .push(MaterialPageRoute(builder: (_) => const ReglagesScreen()));
    await tester.pumpAndSettle();
    await changerHeureRappel(16, 11);
    await tester.pumpAndSettle();
    expect(heures.values.toSet(), {'16:11'});
    await changerHeureRappel(16, 25);
    await tester.pumpAndSettle();
    expect(heures.values.toSet(), {'16:25'});
  });
}
