import 'package:carnet_credit/format.dart';
import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/push.dart';
import 'package:carnet_credit/reglages.dart';
import 'package:carnet_credit/screens/reglages_screen.dart';
import 'package:carnet_credit/widgets/operation_notee.dart';
import 'package:carnet_credit/widgets/reglage_notif_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  var annulations = 0;
  var whatsapp = 0;

  Future<void> noter(
    WidgetTester tester, {
    String type = 'credit',
    NotifClient? etat,
    bool estPatron = true,
  }) async {
    annulations = whatsapp = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => annoncerOperation(
              ScaffoldMessenger.of(context),
              type: type,
              montant: 12500,
              clientNom: 'Mariem',
              onAnnuler: estPatron ? () async => annulations++ : null,
              etatNotif: etat == null ? null : () async => etat,
              onWhatsapp: etat == null ? null : () => whatsapp++,
            ),
            child: const Text('noter'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('noter'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    langue.value = 'fr';
    proposerWhatsapp.value = true;
    notifCredit.value = true;
  });

  testWidgets('crédit : montant, nom, Annuler et WhatsApp', (tester) async {
    await noter(tester, etat: NotifClient.inconnu);
    expect(find.text('Crédit de ${mru(12500)} noté pour Mariem.'), findsOneWidget);
    expect(find.text('Annuler'), findsOneWidget);
    await tester.tap(find.text(t('prevenir_whatsapp')));
    await tester.pumpAndSettle();
    expect((whatsapp, annulations), (1, 0));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('paiement : Annuler, et on dit que c\'est annulé', (tester) async {
    await noter(tester, type: 'paiement');
    expect(find.text('Paiement de ${mru(12500)} noté pour Mariem.'), findsOneWidget);
    expect(find.text(t('prevenir_whatsapp')), findsNothing);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(annulations, 1);
    expect(find.text('Paiement de ${mru(12500)} annulé.'), findsOneWidget);
    expect(find.text('Annuler'), findsNothing);
  });

  testWidgets('assistant : le message, sans Annuler', (tester) async {
    await noter(tester, type: 'paiement', estPatron: false);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Annuler'), findsNothing);
  });

  test('message WhatsApp : boutique, montant, date, et ce que le client a pris', () {
    String message(String l, String description) => messageCredit(
          langueMessage: l,
          client: 'Mariem',
          boutique: 'Boutique A',
          montant: deuxMonnaies(12500),
          // Sans « Z » : la date reste la même quel que soit le fuseau de la machine.
          date: dateNotee('2026-12-23T14:05:00'),
          description: description,
        );
    expect(
      message('fr', ''),
      'Bonjour Mariem, Boutique A a noté un crédit de ${deuxMonnaies(12500)} à votre nom le 23/12/2026 14:05. '
      'C\'est juste pour votre information. Merci !',
    );
    expect(message('ar', ''), contains('سجّل Boutique A ديناً باسمك بمبلغ \u2066${deuxMonnaies(12500)}\u2069'));
    expect(message('fr', 'Riz 5 kg, huile'), contains('\nDétail : Riz 5 kg, huile\n'));
    expect(message('ar', 'Riz 5 kg, huile'), contains('\nالتفاصيل: Riz 5 kg, huile\n'));
  });

  testWidgets('client avec Carnet : pas de WhatsApp, on dit qu\'il sera prévenu', (tester) async {
    await noter(tester, etat: NotifClient.prevenu);
    expect(find.text(t('client_prevenu').replaceAll('{nom}', 'Mariem')), findsOneWidget);
    expect(find.text(t('prevenir_whatsapp')), findsNothing);
    expect(find.text('Annuler'), findsOneWidget);
  });

  testWidgets('WhatsApp coupé par le boutiquier ou par le client : le crédit reste confirmé',
      (tester) async {
    await noter(tester, etat: NotifClient.refuse);
    expect(find.text('Annuler'), findsOneWidget);
    expect(find.text(t('prevenir_whatsapp')), findsNothing);
    proposerWhatsapp.value = false;
    await noter(tester, etat: NotifClient.inconnu);
    expect(find.text('Annuler'), findsOneWidget);
    expect(find.text(t('prevenir_whatsapp')), findsNothing);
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

  testWidgets('le message disparaît seul', (tester) async {
    await noter(tester, etat: NotifClient.inconnu);
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });
}
