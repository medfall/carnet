import 'package:flutter/material.dart';

import '../db/database.dart';
import '../format.dart';
import '../i18n.dart';
import '../push.dart';
import '../reglages.dart';

/// Un crédit ou un paiement qui vient d'être noté.
typedef OperationNotee = ({
  String id,
  String type, // 'credit' ou 'paiement'
  int montant,
  String saisiLe,
  String description,
});

/// Après un crédit ou un paiement : redit le montant et le nom, avec « Annuler »
/// pour corriger tout de suite une erreur ([onAnnuler] null : l'assistant n'a pas
/// le droit d'annuler).
///
/// Après un crédit, [etatNotif] dit si le client sera prévenu par Carnet. Sinon on
/// propose de lui écrire sur WhatsApp, sauf si le boutiquier a coupé
/// [proposerWhatsapp] ou si le client a coupé ses notifications. Le message est
/// prêt, le boutiquier l'envoie lui-même. Null : rien à proposer (paiement, ou
/// client sans numéro).
void annoncerOperation(
  ScaffoldMessengerState messager, {
  required String type,
  required int montant,
  required String clientNom,
  Future<void> Function()? onAnnuler,
  Future<NotifClient> Function()? etatNotif,
  VoidCallback? onWhatsapp,
}) {
  String texte(String cle) =>
      t(cle).replaceAll('{montant}', mru(montant)).replaceAll('{nom}', clientNom);
  // Le message s'affiche sans attendre la réponse du serveur, qui peut être lente.
  final etat = etatNotif?.call();
  messager.clearSnackBars();
  messager.showSnackBar(SnackBar(
    persist: false,
    duration: Duration(seconds: onAnnuler == null && etat == null ? 4 : 10),
    padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 8, 6),
    content: FutureBuilder<NotifClient>(
      future: etat,
      builder: (context, snap) {
        final whatsapp =
            snap.data == NotifClient.inconnu && proposerWhatsapp.value && onWhatsapp != null;
        final style = TextButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.inversePrimary,
        );
        const gros = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(texte('${type}_note'), style: const TextStyle(fontSize: 16)),
            if (snap.data == NotifClient.prevenu)
              Text(texte('client_prevenu'), style: const TextStyle(fontSize: 14)),
            if (onAnnuler != null || whatsapp)
              // « Annuler » reste à sa place quand WhatsApp apparaît à côté.
              Wrap(
                children: [
                  if (onAnnuler != null)
                    TextButton(
                      style: style,
                      onPressed: () async {
                        messager.clearSnackBars();
                        await onAnnuler();
                        if (!messager.mounted) return;
                        messager.showSnackBar(
                            SnackBar(content: Text(texte('${type}_annule'))));
                      },
                      child: Text(t('annuler'), style: gros),
                    ),
                  if (whatsapp)
                    TextButton(
                      style: style,
                      onPressed: () {
                        messager.hideCurrentSnackBar();
                        onWhatsapp();
                      },
                      child: Text(t('prevenir_whatsapp'), style: gros),
                    ),
                ],
              )
            else
              const SizedBox(height: 8),
          ],
        );
      },
    ),
  ));
}

/// Ajoute une ligne d'annulation pour chaque opération (rien n'est jamais effacé).
/// Celles déjà annulées sont laissées : le serveur refuserait une seconde annulation.
Future<void> annulerOperations(
  List<({String id, int montant})> operations, {
  required String boutiqueId,
  required String clientId,
}) =>
    db.writeTransaction((tx) async {
      for (final op in operations) {
        final deja = await tx
            .getAll('SELECT id FROM operations WHERE annule_operation_id = ?', [op.id]);
        if (deja.isNotEmpty) continue;
        await tx.execute(
          'INSERT INTO operations (id, boutique_id, client_id, type, montant_mru, saisi_par, saisi_le, annule_operation_id) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          [
            nouvelId(),
            boutiqueId,
            clientId,
            'annulation',
            op.montant,
            utilisateurId,
            maintenant(),
            op.id,
          ],
        );
      }
    });
