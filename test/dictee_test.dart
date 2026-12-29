import 'dart:convert';

import 'package:carnet_credit/cahier.dart';
import 'package:carnet_credit/dictee.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:speech_to_text_platform_interface/speech_to_text_platform_interface.dart';

/// Le service vocal d'un téléphone Android, joué par le test.
class _Telephone extends SpeechToTextPlatform {
  int ecoutes = 0;
  bool micro = false;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<bool> initialize({debugLogging = false, List<SpeechConfigOption>? options}) async => true;

  @override
  Future<bool> listen(
      {String? localeId,
      partialResults = true,
      onDevice = false,
      int listenMode = 0,
      sampleRate = 0,
      SpeechListenOptions? options}) async {
    if (micro) return false;
    micro = true;
    ecoutes++;
    onStatus?.call('listening');
    return true;
  }

  void _fermer() {
    if (!micro) return;
    micro = false;
    onStatus?.call('notListening');
    onStatus?.call('doneNoResult');
  }

  @override
  Future<void> stop() async => _fermer();

  @override
  Future<void> cancel() async => _fermer();

  void entendre(String texte, {bool fini = true}) => onTextRecognition?.call(jsonEncode({
        'resultType': fini ? 2 : 0,
        'alternates': [
          {'recognizedWords': texte, 'confidence': 0.9},
        ],
      }));

  void erreur(String code) {
    onError?.call(jsonEncode({'errorMsg': code, 'permanent': true}));
    _fermer();
  }
}

void main() {
  final tel = _Telephone();
  // Une seule pour toute l'appli : le greffon garde les premières fonctions reçues.
  final dictee = DicteeTelephone();
  late List<String> finis;
  late List<ErreurDictee?> fins;

  setUp(() {
    SpeechToTextPlatform.instance = tel;
    tel
      ..ecoutes = 0
      ..micro = false;
    finis = [];
    fins = [];
  });

  Future<void> ecouter(WidgetTester tester) async {
    await dictee.ecouter(
      langue: 'fr',
      onTexte: (t, fini) => fini ? finis.add(t.first) : null,
      complet: (t) => analyserDictee(t.first).montant != null,
      onFin: fins.add,
    );
    await tester.pump();
  }

  const relance = Duration(milliseconds: 150);

  testWidgets('coupé par le téléphone au milieu : la suite est écoutée', (tester) async {
    await ecouter(tester);
    tel.entendre('Ahmed');
    await tester.pump(relance);
    expect(tel.ecoutes, 2);
    expect(fins, isEmpty);
    await tester.pump(const Duration(seconds: 3));
    tel.entendre('trois mille', fini: false);
    // Il parle encore : pas de fin, même longtemps après le premier morceau.
    await tester.pump(const Duration(seconds: 6));
    expect(fins, isEmpty);
    tel.entendre('trois mille cinq cents');
    await tester.pump(const Duration(seconds: 3));
    expect(finis, ['Ahmed trois mille cinq cents']);
    expect(fins, [null]);
    expect(tel.micro, isFalse);
  });

  testWidgets('phrase complète : fin après un court silence', (tester) async {
    await ecouter(tester);
    tel.entendre('Ahmed 3500');
    await tester.pump(const Duration(seconds: 2));
    expect(fins, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(finis, ['Ahmed 3500']);
    expect(fins, [null]);
  });

  testWidgets('silence signalé comme une erreur : le texte est gardé', (tester) async {
    await ecouter(tester);
    tel.entendre('Ahmed');
    await tester.pump(relance);
    tel.erreur('error_speech_timeout');
    await tester.pump(const Duration(seconds: 6));
    expect(finis, ['Ahmed']);
    expect(fins, [null]);
  });

  testWidgets('arrêté par l\'utilisateur : fin tout de suite', (tester) async {
    await ecouter(tester);
    tel.entendre('Ahmed 3500');
    await tester.pump(relance);
    await dictee.terminer();
    expect(finis, ['Ahmed 3500']);
    expect(fins, [null]);
    expect(tel.micro, isFalse);
  });

  testWidgets('arrêté pendant qu\'il parle : le texte provisoire est gardé', (tester) async {
    await ecouter(tester);
    tel.entendre('Ahmed 35', fini: false);
    await dictee.terminer();
    await tester.pump(const Duration(seconds: 4));
    expect(finis, ['Ahmed 35']);
    expect(fins, [null]);
  });

  testWidgets('rien dit, réseau coupé, abandon', (tester) async {
    await ecouter(tester);
    tel.erreur('error_speech_timeout');
    await tester.pump();
    expect(fins, [ErreurDictee.rien]);

    await ecouter(tester);
    tel.erreur('error_network');
    await tester.pump();
    expect(fins.last, ErreurDictee.reseau);

    await ecouter(tester);
    tel.entendre('Ahmed');
    await dictee.annuler();
    await tester.pump(const Duration(seconds: 10));
    expect(finis, isEmpty);
    expect(fins, hasLength(2));
    expect(tel.micro, isFalse);
  });

  test('morceaux mis bout à bout', () {
    expect(assembler(const [], ['a', 'b']), ['a', 'b']);
    expect(assembler(['Ahmed', 'Hamed'], ['500', '600']), ['Ahmed 500', 'Ahmed 600', 'Hamed 500']);
    expect(assembler(['Ahmed 500'], ['500']), ['Ahmed 500']);
  });
}
