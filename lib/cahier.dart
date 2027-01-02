import 'apprentissage.dart';
import 'db/database.dart';
import 'db/requetes.dart';
import 'format.dart';
import 'i18n.dart';
import 'monnaie.dart';

/// « Reprendre mon cahier » : comprendre « Ahmed 3 500 », garder les lignes en
/// attente sur le téléphone, puis tout enregistrer dans le carnet.

/// Plus grand montant accepté, comme le pavé numérique (9 chiffres).
const montantMax = 999999999;

/// Ce qui a été compris d'une phrase dictée ou tapée. [montant] est null s'il
/// n'est pas clair : mieux vaut le demander que d'inventer une dette.
typedef LigneDictee = ({String nom, int? montant});

/// « Ahmed 3 500 », « Ahmed trois mille cinq cents » ou « أحمد ثلاثة آلاف وخمسمئة ».
/// Le montant est cherché à la fin, sinon au début (« 3 500 Ahmed »).
LigneDictee analyserDictee(String phrase) {
  final mots = phrase
      .replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x660}')
      .split(RegExp(r'\s+'))
      .where((m) => _nettoyer(m).isNotEmpty)
      .toList();
  var entiers = [...mots];
  while (mots.isNotEmpty && _ignore(mots.last)) {
    mots.removeLast();
  }
  // « سجل على أحمد 500 » : note sur Ahmed 500.
  if (mots.isNotEmpty && _est(mots.first, _noter)) {
    mots.removeAt(0);
    if (mots.isNotEmpty && _est(mots.first, _sur)) mots.removeAt(0);
    entiers = [...mots];
  }

  // Suite de nombres à la fin de la phrase.
  var debut = mots.length;
  while (debut > 0 && _estNombre(mots[debut - 1])) {
    debut--;
  }
  // « Ahmed et 500 » : la liaison n'appartient pas au nombre.
  while (debut < mots.length && _liaisons.contains(_simplifier(_nettoyer(mots[debut])))) {
    debut++;
  }
  if (debut < mots.length) {
    // « سجل عليه الفو 500 » : un mot incompris avant le montant est sans doute un
    // morceau du montant (ألف). On le demande plutôt que de noter 500 pour 1 500.
    final note = _motsIncompris(mots, debut);
    if (note != null) return (nom: _nom(mots.take(note)), montant: null);
    return (nom: _nom(mots.take(_finNom(mots, debut))), montant: _valeur(mots.skip(debut)));
  }

  // Sinon, au début.
  var fin = 0;
  while (fin < mots.length && _estNombre(mots[fin])) {
    fin++;
  }
  if (fin > 0) {
    final reste = mots.skip(fin).skipWhile(_ignore);
    return (nom: _nom(reste), montant: _valeur(mots.take(fin)));
  }
  // Nom seul : « أحمد ولد اعلي اكتب عليه », le montant sera dit après.
  // « سجل عليه 1500 … » suivi d'un mot incompris : le nom s'arrête à « سجل ».
  final finNom = _motsIncompris(entiers, entiers.length) ?? _finNom(entiers, entiers.length);
  return (nom: _nom(entiers.take(finNom)), montant: null);
}

/// Montant tapé dans un champ : « 3 500 », « 3.500 » ou « ٣٥٠٠ ». Null s'il est vide ou nul.
int? lireMontant(String saisie) {
  final chiffres = saisie
      .replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x660}')
      .replaceAll(RegExp(r'\D'), '');
  final v = int.tryParse(chiffres);
  return v == null || v <= 0 || v > montantMax ? null : v;
}

/// Montant tapé dans la monnaie du boutiquier -> MRU. Null s'il est illisible ou
/// ne fait pas un nombre entier de MRU (1 505 MRO).
int? montantSaisi(String saisie) {
  final v = lireMontant(saisie);
  return v == null ? null : monnaie.value.versMru(v);
}

