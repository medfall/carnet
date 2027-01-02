import 'package:carnet_credit/apprentissage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<String> proposer(Map<String, String> valides, String entendu) =>
      Apprentissage([for (final e in valides.entries) (entendu: e.key, valide: e.value)])
          .proposer(entendu);

  test('sans rien avoir appris : les propositions habituelles', () {
    expect(proposer({}, 'بارك ولسالك'), ['امبارك ولد السالك']);
    expect(proposer({}, 'محمد علي'), isEmpty);
  });

  test('le même nom mal écrit est proposé corrigé', () {
    expect(proposer({'سعيدو': 'اسعيد'}, 'سعيدو'), ['اسعيد']);
  });

  test('un morceau corrigé sert dans un nom nouveau', () {
    final appris = {'محمد ولبراهيما': 'محمد ولد ابراهيم', 'شيخ ولد علي': 'الشيخ ولد علي'};
    expect(proposer(appris, 'سيدي ولبراهيما').first, 'سيدي ولد ابراهيم');
    expect(proposer(appris, 'شيخ ولد محمد').first, 'الشيخ ولد محمد');
  });

  test('mots en trop à la fin : retirés la fois suivante', () {
    final appris = {'محمد ولد سيدي سجلا': 'محمد ولد سيدي'};
    expect(proposer(appris, 'مريم منت احمد سجلا'), ['مريم منت احمد']);
  });

  test('raccourcir un nom n\'apprend pas à enlever le père', () {
    expect(proposer({'محمد ولد سالم': 'محمد'}, 'احمد ولد سالم'), isEmpty);
  });

  test('un nom gardé tel quel n\'est plus remis en question', () {
    expect(proposer({}, 'خديجه بنت بلال'), isNotEmpty);
    expect(proposer({'خديجه بنت بلال': 'خديجه بنت بلال'}, 'خديجه بنت بلال'), isEmpty);
  });

  test('une correction démentie ensuite n\'est plus proposée', () {
    expect(proposer({'احمد سالم': 'محمد سالم'}, 'احمد فال'), ['محمد فال']);
    expect(
        proposer({'احمد سالم': 'محمد سالم', 'احمد سيدي': 'احمد سيدي'}, 'احمد فال'), isEmpty);
  });

  test('un tout autre nom tapé à la place n\'apprend rien', () {
    expect(proposer({'محمد علي': 'فاطمة'}, 'محمد علي'), isEmpty);
    expect(proposer({'Moussa Ba': 'Khadija Sow'}, 'Moussa Ba'), isEmpty);
  });

  test('deux clients entendus pareil : les deux noms, le plus récent d\'abord', () {
    final a = Apprentissage([
      (entendu: 'سعيدو', valide: 'اسعيد'),
      (entendu: 'سعيدو', valide: 'سعيد'),
    ]);
    expect(a.proposer('سعيدو'), ['سعيد', 'اسعيد']);
  });

  test('client déjà dans Carnet, presque pareil : proposé', () {
    final a = Apprentissage(const [], clients: ['Mohamed Vall', 'Ahmed Salem', 'Ahmed Sidi']);
    expect(a.proposer('Mohamed Fall'), ['Mohamed Vall']);
    expect(a.proposer('Mohamed Vall'), isEmpty);
    // Deux vrais noms qui se ressemblent : ce n'est pas une faute.
    expect(a.proposer('Mohamed Salem'), isEmpty);
    expect(a.proposer('Khadija Ba'), isEmpty);
  });

  test('aussi en français', () {
    expect(proposer({'Chère Brahim': 'Cheikh Brahim'}, 'Chère Sidi'), ['Cheikh Sidi']);
  });
}
