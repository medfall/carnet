import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/widgets/compte_connecte.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => langue.value = 'fr');

  Future<void> ouvrirMenu(WidgetTester tester, String? telephone) async {
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: langue.value == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          appBar: AppBar(actions: [
            PopupMenuButton<String>(
              itemBuilder: (_) => [
                ...CompteConnecte.pourMenu(telephone),
                PopupMenuItem(value: 'equipe', child: Text(t('equipe'))),
              ],
            ),
          ]),
        ),
      ),
    ));
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
  }

  for (final l in ['fr', 'ar']) {
    testWidgets('le numéro est en haut du menu, lisible de gauche à droite ($l)',
        (tester) async {
      langue.value = l;
      await ouvrirMenu(tester, '22222123456');
      expect(find.text(t('mon_numero')), findsOneWidget);
      final numero = find.text('+222 22 12 34 56');
      expect(tester.widget<Text>(numero).textDirection, TextDirection.ltr);
      expect(tester.getTopLeft(numero).dy,
          lessThan(tester.getTopLeft(find.text(t('equipe'))).dy));
      // Toucher le numéro ne ferme pas le menu.
      await tester.tap(numero);
      await tester.pumpAndSettle();
      expect(numero, findsOneWidget);
    });
  }

  testWidgets('numéro inconnu : le menu reste comme avant', (tester) async {
    for (final tel in [null, '']) {
      await tester.pumpWidget(const SizedBox());
      await ouvrirMenu(tester, tel);
      expect(find.byType(CompteConnecte), findsNothing);
      expect(find.byType(PopupMenuDivider), findsNothing);
      expect(find.text(t('equipe')), findsOneWidget);
    }
  });
}
