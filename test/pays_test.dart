import 'package:carnet_credit/format.dart';
import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/pays.dart';
import 'package:carnet_credit/screens/connexion_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Pays pays(String code) => tousLesPays.firstWhere((p) => p.code == code);

void main() {
  setUp(() => langue.value = 'fr');

  test('drapeaux et liste', () {
    expect(mauritanie.drapeau, '🇲🇷');
    expect(tousLesPays.map((p) => p.code).toSet().length, tousLesPays.length);
    for (final code in paysFrequents) {
      expect(pays(code).code, code);
    }
  });

  test('numéro local avec le pays choisi', () {
    expect(normaliserTelephonePourPays('46 12 34 56', mauritanie), '22246123456');
    expect(normaliserTelephonePourPays('22246123456', mauritanie), '22246123456');
    expect(normaliserTelephonePourPays('06 12 34 56 78', mauritanie), isNull);
    expect(normaliserTelephonePourPays('06 12 34 56 78', pays('FR')), '33612345678');
    expect(normaliserTelephonePourPays('77 123 45 67', pays('SN')), '221771234567');
    expect(normaliserTelephonePourPays('0803 123 4567', pays('NG')), '2348031234567');
    expect(normaliserTelephonePourPays('07 12 34 56 78', pays('CI')), '2250712345678');
    expect(normaliserTelephonePourPays('', pays('FR')), isNull);
  });

  test('indicatif tapé à la main', () {
    Pays? p(String s, [Pays actuel = mauritanie]) => paysDeLaSaisie(s, actuel: actuel);
    expect(p('+33')!.code, 'FR');
    expect(p('0033 6')!.code, 'FR');
    expect(p('+1')!.code, 'US');
    expect(p('+1', pays('CA'))!.code, 'CA');
    expect(p('+212')!.code, 'MA');
    expect(p('+3'), isNull);
    expect(p('46123456'), isNull);
    expect(sansIndicatif('+33 6 12', pays('FR')), '6 12');
    expect(sansIndicatif('0033612', pays('FR')), '612');
    expect(sansIndicatif('+222 22 12 34 56', mauritanie), '22 12 34 56');
  });

  test('recherche', () {
    List<String> r(String s) => [for (final p in chercherPays(s, 'fr')) p.code];
    expect(r('senegal'), ['SN']);
    expect(r('السنغال'), ['SN']);
    expect(r('+221'), ['SN']);
    expect(r('cote d\'ivoire'), ['CI']);
    expect(r('zzz'), isEmpty);
    expect(r('').first, 'AF');
  });

  Future<void> ouvrir(WidgetTester tester) async {
    // Petit téléphone.
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: langue.value == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        child: const ConnexionScreen(),
      ),
    ));
  }

  for (final l in ['fr', 'ar']) {
    testWidgets('choisir un drapeau change l\'indicatif ($l)', (tester) async {
      langue.value = l;
      await ouvrir(tester);
      expect(find.text('+222'), findsOneWidget);
      // L'indicatif reste à gauche du numéro, aussi en arabe.
      expect(tester.getCenter(find.text('+222')).dx,
          lessThan(tester.getCenter(find.byType(EditableText)).dx));
      await tester.tap(find.text('+222'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, l == 'ar' ? 'فرنسا' : 'france');
      await tester.pumpAndSettle();
      await tester.tap(find.text('+33'));
      await tester.pumpAndSettle();
      expect(find.text('🇫🇷'), findsOneWidget);
      expect(find.text('+33'), findsOneWidget);
      expect(find.text('+222'), findsNothing);
    });
  }

  testWidgets('coller un numéro complet choisit le drapeau', (tester) async {
    await ouvrir(tester);
    await tester.enterText(find.byType(TextField), '+221 77 123 45 67');
    await tester.pump();
    expect(find.text('🇸🇳'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '77 123 45 67');
  });

  testWidgets('numéro qui ne va pas avec le pays : refusé', (tester) async {
    await ouvrir(tester);
    await tester.enterText(find.byType(TextField), '06 12 34 56 78');
    await tester.tap(find.text(t('recevoir_code')));
    await tester.pump();
    expect(find.text(t('telephone_invalide_pays')), findsOneWidget);
  });
}
