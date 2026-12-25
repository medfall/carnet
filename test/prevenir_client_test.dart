import 'package:carnet_credit/format.dart';
import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/push.dart';
import 'package:carnet_credit/reglages.dart';
import 'package:carnet_credit/screens/reglages_screen.dart';
import 'package:carnet_credit/widgets/prevenir_client.dart';
import 'package:carnet_credit/widgets/reglage_notif_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // Sans « Z » : la date reste la même quel que soit le fuseau de la machine.
  const credit = (montant: 12500, saisiLe: '2026-12-23T14:05:00', description: '');

  Future<List<String>> noter(
    WidgetTester tester, {
    required NotifClient etat,
    CreditNote credit = credit,
  }) async {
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
              etatNotif: () async => etat,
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

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    langue.value = 'fr';
    proposerWhatsapp.value = true;
    notifCredit.value = true;
  });

  testWidgets('client sans Carnet : WhatsApp avec boutique, montant et date', (tester) async {
    final envoyes = await noter(tester, etat: NotifClient.inconnu);
    await tester.tap(find.text(t('prevenir_whatsapp')));
    expect(envoyes, [
      'Bonjour Mariem, Boutique A a noté un crédit de ${mru(12500)} à votre nom le 23/12/2026 14:05. '
          'C\'est juste pour votre information. Merci !',
    ]);
  });

  testWidgets('ce que le client a pris est dans le message', (tester) async {
    const detaille =
        (montant: 500, saisiLe: '2026-12-23T14:05:00', description: 'Riz 5 kg, huile');
    for (final (l, detail) in [
      ('fr', '\nDétail : Riz 5 kg, huile\n'),
      ('ar', '\nالتفاصيل: Riz 5 kg, huile\n'),
    ]) {
      langue.value = l;
      final envoyes = await noter(tester, etat: NotifClient.inconnu, credit: detaille);
      await tester.tap(find.text(t('prevenir_whatsapp')));
      expect(envoyes.single, contains(detail));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('le message suit la langue de l\'appli', (tester) async {
    langue.value = 'ar';
    final envoyes = await noter(tester, etat: NotifClient.inconnu);
    await tester.tap(find.text(t('prevenir_whatsapp')));
    expect(envoyes.single, contains('سجّل Boutique A ديناً باسمك بمبلغ ${mru(12500)}'));
  });

  testWidgets('client avec Carnet : pas de bouton, on dit qu\'il sera prévenu', (tester) async {
    await noter(tester, etat: NotifClient.prevenu);
    expect(find.text(t('client_prevenu').replaceAll('{nom}', 'Mariem')), findsOneWidget);
    expect(find.text(t('prevenir_whatsapp')), findsNothing);
  });

  testWidgets('proposition coupée par le boutiquier : rien, sauf si Carnet prévient', (tester) async {
    proposerWhatsapp.value = false;
    await noter(tester, etat: NotifClient.inconnu);
    expect(find.byType(SnackBar), findsNothing);
    await noter(tester, etat: NotifClient.prevenu);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('client qui a coupé ses notifications : WhatsApp n\'est pas proposé', (tester) async {
    await noter(tester, etat: NotifClient.refuse);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('le boutiquier coupe la proposition, et c\'est retenu', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ReglagesScreen()));
    await tester.ensureVisible(find.text(t('proposer_whatsapp')));
    await tester.tap(find.text(t('proposer_whatsapp')));
    await tester.pumpAndSettle();
    expect(proposerWhatsapp.value, isFalse);
    await chargerReglages();
    expect(proposerWhatsapp.value, isFalse);
  });

  testWidgets('le client coupe puis remet ses notifications', (tester) async {
    var inscriptions = 0;
    var autorisees = true;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: BoutonNotifClient(
          autorisees: () async => autorisees,
          demander: () async {},
          inscrire: () async => inscriptions++,
        ),
      ),
    ));
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect((notifCredit.value, inscriptions), (false, 1));
    expect(find.byIcon(Icons.notifications_off_outlined), findsOneWidget);
    expect(find.text(t('notif_bloquees')), findsNothing);

    // Remises, mais bloquées par le téléphone : on le dit.
    autorisees = false;
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect((notifCredit.value, inscriptions), (true, 2));
    expect(find.text(t('notif_bloquees')), findsOneWidget);
  });

  testWidgets('la proposition disparaît seule', (tester) async {
    await noter(tester, etat: NotifClient.inconnu);
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.text(t('prevenir_whatsapp')), findsNothing);
  });
}