/// Comme [analyserDictee], avec le montant converti en MRU pour l'enregistrer.
LigneDictee comprendreDictee(String texte) {
  final l = analyserDictee(texte);
  final dit = l.montant;
  return (nom: l.nom, montant: dit == null ? null : monnaie.value.versMru(dit));
}

/// Où finit le nom, avant le montant. La phrase habituelle d'un boutiquier est
/// « nom, noté sur lui, montant » : « أحمد سالم ولد اعلي اكتب عليه 1500 ».
/// Ce qui précède « اكتب عليه » est gardé tel quel : « اعلي » (Ely) est souvent
/// écrit « عليه » par la dictée.
int _finNom(List<String> mots, int debut) {
  var fin = debut;
  while (fin > 0 && debut - fin < 2 && _est(mots[fin - 1], _sur)) {
    fin--;
  }
  if (fin > 0 && _est(mots[fin - 1], _noter)) return fin - 1;
  // « ktib 3lih » écrit « تبع ليه ». Seul, « تبع » peut finir un nom (Fatimata Ba).
  if (fin > 0 && fin < debut && _est(mots[fin - 1], const {'تبع'})) return fin - 1;

  // « اكتب » pas entendu : « Ahmed me doit 500 », « أحمد عليه 500 ».
  fin = debut;
  while (fin > 0 && _ignore(mots[fin - 1])) {
    fin--;
  }
  // « ولد عليه عليه 500 » : un nom ne finit pas par « fils de », le premier est Ely.
  if (fin > 0 && fin < debut && _est(mots[fin - 1], _filsDe) && _est(mots[fin], _sur)) fin++;
  return fin;
}

/// Position de « noté sur lui » s'il reste un mot incompris entre lui et le montant.
int? _motsIncompris(List<String> mots, int debut) {
  for (var i = 1; i < debut; i++) {
    final note = _est(mots[i], _noter) ||
        _est(mots[i], const {'تبع'}) && i + 1 < debut && _est(mots[i + 1], _sur);
    if (!note) continue;
    final reste = mots.sublist(i + 1, debut);
    final incompris = reste.any((m) => !_est(m, _sur) && !_ignore(m)) ||
        // « عليه على 500 » : « على » ressemble à « ألف ».
        reste.length > 1 && _est(reste.last, const {'علي'});
    return incompris ? i : null;
  }
  return null;
}

bool _est(String mot, Set<String> parmi) => parmi.contains(_simplifier(_nettoyer(mot)));

/// Noms à proposer sous le nom entendu, le plus probable d'abord. « والمحمد » a été
/// écrit pour « ولد المختار », mais ressemble aussi à « ولد محمد » : les deux sont montrés.
List<String> nomsProposes(String nom) {
  final propose = nomPropose(nom);
  return [
    if (propose != null) propose,
    if (propose != null && _simplifier(nom).split(' ').skip(1).contains('والمحمد'))
      propose.replaceFirst('ولد المختار', 'ولد محمد'),
  ];
}

