import 'package:carnet_credit/presence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('un signal tout de suite, puis toutes les 4 minutes, rien après l\'arrêt',
      (tester) async {
    var n = 0;
    final p = Presence(() async => n++);
    p.demarrer();
    p.demarrer();
    expect(n, 1);
    await tester.pump(Presence.periode);
    expect(n, 2);
    p.arreter();
    await tester.pump(Presence.periode * 3);
    expect(n, 2);
    p.demarrer();
    expect(n, 3);
    p.arreter();
  });

  testWidgets('sans réseau, on réessaie au signal suivant', (tester) async {
    var n = 0;
    final p = Presence(() async {
      n++;
      throw Exception('hors ligne');
    });
    p.demarrer();
    await tester.pump(Presence.periode);
    expect(n, 2);
    p.arreter();
  });
}
