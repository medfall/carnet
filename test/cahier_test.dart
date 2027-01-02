import 'package:carnet_credit/cahier.dart';
import 'package:carnet_credit/dictee.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void lit(String phrase, String nom, int? montant) => test('« $phrase »', () {
        expect(analyserDictee(phrase), (nom: nom, montant: montant));
      });

  group('en chiffres', () {
    lit('Ahmed 3500', 'Ahmed', 3500);
    lit('Ahmed, 3 500 MRU.', 'Ahmed', 3500);
    lit('Ahmed Vall 3.500 ouguiyas', 'Ahmed Vall', 3500);
    lit('Sidi 1 250 000', 'Sidi', 1250000);
    lit('Fatimetou me doit 800', 'Fatimetou', 800);
    lit('3500 Ahmed', 'Ahmed', 3500);
    lit('El-Hadj 40', 'El-Hadj', 40);
    lit('أحمد ٣٥٠٠ أوقية', 'أحمد', 3500);
  });

  group('en lettres, français', () {
    lit('Ahmed trois mille cinq cents', 'Ahmed', 3500);
    lit('Ahmed mille', 'Ahmed', 1000);
    lit('Ahmed 3 mille 500', 'Ahmed', 3500);
    lit('Awa vingt et un', 'Awa', 21);
    lit('Awa quatre-vingt-dix-sept', 'Awa', 97);
    lit('Awa soixante et onze', 'Awa', 71);
    lit('Awa cent quatre vingts', 'Awa', 180);
    lit('Awa vingt-quatre mille deux cent dix', 'Awa', 24210);
    lit('Awa deux millions trois cent mille', 'Awa', 2300000);
  });

  group('en lettres, arabe', () {
    lit('أحمد ثلاثة آلاف وخمسمئة', 'أحمد', 3500);
    lit('أحمد ثلاثة آلاف و خمسمائة', 'أحمد', 3500);
    lit('محمد ألف', 'محمد', 1000);
    lit('محمد ألفين ومئتين', 'محمد', 2200);
    lit('مريم خمسة وعشرين ألف', 'مريم', 25000);
    lit('مريم مية وخمسين', 'مريم', 150);
    lit('مريم خمسة عشر ألف', 'مريم', 15000);
    lit('مريم 3 آلاف', 'مريم', 3000);
  });

  group('en hassaniya, comme la dictée l\'écrit', () {
    lit('أحمد سالم واللي عليه سجل عليه 5000 وقية.', 'أحمد سالم واللي عليه', 5000);
    lit('فاتمة تابع سجل عليه 4270 وقية.', 'فاتمة تابع', 4270);
    lit('مريم بنت أحمد سالم، سجل عليه 3070 وجية.', 'مريم بنت أحمد سالم', 3070);
    lit('مريم أحمد سالم سجل على 3272', 'مريم أحمد سالم', 3272);
    lit('سيدي محمد ولد علي سجلي 750', 'سيدي محمد ولد علي', 750);
    lit('عبد الله بن محمد سالم اكتبي 3270', 'عبد الله بن محمد سالم', 3270);
    lit('باركوا للسالك سجلي 15000 أوقية', 'باركوا للسالك', 15000);
    lit('خديجة منت بلال سجلها 2000', 'خديجة منت بلال', 2000);
    lit('سجل على أحمد 500', 'أحمد', 500);
    lit('بارك ولسالك تبع ليه 1850', 'بارك ولسالك', 1850);
    lit('فاتمة تبع 500', 'فاتمة تبع', 500);
    lit('أحمد ولد علي سجل عليه ألف وخمسمية', 'أحمد ولد علي', 1500);
    lit('أحمد ولد علي سجل عليه ألف 500', 'أحمد ولد علي', 1500);
    // Un morceau du montant n'est pas compris : à demander, pas 500.
    lit('أحمد ولد علي سجل عليه الفو 500', 'أحمد ولد علي', null);
    lit('أحمد ولد علي سجل عليه لف خمسمية', 'أحمد ولد علي', null);
    lit('أحمد ولد علي سجل عليه على 500', 'أحمد ولد علي', null);
    lit('أحمد ولد علي تبع ليه لف 500', 'أحمد ولد علي', null);
    lit('أحمد ولد علي سجل عليه خمسمية وألف', 'أحمد ولد علي', null);
    lit('أحمد ولد علي سجل عليه خمسمية ألف', 'أحمد ولد علي', 500000);
    lit('أحمد ول محمد سجل عليه 500', 'أحمد ولد محمد', 500);
    lit('أحمد ول عليه سجل عليه 500', 'أحمد ولد عليه', 500);
    lit('احمد سالم ولا عالي سجل عليه 1500', 'احمد سالم ولا عالي', 1500);
    lit('محمد علي 500', 'محمد علي', 500);
    lit('أحمد عليه 500', 'أحمد', 500);
  });

  group('« ouguiya » dit après le montant, « ouguiye » en hassaniya', () {
    for (final o in [
      'أوقية', 'اوقيه', 'أوقيه.', 'وقية', 'وقيه', 'وجية', 'أوجية', 'أوغية', 'وغية', 'أوكية', //
      'أوقيات', 'وقيات', 'أوقيا', 'وقيا', 'أوقيي', 'وقيي', 'الأوقية', 'أواق', //
      'ouguiya', 'ouguiyas', 'ouguiye', 'ougiye', 'ouguiyé', 'ouguia', 'ougiya', 'Ouguiyeh', 'MRU',
    ]) {
      lit('أحمد ولد محمد سجل عليه 1500 $o', 'أحمد ولد محمد', 1500);
      lit('أحمد ولد محمد اكتب عليه ألف وخمسمية $o', 'أحمد ولد محمد', 1500);
      lit('محمد ولد علي سجلي 1500 $o', 'محمد ولد علي', 1500);
      lit('Ahmed 1500 $o', 'Ahmed', 1500);
    }
    // Un autre mot après le montant : le nom reste propre, le montant est demandé.
    lit('أحمد ولد محمد سجل عليه 1500 كلمة', 'أحمد ولد محمد', null);
  });

  test('nom mal écrit par la dictée : une proposition', () {
    expect(nomPropose('أحمد سالم واللي عليه'), 'أحمد سالم ولد اعلي');
    expect(nomPropose('فاتمة تابع'), 'فاطمتا با');
    expect(nomPropose('مريم بنت أحمد سالم'), 'مريم منت أحمد سالم');
    expect(nomPropose('أحمد سالم ولد عليه'), 'أحمد سالم ولد اعلي');
    expect(nomPropose('عبد الله بن محمد سالم'), 'عبد الله ولد محمد سالم');
    expect(nomPropose('باركوا للسالك'), 'امبارك ولد السالك');
    expect(nomPropose('عشت من تحمد'), 'عيشة منت امحمد');
    expect(nomPropose('اتمد بعد'), 'فاطمتا با');
    expect(nomPropose('عبد الله ولد محمد سالم'), isNull);
    expect(nomPropose('محمد علي'), isNull);
    expect(nomPropose('احمد سالم ولا عالي'), 'احمد سالم ولد اعلي');
    expect(nomPropose('خديجه بنت بلال'), 'خديجة منت بلال');
    expect(nomPropose('خديجة منت بلال'), isNull);
    expect(nomPropose('مبارك ولد السالك'), 'امبارك ولد السالك');
    expect(nomPropose('فاطمه من سيدي'), 'فاطمه منت سيدي');
    expect(nomPropose('مسابا'), 'موسى با');
    expect(nomPropose('شيخ ولد ابراهيم'), isNull);
    expect(nomPropose('محمد ول السالك'), 'محمد ولد السالك');
    expect(nomPropose('محمد ولاحمد'), 'محمد ولد احمد');
    expect(nomPropose('محمد وليد'), isNull);
    expect(nomPropose('احمد سالم والعالي'), 'احمد سالم ولد اعلي');
    expect(nomPropose('علي والمختار'), 'اعلي ولد المختار');
    expect(nomPropose('بارك ولسالك'), 'امبارك ولد السالك');
    expect(nomPropose('محمد والسالك'), 'محمد ولد السالك');
    expect(nomPropose('محمد ولد علي'), isNull);
    expect(nomPropose('علي'), isNull);
    expect(nomsProposes('علي والمحمد'), ['اعلي ولد المختار', 'اعلي ولد محمد']);
    expect(nomsProposes('محمد علي'), isEmpty);
    expect(nomPropose('Ahmed Salem'), isNull);
  });

  group('« nom, noté sur lui, montant », comme le disent les boutiquiers', () {
    lit('أحمد سالم ولد اعلي اكتب عليه 1500', 'أحمد سالم ولد اعلي', 1500);
    lit('أحمد سالم ولد علي أكتب عليه 1500 أوقية', 'أحمد سالم ولد علي', 1500);
    lit('أحمد سالم ولد علي يكتب عليه ألف وخمسمية', 'أحمد سالم ولد علي', 1500);
    lit('أحمد سالم ولد عليه اكتب عليه 1500', 'أحمد سالم ولد عليه', 1500);
    lit('أحمد سالم ولد علي اكتب علي 1500', 'أحمد سالم ولد علي', 1500);
    lit('أحمد سالم ولد علي سجل عليه 1500', 'أحمد سالم ولد علي', 1500);
    lit('أحمد سالم ولد اعلي سجّل عليه ألف وخمسمية', 'أحمد سالم ولد اعلي', 1500);
    lit('أحمد سالم ولد عليه سجل عليه 1500', 'أحمد سالم ولد عليه', 1500);
    lit('أحمد سالم ولد علي سجل علي 1500', 'أحمد سالم ولد علي', 1500);
    lit('أحمد سالم ولد علي كتب علي 1500', 'أحمد سالم ولد علي', 1500);
    lit('أحمد سالم ولد علي كتيب عليه 1500', 'أحمد سالم ولد علي', 1500);
    lit('محمد علي سجل علي 1500', 'محمد علي', 1500);
    lit('مريم منت الشيخ اكتب عليها 3500', 'مريم منت الشيخ', 3500);
    lit('مريم منت الشيخ سجل عليها 3500', 'مريم منت الشيخ', 3500);
    lit('أحمد ولد علي اكتب 1500', 'أحمد ولد علي', 1500);
    lit('علي اكتب عليه 1500', 'علي', 1500);
    lit('اكتب على أحمد سالم 1500', 'أحمد سالم', 1500);
    lit('Ahmed Salem Ould Ali ekteb e3lih 1500', 'Ahmed Salem Ould Ali', 1500);
    lit('Ahmed Salem Ould Ali noté sur lui 1500', 'Ahmed Salem Ould Ali', 1500);
    // « اكتب » pas entendu.
    lit('أحمد سالم ولد علي عليه 1500', 'أحمد سالم ولد علي', 1500);
    lit('أحمد سالم ولد عليه عليه 1500', 'أحمد سالم ولد عليه', 1500);
    // Nom dit seul, montant plus tard.
    lit('أحمد سالم ولد علي اكتب عليه', 'أحمد سالم ولد علي', null);
    lit('أحمد سالم ولد عليه', 'أحمد سالم ولد عليه', null);
  });

  group('pas clair : le montant reste à compléter', () {
    lit('Ahmed', 'Ahmed', null);
    lit('3500', '', 3500);
    lit('Ahmed 46 12 34 56', 'Ahmed', null);
    lit('Ahmed trois cinq cents', 'Ahmed', null);
    lit('Ahmed zéro', 'Ahmed zéro', null);
    lit('Ahmed 0', 'Ahmed', null);
    lit('Ahmed 5000000000', 'Ahmed', null);
    lit('Ahmed et', 'Ahmed et', null);
    lit('', '', null);
  });

  test('montant tapé', () {
    expect(lireMontant('3 500'), 3500);
    expect(lireMontant('٣٥٠٠'), 3500);
    expect(lireMontant('0'), isNull);
    expect(lireMontant(''), isNull);
    expect(lireMontant('1000000000'), isNull);
  });

  test('même nom malgré les majuscules, accents, espaces et variantes arabes', () {
    expect(cleNom(' Mohamed  VALL '), cleNom('mohamed vall'));
    expect(cleNom('Aïcha'), cleNom('Aicha'));
    expect(cleNom('El-Hadj'), cleNom('el hadj'));
    expect(cleNom('أحمد'), cleNom('احمد'));
    expect(cleNom('فاطمة'), cleNom('فاطمه'));
    expect(cleNom('Ahmed'), isNot(cleNom('Ahmedou')));
  });

  test('un nom déjà dans Carnet demande un choix, qui ne vaut que pour ce client', () {
    const ahmed = (id: 'c1', nom: 'Ahmed', telephone: null, solde: 500);
    LigneCahier ligne(String? choix) =>
        LigneCahier(id: 'l', nom: 'ahmed', montant: 100, choix: choix);
    expect(ligne(null).aChoisir(const []), isFalse);
    expect(ligne(null).aChoisir(const [ahmed]), isTrue);
    expect(ligne(autreClient).aChoisir(const [ahmed]), isFalse);
    expect(ligne('c1').clientChoisi(const [ahmed]), ahmed);
    // Client archivé ou renommé entre-temps : on redemande.
    expect(ligne('parti').aChoisir(const [ahmed]), isTrue);
  });

  test('erreurs de la dictée', () {
    expect(erreurDepuisCode('error_permission'), ErreurDictee.micro);
    expect(erreurDepuisCode('error_network_timeout'), ErreurDictee.reseau);
    expect(erreurDepuisCode('error_language_unavailable'), ErreurDictee.indisponible);
    expect(erreurDepuisCode('error_no_match'), ErreurDictee.rien);
  });
}
