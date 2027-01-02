import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'format.dart';
import 'i18n.dart';
import 'push.dart';
import 'reglages.dart';
import 'relances.dart';

/// Rappel quotidien au boutiquier, calculé sur le téléphone (aucun serveur).
/// Les alertes des prochains jours sont programmées à l'avance, chacune avec ses
/// propres chiffres : elles restent justes même si l'appli n'est pas ouverte.
/// Elles sont recalculées à chaque changement des données ou des réglages.

final _plugin = FlutterLocalNotificationsPlugin();

/// Numéros des rappels : [_premierRappel] et les suivants, un par jour programmé.
/// Le 1 était celui de l'ancien rappel, répété chaque jour : il est donc remplacé
/// ou annulé à la première ouverture après la mise à jour.
/// Un numéro de plus que de jours programmés : celui d'aujourd'hui reste à part
/// quand son heure est passée.
const _premierRappel = 1;
const _nbRappels = joursProgrammes + 1;

/// Retard possible d'Android, qui groupe les alertes pour économiser la batterie.
const _retardAndroid = Duration(hours: 1);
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

/// Ce qui est programmé, par numéro de rappel : on ne refait que ce qui change.
final _programme = <int, String>{};

/// Les mises à jour passent l'une après l'autre : deux à la fois se mélangeraient.
Future<void> _enCours = Future.value();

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
    // Un numéro par crédit, différent de ceux du rappel quotidien.
    id: (cle.hashCode & 0x3fffffff) + 1000,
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

/// Programme les rappels des prochains jours (voir [prevoirAlertes]), et retire ceux
/// des jours sans client à relancer. Renvoie vrai si au moins un rappel est prévu.
Future<bool> mettreAJourRappel(List<SituationClient> clients) async {
  if (!_pret) return false;
  final maintenant = tz.TZDateTime.now(tz.local);
  final alertes = prevoirAlertes(
    clients,
    maintenant: maintenant,
    heure: rappelHeure.value,
    minute: rappelMinute.value,
    seuil: seuilRetard.value,
  );
  final actif = rappelActif.value;
  await _aLaSuite(() async {
    await _nettoyerAujourdhui(maintenant, actif: actif);
    for (final a in alertes) {
      await _programmer(a, actif: actif);
    }
  });
  return actif && alertes.any((a) => a.nb > 0);
}

/// Un jour garde toujours le même numéro, quel que soit le jour où on programme.
int _numero(tz.TZDateTime d) =>
    _premierRappel +
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay %
        _nbRappels;

/// Le rappel d'aujourd'hui, une fois son heure passée. Android peut ne pas l'avoir
/// encore affiché : on le laisse venir, même si l'appli est ouverte entre-temps.
/// Sinon on l'annule : rappel coupé, ou programmé pour une autre heure.
Future<void> _nettoyerAujourdhui(tz.TZDateTime maintenant, {required bool actif}) async {
  final quand = tz.TZDateTime(tz.local, maintenant.year, maintenant.month, maintenant.day,
      rappelHeure.value, rappelMinute.value);
  if (quand.isAfter(maintenant)) return;
  final id = _numero(quand);
  final cle = _programme[id];
  final attendu = actif &&
      maintenant.difference(quand) < _retardAndroid &&
      (cle == null || cle.startsWith('$quand|'));
  if (attendu || cle == 'aucun') return;
  await _plugin.cancel(id: id);
  _programme[id] = 'aucun';
}

Future<void> _programmer(Alerte a, {required bool actif}) async {
  final id = _numero(a.quand);
  final prevu = actif && a.nb > 0;
  final titre = tn('notif_titre', a.nb);
  final texte = t('notif_texte').replaceAll('{montant}', mru(a.montant));
  final cle = prevu ? '${a.quand}|$titre|$texte' : 'aucun';
  if (_programme[id] == cle) return;

  _programme.remove(id);
  if (prevu) {
    await _plugin.zonedSchedule(
      id: id,
      title: titre,
      body: texte,
      scheduledDate: a.quand,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'rappels_clients',
          t('notif_canal'),
          channelDescription: t('notif_canal_info'),
          importance: Importance.defaultImportance,
          // Disparaît avant la suivante : elles ne s'empilent pas.
          timeoutAfter: const Duration(hours: 23).inMilliseconds,
        ),
        iOS: const DarwinNotificationDetails(threadIdentifier: 'rappels_clients'),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: _payloadRelance,
    );
  } else {
    await _plugin.cancel(id: id);
  }
  _programme[id] = cle;
}

/// À la déconnexion : plus de rappel.
Future<void> annulerRappel() async {
  if (!_pret) return;
  await _aLaSuite(() async {
    _programme.clear();
    for (var i = 0; i < _nbRappels; i++) {
      await _plugin.cancel(id: _premierRappel + i);
    }
  });
}

Future<void> _aLaSuite(Future<void> Function() action) {
  final suite = _enCours.then((_) => action());
  // Un échec ne bloque pas les mises à jour suivantes.
  _enCours = suite.catchError((_) {});
  return suite;
}
