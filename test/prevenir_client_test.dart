import 'package:carnet_credit/format.dart';
import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/widgets/prevenir_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Sans « Z » : la date reste la même quel que soit le fuseau de la machine.
  const credit = (montant: 12500, saisiLe: '2026-12-23T14:05:00');

  Future<List<String>> noter(WidgetTester tester, {required bool parCarnet}) async {
    final envoyes = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => proposerDePrevenir(
              ScaffoldMessenger.of(context),
              credit: credit,
              clientNom: 'Mariem',
              boutiqueNom: 'Boutique A',
              auraNotification: () async => parCarnet,
              ouvrirWhatsapp: envoyes.add,
            ),
            child: const Text('noter'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('noter'));
    await tester.pumpAndSettle();
    return envoyes;
  }

  setUp(() => langue.value = 'fr');

  testWidgets('client sans Carnet : WhatsApp avec boutique, montant et date', (tester) async {
    final envoyes = await noter(tester, parCarnet: false);
    await tester.tap(find.text(t('prevenir_whatsapp')));
    expect(envoyes, [
      'Bonjour Mariem, Boutique A a noté un crédit de ${mru(12500)} à votre nom le 23/12/2026 14:05.',
    ]);
  });

  testWidgets('le message suit la langue de l\'appli', (tester) async {
    langue.value = 'ar';
    final envoyes = await noter(tester, parCarnet: false);
    await tester.tap(find.text(t('prevenir_whatsapp')));
    expect(envoyes.single, contains('سجّل Boutique A ديناً عليك بمبلغ ${mru(12500)}'));
  });

  testWidgets('client avec Carnet : pas de bouton, on dit qu\'il sera prévenu', (tester) async {
    await noter(tester, parCarnet: true);
    expect(find.text(t('client_prevenu').replaceAll('{nom}', 'Mariem')), findsOneWidget);
    expect(find.text(t('prevenir_whatsapp')), findsNothing);
  });

  testWidgets('la proposition disparaît seule', (tester) async {
    await noter(tester, parCarnet: false);
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.text(t('prevenir_whatsapp')), findsNothing);
  });
}