/// Écriture probable d'un nom mauritanien que la dictée arabe a mal rendu, ou null
/// s'il n'y a rien à proposer. À proposer au boutiquier, jamais à enregistrer seul.
String? nomPropose(String nom) {
  final mots = nom.split(' ');
  final res = <String>[];
  for (var i = 0; i < mots.length; i++) {
    final mot = _simplifier(mots[i]);
    final suivant = i + 1 < mots.length ? _simplifier(mots[i + 1]) : null;
    if (i > 0 && suivant != null && mot == 'واللي') {
      res.add('ولد');
      if (_sur.contains(suivant)) {
        res.add('اعلي');
        i++;
      }
    } else if (i > 0 && res.last == 'ولد' && (mot == 'عليه' || mot == 'عالي')) {
      res.add('اعلي');
    } else if (i > 0 && suivant != null && (mot == 'ولا' || mot == 'ول')) {
      res.add('ولد');
    } else if (i > 0 && mot == 'والمحمد') {
      res.addAll(['ولد', 'المختار']);
    } else if (i > 0 && mot.length > 5 && mot.startsWith('وال')) {
      res.addAll(['ولد', _peres[mot.substring(1)] ?? mots[i].substring(1)]); // « والسالك »
    } else if (i > 0 && _olColle(mot)) {
      res.addAll(['ولد', _peres[mot.substring(2)] ?? mots[i].substring(2)]); // « ولاحمد »
    } else if (i == 0 && mot == 'علي' && suivant != null && _ouvreFilsDe(suivant)) {
      res.add('اعلي');
    } else if (i > 0 && suivant != null && mot == 'بنت') {
      res.add('منت');
    } else if (i > 0 && suivant != null && mot == 'بن') {
      res.add('ولد');
    } else if (i > 0 && mot == 'من' && suivant == 'تحمد') {
      res.addAll(['منت', 'امحمد']); // le « t » de منت passé au mot suivant
      i++;
    } else if (i > 0 && suivant != null && mot == 'من') {
      res.add('منت'); // « من » n'existe pas dans un nom
    } else if (i > 0 && mot.length > 4 && mot.startsWith('لل')) {
      res.addAll(['ولد', 'ال${mots[i].substring(2)}']); // « للسالك »
    } else if (suivant != null && _prenoms.containsKey(mot)) {
      res.add(_prenoms[mot]!);
    } else if (mot == 'مسابا') {
      res.addAll(['موسى', 'با']);
    } else if (mot == 'اتمد' && suivant == 'بعد') {
      res.addAll(['فاطمتا', 'با']);
      i++;
    } else if (mot == 'فاتمه' && suivant == 'تابع') {
      res.addAll(['فاطمتا', 'با']);
      i++;
    } else {
      res.add(mots[i]);
    }
  }
  final propose = res.join(' ');
  return propose == nom ? null : propose;
}

/// « ول » (fils de, en hassaniya) collé au nom qui suit. Walid est un prénom.
bool _olColle(String mot) =>
    mot.length > 4 && mot.startsWith('ول') && !mot.startsWith('ولد') && !mot.startsWith('وليد');

/// « ولد », ou ce que la dictée écrit à sa place.
bool _ouvreFilsDe(String mot) =>
    const {'ولد', 'ول', 'ولا', 'واللي'}.contains(mot) ||
    (mot.length > 5 && mot.startsWith('وال')) ||
    _olColle(mot);

/// Vrai si [mot] veut dire « fils de » ou « fille de », ou le contient, collé au nom.
bool estFilsDe(String mot) => _est(mot, _filsDe) || _ouvreFilsDe(_simplifier(_nettoyer(mot)));

String _nettoyer(String mot) =>
    mot.replaceAll(RegExp(r'^[.,;:،؛!?؟"«»()]+|[.,;:،؛!?؟"«»()]+$'), '');

bool _ignore(String mot) {
  final m = _simplifier(_nettoyer(mot));
  return _motsIgnores.contains(m) || _ouguiya.hasMatch(m);
}

/// « Ouguiya », ou « ouguiye » en hassaniya, avec les écritures voisines de la dictée :
/// أوقية، وقية، وجية، أوغية، أوقيات، وقيا، ouguiye, ougiya…
final _ouguiya = RegExp(r'^(?:(?:ال|ل)?ا?و[قجغكگڭ]ي[هايت]*|(?:ou|u|o|w)gu?i+y*[ae]h?s?)$');

/// « ول », fils de en hassaniya, s'écrit « ولد » dans Carnet.
String _nom(Iterable<String> mots) => mots
    .map(_nettoyer)
    .join(' ')
    .trim()
    .replaceAllMapped(RegExp(r'(?<=\S )ول(?= \S)'), (_) => 'ولد');

