import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'format.dart';
import 'i18n.dart';
import 'monnaie.dart';
import 'push.dart';
import 'reglages.dart';

/// Rappel quotidien au boutiquier, calculé sur le téléphone (aucun serveur).
/// Le contenu est recalculé à chaque changement des données ou des réglages.

final _plugin = FlutterLocalNotificationsPlugin();
const _idRappel = 1;
const _payloadRelance = 'relancer';
const _payloadDettes = 'mes_dettes';

/// Canal Android des crédits annoncés au client. Le serveur utilise le même nom
/// (supabase/functions/notifier-credit).
const _canalCredits = 'credits_notes';

/// Passe à vrai quand le boutiquier touche la notification :
/// l'accueil affiche alors les clients à relancer.
final ouvrirRelances = ValueNotifier<bool>(false);

bool _pret = false;

AndroidFlutterLocalNotificationsPlugin? get _android =>
    _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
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
        android: AndroidInitializationSettings('@drawable/ic_notification'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        if (r.payload == _payloadRelance) ouvrirRelances.value = true;
        if (r.payload == _payloadDettes) demanderOuvertureDettes();
      },
    );
    final lancement = await _plugin.getNotificationAppLaunchDetails();
    if (lancement?.didNotificationLaunchApp == true &&
        lancement?.notificationResponse?.payload == _payloadRelance) {
      ouvrirRelances.value = true;
    }
    if (lancement?.didNotificationLaunchApp == true &&
        lancement?.notificationResponse?.payload == _payloadDettes) {
      ouvrirMesDettes.value = true;
    }
    await _android?.createNotificationChannel(AndroidNotificationChannel(
      _canalCredits,
      t('notif_credit_canal'),
      description: t('notif_credit_canal_info'),
      importance: Importance.high,
    ));
    _pret = true;
  } catch (e) {
    debugPrint('Notifications indisponibles : $e');
  }
}

/// Demande l'autorisation d'afficher des notifications (Android 13+, iOS).
Future<void> demanderAutorisation() async {
  if (!_pret) return;
  await _android?.requestNotificationsPermission();
  await _plugin
      .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
      ?.requestPermissions(alert: true, badge: true, sound: true);
}

/// Vrai si ce téléphone Android peut afficher des notifications.
Future<bool> notificationsAutorisees() async =>
    _pret && (await _android?.areNotificationsEnabled() ?? false);

/// Affiche un crédit annoncé par le serveur pendant que l'appli est ouverte.
Future<void> afficherCredit({
  required String titre,
  required String texte,
  required String cle,
}) async {
  if (!_pret) return;
  await _plugin.show(
    // Un numéro par crédit, différent de celui du rappel quotidien.
    id: (cle.hashCode & 0x3fffffff) + 2,
    title: titre,
    body: texte,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        _canalCredits,
        t('notif_credit_canal'),
        channelDescription: t('notif_credit_canal_info'),
        importance: Importance.high,
        priority: Priority.high,
        // Dépliée, elle montre tout le texte, comme celles que Firebase affiche.
        styleInformation: BigTextStyleInformation(texte),
      ),
    ),
    payload: _payloadDettes,
  );
}

/// Planifie (ou annule) le rappel quotidien selon le nombre de clients à relancer.
Future<void> mettreAJourRappel({required int nbClients, required int montant}) async {
  if (!_pret) return;
  final actif = rappelActif.value && nbClients > 0;
  final cle = actif
      ? '$nbClients|$montant|${rappelHeure.value}:${rappelMinute.value}|${langue.value}|${monnaie.value.code}'
      : 'aucun';
  if (cle == _dernierePlanification) return;
  _dernierePlanification = cle;

  await _plugin.cancel(id: _idRappel);
  if (!actif) return;

  final maintenant = tz.TZDateTime.now(tz.local);
  var quand = tz.TZDateTime(tz.local, maintenant.year, maintenant.month, maintenant.day,
      rappelHeure.value, rappelMinute.value);
  if (!quand.isAfter(maintenant)) quand = quand.add(const Duration(days: 1));

  await _plugin.zonedSchedule(
    id: _idRappel,
    title: tn('notif_titre', nbClients),
    body: t('notif_texte').replaceAll('{montant}', mru(montant)),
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
    matchDateTimeComponents: DateTimeComponents.time,
    payload: _payloadRelance,
  );
}

/// À la déconnexion : plus de rappel.
Future<void> annulerRappel() async {
  _dernierePlanification = null;
  if (_pret) await _plugin.cancel(id: _idRappel);
}
