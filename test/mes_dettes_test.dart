import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/mes_dettes.dart';
import 'package:carnet_credit/monnaie.dart';
import 'package:carnet_credit/screens/mes_dettes_screen.dart';
import 'package:carnet_credit/screens/sans_boutique_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Même forme que la réponse de mes_dettes() (migration 0007).
const reponse = [
  {
    'boutique_id': 'b1',
    'nom': 'Boutique El Baraka',
    'quartier': null,
    'solde_mru': 700,
    'operations': [
      {'id': '4', 'type': 'annulation', 'type_annule': 'credit', 'annulee': false, 'montant_mru': 500, 'description': null, 'moyen': null, 'saisi_le': '2026-12-04T10:00:00+00:00', 'reste_mru': 700},
      {'id': '3', 'type': 'credit', 'type_annule': null, 'annulee': true, 'montant_mru': 500, 'description': 'Huile', 'moyen': null, 'saisi_le': '2026-12-03T10:00:00+00:00', 'reste_mru': 1200},
      {'id': '2', 'type': 'paiement', 'type_annule': null, 'annulee': false, 'montant_mru': 300, 'description': null, 'moyen': 'bankily', 'saisi_le': '2026-12-02T10:00:00+00:00', 'reste_mru': 700},
      {'id': '1', 'type': 'credit', 'type_annule': null, 'annulee': false, 'montant_mru': 1000, 'description': 'Riz et sucre', 'moyen': null, 'saisi_le': '2026-12-01T10:00:00.123456+00:00', 'reste_mru': 1000},
    ],
  },
  {
    'boutique_id': 'b2',
    'nom': 'Épicerie Tevragh Zeina',
    'quartier': null,
    'solde_mru': -200,
    'operations': [
      {'id': '5', 'type': 'paiement', 'type_annule': null, 'annulee': false, 'montant_mru': 200, 'description': null, 'moyen': 'especes', 'saisi_le': '2026-12-05T10:00:00+00:00', 'reste_mru': -200},
    ],
  },
];

final dettes = MesDettes.depuisJson(reponse, '2026-12-22T20:00:00Z');

Widget appli(Widget ecran) => MaterialApp(home: ecran);

