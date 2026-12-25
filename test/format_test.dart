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

  test('numéros internationaux : Mauritanie par défaut, autres pays avec indicatif', () {
    expect(normaliserTelephoneInternational('22 12 34 56'), '22222123456');
    expect(normaliserTelephoneInternational('+222 46 12 34 56'), '22246123456');
    expect(normaliserTelephoneInternational('+33 6 12 34 56 78'), '33612345678');
    expect(normaliserTelephoneInternational('0033 612345678'), '33612345678');
    expect(normaliserTelephoneInternational('+221 77 123 45 67'), '221771234567');
    expect(normaliserTelephoneInternational('+222 12345678'), isNull);
    expect(normaliserTelephoneInternational('+33 0612'), isNull);
    expect(normaliserTelephoneInternational('06 12 34 56 78'), isNull);
  });

  test('0 local tapé après l\'indicatif', () {
    expect(normaliserTelephoneInternational('+33 06 12 34 56 78'), '33612345678');
    expect(normaliserTelephoneInternational('+33 (0)6 12 34 56 78'), '33612345678');
    expect(normaliserTelephoneInternational('+212 0612345678'), '212612345678');
    // Ici le 0 fait partie du numéro.
    expect(normaliserTelephoneInternational('+225 07 12 34 56 78'), '2250712345678');
    expect(normaliserTelephoneInternational('+39 06 1234 5678'), '390612345678');
  });

  test('modifier une fiche redonne le même numéro', () {
    expect(telephoneAModifier('22246123456'), '46123456');
    expect(telephoneAModifier('33612345678'), '+33612345678');
    expect(telephoneAModifier(null), '');
    for (final tel in ['22246123456', '33612345678', '2250712345678']) {
      expect(normaliserTelephoneInternational(telephoneAModifier(tel)), tel);
    }
  });

  test('recherche par numéro', () {
    for (final r in ['+33 6 12', '0033612', '06 12', '345678']) {
      expect(telephoneCorrespond('33612345678', r), isTrue, reason: r);
    }
    expect(telephoneCorrespond('22246123456', '46 12'), isTrue);
    expect(telephoneCorrespond('22246123456', '+33'), isFalse);
    expect(telephoneCorrespond('22246123456', 'ahmed'), isFalse);
    expect(telephoneCorrespond('22246123456', '+'), isFalse);
    expect(telephoneCorrespond(null, '46'), isFalse);
  });

  test('affichage du téléphone', () {
    expect(afficherTelephone('22246123456'), '+222 46 12 34 56');
    expect(afficherTelephone('33612345678'), '+33612345678');
    expect(afficherTelephone(null), '');
  });
}
