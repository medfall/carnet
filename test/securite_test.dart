import 'package:carnet_credit/securite.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('la clé de la base est créée une fois puis réutilisée', () async {
    expect(await cleExiste(), isFalse);
    final cle = await cleDeChiffrement();
    expect(cle.length, greaterThanOrEqualTo(40));
    expect(await cleExiste(), isTrue);
    expect(await cleDeChiffrement(), cle);
  });

  test('le bon code PIN déverrouille', () async {
    expect(await pinDefini(), isFalse);
    await definirPin('2580');
    expect(await pinDefini(), isTrue);
    expect(await verifierPin('2580'), isNull);
  });

  test('les essais restants diminuent, et le bon code remet le compteur à zéro', () async {
    await definirPin('1234');
    expect(await verifierPin('0000'), essaisPinMax - 1);
    expect(await verifierPin('1111'), essaisPinMax - 2);
    expect(await verifierPin('1234'), isNull);
    expect(await verifierPin('9999'), essaisPinMax - 1);
  });

  test('après le nombre maximum d\'erreurs, il ne reste aucun essai', () async {
    await definirPin('1234');
    int? restants;
    for (var i = 0; i < essaisPinMax; i++) {
      restants = await verifierPin('0000');
    }
    expect(restants, 0);
  });

  test('effacerPin oublie le code mais garde la clé de la base', () async {
    final cle = await cleDeChiffrement();
    await definirPin('1234');
    await effacerPin();
    expect(await pinDefini(), isFalse);
    expect(await cleDeChiffrement(), cle);
  });
}