void main() {
  setUp(() {
    langue.value = 'fr';
    SharedPreferences.setMockInitialValues({});
  });

  test('totaux : une avance ailleurs ne réduit pas la dette, les annulations ne comptent pas', () {
    expect(dettes.total, 700);
    expect(dettes.nbBoutiquesDues, 1);
    final b = dettes.boutiques.first;
    expect(b.totalCredits, 1000);
    expect(b.totalPaye, 300);
    expect(b.totalCredits - b.totalPaye, b.solde);
    expect(b.dernierPaiementLe, '2026-12-02T10:00:00+00:00');
  });

  testWidgets('total, boutiques, puis historique daté d\'une boutique', (tester) async {
    await tester.pumpWidget(appli(MesDettesScreen(
      charger: () async => dettes,
      lireLocales: () async => null,
    )));
    await tester.pumpAndSettle();
    expect(find.text('7 000 MRO\n700 MRU'), findsNWidgets(2)); // total et ligne de la boutique
    expect(find.text('Épicerie Tevragh Zeina'), findsOneWidget);
    expect(find.text('Avance'), findsOneWidget);

    await tester.tap(find.text('Boutique El Baraka'));
    await tester.pumpAndSettle();
    expect(find.text('Déjà payé'), findsOneWidget);
    expect(find.text('Crédit · Riz et sucre'), findsOneWidget);
    expect(find.textContaining('2 déc. 2026 · Bankily'), findsOneWidget);
    // 300 payés sur 1 000 : le crédit est encore à régler, pour 700.
    expect(find.text('reste 7 000 MRO'), findsOneWidget);
    expect(find.text('700 MRU'), findsOneWidget); // sous le reste de la ligne
  });

  testWidgets('les deux monnaies, même si ce téléphone est réglé en MRU', (tester) async {
    monnaie.value = Monnaie.mru;
    addTearDown(() => monnaie.value = Monnaie.mro);
    await tester.pumpWidget(appli(DetteBoutiqueScreen(dette: dettes.boutiques.first)));
    expect(find.text('7 000 MRO\n700 MRU'), findsOneWidget);
    expect(find.text('reste 7 000 MRO'), findsOneWidget);
  });

  testWidgets('hors ligne : la dernière copie reste affichée, avec un avis', (tester) async {
    await tester.pumpWidget(appli(MesDettesScreen(
      charger: () async => throw Exception('réseau'),
      lireLocales: () async => dettes,
    )));
    await tester.pumpAndSettle();
    expect(find.text('Boutique El Baraka'), findsOneWidget);
    expect(find.text(t('dettes_hors_ligne')), findsOneWidget);
  });

  testWidgets('numéro inconnu des boutiquiers : message, pas d\'erreur', (tester) async {
    await tester.pumpWidget(appli(MesDettesScreen(
      charger: () async => const MesDettes([], '2026-12-22T20:00:00Z'),
      lireLocales: () async => null,
    )));
    await tester.pumpAndSettle();
    expect(find.text(t('aucune_dette')), findsOneWidget);
  });

  testWidgets('sans boutique mais avec des dettes : l\'espace client s\'ouvre', (tester) async {
    await tester.pumpWidget(appli(SansBoutiqueScreen(
      charger: () async => dettes,
      lireLocales: () async => null,
    )));
    await tester.pumpAndSettle();
    expect(find.text(t('mes_dettes')), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.text(t('creer_boutique')), findsOneWidget);
  });

  testWidgets('numéro inconnu : on demande boutiquier ou client, et « client » est retenu',
      (tester) async {
    Widget ecran() => appli(SansBoutiqueScreen(
          key: UniqueKey(),
          charger: () async => const MesDettes([], '2026-12-22T20:00:00Z'),
          lireLocales: () async => null,
        ));
    await tester.pumpWidget(ecran());
    await tester.pumpAndSettle();
    expect(find.text(t('choix_boutiquier')), findsOneWidget);
    await tester.tap(find.text(t('choix_client')));
    await tester.pumpAndSettle();
    expect(find.text(t('aucune_dette')), findsOneWidget);

    // Prochaine ouverture de l'appli : pas de nouvelle question.
    await tester.pumpWidget(ecran());
    await tester.pumpAndSettle();
    expect(find.text(t('choix_client')), findsNothing);
    expect(find.text(t('aucune_dette')), findsOneWidget);
  });

  testWidgets('hors ligne au premier lancement : la question est posée quand même',
      (tester) async {
    await tester.pumpWidget(appli(SansBoutiqueScreen(
      charger: () async => throw Exception('réseau'),
      lireLocales: () async => null,
    )));
    await tester.pumpAndSettle();
    expect(find.text(t('choix_boutiquier')), findsOneWidget);
    expect(find.text(t('choix_client')), findsOneWidget);
  });

  group('compte supprimé', () {
    final effacement = DateTime(2027, 1, 24, 12);
    Widget ecran({
      required Future<DateTime?> Function() lire,
      Future<bool> Function()? recuperer,
    }) =>
        appli(SansBoutiqueScreen(
          charger: () async => dettes,
          lireLocales: () async => null,
          lireEffacement: lire,
          recuperer: recuperer ?? () async => false,
        ));

    for (final code in ['fr', 'ar']) {
      testWidgets('$code : on propose de le récupérer, avec la date', (tester) async {
        langue.value = code;
        await tester.pumpWidget(ecran(lire: () async => effacement));
        await tester.pumpAndSettle();
        expect(find.text(t('recuperer_compte')), findsOneWidget);
        expect(find.textContaining('24/01/2027'), findsOneWidget);
        expect(find.text(t('mes_dettes')), findsNothing);
      });
    }

    testWidgets('récupéré : l\'espace client revient', (tester) async {
      DateTime? date = effacement;
      await tester.pumpWidget(ecran(
        lire: () async => date,
        recuperer: () async {
          date = null;
          return false;
        },
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('recuperer_compte')));
      await tester.pumpAndSettle();
      expect(find.text(t('mes_dettes')), findsOneWidget);
    });

    testWidgets('échec du réseau : un message, et on peut réessayer', (tester) async {
      await tester.pumpWidget(ecran(
        lire: () async => effacement,
        recuperer: () async => throw Exception('réseau'),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('recuperer_compte')));
      await tester.pump();
      await tester.pump();
      expect(find.text(t('recuperer_compte_erreur')), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
    });

    testWidgets('même si « client » était retenu sur ce téléphone', (tester) async {
      SharedPreferences.setMockInitialValues({'profil_client': true});
      await tester.pumpWidget(ecran(lire: () async => effacement));
      await tester.pumpAndSettle();
      expect(find.text(t('recuperer_compte')), findsOneWidget);
    });
  });
}
