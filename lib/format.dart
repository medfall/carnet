import 'config.dart';
import 'i18n.dart';
import 'monnaie.dart';
import 'pays.dart';

/// Montant enregistré (en MRU) -> texte dans la monnaie choisie par le boutiquier :
/// 150 -> "1 500 MRO", ou "150 MRU".
String mru(int montantMru) => montantEn(monnaie.value, montantMru);

/// Les deux monnaies, pour le client : 150 -> "1 500 MRO (150 MRU)".
String deuxMonnaies(int montantMru) =>
    '${montantEn(Monnaie.mro, montantMru)} (${montantEn(Monnaie.mru, montantMru)})';

/// Montant enregistré (en MRU) -> texte dans la monnaie [m].
String montantEn(Monnaie m, int montantMru) {
  final montant = m.depuisMru(montantMru);
  return '${grouper(montant)} ${m.code}';
}

/// 12500 -> "12 500"
String grouper(int montant) {
  final negatif = montant < 0;
  final chiffres = montant.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < chiffres.length; i++) {
    if (i > 0 && (chiffres.length - i) % 3 == 0) buffer.write(' ');
    buffer.write(chiffres[i]);
  }
  return '${negatif ? '-' : ''}$buffer';
}

/// Normalise un numéro mauritanien. Renvoie "222XXXXXXXX" ou null s'il est invalide.
/// Accepte "22 12 34 56", "+222 22123456", "0022222123456"…
String? normaliserTelephone(String saisie) {
  var chiffres = saisie.replaceAll(RegExp(r'\D'), '');
  if (chiffres.startsWith('00')) chiffres = chiffres.substring(2);
  if (chiffres.length == 11 && chiffres.startsWith(Config.indicatif)) {
    chiffres = chiffres.substring(3);
  }
  if (chiffres.length != 8) return null;
  if (!RegExp(r'^[234]').hasMatch(chiffres)) return null;
  return '${Config.indicatif}$chiffres';
}

/// Pays où le numéro local commence par un 0 qui disparaît après l'indicatif :
/// « +33 06 12… » s'écrit en fait « +33 6 12… ». Ailleurs (Italie, Côte d'Ivoire,
/// Congo…), ce 0 fait partie du numéro : on n'y touche pas. Liste : libphonenumber.
const _indicatifsSansZero = [
  '20', '27', '31', '32', '33', '40', '41', '43', '44', '46', '49', '51', //
  '53', '54', '55', '57', '58', '60', '61', '62', '63', '64', '66', '81', //
  '82', '84', '86', '90', '91', '92', '93', '94', '95', '98', '211', '212', //
  '213', '218', '231', '232', '233', '234', '243', '249', '250', '251', '252', '254', //
  '255', '256', '260', '261', '262', '263', '264', '265', '291', '353', '355', '358', //
  '359', '370', '373', '374', '377', '380', '381', '382', '383', '385', '386', '387', //
  '389', '421', '423', '508', '590', '591', '593', '594', '595', '596', '598', '686', //
  '850', '855', '856', '880', '886', '961', '962', '963', '964', '966', '967', '970', //
  '971', '972', '976', '977', '994', '995', '996', //
];

/// Vrai si le numéro est saisi avec son indicatif (« +33 6… » ou « 0033 6… »).
bool saisieInternationale(String saisie) =>
    RegExp(r'^(\+|00)').hasMatch(saisie.replaceAll(RegExp(r'[^\d+]'), ''));

/// Numéro mauritanien par défaut (8 chiffres), ou d'un autre pays s'il est saisi
/// avec son indicatif (« +33 6… » ou « 0033 6… »).
/// Renvoie les chiffres sans « + », comme auth.users.phone (l'espace client et les
/// notifications comparent les deux), ou null si le numéro est invalide.
String? normaliserTelephoneInternational(String saisie) {
  if (!saisieInternationale(saisie)) return normaliserTelephone(saisie);
  var chiffres = saisie.replaceAll(RegExp(r'\D'), '');
  if (chiffres.startsWith('00')) chiffres = chiffres.substring(2);
  if (chiffres.startsWith(Config.indicatif)) return normaliserTelephone(chiffres);
  for (final indicatif in _indicatifsSansZero) {
    if (chiffres.startsWith('${indicatif}0')) {
      chiffres = indicatif + chiffres.substring(indicatif.length + 1);
      break;
    }
  }
  // Norme E.164 : 15 chiffres au plus, indicatif sans 0 au début.
  if (chiffres.length < 8 || chiffres.length > 15 || chiffres.startsWith('0')) return null;
  return chiffres;
}

