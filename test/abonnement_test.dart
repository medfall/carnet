import 'package:carnet_credit/abonnement.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final maintenant = DateTime.utc(2027, 1, 10, 12);

  Droits droits(String? formule, DateTime? fin, {List<Map> formules = const []}) =>
      calculerDroits(
        abonnement: formule == null
            ? null
            : {'formule': formule, 'expire_le': fin?.toIso8601String(), 'sms_restants': 4},
        lignesFormules: formules,
        maintenant: maintenant,
      );

  test('sans abonnement synchronisé : Gratuit, 30 clients, 1 téléphone', () {
    final d = droits(null, null);
    expect(d.etat, EtatAbonnement.gratuit);
    expect(d.formule.id, 'gratuit');
    expect(d.peutAjouterClient(29), isTrue);
    expect(d.peutAjouterClient(30), isFalse);
    expect(d.peutAjouterTelephone(1), isFalse);
    expect(d.smsRestants, 0);
  });

  test('Pro valable : clients illimités, 2 téléphones', () {
    final d = droits('pro', maintenant.add(const Duration(days: 20)));
    expect(d.etat, EtatAbonnement.actif);
    expect(d.formule.id, 'pro');
    expect(d.peutAjouterClient(5000), isTrue);
    expect(d.peutAjouterTelephone(1), isTrue);
    expect(d.peutAjouterTelephone(2), isFalse);
    expect(d.joursRestants(maintenant), 20);
    expect(d.smsRestants, 4);
  });

  test('délai de grâce de 7 jours après la fin', () {
    final d = droits('pro', maintenant.subtract(const Duration(days: 3)));
    expect(d.etat, EtatAbonnement.grace);
    expect(d.formule.id, 'pro');
    expect(d.joursGrace(maintenant), 4);
  });

  test('après le délai de grâce : retour à Gratuit, la formule payée est gardée pour l\'affichage', () {
    final d = droits('commercant', maintenant.subtract(const Duration(days: 8)));
    expect(d.etat, EtatAbonnement.expire);
    expect(d.formule.id, 'gratuit');
    expect(d.formulePayee, 'commercant');
    expect(d.peutAjouterClient(30), isFalse);
  });

  test('formule offerte sans date de fin', () {
    final d = droits('pro', null);
    expect(d.etat, EtatAbonnement.actif);
    expect(d.joursRestants(maintenant), isNull);
  });

  test('les valeurs synchronisées remplacent celles par défaut', () {
    final d = droits(null, null, formules: [
      {'id': 'gratuit', 'ordre': 0, 'max_clients': 50, 'max_telephones': 1,
       'rappels_auto_mois': 0, 'export_pdf': 0, 'multi_boutiques': 0},
    ]);
    expect(d.peutAjouterClient(49), isTrue);
    expect(d.formules.map((f) => f.id), ['gratuit', 'pro', 'commercant']);
  });

  test('formule inconnue : traitée comme Gratuit', () {
    expect(droits('or', maintenant.add(const Duration(days: 5))).formule.id, 'gratuit');
  });

  group('lancement gratuit', () {
    Droits avec(Map parametres, {String? formule}) => calculerDroits(
          abonnement: formule == null ? null : {'formule': formule, 'expire_le': null},
          lignesFormules: const [],
          parametres: parametres,
          maintenant: maintenant,
        );

    test('actif : plus de limite de clients, 5 téléphones', () {
      final d = avec({'lancement_gratuit': 1, 'fin_lancement': null});
      expect(d.lancement, isTrue);
      expect(d.peutAjouterClient(1000), isTrue);
      expect(d.peutAjouterTelephone(4), isTrue);
      expect(d.peutAjouterTelephone(5), isFalse);
      expect(d.etat, EtatAbonnement.gratuit);
    });

    test('coupé, ou date de fin passée : limites normales', () {
      expect(avec({'lancement_gratuit': 0}).peutAjouterClient(30), isFalse);
      final fini = avec({
        'lancement_gratuit': 1,
        'fin_lancement': maintenant.subtract(const Duration(days: 1)).toIso8601String(),
      });
      expect(fini.lancement, isFalse);
      expect(fini.peutAjouterClient(30), isFalse);
    });

    test('date de fin à venir : encore actif', () {
      final d = avec({
        'lancement_gratuit': 1,
        'fin_lancement': maintenant.add(const Duration(days: 30)).toIso8601String(),
      });
      expect(d.lancement, isTrue);
      expect(d.finLancement, isNotNull);
    });
  });

  test('le code est normalisé comme sur le serveur', () {
    expect(normaliserCode(' abcde-23 fgh '), 'ABCDE23FGH');
  });

  test('réponse du serveur', () {
    final r = ResultatCode.depuisJson({
      'ok': true, 'type': 'formule', 'formule': 'pro',
      'expire_le': '2027-02-09T22:00:00+00:00', 'sms_ajoutes': null,
    });
    expect(r.ok, isTrue);
    expect(r.expireLe!.toUtc().month, 2);
    expect(ResultatCode.depuisJson({'ok': false, 'raison': 'trop_essais'}).raison, 'trop_essais');
    expect(ResultatCode.depuisJson(null).raison, 'reseau');
  });
}
