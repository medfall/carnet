import 'package:carnet_credit/db/database.dart';
import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/monnaie.dart';
import 'package:carnet_credit/screens/client_form.dart';
import 'package:carnet_credit/screens/operation_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync_sqlcipher/powersync.dart';
import 'package:powersync_sqlcipher/sqlite3_common.dart' show ResultSet;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Garde les valeurs des écritures, colonne par colonne pour les INSERT.
class _Base implements PowerSyncDatabase {
  final ecrits = <List<Object?>>[];

  @override
  Future<ResultSet> execute(String sql, [List<Object?> parameters = const []]) async {
    ecrits.add(parameters);
    return ResultSet(const [], null, const []);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Crédits, paiements et plafond : tapés en MRO, enregistrés en MRU.
void main() {
  final base = _Base();

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    db = base;
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost',
      anonKey: 'cle',
      authOptions: const FlutterAuthClientOptions(
          localStorage: EmptyLocalStorage(), detectSessionInUri: false),
    );
  });

  setUp(() {
    langue.value = 'fr';
    monnaie.value = Monnaie.mro;
    base.ecrits.clear();
  });

  Future<void> ouvrir(WidgetTester tester, Widget Function() ecran) async {
    tester.view.physicalSize = const Size(360, 690);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () => Navigator.of(c).push(MaterialPageRoute(builder: (_) => ecran())),
          child: const Text('ouvrir'),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
  }

  Widget operation(String type) => OperationScreen(
      type: type, boutiqueId: 'b', clientId: 'c', clientNom: 'Mariem', soldeActuel: 150, plafond: 200);

  Future<void> touches(WidgetTester tester, List<String> t) async {
    for (final v in t) {
      await tester.tap(find.widgetWithText(InkWell, v));
    }
    await tester.pump();
  }

  testWidgets('crédit de 1 500 MRO : 150 MRU enregistrés', (tester) async {
    await ouvrir(tester, () => operation('credit'));
    await touches(tester, ['1', '5', '0', '0']);
    expect(find.text('1 500 MRO'), findsOneWidget);
    expect(find.text(t('plafond_depasse')), findsOneWidget); // 150 + 150 > 200 MRU
    await tester.tap(find.text(t('noter_credit')));
    await tester.pumpAndSettle();
    expect(base.ecrits.single, contains(150));
    expect(base.ecrits.single, isNot(contains(1500)));
  });

  testWidgets('1 505 MRO : refusé avec une explication, puis corrigé', (tester) async {
    await ouvrir(tester, () => operation('credit'));
    await touches(tester, ['1', '5', '0', '5']);
    await tester.tap(find.text(t('noter_credit')));
    await tester.pump();
    expect(find.text(t('montant_finit_0')), findsOneWidget);
    expect(base.ecrits, isEmpty);
    await tester.tap(find.byIcon(Icons.backspace_outlined));
    await touches(tester, ['0']);
    expect(find.text(t('montant_finit_0')), findsNothing);
    await tester.tap(find.text(t('noter_credit')));
    await tester.pumpAndSettle();
    expect(base.ecrits.single, contains(150));
  });

  testWidgets('tout payé : le solde en MRO, son équivalent en MRU affiché', (tester) async {
    await ouvrir(tester, () => operation('paiement'));
    await tester.tap(find.textContaining(t('tout_paye')));
    await tester.pump();
    expect(find.text('1 500 MRO'), findsOneWidget);
    expect(find.textContaining('= 150 MRU'), findsOneWidget);
    await tester.tap(find.text(t('noter_paiement')));
    await tester.pumpAndSettle();
    expect(base.ecrits.single, contains(150));
  });

  testWidgets('réglé en MRU : rien n\'est converti', (tester) async {
    monnaie.value = Monnaie.mru;
    await ouvrir(tester, () => operation('paiement'));
    await touches(tester, ['1', '2', '5']);
    expect(find.text('125 MRU'), findsOneWidget);
    await tester.tap(find.text(t('noter_paiement')));
    await tester.pumpAndSettle();
    expect(base.ecrits.single, contains(125));
  });

  testWidgets('crédit maximum : affiché et tapé en MRO, gardé s\'il n\'est pas touché',
      (tester) async {
    Future<void> fiche() async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => afficherFormulaireClient(c,
                  boutiqueId: 'b', clientId: 'c', nom: 'Awa', plafond: 200),
              child: const Text('fiche'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('fiche'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '2000'), findsOneWidget);
    }

    await fiche();
    await tester.tap(find.text(t('enregistrer')));
    await tester.pumpAndSettle();
    expect(base.ecrits.single[2], 200);

    await fiche();
    await tester.enterText(find.byType(TextField).last, '3005');
    await tester.tap(find.text(t('enregistrer')));
    await tester.pump();
    expect(find.text(t('montant_finit_0')), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '3000');
    await tester.tap(find.text(t('enregistrer')));
    await tester.pumpAndSettle();
    expect(base.ecrits.last[2], 300);
  });
}
