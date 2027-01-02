import 'dart:async';

import 'package:carnet_credit/db/database.dart';
import 'package:carnet_credit/format.dart';
import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/screens/client_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync_sqlcipher/powersync.dart';
import 'package:powersync_sqlcipher/sqlite3_common.dart' show ResultSet;
import 'package:powersync_sqlcipher/sqlite_async.dart' show SqliteWriteContext;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Base en mémoire : garde les opérations ajoutées et rafraîchit l'écran.
class _BaseMemoire implements PowerSyncDatabase {
  final ops = <Map<String, Object?>>[];
  String? telephone = '22222123456';
  final _changement = StreamController<void>.broadcast();

  static ResultSet _table(List<Map<String, Object?>> lignes) {
    final colonnes = {for (final l in lignes) ...l.keys}.toList();
    return ResultSet(colonnes, null, [
      for (final l in lignes) [for (final c in colonnes) l[c]],
    ]);
  }

  bool _annulee(Map<String, Object?> op) =>
      ops.any((x) => x['annule_operation_id'] == op['id']);

  ResultSet _lire(String sql) {
    if (sql.contains('FROM clients')) {
      return _table([{'id': 'c', 'nom': 'Mariem', 'telephone': telephone}]);
    }
    if (sql.contains('AS solde')) {
      final solde = ops.where((o) => o['type'] != 'annulation' && !_annulee(o)).fold(
          0, (s, o) => s + (o['type'] == 'credit' ? 1 : -1) * (o['montant_mru']! as int));
      return _table([{'solde': solde}]);
    }
    return _table([
      for (final o in ops.reversed) {...o, 'est_annulee': _annulee(o) ? 1 : 0},
    ]);
  }

  Stream<ResultSet> _suivre(String sql) async* {
    yield _lire(sql);
    yield* _changement.stream.map((_) => _lire(sql));
  }

  @override
  Future<T> writeTransaction<T>(Future<T> Function(SqliteWriteContext tx) callback,
      {Duration? lockTimeout}) async {
    final r = await callback(_Transaction(this));
    _changement.add(null);
    return r;
  }

  @override
  Future<ResultSet> execute(String sql, [List<Object?> parameters = const []]) =>
      writeTransaction((tx) => tx.execute(sql, parameters));

