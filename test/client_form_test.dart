import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/screens/client_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => langue.value = 'fr');

  Future<void> ouvrir(WidgetTester tester, {String? clientId, String? telephone}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => afficherFormulaireClient(context,
                boutiqueId: 'b', clientId: clientId, nom: 'Awa', telephone: telephone),
            child: const Text('ouvrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
  }

  TextField champTel(WidgetTester tester) => tester.widget(find.byType(TextField).at(1));

  testWidgets('+222 par défaut, le drapeau suit un autre indicatif tapé', (tester) async {
    await ouvrir(tester);
    expect(find.text('+222'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), '+33 6');
    await tester.pump();
    expect(find.text('🇫🇷'), findsOneWidget);
    expect(champTel(tester).controller!.text, '6');
  });

  testWidgets('numéro qui ne va pas avec le pays : refusé avec une explication', (tester) async {
    await ouvrir(tester);
    await tester.enterText(find.byType(TextField).at(1), '06 12 34 56 78');
    await tester.tap(find.text(t('enregistrer')));
    await tester.pump();
    expect(find.text(t('telephone_invalide_pays')), findsOneWidget);
  });

  testWidgets('choisir un drapeau dans la fiche', (tester) async {
    await ouvrir(tester);
    await tester.tap(find.text('+222'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+221').first);
    await tester.pumpAndSettle();
    expect(find.text('🇸🇳'), findsOneWidget);
    expect(find.text(t('nouveau_client')), findsOneWidget);
  });

  testWidgets('modifier : le numéro enregistré est affiché avec son pays', (tester) async {
    await ouvrir(tester, clientId: 'c', telephone: '33612345678');
    expect(champTel(tester).controller!.text, '612345678');
    expect(find.text('+33'), findsOneWidget);
  });

  testWidgets('modifier : un numéro mauritanien reste à 8 chiffres', (tester) async {
    await ouvrir(tester, clientId: 'c', telephone: '22246123456');
    expect(champTel(tester).controller!.text, '46123456');
    expect(find.text('+222'), findsOneWidget);
  });
}
