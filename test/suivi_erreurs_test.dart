import 'package:carnet_credit/suivi_erreurs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

void main() {
  test('les numéros de téléphone et montants sont masqués', () {
    expect(masquer('Envoi refusé pour +22236123456 : 12500 MRU'), 'Envoi refusé pour +# : # MRU');
    expect(masquer('Key (telephone)=(Ahmed 2223) already exists'), 'Key (telephone)=(…) already exists');
    expect(masquer(null), isNull);
  });

  test('un rapport ne garde ni utilisateur ni données de client', () {
    final e = SentryEvent(
      user: SentryUser(id: 'abc', ipAddress: '1.2.3.4'),
      message: SentryMessage('solde 4500 MRU', params: ['4500']),
      exceptions: [SentryException(type: 'PostgrestException', value: 'tel 22236123456')],
    );
    final propre = nettoyerEvenement(e, Hint())!;
    expect(propre.user, isNull);
    expect(propre.message!.formatted, 'solde # MRU');
    expect(propre.message!.params, isNull);
    expect(propre.exceptions!.single.value, 'tel #');
  });

  test('les debugPrint ne partent pas dans le fil d\'Ariane', () {
    expect(nettoyerFilAriane(Breadcrumb.console(message: 'verifyOTP : 22236123456'), Hint()), isNull);
    final b = nettoyerFilAriane(Breadcrumb(message: 'ouvert', data: {'url': '/clients?telephone=eq.22236123456', 'n': 3}), Hint())!;
    expect(b.data, {'url': '/clients?telephone=eq.#', 'n': 3});
  });

  test('sans DSN, un envoi refusé ne part pas et ne plante pas', () {
    signalerEnvoiRefuse(table: 'operations', typeOp: 'put', code: '42501', message: 'refus 12500');
  });

  test('sans DSN, un envoi refusé ne part pas et ne plante pas', () {
    signalerEnvoiRefuse(table: 'operations', typeOp: 'put', code: '42501', message: 'refus 12500');
  });
}
