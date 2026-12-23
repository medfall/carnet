import 'package:carnet_credit/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('montants en MRU', () {
    expect(mru(0), '0 MRU');
    expect(mru(950), '950 MRU');
    expect(mru(12500), '12 500 MRU');
    expect(mru(-1000000), '-1 000 000 MRU');
  });

  test('numéros mauritaniens', () {
    expect(normaliserTelephone('22 12 34 56'), '22222123456');
    expect(normaliserTelephone('+222 46 12 34 56'), '22246123456');
    expect(normaliserTelephone('00222 36123456'), '22236123456');
    expect(normaliserTelephone('12345678'), isNull);
    expect(normaliserTelephone('1234'), isNull);
  });

  test('numéros de connexion : Mauritanie par défaut, autres pays avec indicatif', () {
    expect(normaliserTelephoneConnexion('22 12 34 56'), '22222123456');
    expect(normaliserTelephoneConnexion('+222 46 12 34 56'), '22246123456');
    expect(normaliserTelephoneConnexion('+33 6 12 34 56 78'), '33612345678');
    expect(normaliserTelephoneConnexion('0033 612345678'), '33612345678');
    expect(normaliserTelephoneConnexion('+221 77 123 45 67'), '221771234567');
    expect(normaliserTelephoneConnexion('+222 12345678'), isNull);
    expect(normaliserTelephoneConnexion('+33 0612'), isNull);
    expect(normaliserTelephoneConnexion('06 12 34 56 78'), isNull);
  });

  test('affichage du téléphone', () {
    expect(afficherTelephone('22246123456'), '+222 46 12 34 56');
    expect(afficherTelephone('33612345678'), '+33612345678');
    expect(afficherTelephone(null), '');
  });
}
