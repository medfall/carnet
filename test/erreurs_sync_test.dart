import 'dart:convert';

import 'package:carnet_credit/format.dart';
import 'package:carnet_credit/widgets/erreurs_sync.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('crédit refusé : montant, client et description restent lisibles', () {
    final ligne = {
      'table_nom': 'operations',
      'type_op': 'put',
      'client_nom': 'Ahmed',
      'code': '42501',
      'donnees': jsonEncode({'type': 'credit', 'montant_mru': 12500, 'description': 'riz'}),
    };
    final texte = descriptionErreur(ligne);
    expect(texte, contains(mru(12500)));
    expect(texte, contains('Ahmed'));
    expect(texte, contains('riz'));
    expect(raisonErreur(ligne), isNot('42501'));
  });

  test('archivage refusé par le serveur : on montre son message', () {
    final ligne = {
      'table_nom': 'clients',
      'type_op': 'patch',
      'client_nom': 'Fatima',
      'code': 'P0001',
      'message': 'Archivage refusé : le solde de ce client n\'est pas à zéro (500 MRU).',
      'donnees': jsonEncode({'archive': 1, 'modifie_le': '2026-12-09T10:00:00Z'}),
    };
    expect(descriptionErreur(ligne), contains('Fatima'));
    expect(raisonErreur(ligne), contains('(5 000 MRO)'));
  });

  test('données illisibles : pas de plantage', () {
    expect(descriptionErreur({'table_nom': 'operations', 'donnees': '{oups'}), contains('?'));
  });

  test('limite de formule atteinte : raison traduite', () {
    final ligne = {
      'table_nom': 'clients',
      'type_op': 'put',
      'code': 'P0001',
      'message': 'Limite de 30 clients atteinte pour la formule Gratuit. Passez à Pro pour en ajouter.',
    };
    expect(raisonErreur(ligne), isNot(contains('P0001')));
    expect(raisonErreur(ligne), isNot(startsWith('Limite de 30')));
  });
}