/// Pour comparer deux noms ou reconnaître un nombre : sans majuscules, accents,
/// voyelles arabes ni variantes d'alif.
String _simplifier(String s) {
  const avec = 'àâäéèêëîïôöùûüçأإآٱىةؤئ';
  const sans = 'aaaeeeeiioouuucاااايهوي';
  final b = StringBuffer();
  for (final c in s.toLowerCase().replaceAll(RegExp('[\u064B-\u0652\u0670\u0640]'), '').split('')) {
    final i = avec.indexOf(c);
    b.write(i < 0 ? c : sans[i]);
  }
  return b.toString();
}

/// Clé de comparaison de deux noms de clients : « Mohamed  Vall » = « mohamed vall ».
String cleNom(String nom) =>
    _simplifier(nom).replaceAll(RegExp(r"[\s\-'’.]+"), ' ').trim();

// Tous les mots ci-dessous sont écrits comme les rend _simplifier().
const _motsIgnores = {
  'mru', 'mro', 'um', 'اواق', // l'ouguiya en lettres : voir [_ouguiya]
  'doit', 'me', 'عليه', 'عليها', 'اعليه', 'اعليها', //
};

/// « Note » : سجل, ou اكتب (« ekteb ») en hassaniya, avec les écritures voisines.
const _noter = {
  'سجل', 'اكتب', 'كتب', 'يكتب', 'نكتب', 'تكتب', 'واكتب', 'وكتب', //
  'كتيب', 'اكتيب', 'سجال', // « ktib », « sajjal », comme on les prononce
  // « سجل عليه » et « اكتب عليه » dits vite, écrits en un seul mot.
  'سجلي', 'اكتبي', 'سجليه', 'اكتبيه', 'سجله', 'اكتبه', 'سجلها', 'اكتبها', //
  'note', 'notez', 'ecris', 'ecrit', 'ekteb', 'ektb', 'ikteb', 'akteb',
};

/// « Sur lui », seulement juste après [_noter] : « علي » est aussi le prénom Ali.
const _sur = {
  'عليه', 'عليها', 'علي', 'اعليه', 'اعليها', 'اعلي', 'ليه', 'ليها', //
  'sur', 'lui', 'elle', 'e3lih', '3lih', 'elih', 'alih',
};

/// Prénoms que la dictée arabe remplace par un mot courant, vus dans les essais.
const _prenoms = {'مبارك': 'امبارك', 'بارك': 'امبارك', 'خديجه': 'خديجة', 'باركوا': 'امبارك', 'عشت': 'عيشة'};

/// Nom du père, quand « ول » s'est collé devant : « ولسالك », « والعالي ».
const _peres = {'سالك': 'السالك', 'مختار': 'المختار', 'عالي': 'اعلي', 'العالي': 'اعلي'};
const _filsDe = {'ولد', 'ول', 'منت', 'بنت', 'بن', 'واللي', 'ould', 'mint'};
const _liaisons = {'et', 'و'};

const _unites = {
  'un': 1, 'une': 1, 'deux': 2, 'trois': 3, 'quatre': 4, 'cinq': 5, 'six': 6, 'sept': 7,
  'huit': 8, 'neuf': 9, 'dix': 10, 'onze': 11, 'douze': 12, 'treize': 13, 'quatorze': 14,
  'quinze': 15, 'seize': 16, //
  'واحد': 1, 'واحده': 1, 'احد': 1, 'احدي': 1, 'اثنان': 2, 'اثنين': 2, 'اثنا': 2, 'اثني': 2,
  'ثلاثه': 3, 'ثلاث': 3, 'اربعه': 4, 'اربع': 4, 'خمسه': 5, 'خمس': 5, 'سته': 6, 'ست': 6,
  'سبعه': 7, 'سبع': 7, 'ثمانيه': 8, 'ثماني': 8, 'ثمان': 8, 'تسعه': 9, 'تسع': 9,
  'عشره': 10, 'عشر': 10,
};
const _dizaines = {
  'vingt': 20, 'vingts': 20, 'trente': 30, 'quarante': 40, 'cinquante': 50, 'soixante': 60, //
  'عشرون': 20, 'عشرين': 20, 'ثلاثون': 30, 'ثلاثين': 30, 'اربعون': 40, 'اربعين': 40,
  'خمسون': 50, 'خمسين': 50, 'ستون': 60, 'ستين': 60, 'سبعون': 70, 'سبعين': 70,
  'ثمانون': 80, 'ثمانين': 80, 'تسعون': 90, 'تسعين': 90,
};
const _cents = {'cent', 'cents', 'مئه', 'ميه', 'مايه', 'مييه'};
const _deuxCents = {'ميتين', 'ميتان', 'مايتين', 'مايتان'};
const _mille = {'mille', 'milles', 'الف', 'الاف'};
const _deuxMille = {'الفين', 'الفان'};
const _million = {'million', 'millions', 'مليون', 'ملايين'};