/// Numéro local tapé avec un [pays] choisi dans la liste. Même résultat que
/// [normaliserTelephoneInternational].
String? normaliserTelephonePourPays(String saisie, Pays pays) {
  if (saisieInternationale(saisie) || pays.indicatif == Config.indicatif) {
    return normaliserTelephoneInternational(saisie);
  }
  return normaliserTelephoneInternational('+${pays.indicatif} $saisie');
}

/// Numéro enregistré -> texte à modifier dans un formulaire : 8 chiffres pour la
/// Mauritanie (« +222 » est déjà affiché), « +33612345678 » pour un autre pays.
String telephoneAModifier(String? tel) {
  if (tel == null || tel.isEmpty) return '';
  if (tel.length == 11 && tel.startsWith(Config.indicatif)) return tel.substring(3);
  return RegExp(r'^\d+$').hasMatch(tel) ? '+$tel' : tel;
}

/// Vrai si [recherche] ressemble à un numéro contenu dans [tel], quelle que soit
/// l'écriture : « +33 6 12 », « 0033612 » ou « 06 12 ».
bool telephoneCorrespond(String? tel, String recherche) {
  if (tel == null || !RegExp(r'^[\d\s+().-]+$').hasMatch(recherche)) return false;
  final chiffres = recherche.replaceAll(RegExp(r'\D'), '');
  if (chiffres.isEmpty) return false;
  final sansZero = chiffres.replaceFirst(RegExp(r'^0{1,2}'), '');
  return tel.contains(chiffres) || (sansZero.isNotEmpty && tel.contains(sansZero));
}

/// "22212345678" -> "+222 12 34 56 78"
String afficherTelephone(String? tel) {
  if (tel == null || tel.isEmpty) return '';
  if (tel.length == 11 && tel.startsWith(Config.indicatif)) {
    final n = tel.substring(3);
    return '+222 ${n.substring(0, 2)} ${n.substring(2, 4)} ${n.substring(4, 6)} ${n.substring(6)}';
  }
  return RegExp(r'^\d+$').hasMatch(tel) ? '+$tel' : tel;
}

/// Isole [texte] (numéro, montant) de gauche à droite au milieu d'une phrase :
/// sinon l'arabe met le « + » à la fin.
String isoler(String texte) => texte.isEmpty ? '' : '\u2066$texte\u2069';

/// Nombre de jours écoulés depuis une date ISO (null si absente).
int? joursDepuis(String? iso) {
  if (iso == null) return null;
  final d = DateTime.tryParse(iso);
  if (d == null) return null;
  return DateTime.now().difference(d.toLocal()).inDays;
}

/// "2026-12-01T10:05:00Z" -> "01/12/2026 11:05" (heure locale)
String dateCourte(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  String deux(int v) => v.toString().padLeft(2, '0');
  return '${deux(d.day)}/${deux(d.month)}/${d.year} ${deux(d.hour)}:${deux(d.minute)}';
}

const _mois = {
  'fr': [
    'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', //
    'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.',
  ],
  'ar': [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', //
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ],
};

/// "2026-12-26T10:05:00Z" -> "26 déc. 2026", dans la langue de l'appli.
String dateJour(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  return '${d.day} ${_mois[langue.value]![d.month - 1]} ${d.year}';
}

/// Date à enregistrer pour une opération du [jour] choisi (null : maintenant).
/// Un jour passé est enregistré à midi pile : l'heure n'est pas connue, et midi
/// donne le même jour sur un téléphone réglé sur un fuseau voisin.
String saisiLePour(DateTime? jour) {
  final d = jour == null ? DateTime.now() : DateTime(jour.year, jour.month, jour.day, 12);
  return d.toUtc().toIso8601String();
}

/// Comme [dateCourte], sans l'heure si elle n'est pas connue (voir [saisiLePour]).
String dateNotee(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  final midiPile = d == DateTime(d.year, d.month, d.day, 12);
  return midiPile ? dateCourte(iso).split(' ').first : dateCourte(iso);
}
