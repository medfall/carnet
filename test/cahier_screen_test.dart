import 'dart:async';

import 'package:carnet_credit/db/database.dart';
import 'package:carnet_credit/dictee.dart';
import 'package:carnet_credit/format.dart';
import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/monnaie.dart';
import 'package:carnet_credit/screens/cahier_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync_sqlcipher/powersync.dart';
import 'package:powersync_sqlcipher/sqlite3_common.dart' as sqlite show Row;
import 'package:powersync_sqlcipher/sqlite3_common.dart' show ResultSet;
import 'package:powersync_sqlcipher/sqlite_async.dart' show SqliteWriteContext;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef _Ligne = Map<String, Object?>;

/// Base en mémoire : trois tables, et le strict nécessaire de SQL.
class _BaseMemoire implements PowerSyncDatabase {
  final tables = <String, List<_Ligne>>{};
  final _changement = StreamController<void>.broadcast();

  /// Nombre de transactions, et numéro de celle à faire échouer.
  int transactions = 0;
  int? panne;

  List<_Ligne> table(String nom) => tables[nom] ??= [];

  void vider() {
    tables.clear();
    transactions = 0;
    panne = null;
  }

  static ResultSet _resultat(List<_Ligne> lignes) {
    final colonnes = {for (final l in lignes) ...l.keys}.toList();
    return ResultSet(colonnes, null, [
      for (final l in lignes) [for (final c in colonnes) l[c]],
    ]);
  }

  void ecrire(String sql, List<Object?> p) {
    if (RegExp(r'INSERT INTO (\w+) \((.*?)\) VALUES \((.*?)\)').firstMatch(sql) case final m?) {
      final valeurs = m[3]!.split(', ');
      var i = 0;
      table(m[1]!).add(Map.fromIterables(
          m[2]!.split(', '), [for (final v in valeurs) v == '?' ? p[i++] : int.parse(v)]));
    } else if (RegExp(r'UPDATE (\w+) SET (.*) WHERE id = \?').firstMatch(sql) case final m?) {
      final colonnes = [for (final c in m[2]!.split(', ')) c.split(' ').first];
      table(m[1]!)
          .firstWhere((l) => l['id'] == p.last)
          .addAll(Map.fromIterables(colonnes, p.take(colonnes.length)));
    } else if (RegExp(r'DELETE FROM (\w+) WHERE id = \?').firstMatch(sql) case final m?) {
      table(m[1]!).removeWhere((l) => l['id'] == p.single);
    } else {
      throw UnsupportedError(sql);
    }
  }

  ResultSet _lire(String sql) {
    if (sql.contains('FROM lignes_cahier')) {
      return _resultat(table('lignes_cahier').reversed.toList());
    }
    if (sql.contains('FROM noms_appris')) {
      return _resultat(table('noms_appris').reversed.toList());
    }
    return _resultat([
      for (final c in table('clients'))
        {
          ...c,
          'telephone': c['telephone'],
          'solde': table('operations')
              .where((o) => o['client_id'] == c['id'])
              .fold<int>(0, (s, o) => s + (o['montant_mru']! as int)),
        },
    ]);
  }

  Stream<ResultSet> _suivre(String sql) async* {
    yield _lire(sql);
    yield* _changement.stream.map((_) => _lire(sql));
  }

  @override
  Future<ResultSet> execute(String sql, [List<Object?> parameters = const []]) async {
    ecrire(sql, parameters);
    _changement.add(null);
    return _resultat(const []);
  }

  @override
  Future<sqlite.Row> get(String sql, [List<Object?> parameters = const []]) async =>
      _resultat([{'n': table('clients').length}]).first;

  @override
  Future<sqlite.Row?> getOptional(String sql, [List<Object?> parameters = const []]) async => null;

  @override
  Future<ResultSet> getAll(String sql, [List<Object?> parameters = const []]) async =>
      _resultat(const []);