/// Découpe un mot en morceaux de nombre : « trente-cinq », « وخمسمئة ».
/// Null si ce n'est pas un nombre.
List<String>? _morceaux(String mot) {
  final propre = _simplifier(_nettoyer(mot));
  if (_liaisons.contains(propre)) return [propre];
  final res = <String>[];
  for (final partie in propre.split('-')) {
    final m = _morceau(partie);
    final apresEt = m == null && partie.startsWith('و') ? _morceau(partie.substring(1)) : null;
    if (m == null && apresEt == null) return null;
    res.addAll(m ?? ['و', ...apresEt!]);
  }
  return res;
}

List<String>? _morceau(String m) {
  // « 3.500 » ou « 3,500 » : séparateurs de milliers.
  if (RegExp(r'^\d{1,3}([.,]\d{3})+$').hasMatch(m)) return [m.replaceAll(RegExp('[.,]'), '')];
  if (RegExp(r'^\d+$').hasMatch(m) ||
      _unites.containsKey(m) ||
      _dizaines.containsKey(m) ||
      _cents.contains(m) ||
      _deuxCents.contains(m) ||
      _mille.contains(m) ||
      _deuxMille.contains(m) ||
      _million.contains(m)) {
    return [m];
  }
  // « خمسمئة » : cinq + cent, en un seul mot.
  for (final cent in _cents) {
    if (m.endsWith(cent)) {
      final u = m.substring(0, m.length - cent.length);
      if ((_unites[u] ?? 0) >= 3 && _unites[u]! <= 9) return [u, cent];
    }
  }
  return null;
}

bool _estNombre(String mot) => _morceaux(mot) != null;

