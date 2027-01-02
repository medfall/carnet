import 'dart:math';

import 'package:carnet_credit/format.dart';
import 'package:carnet_credit/historique.dart';
import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/screens/operation_screen.dart';
import 'package:carnet_credit/widgets/historique_operations.dart';
import 'package:carnet_credit/widgets/regler_credits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

LigneDette credit(String id, int montant,
        {String le = '2026-12-01T10:00:00', bool annulee = false, String? quoi, String fiche = ''}) =>
    LigneDette(
        id: id, type: 'credit', montant: montant, saisiLe: le,
        annulee: annulee, description: quoi, fiche: fiche);

LigneDette paiement(String id, int montant,
        {String? regle, String le = '2026-12-10T10:00:00', bool annulee = false, String fiche = ''}) =>
    LigneDette(
        id: id, type: 'paiement', montant: montant, saisiLe: le,
        regleId: regle, moyen: 'especes', annulee: annulee, fiche: fiche);

/// Reste à payer par crédit actif.
Map<String, int> restes(List<LigneDette> lignes) => {
      for (final l in suivreCredits(lignes))
        if (l.estCredit) l.ligne.id: l.reste,
    };

void main() {
  setUp(() => langue.value = 'fr');

  group('reste à payer par crédit', () {
    test('le crédit coché est payé, pas le plus ancien', () {
      final l = [credit('1', 60), credit('2', 5000), paiement('3', 5000, regle: '2')];
      expect(restes(l), {'1': 60, '2': 0});
      // Le paiement est porté par la ligne du crédit : pas de ligne en double.
      final suivies = suivreCredits(l);
      expect(suivies.map((s) => s.ligne.id), ['1', '2']);
      expect(suivies.last.payeLe, '2026-12-10T10:00:00');
      expect(suivies.last.reglements.single.id, '3');
    });

    test('une somme libre va sur les crédits les plus anciens', () {
      final l = [credit('1', 100), credit('2', 100), credit('3', 100), paiement('4', 150)];
      expect(restes(l), {'1': 0, '2': 50, '3': 100});
      expect(suivreCredits(l), hasLength(4)); // la somme libre garde sa ligne
    });

    test('un crédit entamé puis coché : seul le reste est payé', () {
      expect(
          restes([credit('1', 100), credit('2', 50), paiement('3', 40), paiement('4', 60, regle: '1')]),
          {'1': 0, '2': 50});
    });

    test('opération annulée : une seule ligne, sans ligne d\'annulation', () {
      LigneDette annulation(String id, {String? de}) => LigneDette(
          id: id, type: 'annulation', typeAnnule: de, montant: 100, saisiLe: '2026-12-11T10:00:00');
      for (final type in [credit('1', 100, annulee: true), paiement('1', 100, annulee: true)]) {
        final l = [annulation('2', de: type.type), type, credit('0', 50)];
        expect(suivreCredits(l).map((s) => s.ligne.id), ['1', '0']);
      }
      // Opération d'origine introuvable : l'annulation reste visible.
      expect(suivreCredits([annulation('2')]), hasLength(1));
    });

    test('paiement annulé : le crédit redevient à régler', () {
      final l = [credit('1', 100), paiement('2', 100, regle: '1', annulee: true)];
      expect(restes(l), {'1': 100});
      expect(suivreCredits(l), hasLength(2));
    });

    test('crédit réglé puis annulé, ou réglé deux fois : l\'argent n\'est pas perdu', () {
      expect(restes([credit('1', 100, annulee: true), credit('2', 80), paiement('3', 100, regle: '1')]),
          {'2': 0});
      final double = [
        credit('1', 100), credit('2', 80), //
        paiement('3', 100, regle: '1'), paiement('4', 100, regle: '1'),
      ];
      expect(restes(double), {'1': 0, '2': 0});
      expect(suivreCredits(double).map((s) => s.ligne.id), ['1', '2', '4']);
    });

    test('un crédit noté après coup avec une date passée ne rouvre pas un crédit payé', () {
      expect(
          restes([credit('1', 100), paiement('2', 100), credit('3', 50, le: '2026-11-01T12:00:00')]),
          {'1': 0, '3': 50});
    });

    test('deux fiches avec le même numéro ne se mélangent pas', () {
      expect(restes([credit('1', 100, fiche: 'a'), paiement('2', 100, fiche: 'b')]), {'1': 100});
    });

    test('la somme des restes moins l\'avance est toujours le solde', () {
      final hasard = Random(7);
      for (var essai = 0; essai < 300; essai++) {
        final l = <LigneDette>[];
        for (var i = 10; i < 25; i++) {
          final credits = l.where((x) => x.type == 'credit').toList();
          final montant = 1 + hasard.nextInt(100);
          final annulee = hasard.nextInt(5) == 0;
          if (credits.isEmpty || hasard.nextBool()) {
            l.add(credit('$i', montant, annulee: annulee));
          } else {
            l.add(paiement('$i', montant,
                annulee: annulee,
                regle: hasard.nextBool() ? credits[hasard.nextInt(credits.length)].id : null));
          }
        }
        final solde = l.where((x) => !x.annulee).fold(
            0, (s, x) => s + (x.type == 'credit' ? x.montant : -x.montant));
        final du = restes(l).values.fold(0, (s, r) => s + r);
        expect(du, greaterThanOrEqualTo(0));
        expect(du, max(0, solde));
      }
    });
  });

  group('date de l\'opération', () {
    test('un jour passé est enregistré à midi, sans heure à l\'affichage', () {
      final iso = saisiLePour(DateTime(2026, 12, 20));
      expect(dateJour(iso), '20 déc. 2026');
      expect(dateNotee(iso), '20/12/2026');
      expect(dateNotee('2026-12-20T14:05:00'), '20/12/2026 14:05');
      langue.value = 'ar';
      expect(dateJour(iso), '20 ديسمبر 2026');
    });

    test('sans choix : maintenant', () {
      final ecart = DateTime.now().difference(DateTime.parse(saisiLePour(null)));
      expect(ecart.inSeconds, 0);
    });

    for (final type in ['credit', 'paiement']) {
      testWidgets('$type : la date se change, même sur un petit téléphone', (tester) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          home: OperationScreen(
              type: type, boutiqueId: 'b', clientId: 'c', clientNom: 'Mariem', soldeActuel: 500),
        ));
        expect(find.text('Date : aujourd\'hui'), findsOneWidget);
        await tester.tap(find.byType(ActionChip));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.chevron_left));
        await tester.pumpAndSettle();
        await tester.tap(find.text('15'));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        final n = DateTime.now();
        final attendu = dateJour(DateTime(n.year, n.month - 1, 15).toIso8601String());
        expect(find.text('Date : $attendu'), findsOneWidget);
      });
    }
  });

  group('historique affiché', () {
    final lignes = suivreCredits([
      credit('1', 55, quoi: 'thé'),
      credit('2', 60, quoi: 'eau'),
      credit('3', 5000, quoi: 'coca'),
      paiement('4', 55, regle: '1'),
    ]);

    Future<void> afficher(WidgetTester tester, Widget w) =>
        tester.pumpWidget(MaterialApp(home: Scaffold(body: w)));

    testWidgets('le crédit payé est barré avec 0', (tester) async {
      await afficher(tester, HistoriqueOperations(lignes: lignes, onAnnuler: (_) {}));
      expect(find.text('0'), findsOneWidget);
      expect(find.text('payé'), findsOneWidget);
      expect(find.textContaining('payé le 10 déc. 2026 · Espèces'), findsOneWidget);
      final montant = tester.widget<Text>(find.text('+${mru(55)}'));
      expect(montant.style!.decoration, TextDecoration.lineThrough);
      expect(find.byType(Checkbox), findsNothing);
    });

    testWidgets('choisir les crédits payés : seulement ceux à régler, avec une case',
        (tester) async {
      final coches = <String>[];
      await afficher(tester,
          HistoriqueOperations(lignes: lignes, onCocher: (l) => coches.add(l.ligne.id)));
      expect(find.text('Crédit · thé'), findsNothing);
      expect(find.byType(Checkbox), findsNWidgets(2));
      await tester.tap(find.byType(Checkbox).first);
      await tester.tap(find.text('Crédit · coca'));
      expect(coches, ['2', '3']);
    });

    testWidgets('annuler : seulement sur la ligne touchée', (tester) async {
      final annules = <String>[];
      await afficher(tester,
          HistoriqueOperations(lignes: lignes, onAnnuler: (l) => annules.add(l.ligne.id)));
      expect(find.byType(TextButton), findsNothing);
      await tester.tap(find.text('Crédit · eau'));
      await tester.pump();
      await tester.tap(find.text('Crédit · coca'));
      await tester.pump();
      expect(find.byType(TextButton), findsOneWidget);
      await tester.tap(find.text(t('annuler_ce_credit')));
      await tester.pump();
      expect(annules, ['3']);
      expect(find.byType(TextButton), findsNothing);
    });

    testWidgets('sans opération : ni titre, ni filtres', (tester) async {
      await afficher(tester, const HistoriqueOperations(lignes: []));
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.text(t('historique')), findsNothing);
      expect(find.text(t('aucune_operation')), findsOneWidget);
    });

    testWidgets('filtres À régler et Payé', (tester) async {
      await afficher(tester, HistoriqueOperations(lignes: lignes));
      await tester.tap(find.text('À régler'));
      await tester.pump();
      expect(find.text('Crédit · thé'), findsNothing);
      expect(find.text('Crédit · eau'), findsOneWidget);
      await tester.tap(find.text('Payé'));
      await tester.pump();
      expect(find.text('Crédit · thé'), findsOneWidget);
      expect(find.text('Crédit · eau'), findsNothing);
    });

    testWidgets('côté client : ni case, ni annulation', (tester) async {
      await afficher(tester, HistoriqueOperations(lignes: lignes));
      expect(find.byType(Checkbox), findsNothing);
      await tester.tap(find.text('Crédit · eau'));
      await tester.pump();
      expect(find.byType(TextButton), findsNothing);
      expect(find.text(t('cochez_credits')), findsNothing);
    });
  });

  testWidgets('régler les crédits cochés : moyen et date', (tester) async {
    Reglement? recu;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => recu = await demanderReglement(context, nombre: 2, total: 5060),
            child: const Text('régler'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('régler'));
    await tester.pumpAndSettle();
    expect(find.text('2 crédit(s) payé(s) : ${mru(5060)}'), findsOneWidget);
    await tester.tap(find.text('Bankily'));
    await tester.tap(find.text(t('marquer_paye')));
    await tester.pumpAndSettle();
    expect(recu!.moyen, 'bankily');
  });
}
