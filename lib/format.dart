import 'config.dart';

/// 12500 -> "12 500 MRU"
String mru(int montant) {
  final negatif = montant < 0;
  final chiffres = montant.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < chiffres.length; i++) {
    if (i > 0 && (chiffres.length - i) % 3 == 0) buffer.write(' ');
    buffer.write(chiffres[i]);
  }
  return '${negatif ? '-' : ''}$buffer MRU';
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

/// "22212345678" -> "+222 12 34 56 78"
String afficherTelephone(String? tel) {
  if (tel == null || tel.isEmpty) return '';
  if (tel.length == 11 && tel.startsWith(Config.indicatif)) {
    final n = tel.substring(3);
    return '+222 ${n.substring(0, 2)} ${n.substring(2, 4)} ${n.substring(4, 6)} ${n.substring(6)}';
  }
  return tel;
}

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