/// Valeur d'une suite de nombres, ou null si elle ne forme pas un seul montant clair
/// (par exemple un numéro de téléphone, ou « trois cinq cents »).
int? _valeur(Iterable<String> mots) {
  final m = [for (final mot in mots) ..._morceaux(mot)!];
  var total = 0; // milliers et millions déjà comptés
  var palier = 1000000000; // dernier multiplicateur utilisé : ils doivent diminuer
  int? courant; // partie en dessous du prochain multiplicateur

  bool multiplier(int par) {
    if (palier <= par) return false;
    total += (courant ?? 1) * par;
    courant = null;
    palier = par;
    return true;
  }

  for (var i = 0; i < m.length; i++) {
    final mot = m[i];
    if (_liaisons.contains(mot)) continue;
    final c = courant ?? 0;
    final chiffres = int.tryParse(mot);
    if (chiffres != null) {
      if (courant != null || chiffres >= palier) return null;
      var texte = mot;
      // « 3 500 » : groupes de trois chiffres.
      while (texte.length <= 6 &&
          !texte.startsWith('0') &&
          mot.length <= 3 &&
          i + 1 < m.length &&
          RegExp(r'^\d{3}$').hasMatch(m[i + 1])) {
        texte += m[++i];
      }
      final v = int.parse(texte);
      if (v >= palier) return null;
      courant = v;
    } else if (_unites[mot] case final u?) {
      final dizaine = c % 100;
      final possible = u < 10
          ? c % 10 == 0 && dizaine != 10
          : u == 10 && dizaine >= 1 && dizaine <= 9 && _arabe(mot) || // خمسة عشر
              const {0, 60, 80}.contains(dizaine);
      // « dix-sept », « soixante-dix-sept » : une unité après dix, en français.
      final apresDix = !_arabe(mot) && u >= 7 && u <= 9 && dizaine % 20 == 10;
      if (!possible && !apresDix) return null;
      courant = c + u;
    } else if (_dizaines[mot] case final d?) {
      if (d == 20 && !_arabe(mot) && c % 100 == 4) {
        courant = c + 76; // quatre-vingts
      } else if (c % 100 == 0 || (_arabe(mot) && c % 100 < 10)) {
        courant = c + d; // خمسة وعشرين : l'unité vient avant
      } else {
        return null;
      }
    } else if (_cents.contains(mot)) {
      if (c > 9) return null;
      courant = (c == 0 ? 1 : c) * 100;
    } else if (_deuxCents.contains(mot)) {
      if (c != 0) return null;
      courant = 200;
    } else if (_deuxMille.contains(mot)) {
      if (courant != null) return null;
      courant = 2;
      if (!multiplier(1000)) return null;
    } else if (courant != null && _liaisons.contains(m[i - 1])) {
      return null; // « خمسمية وألف » : 1 500 dit à l'envers, ou mal entendu ? Pas 500 000.
    } else if (!multiplier(_mille.contains(mot) ? 1000 : 1000000)) {
      return null;
    }
  }
  final v = total + (courant ?? 0);
  return v <= 0 || v > montantMax ? null : v;
}

bool _arabe(String mot) => mot.codeUnitAt(0) >= 0x600;

/// Client déjà dans Carnet, avec ce qu'il doit.
typedef ClientConnu = ({String id, String nom, String? telephone, int solde});

/// Valeur de [LigneCahier.choix] : ce n'est pas le client du même nom déjà noté.
const autreClient = 'nouveau';

/// Une ligne du cahier, pas encore dans le carnet.
class LigneCahier {
  const LigneCahier({required this.id, required this.nom, required this.montant, this.choix, this.entendu});

  final String id;
  final String nom;
  final int montant;

  /// Si le nom existe déjà : id de ce client, [autreClient], ou null (à choisir).
  final String? choix;

  /// Nom écrit par la dictée, null si la ligne a été tapée.
  final String? entendu;

  factory LigneCahier.depuisLigne(Map l) => LigneCahier(
        id: l['id'] as String,
        nom: l['nom'] as String? ?? '',
        montant: l['montant_mru'] as int? ?? 0,
        choix: l['choix'] as String?,
        entendu: l['entendu'] as String?,
      );

  /// Client existant auquel ajouter ce montant (null : aucun, ou pas encore choisi).
  ClientConnu? clientChoisi(List<ClientConnu> memeNom) {
    for (final c in memeNom) {
      if (c.id == choix) return c;
    }
    return null;
  }

  /// Vrai si le boutiquier doit encore dire s'il s'agit du même client.
  bool aChoisir(List<ClientConnu> memeNom) =>
      memeNom.isNotEmpty && choix != autreClient && clientChoisi(memeNom) == null;
}

/// Clients actifs de la boutique, rangés par [cleNom].
Map<String, List<ClientConnu>> rangerParNom(Iterable<Map> lignes) {
  final res = <String, List<ClientConnu>>{};
  for (final l in lignes) {
    final nom = l['nom'] as String? ?? '';
    (res[cleNom(nom)] ??= []).add((
      id: l['id'] as String,
      nom: nom,
      telephone: l['telephone'] as String?,
      solde: l['solde'] as int? ?? 0,
    ));
  }
  return res;
}

