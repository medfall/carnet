import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/monnaie.dart';
import 'package:carnet_credit/screens/parametres_screen.dart';
import 'package:carnet_credit/screens/reglages_screen.dart';
import 'package:carnet_credit/widgets/compte_connecte.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() => langue.value = 'fr');

  Future<void> ouvrir(WidgetTester tester, String? telephone, {bool estPatron = true}) =>
      tester.pumpWidget(MaterialApp(
        home: Directionality(
          textDirection: langue.value == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          child: ParametresScreen(boutiqueId: 'b', estPatron: estPatron, telephone: telephone),
        ),
      ));

  for (final l in ['fr', 'ar']) {
    testWidgets('numéro en haut, lisible de gauche à droite ; suppression en bas ($l)',
        (tester) async {
      langue.value = l;
      await ouvrir(tester, '22222123456');
      final numero = find.text('+222 22 12 34 56');
      expect(tester.widget<Text>(numero).textDirection, TextDirection.ltr);
      final hauteurs = [
        for (final f in [
          numero,
          for (final c in ['notifications', 'a_propos', 'deconnexion', 'supprimer_compte'])
            find.text(t(c)),
        ])
          tester.getTopLeft(f).dy,
      ];
      expect(hauteurs, [...hauteurs]..sort());
    });
  }

  testWidgets('monnaie : MRO par défaut, MRU au choix', (tester) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => monnaie.value = Monnaie.mro);
    await ouvrir(tester, null);
    expect(monnaie.value, Monnaie.mro);
    await tester.tap(find.text('MRU'));
    await tester.pumpAndSettle();
    expect(monnaie.value, Monnaie.mru);
  });

  testWidgets('numéro inconnu : pas de ligne vide', (tester) async {
    for (final tel in [null, '']) {
      await ouvrir(tester, tel);
      expect(find.byType(CompteConnecte), findsNothing);
    }
  });

  testWidgets('ouvre les notifications ; la suppression demande confirmation', (tester) async {
    langue.value = 'fr';
    await ouvrir(tester, null, estPatron: false);
    await tester.tap(find.text(t('notifications')));
    await tester.pumpAndSettle();
    expect(find.byType(ReglagesScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('supprimer_compte')));
    await tester.pumpAndSettle();
    expect(find.text(t('supprimer_compte_assistant')), findsOneWidget);
  });
}