  @override
  // ignore: invalid_use_of_internal_member
  SyncStatus get currentStatus => const SyncStatus();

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
    final colonnes = RegExp(r'operations \((.*?)\)').firstMatch(sql)![1]!.split(', ');
    base.ops.add(Map.fromIterables(colonnes, parameters));
    return _BaseMemoire._table(const []);
  }

  @override
  Future<ResultSet> getAll(String sql, [List<Object?> parameters = const []]) async =>
      _BaseMemoire._table([
        for (final o in base.ops)
          if (o['annule_operation_id'] == parameters.single) {'id': o['id']},
      ]);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  final base = _BaseMemoire();
  setUpAll(() => db = base);

  testWidgets('cocher deux crédits, les marquer payés, puis annuler un des paiements',
      (tester) async {
    tester.view.physicalSize = const Size(412, 1600); // tout l'historique est visible
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    langue.value = 'fr';
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() => Supabase.initialize(
          url: 'http://localhost',
          anonKey: 'cle',
          authOptions: const FlutterAuthClientOptions(
              localStorage: EmptyLocalStorage(), detectSessionInUri: false),
        ));
    for (final (id, montant, quoi) in [('1', 60, 'eau'), ('2', 5000, 'coca'), ('3', 300, 'riz')]) {
      base.ops.add({
        'id': id, 'type': 'credit', 'montant_mru': montant, 'description': quoi, //
        'saisi_le': '2026-12-20T12:00:00', 'annule_operation_id': null,
        'regle_operation_id': null, 'moyen': null,
      });
    }
    await tester.pumpWidget(const MaterialApp(
      home: ClientScreen(clientId: 'c', boutiqueId: 'b', boutiqueNom: 'B', estPatron: true),
    ));
    await tester.pumpAndSettle();
    expect(find.text(mru(5360)), findsOneWidget);

    // Une seule façon de payer sur la fiche : les cases sont derrière « Paiement ».
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text(t('filtre_tout')), findsNothing); // rien de payé : rien à filtrer
    await tester.tap(find.text(t('paiement')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('choisir_credits')));
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsNWidgets(3));

    // Retour ramène à la fiche, sans rien garder de coché.
    await tester.tap(find.text('Crédit · riz'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text(mru(5360)), findsOneWidget);
    expect(find.textContaining('Il a payé'), findsNothing);
    await tester.tap(find.text(t('paiement')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('choisir_credits')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Il a payé'), findsNothing);

    await tester.tap(find.text('Crédit · eau'));
    await tester.tap(find.text('Crédit · coca'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Il a payé ${mru(5060)}'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('marquer_paye')));
    await tester.pumpAndSettle();

    final paiements = base.ops.where((o) => o['type'] == 'paiement');
    expect({for (final p in paiements) p['regle_operation_id']: p['montant_mru']},
        {'1': 60, '2': 5000});
    expect(find.text('payé'), findsNWidgets(2));
    expect(find.text(mru(300)), findsOneWidget); // le solde
    expect(find.byType(Checkbox), findsNothing);
    expect(find.textContaining('Il a payé'), findsNothing);
    expect(find.text(t('filtre_tout')), findsOneWidget);

    // Le message redit le total. « Annuler » annule les deux paiements d'un coup.
    expect(find.text('Paiement de ${mru(5060)} noté pour Mariem.'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text(mru(5360)), findsOneWidget);
    expect(find.text('payé'), findsNothing);
    expect(find.text('Paiement de ${mru(5060)} annulé.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // On recommence, et on laisse passer le message.
    await tester.tap(find.text(t('paiement')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('choisir_credits')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crédit · eau'));
    await tester.tap(find.text('Crédit · coca'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Il a payé ${mru(5060)}'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('marquer_paye')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.text('payé'), findsNWidgets(2));

    // Erreur sur « eau » : le crédit redevient à régler.
    expect(find.textContaining('Annuler'), findsNothing);
    await tester.tap(find.text('Crédit · eau'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('annuler_ce_paiement')));
    await tester.pumpAndSettle();
    expect(find.text(t('annuler_reglement')), findsOneWidget);
    await tester.tap(find.text(t('confirmer_annulation')));
    await tester.pumpAndSettle();
    expect(find.text(mru(360)), findsOneWidget);
    expect(find.text('payé'), findsOneWidget);
    expect(find.textContaining('Annuler'), findsNothing); // la ligne s'est refermée

    // Paiement au pavé, puis « Annuler » dans le message : le solde revient.
    await tester.tap(find.text(t('paiement')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('5'));
    await tester.tap(find.text('0')); // 50 MRO = 5 MRU
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('noter_paiement')));
    await tester.pumpAndSettle();
    expect(find.text(mru(355)), findsOneWidget);
    expect(find.text('Paiement de ${mru(5)} noté pour Mariem.'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text(mru(360)), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Un seul crédit à régler, ou plus rien : ni choix, ni rappel.
    expect(find.text(t('rappel_whatsapp')), findsOneWidget);
    for (final quoi in ['eau', 'riz']) {
      await tester.tap(find.text('Crédit · $quoi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('annuler_ce_credit')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('confirmer_annulation')));
      await tester.pumpAndSettle();
    }
    expect(find.text(mru(0)), findsOneWidget);
    expect(find.text(t('rappel_whatsapp')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Supabase.instance.dispose());
  });

  void credits(int nombre) {
    base.ops
      ..clear()
      ..addAll([
        for (var i = 0; i < nombre; i++)
          {
            'id': '$i', 'type': 'credit', 'montant_mru': 100, 'description': 'n$i', //
            'saisi_le': '2026-12-20T12:00:00', 'annule_operation_id': null,
            'regle_operation_id': null, 'moyen': null,
          },
      ]);
  }

  testWidgets('« Ajouter un numéro » marche encore après avoir quitté la fiche', (tester) async {
    langue.value = 'fr';
    credits(1);
    base.telephone = null;
    addTearDown(() => base.telephone = '22222123456');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const ClientScreen(
                  clientId: 'c', boutiqueId: 'b', boutiqueNom: 'B', estPatron: true),
            )),
            child: const Text('ouvrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('rappel_whatsapp')));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ClientScreen), findsNothing);

    await tester.tap(find.text(t('ajouter_numero')));
    await tester.pumpAndSettle();
    expect(find.text(t('modifier_client')), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Mariem'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('le solde revient après un aller-retour dans un long historique', (tester) async {
    langue.value = 'fr';
    credits(60);
    await tester.pumpWidget(const MaterialApp(
      home: ClientScreen(clientId: 'c', boutiqueId: 'b', boutiqueNom: 'B', estPatron: true),
    ));
    await tester.pumpAndSettle();
    expect(find.text(mru(6000)), findsOneWidget);
    final liste = find.byType(Scrollable).first;
    await tester.drag(liste, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(find.text(mru(6000)), findsNothing);
    await tester.drag(liste, const Offset(0, 4000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(mru(6000)), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
