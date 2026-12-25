import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'db/database.dart';
import 'i18n.dart';
import 'notifications.dart';
import 'reglages.dart';

/// Notification au client quand un boutiquier note un crédit sur son numéro.
/// Elle est envoyée par le serveur (migration 0008, fonction notifier-credit)
/// et passe par Firebase. Ici : inscrire ce téléphone, et réagir à l'arrivée.
///
/// Sans réglages Firebase, sans Google Play Services ou sans réseau, tout se
/// tait : le boutiquier se voit alors proposer WhatsApp.

/// Passe à vrai quand le client touche la notification : l'accueil du
/// boutiquier ouvre alors « Ce que je dois » (c'est déjà l'accueil du client).
final ouvrirMesDettes = ValueNotifier<bool>(false);

/// Change à chaque crédit annoncé pendant que l'appli est ouverte.
final creditRecu = ValueNotifier<int>(0);

/// Identifiant Firebase de ce téléphone, tant qu'il est inscrit.
const _cleFid = 'push_fid';

bool _pret = false;
bool _aOuvrir = false;
String? _dernierEnvoi;
String? _dernierChoix;

/// Vrai si ce téléphone peut recevoir les notifications (réglages Firebase, Android).
bool get pushDisponible => _pret;

/// Le client les veut (réglage de l'appli) et le téléphone les autorise.
Future<bool> _voulues() async => notifCredit.value && await notificationsAutorisees();

Future<void> initialiserPush() async {
  // iPhone : à activer avec le compte Apple Developer (clé APNs).
  if (!Config.pushPossible || !Platform.isAndroid) return;
  try {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: Config.firebaseApiKey,
        appId: Config.firebaseAppId,
        messagingSenderId: Config.firebaseSenderId,
        projectId: Config.firebaseProjectId,
      ),
    );
    FirebaseMessaging.instance.onRegistered.listen(_surInscription);
    FirebaseMessaging.onMessage.listen((m) {
      // Appli ouverte : Android n'affiche rien de lui-même.
      final n = m.notification;
      if (n == null || !notifCredit.value) return;
      creditRecu.value++;
      afficherCredit(titre: n.title ?? '', texte: n.body ?? '', cle: m.messageId ?? '');
    });
    FirebaseMessaging.onMessageOpenedApp.listen((_) => demanderOuvertureDettes());
    if (await FirebaseMessaging.instance.getInitialMessage() != null) {
      ouvrirMesDettes.value = true;
    }
    langue.addListener(_renvoyer);
    _pret = true;
    // Déconnexion faite sans réseau la dernière fois : on la termine.
    if (utilisateurId == null) unawaited(_desinscrire());
  } catch (e) {
    debugPrint('Push indisponible : $e');
  }
}

/// À appeler une fois connecté, puis au retour dans l'appli : l'autorisation
/// a pu changer dans les réglages du téléphone. Aussi après un changement de
/// [notifCredit]. Sans autorisation, ou si le client a coupé, le téléphone n'est
/// pas inscrit.
Future<void> inscrireTelephone() async {
  if (!_pret || utilisateurId == null) return;
  try {
    await _envoyerChoix();
    if (!await _voulues()) {
      await _oublierSurServeur();
      return;
    }
    await FirebaseMessaging.instance.register();
    await _renvoyer();
  } catch (e) {
    debugPrint('Inscription push : $e');
  }
}

/// À la déconnexion, avant de fermer la session.
Future<void> oublierTelephone() async {
  if (!_pret) return;
  await _oublierSurServeur();
  await _desinscrire();
}

/// Dit au serveur si le client veut être prévenu : s'il a coupé, le boutiquier
/// ne se voit pas proposer WhatsApp à la place. Un échec est réessayé au retour
/// dans l'appli.
Future<void> _envoyerChoix() async {
  final choix = '$utilisateurId|${notifCredit.value}';
  if (choix == _dernierChoix) return;
  try {
    await supabase.rpc('regler_notifications', params: {'p_actives': notifCredit.value});
    _dernierChoix = choix;
  } catch (e) {
    debugPrint('regler_notifications : $e');
  }
}

Future<void> _surInscription(String fid) async {
  await (await SharedPreferences.getInstance()).setString(_cleFid, fid);
  if (utilisateurId == null) return;
  await _renvoyer();
}

/// Envoie au serveur l'identifiant et la langue, seulement s'ils ont changé.
Future<void> _renvoyer() async {
  final uid = utilisateurId;
  final fid = (await SharedPreferences.getInstance()).getString(_cleFid);
  if (uid == null || fid == null) return;
  final envoi = '$uid|$fid|${langue.value}';
  if (envoi == _dernierEnvoi) return;
  try {
    if (!await _voulues()) return;
    await supabase.rpc('enregistrer_appareil', params: {'p_fid': fid, 'p_langue': langue.value});
    _dernierEnvoi = envoi;
  } catch (e) {
    debugPrint('enregistrer_appareil : $e');
  }
}

Future<void> _oublierSurServeur() async {
  _dernierEnvoi = null;
  final fid = (await SharedPreferences.getInstance()).getString(_cleFid);
  if (fid == null) return;
  try {
    await supabase
        .rpc('oublier_appareil', params: {'p_fid': fid})
        .timeout(const Duration(seconds: 5));
  } catch (e) {
    debugPrint('oublier_appareil : $e');
  }
}

Future<void> _desinscrire() async {
  final p = await SharedPreferences.getInstance();
  if (p.getString(_cleFid) == null) return;
  try {
    await FirebaseMessaging.instance.unregister().timeout(const Duration(seconds: 5));
    await p.remove(_cleFid);
  } catch (e) {
    debugPrint('Désinscription push : $e');
  }
}

/// La notification a été touchée. Si l'appli revient de l'arrière-plan, on
/// attend [livrerOuverture] : le code PIN doit passer avant.
void demanderOuvertureDettes() {
  _aOuvrir = true;
  if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) livrerOuverture();
}

/// Appelée au retour dans l'appli, une fois le verrouillage décidé.
void livrerOuverture() {
  if (!_aOuvrir) return;
  _aOuvrir = false;
  ouvrirMesDettes.value = true;
}

/// Le client d'une fiche recevra-t-il la notification ?
enum NotifClient {
  prevenu,

  /// Il a coupé les notifications dans Carnet : ne pas insister sur WhatsApp.
  refuse,

  /// Pas de compte Carnet, notifications bloquées par son téléphone, ou hors ligne.
  inconnu,
}

Future<NotifClient> notifClient(String clientId) async {
  if (!db.currentStatus.connected) return NotifClient.inconnu;
  try {
    final r = await supabase
        .rpc('notif_client', params: {'p_client': clientId})
        .timeout(const Duration(seconds: 3));
    return NotifClient.values.asNameMap()[r] ?? NotifClient.inconnu;
  } catch (e) {
    debugPrint('notif_client : $e');
    return NotifClient.inconnu;
  }
}