/// Lignes en attente, la dernière saisie d'abord (les id sont triés par date).
Stream<List<LigneCahier>> suivreCahier(String boutiqueId) => db
    .watch('SELECT * FROM lignes_cahier WHERE boutique_id = ? ORDER BY id DESC',
        parameters: [boutiqueId])
    .map((r) => [for (final l in r) LigneCahier.depuisLigne(l)]);

Stream<Map<String, List<ClientConnu>>> suivreClientsParNom(String boutiqueId) =>
    db.watch(sqlSoldesClients, parameters: [boutiqueId]).map(rangerParNom);

/// Noms dictés puis enregistrés dans le carnet, les derniers d'abord.
Stream<List<NomValide>> suivreNomsAppris(String boutiqueId) => db
    .watch('SELECT * FROM noms_appris WHERE boutique_id = ? ORDER BY id DESC LIMIT 500',
        parameters: [boutiqueId])
    .map((r) => [
          for (final l in r)
            (entendu: l['entendu'] as String? ?? '', valide: l['valide'] as String? ?? ''),
        ]);

/// [entendu] : le nom écrit par la dictée, s'il a été dicté.
Future<void> ajouterLigne(String boutiqueId, String nom, int montant, {String? entendu}) =>
    db.execute(
      'INSERT INTO lignes_cahier (id, boutique_id, nom, montant_mru, entendu) VALUES (?, ?, ?, ?, ?)',
      [nouvelId(), boutiqueId, nom, montant, entendu],
    );

/// Un nom corrigé peut désigner un autre client : le choix est alors redemandé.
Future<void> modifierLigne(LigneCahier ligne, String nom, int montant) => db.execute(
      'UPDATE lignes_cahier SET nom = ?, montant_mru = ?, choix = ? WHERE id = ?',
      [nom, montant, cleNom(nom) == cleNom(ligne.nom) ? ligne.choix : null, ligne.id],
    );

Future<void> choisirClient(String ligneId, String choix) =>
    db.execute('UPDATE lignes_cahier SET choix = ? WHERE id = ?', [choix, ligneId]);

Future<void> retirerLigne(String ligneId) =>
    db.execute('DELETE FROM lignes_cahier WHERE id = ?', [ligneId]);

/// Met les lignes dans le carnet : le client, s'il est nouveau, et un crédit du total dû.
/// Une transaction par ligne, qui la retire aussi de la liste en attente :
/// - si l'appli se ferme au milieu, on reprend où on en était, sans doublon ;
/// - si le serveur refuse une ligne, les autres passent (voir uploadData).
Future<void> enregistrerCahier(
  String boutiqueId,
  List<LigneCahier> lignes,
  Map<String, List<ClientConnu>> clients,
) async {
  final description = t('cahier_description');
  for (final l in lignes) {
    final existant = l.clientChoisi(clients[cleNom(l.nom)] ?? const []);
    await db.writeTransaction((tx) async {
      final clientId = existant?.id ?? nouvelId();
      if (existant == null) {
        await tx.execute(
          'INSERT INTO clients (id, boutique_id, nom, archive, cree_le, modifie_le) '
          'VALUES (?, ?, ?, 0, ?, ?)',
          [clientId, boutiqueId, l.nom, maintenant(), maintenant()],
        );
      }
      await tx.execute(
        'INSERT INTO operations (id, boutique_id, client_id, type, montant_mru, description, saisi_par, saisi_le) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          nouvelId(), boutiqueId, clientId, 'credit', l.montant, description, //
          utilisateurId, saisiLePour(null),
        ],
      );
      if (l.entendu case final entendu?) {
        await tx.execute(
          'INSERT INTO noms_appris (id, boutique_id, entendu, valide) VALUES (?, ?, ?, ?)',
          [nouvelId(), boutiqueId, entendu, l.nom],
        );
      }
      await tx.execute('DELETE FROM lignes_cahier WHERE id = ?', [l.id]);
    });
  }
}
