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

  test('affichage du téléphone', () {
    expect(afficherTelephone('22246123456'), '+222 46 12 34 56');
    expect(afficherTelephone(null), '');
  });
}
