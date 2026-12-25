import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Choix proposés pour le seuil de retard, en jours.
const seuilsPossibles = [15, 30, 60];

/// Un client déjà relancé depuis moins de ce délai n'est pas recompté.
const delaiEntreRelances = 7;

/// Nombre de jours sans paiement après lequel un client est « en retard ».
final seuilRetard = ValueNotifier<int>(30);

/// Rappel quotidien au boutiquier : activé, et à quelle heure.
final rappelActif = ValueNotifier<bool>(true);
final rappelHeure = ValueNotifier<int>(9);
final rappelMinute = ValueNotifier<int>(0);

/// Boutiquier : proposer WhatsApp après un crédit, si le client n'est pas
/// prévenu par Carnet.
final proposerWhatsapp = ValueNotifier<bool>(true);

/// Client : être prévenu quand un boutiquier note un crédit sur son numéro.
final notifCredit = ValueNotifier<bool>(true);

Future<void> chargerReglages() async {
  final p = await SharedPreferences.getInstance();
  final seuil = p.getInt('seuil_retard') ?? 30;
  seuilRetard.value = seuilsPossibles.contains(seuil) ? seuil : 30;
  rappelActif.value = p.getBool('rappel_actif') ?? true;
  rappelHeure.value = p.getInt('rappel_heure') ?? 9;
  rappelMinute.value = p.getInt('rappel_minute') ?? 0;
  proposerWhatsapp.value = p.getBool('proposer_whatsapp') ?? true;
  notifCredit.value = p.getBool('notif_credit') ?? true;
}

Future<void> changerSeuil(int jours) async {
  seuilRetard.value = jours;
  await (await SharedPreferences.getInstance()).setInt('seuil_retard', jours);
}

Future<void> changerRappelActif(bool actif) async {
  rappelActif.value = actif;
  await (await SharedPreferences.getInstance()).setBool('rappel_actif', actif);
}

Future<void> changerProposerWhatsapp(bool actif) async {
  proposerWhatsapp.value = actif;
  await (await SharedPreferences.getInstance()).setBool('proposer_whatsapp', actif);
}

Future<void> changerNotifCredit(bool actif) async {
  notifCredit.value = actif;
  await (await SharedPreferences.getInstance()).setBool('notif_credit', actif);
}

Future<void> changerHeureRappel(int heure, int minute) async {
  rappelHeure.value = heure;
  rappelMinute.value = minute;
  final p = await SharedPreferences.getInstance();
  await p.setInt('rappel_heure', heure);
  await p.setInt('rappel_minute', minute);
}

/// Vrai si le client doit être relancé : il doit de l'argent, n'a rien payé
/// depuis le seuil choisi, et n'a pas reçu de rappel ces 7 derniers jours.
bool aRelancer({
  required int solde,
  required int? joursSansPaiement,
  required int? joursDepuisRappel,
  required int seuil,
}) {
  if (solde <= 0 || joursSansPaiement == null || joursSansPaiement < seuil) return false;
  return joursDepuisRappel == null || joursDepuisRappel >= delaiEntreRelances;
}
