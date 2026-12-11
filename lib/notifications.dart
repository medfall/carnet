import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'format.dart';
import 'i18n.dart';
import 'reglages.dart';

/// Rappel quotidien au boutiquier, calculé sur le téléphone (aucun serveur).
/// Le contenu est recalculé à chaque changement des données ou des réglages.

final _plugin = FlutterLocalNotificationsPlugin();

/// Ancienne alerte quotidienne répétée (versions précédentes) : annulée au passage.
const _idRappel = 1;
const _payloadRelance = 'relancer';

/// Passe à vrai quand le boutiquier touche la notification :
/// l'accueil affiche alors les clients à relancer.
final ouvrirRelances = ValueNotifier<bool>(false);

bool _pret = false;
String? _dernierePlanification;

Future<void> initialiserNotifications() async {
  try {
    tz_data.initializeTimeZones();
    try {
      final fuseau = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(fuseau.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Africa/Nouakchott'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        if (r.payload == _payloadRelance) ouvrirRelances.value = true;
      },
    );
    final lancement = await _plugin.getNotificationAppLaunchDetails();
    if (lancement?.didNotificationLaunchApp == true &&
        lancement?.notificationResponse?.payload == _payloadRelance) {
      ouvrirRelances.value = true;
    }
    _pret = true;
  } catch (e) {
    debugPrint('Notifications indisponibles : $e');
  }
}

/// Demande l'autorisation d'afficher des notifications (Android 13+, iOS).
Future<void> demanderAutorisation() async {
  if (!_pret) return;
  await _plugin
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.requestNotificationsPermission();
  await _plugin
      .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
      ?.requestPermissions(alert: true, badge: true, sound: true);
}

/// Nombre de jours d'alertes programmées à l'avance.
const joursProgrammes = 14;

/// Identifiants des alertes : une par jour, à partir de celui-ci.
const _idPremierJour = 100;

/// Programme les alertes des [joursProgrammes] prochains jours, chacune avec
/// les clients qui seront en retard ce jour-là. Même si l'appli reste fermée,
/// le boutiquier reçoit chaque jour une alerte juste (ou rien si personne n'est en retard).
Future<void> mettreAJourRappel(List<SituationClient> clients) async {
  if (!_pret) return;
  final maintenant = tz.TZDateTime.now(tz.local);
  var premier = tz.TZDateTime(tz.local, maintenant.year, maintenant.month, maintenant.day,
      rappelHeure.value, rappelMinute.value);
  // L'heure est passée aujourd'hui : on commence demain.
  final decalage = premier.isAfter(maintenant) ? 0 : 1;
  premier = premier.add(Duration(days: decalage));

  final alertes = <(tz.TZDateTime, Prevision)>[];
  if (rappelActif.value) {
    for (var i = 0; i < joursProgrammes; i++) {
      final p = prevoirRelances(clients, seuil: seuilRetard.value, dans: i + decalage);
      if (p.nb > 0) alertes.add((premier.add(Duration(days: i)), p));
    }
  }
  final cle = '${premier.toIso8601String()}|${langue.value}|'
      '${alertes.map((a) => '${a.$2.nb}:${a.$2.montant}').join(',')}';
  if (cle == _dernierePlanification) return;
  _dernierePlanification = cle;

  await _toutAnnuler();
  for (final (quand, p) in alertes) {
    await _plugin.zonedSchedule(
      id: _idPremierJour + quand.difference(premier).inDays,
      title: t('notif_titre').replaceAll('{n}', '${p.nb}'),
      body: t('notif_texte').replaceAll('{montant}', mru(p.montant)),
      scheduledDate: quand,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'rappels_clients',
          t('notif_canal'),
          channelDescription: t('notif_canal_info'),
          importance: Importance.defaultImportance,
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: _payloadRelance,
    );
  }
}

/// Annule toutes les alertes, y compris l'ancienne alerte répétée (id 1).
Future<void> _toutAnnuler() async {
  await _plugin.cancel(id: _idRappel);
  for (var i = 0; i < joursProgrammes; i++) {
    await _plugin.cancel(id: _idPremierJour + i);
  }
}

/// À la déconnexion : plus de rappel.
Future<void> annulerRappel() async {
  _dernierePlanification = null;
  if (_pret) await _toutAnnuler();
}
