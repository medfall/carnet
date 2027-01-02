import 'package:carnet_credit/format.dart';
import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/monnaie.dart';
import 'package:carnet_credit/notifications.dart';
import 'package:carnet_credit/reglages.dart';
import 'package:carnet_credit/relances.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tz_data.initializeTimeZones();

  group('prévision', () {
    final nouakchott = tz.getLocation('Africa/Nouakchott');
    final maintenant = tz.TZDateTime(nouakchott, 2027, 1, 2, 15);

    List<Alerte> prevoir(List<SituationClient> clients, {int heure = 9, tz.TZDateTime? a}) =>
        prevoirAlertes(clients, maintenant: a ?? maintenant, heure: heure, minute: 0, seuil: 30);

    test('personne en retard aujourd\'hui : l\'alerte commence le jour du retard', () {
      // Crédit du 5 décembre à midi : 30 jours pleins le 4 janvier à midi.
      final alertes =
          prevoir([const SituationClient(solde: 100, sansPaiementDepuis: '2026-12-05T12:00:00Z')]);
      expect(alertes, hasLength(joursProgrammes));
      final premiere = alertes.firstWhere((a) => a.nb > 0);
      // Le 4 à 9 h, l'accueil ne le montre pas encore en retard : alerte le 5.
      expect(premiere.quand, tz.TZDateTime(nouakchott, 2027, 1, 5, 9));
      expect(premiere.montant, 100);
    });

    test('les chiffres changent d\'un jour à l\'autre', () {
      final alertes = prevoir([
        const SituationClient(solde: 100, sansPaiementDepuis: '2026-11-01T08:00:00Z'),
        const SituationClient(solde: 50, sansPaiementDepuis: '2026-12-06T08:00:00Z'),
        // Relancé le 1er janvier : de nouveau à relancer 7 jours après.
        const SituationClient(
            solde: 7,
            sansPaiementDepuis: '2026-11-01T08:00:00Z',
            dernierRappel: '2027-01-01T08:00:00Z'),
        const SituationClient(solde: 0, sansPaiementDepuis: '2026-11-01T08:00:00Z'),
      ]);
      expect(alertes.take(6).map((a) => (a.quand.day, a.nb, a.montant)),
          [(3, 1, 100), (4, 1, 100), (5, 2, 150), (6, 2, 150), (7, 2, 150), (8, 3, 157)]);
    });

    test('aujourd\'hui compte si l\'heure n\'est pas passée', () {
      expect(prevoir([]).first.quand.day, 3);
      expect(prevoir([], heure: 16).first.quand.day, 2);
    });

    test('même heure après le passage à l\'heure d\'été', () {
      final paris = tz.getLocation('Europe/Paris');
      final alertes = prevoir([], a: tz.TZDateTime(paris, 2027, 3, 20, 15));
      expect(alertes.map((a) => a.quand.hour).toSet(), {9});
      expect(alertes.map((a) => a.quand.day).toSet(), hasLength(joursProgrammes));
    });
  });

  test('programmation sur le téléphone', () async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    final programmes = <int, Map>{};
    final appels = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'), (appel) async {
      appels.add(appel.method);
      if (appel.method == 'initialize') return true;
      if (appel.method == 'zonedSchedule') {
        programmes[appel.arguments['id'] as int] = appel.arguments as Map;
      }
      if (appel.method == 'cancel') programmes.remove(appel.arguments['id']);
      return null;
    });
    langue.value = 'fr';
    monnaie.value = Monnaie.mro;
    // Minuit : toujours passé, la première alerte est demain.
    rappelHeure.value = 0;
    await initialiserNotifications();

    String ilYA(int jours) =>
        DateTime.now().subtract(Duration(days: jours)).toUtc().toIso8601String();

    // L'ancien rappel, répété chaque jour, porte le numéro 1.
    programmes[1] = {'ancien': true};

    // En retard dans 10 jours : rien avant, une alerte par jour ensuite.
    final client = SituationClient(solde: 150, sansPaiementDepuis: ilYA(20));
    expect(await mettreAJourRappel([client]), isTrue);
    expect(programmes.length, inInclusiveRange(19, 21));
    for (final p in programmes.values) {
      expect(p['title'], '1 client(s) à relancer');
      expect(p['body'], contains(mru(150)));
      // Pas de répétition : chaque jour a sa propre alerte.
      expect(p['matchDateTimeComponents'], isNull);
      expect(DateTime.parse(p['scheduledDateTime'] as String).difference(DateTime.now()).inDays,
          greaterThanOrEqualTo(9));
    }

    // Rien n'a changé : rien n'est refait.
    appels.clear();
    await mettreAJourRappel([client]);
    expect(appels, isEmpty);

    // Deux mises à jour à la fois : la dernière gagne.
    final enRetard = SituationClient(solde: 20, sansPaiementDepuis: ilYA(40));
    await Future.wait([
      mettreAJourRappel([]),
      mettreAJourRappel([enRetard]),
    ]);
    expect(programmes, hasLength(joursProgrammes));
    expect(programmes.values.map((p) => p['body']).toSet().single, contains(mru(20)));

    // Le client a payé, ou le rappel est coupé : plus rien.
    expect(await mettreAJourRappel([]), isFalse);
    expect(programmes, isEmpty);
    await mettreAJourRappel([enRetard]);
    rappelActif.value = false;
    expect(await mettreAJourRappel([enRetard]), isFalse);
    expect(programmes, isEmpty);
    rappelActif.value = true;

    // L'heure vient de passer, Android n'a pas encore affiché l'alerte : ouvrir
    // l'appli ne l'efface pas. Changer l'heure ou couper le rappel, si.
    final ilYAUneMinute = DateTime.now().subtract(const Duration(minutes: 1));
    rappelHeure.value = ilYAUneMinute.hour;
    rappelMinute.value = ilYAUneMinute.minute;
    await annulerRappel();
    final jour = DateTime.now();
    final numeroDuJour = 1 +
        DateTime.utc(jour.year, jour.month, jour.day).millisecondsSinceEpoch ~/
            Duration.millisecondsPerDay %
            (joursProgrammes + 1);
    programmes[numeroDuJour] = {'en attente': true};
    await mettreAJourRappel([enRetard]);
    expect(programmes, hasLength(joursProgrammes + 1));
    expect(programmes[numeroDuJour], {'en attente': true});
    rappelActif.value = false;
    await mettreAJourRappel([enRetard]);
    expect(programmes, isEmpty);
    rappelActif.value = true;

    await mettreAJourRappel([enRetard]);
    await annulerRappel();
    expect(programmes, isEmpty);
  });
}
