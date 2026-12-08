import 'package:carnet_credit/reglages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  bool r(int solde, int? jours, int? rappel, [int seuil = 30]) =>
      aRelancer(solde: solde, joursSansPaiement: jours, joursDepuisRappel: rappel, seuil: seuil);

  test('client qui doit et n\'a rien payé depuis le seuil : à relancer', () {
    expect(r(5000, 30, null), isTrue);
    expect(r(5000, 45, null), isTrue);
  });

  test('pas avant le seuil, ni sans dette', () {
    expect(r(5000, 29, null), isFalse);
    expect(r(0, 90, null), isFalse);
    expect(r(-200, 90, null), isFalse);
    expect(r(5000, null, null), isFalse);
  });

  test('le seuil choisi est respecté', () {
    expect(r(5000, 20, null, 15), isTrue);
    expect(r(5000, 45, null, 60), isFalse);
  });

  test('un client relancé il y a moins de 7 jours n\'est pas recompté', () {
    expect(r(5000, 40, 3), isFalse);
    expect(r(5000, 40, delaiEntreRelances), isTrue);
  });
}
