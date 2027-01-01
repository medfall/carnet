import 'package:flutter/material.dart';

import '../format.dart';
import '../i18n.dart';
import '../push.dart';
import '../reglages.dart';

/// Un crédit qui vient d'être noté.
typedef CreditNote = ({int montant, String saisiLe, String description});

/// Après un crédit : dit que le client sera prévenu par Carnet, ou propose de
/// lui écrire sur WhatsApp (sauf si le boutiquier a coupé
/// [proposerWhatsapp], ou si le client a coupé ses notifications). Le message est prêt, le boutiquier l'envoie lui-même.
Future<void> proposerDePrevenir(
  ScaffoldMessengerState messager, {
  required CreditNote credit,
  required String clientNom,
  required String boutiqueNom,
  required Future<NotifClient> Function() etatNotif,
  required void Function(String texte) ouvrirWhatsapp,
}) async {
  final etat = await etatNotif();
  if (!messager.mounted || etat == NotifClient.refuse) return;
  final parCarnet = etat == NotifClient.prevenu;
  if (!parCarnet && !proposerWhatsapp.value) return;
  messager.hideCurrentSnackBar();
  messager.showSnackBar(SnackBar(
    persist: false,
    duration: Duration(seconds: parCarnet ? 4 : 10),
    content: Text(t(parCarnet ? 'client_prevenu' : 'credit_note').replaceAll('{nom}', clientNom)),
    action: parCarnet
        ? null
        : SnackBarAction(
            label: t('prevenir_whatsapp'),
            onPressed: () => ouvrirWhatsapp(messageCredit(
              langueMessage: langue.value,
              client: clientNom,
              boutique: boutiqueNom,
              montant: deuxMonnaies(credit.montant),
              date: dateNotee(credit.saisiLe),
              description: credit.description,
            )),
          ),
  ));
}