  @override
  Future<T> writeTransaction<T>(Future<T> Function(SqliteWriteContext tx) callback,
      {Duration? lockTimeout}) async {
    if (++transactions == panne) throw StateError('panne');
    final r = await callback(_Transaction(this));
    _changement.add(null);
    return r;
  }

  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.memberName == #watch) return _suivre(i.positionalArguments.first as String);
    return super.noSuchMethod(i);
  }
}

class _Transaction implements SqliteWriteContext {
  _Transaction(this.base);
  final _BaseMemoire base;

  @override
  Future<ResultSet> execute(String sql, [List<Object?> parameters = const []]) async {
    base.ecrire(sql, parameters);
    return _BaseMemoire._resultat(const []);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Dictée dont le test choisit les réponses.
class _DicteeTest implements Dictee {
  late void Function(List<String>, bool) onTexte;
  late void Function(ErreurDictee?) onFin;
  String? langue;

  @override
  Future<void> ecouter({
    required String langue,
    required void Function(List<String> textes, bool fini) onTexte,
    required bool Function(List<String> textes) complet,
    required void Function(ErreurDictee? erreur) onFin,
  }) async {
    this.langue = langue;
    this.onTexte = onTexte;
    this.onFin = onFin;
  }

  @override
  Future<void> terminer() async {}

  @override
  Future<void> annuler() async {}
}

void main() {
  final base = _BaseMemoire();
  final voix = _DicteeTest();

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost',
      publishableKey: 'x',
      authOptions: const FlutterAuthClientOptions(
          localStorage: EmptyLocalStorage(), detectSessionInUri: false),
    );
    db = base;
    dictee = voix;
  });

  setUp(() {
    langue.value = 'fr';
    // Ce qui est dit est ce qui est enregistré. En MRO : voir le groupe « en MRO ».
    monnaie.value = Monnaie.mru;
    base.vider();
  });

  Future<void> ouvrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const CahierScreen(boutiqueId: 'b', estPatron: true))),
          child: const Text('ouvrir'),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
  }

  Future<void> accepter(WidgetTester tester) async {
    await tester.tap(find.text(t('cest_bon')));
    await tester.pumpAndSettle();
  }

  Future<void> dire(WidgetTester tester, List<String> textes) async {
    await tester.tap(find.text(t('dicter')));
    await tester.pump();
    voix.onTexte(textes, true);
    voix.onFin(null);
    await tester.pumpAndSettle();
  }

  Future<void> taper(WidgetTester tester, String nom, String montant) async {
    await tester.enterText(find.byType(TextField).at(0), nom);
    await tester.enterText(find.byType(TextField).at(1), montant);
    await tester.tap(find.text(t('ajouter_ligne')));
    await tester.pumpAndSettle();
  }

  Future<void> valider(WidgetTester tester, int n) async {
    await tester.tap(find.text('Tout enregistrer ($n)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('enregistrer')));
    await tester.pumpAndSettle();
  }

  group('en MRO', () {
    setUp(() => monnaie.value = Monnaie.mro);

    testWidgets('dicté ou tapé en MRO, enregistré en MRU', (tester) async {
      await ouvrir(tester);
      await dire(tester, ['Ahmed 3500']);
      expect(find.text('3 500 MRO'), findsOneWidget);
      await accepter(tester);
      await taper(tester, 'Mariem', '1 200');
      await valider(tester, 2);
      expect(base.table('operations').map((o) => o['montant_mru']), [350, 120]);
    });

    testWidgets('en hassaniya, avec « ouguiya » et un montant à choisir', (tester) async {
      await ouvrir(tester);
      await dire(tester, ['محمد علي سجل عليه 500 وقية', 'محمد علي سجل عليه 1500 وقية']);
      await tester.tap(find.widgetWithText(OutlinedButton, mru(150)));
      await tester.pumpAndSettle();
      await accepter(tester);
      expect(base.table('lignes_cahier').single['montant_mru'], 150);
    });

    testWidgets('un montant qui ne finit pas par 0 est refusé, pas arrondi', (tester) async {
      await ouvrir(tester);
      await taper(tester, 'Mariem', '1205');
      expect(find.text(t('montant_finit_0')), findsOneWidget);
      expect(base.table('lignes_cahier'), isEmpty);
      await dire(tester, ['Sidi 1505']);
      expect(find.text(t('cest_bon')), findsNothing);
      expect(base.table('lignes_cahier'), isEmpty);
    });

    testWidgets('corriger une ligne : le montant revient en MRO', (tester) async {
      await ouvrir(tester);
      await taper(tester, 'Mariem', '1200');
      await tester.tap(find.text('Mariem'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '1200'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '1300');
      await tester.tap(find.text(t('enregistrer')));
      await tester.pumpAndSettle();
      expect(base.table('lignes_cahier').single['montant_mru'], 130);
    });
  });

  testWidgets('dicter et taper, puis tout enregistrer d\'un coup', (tester) async {
    await ouvrir(tester);
    await dire(tester, ['Ahmed 3500']);
    // Montrée en grand, pas encore dans la liste.
    expect(find.text(mru(3500)), findsOneWidget);
    expect(base.table('lignes_cahier'), isEmpty);
    await accepter(tester);
    await taper(tester, 'Mariem', '1 200');
    expect(find.text(mru(3500)), findsOneWidget);
    expect(find.text(mru(1200)), findsOneWidget);
    // Rien dans le carnet avant l'accord.
    expect(base.table('clients'), isEmpty);
    expect(base.table('operations'), isEmpty);

    await valider(tester, 2);
    expect(base.table('clients').map((c) => c['nom']), ['Ahmed', 'Mariem']);
    expect(base.table('operations').map((o) => o['montant_mru']), [3500, 1200]);
    expect(base.table('operations').map((o) => o['client_id']),
        base.table('clients').map((c) => c['id']));
    expect(base.table('operations').every((o) => o['type'] == 'credit'), isTrue);
    expect(base.table('lignes_cahier'), isEmpty);
    expect(find.text('ouvrir'), findsOneWidget);
  });

  testWidgets('le nom puis le montant, en deux fois', (tester) async {
    await ouvrir(tester);
    await dire(tester, ['Ahmed']);
    expect(find.text(t('dictee_montant_manque')), findsOneWidget);
    expect(base.table('lignes_cahier'), isEmpty);
    await dire(tester, ['500']);
    await accepter(tester);
    expect(base.table('lignes_cahier').single, containsPair('nom', 'Ahmed'));
    expect(base.table('lignes_cahier').single, containsPair('montant_mru', 500));
  });

  testWidgets('montant mal compris : corrigé au clavier ou redit', (tester) async {
    await ouvrir(tester);
    await dire(tester, ['Mariem 3070']);
    await tester.tap(find.text(t('corriger')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '3270');
    await tester.tap(find.text(t('enregistrer')));
    await tester.pumpAndSettle();
    expect(base.table('lignes_cahier').single['montant_mru'], 3270);

    await dire(tester, ['Sidi 60']);
    await tester.tap(find.text(t('redire')));
    await tester.pump();
    voix.onTexte(['Sidi 70'], true);
    voix.onFin(null);
    await tester.pumpAndSettle();
    await accepter(tester);
    expect(base.table('lignes_cahier').map((l) => l['montant_mru']), [3270, 70]);
  });

  testWidgets('un client commencé n\'est pas perdu quand on dicte le suivant', (tester) async {
    await ouvrir(tester);
    await dire(tester, ['Ahmed']);
    await dire(tester, ['Mariem 800']);
    await accepter(tester);
    expect(base.table('lignes_cahier').single['nom'], 'Mariem');
    final reste = t('ligne_pas_finie').replaceAll('{nom}', 'Ahmed');
    expect(find.text(reste), findsOneWidget);
    // Et on ne peut pas tout enregistrer en l'oubliant.
    await tester.tap(find.text('Tout enregistrer (1)'));
    await tester.pumpAndSettle();
    expect(find.text(t('cahier_verifier')), findsNothing);
    await dire(tester, ['500']);
    await accepter(tester);
    expect(base.table('lignes_cahier').map((l) => l['nom']), ['Mariem', 'Ahmed']);
  });

  testWidgets('nom hassaniya : proposé, jamais changé tout seul', (tester) async {
    await ouvrir(tester);
    const phrase = 'أحمد سالم واللي عليه سجل عليه 5000 وقية.';
    await dire(tester, [phrase]);
    // Pas de « C'est bon » : il faut dire quel nom est le bon.
    expect(find.text(t('cest_bon')), findsNothing);
    expect(base.table('lignes_cahier'), isEmpty);
    await tester.tap(find.widgetWithText(OutlinedButton, 'أحمد سالم واللي عليه'));
    await tester.pumpAndSettle();
    expect(base.table('lignes_cahier').single['nom'], 'أحمد سالم واللي عليه');
    // Gardé tel quel : Carnet ne le redemande pas.
    await dire(tester, [phrase]);
    expect(find.text(t('cest_bon')), findsOneWidget);
    await accepter(tester);
    base.vider();
    await base.execute('DELETE FROM lignes_cahier WHERE id = ?', ['']);
    await tester.pumpAndSettle();
    await dire(tester, [phrase]);
    await tester.tap(find.widgetWithText(OutlinedButton, 'أحمد سالم ولد اعلي'));
    await tester.pumpAndSettle();
    expect(base.table('lignes_cahier').last['nom'], 'أحمد سالم ولد اعلي');
    expect(find.text(mru(5000)), findsOneWidget);
  });

  testWidgets('apprend des corrections, même pour un nom nouveau', (tester) async {
    await ouvrir(tester);
    // « سعيدو » : pas connu de Carnet. Corrigé une fois au clavier.
    await dire(tester, ['سعيدو ولد محمد سجل عليه 500']);
    await tester.tap(find.text(t('corriger')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'سعيدو ولد محمد'), 'اسعيد ولد محمد');
    await tester.tap(find.text(t('enregistrer')));
    await tester.pumpAndSettle();
    expect(base.table('lignes_cahier').single['nom'], 'اسعيد ولد محمد');
    // Ligne suivante : proposé dans un autre nom, avant même « Tout enregistrer ».
    await dire(tester, ['سعيدو ولد احمد سجل عليه 700']);
    await tester.tap(find.widgetWithText(OutlinedButton, 'اسعيد ولد احمد'));
    await tester.pumpAndSettle();
    expect(base.table('lignes_cahier').last['nom'], 'اسعيد ولد احمد');
    // Retenu après l'enregistrement, et l'écran rouvert.
    await valider(tester, 2);
    expect(base.table('noms_appris').map((l) => l['valide']).toSet(),
        {'اسعيد ولد محمد', 'اسعيد ولد احمد'});
    await tester.pumpWidget(const SizedBox());
    await ouvrir(tester);
    await dire(tester, ['سعيدو ولد سيدي سجل عليه 900']);
    expect(find.widgetWithText(OutlinedButton, 'اسعيد ولد سيدي'), findsOneWidget);
  });

  testWidgets('une ligne tapée au clavier n\'apprend rien', (tester) async {
    await ouvrir(tester);
    await taper(tester, 'Mariem', '100');
    await valider(tester, 1);
    expect(base.table('noms_appris'), isEmpty);
  });

  testWidgets('montant entendu de deux façons : il faut choisir', (tester) async {
    await ouvrir(tester);
    await dire(tester, ['محمد علي سجل عليه 500', 'محمد علي سجل عليه 1500']);
    expect(find.text(t('cest_bon')), findsNothing);
    await tester.tap(find.widgetWithText(OutlinedButton, mru(1500)));
    await tester.pumpAndSettle();
    await accepter(tester);
    expect(base.table('lignes_cahier').single['nom'], 'محمد علي');
    expect(find.text('1 client(s) · ${mru(1500)}'), findsOneWidget);
  });

  testWidgets('la liste suit l\'ordre du cahier, avec le total', (tester) async {
    await ouvrir(tester);
    await taper(tester, 'Ahmed', '100');
    await taper(tester, 'Mariem', '200');
    expect(tester.getTopLeft(find.text('Ahmed')).dy,
        lessThan(tester.getTopLeft(find.text('Mariem')).dy));
    expect(find.text('2 client(s) · ${mru(300)}'), findsOneWidget);
  });

  testWidgets('la dictée suit la langue choisie et explique ses erreurs', (tester) async {
    await ouvrir(tester);
    await tester.tap(find.text('عربي'));
    await tester.pump();
    await tester.tap(find.text(t('dicter')));
    await tester.pump();
    expect(voix.langue, 'ar');
    voix.onFin(ErreurDictee.reseau);
    await tester.pump();
    expect(find.text(t('dictee_reseau')), findsOneWidget);
    expect(find.text(t('dicter')), findsOneWidget);
  });

  testWidgets('client déjà dans Carnet : le même, son solde augmente', (tester) async {
    base.table('clients').add({'id': 'c1', 'nom': 'Ahmed'});
    base.table('operations').add({'client_id': 'c1', 'montant_mru': 500, 'type': 'credit'});
    await ouvrir(tester);
    await taper(tester, 'ahmed', '3500');

    // Bloqué tant que le boutiquier n'a pas choisi.
    await tester.tap(find.text('Tout enregistrer (1)'));
    await tester.pumpAndSettle();
    expect(find.text(t('enregistrer')), findsNothing);

    await tester.tap(find.text(t('deja_dans_carnet')));
    await tester.pumpAndSettle();
    expect(find.text('Il doit déjà ${mru(500)}. Avec le cahier : ${mru(4000)}.'), findsOneWidget);
    await tester.tap(find.text(t('meme_client')));
    await tester.pumpAndSettle();

    await valider(tester, 1);
    expect(base.table('clients'), hasLength(1));
    expect(base.table('operations').last, containsPair('client_id', 'c1'));
  });

  testWidgets('client déjà dans Carnet : une autre personne', (tester) async {
    base.table('clients').add({'id': 'c1', 'nom': 'Ahmed'});
    await ouvrir(tester);
    await taper(tester, 'Ahmed', '3500');
    await tester.tap(find.text(t('deja_dans_carnet')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('autre_client')));
    await tester.pumpAndSettle();
    await valider(tester, 1);
    expect(base.table('clients'), hasLength(2));
    expect(base.table('operations').single['client_id'], isNot('c1'));
  });

  testWidgets('corriger et retirer une ligne', (tester) async {
    await ouvrir(tester);
    await taper(tester, 'Ahmed', '7500');
    await tester.tap(find.text('Ahmed'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1500');
    await tester.tap(find.text(t('enregistrer')));
    await tester.pumpAndSettle();
    expect(base.table('lignes_cahier').single['montant_mru'], 1500);
    await tester.tap(find.byTooltip(t('retirer')));
    await tester.pumpAndSettle();
    expect(base.table('lignes_cahier'), isEmpty);
  });

  testWidgets('panne au milieu : on reprend sans doublon', (tester) async {
    await ouvrir(tester);
    await taper(tester, 'Ahmed', '100');
    await taper(tester, 'Mariem', '200');
    base.panne = 2;
    await valider(tester, 2);
    expect(find.text(t('cahier_erreur')), findsOneWidget);
    expect(base.table('lignes_cahier').single['nom'], 'Mariem');

    await valider(tester, 1);
    expect(base.table('clients').map((c) => c['nom']), ['Ahmed', 'Mariem']);
    expect(base.table('operations'), hasLength(2));
  });

  testWidgets('au-delà de la limite de clients, rien n\'est enregistré', (tester) async {
    for (var i = 0; i < 30; i++) {
      base.table('clients').add({'id': 'c$i', 'nom': 'Client $i'});
    }
    await ouvrir(tester);
    await taper(tester, 'Ahmed', '100');
    await tester.tap(find.text('Tout enregistrer (1)'));
    await tester.pumpAndSettle();
    expect(find.text(t('limite_titre')), findsOneWidget);
    expect(base.table('operations'), isEmpty);
  });
}
