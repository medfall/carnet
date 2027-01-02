import 'dart:math';

import 'cahier.dart';

/// Un nom dicté : ce que le téléphone a écrit, et ce que le boutiquier a validé
/// (touché, corrigé au clavier, ou gardé tel quel).
typedef NomValide = ({String entendu, String valide});

/// Ce que Carnet retient des noms validés, pour mieux proposer les suivants.
///
/// Un client n'est dicté qu'une fois : retenir des noms entiers ne suffit pas. On
/// compare donc les deux écritures morceau par morceau (« ولسالك » → « ولد السالك »)
/// et on réutilise chaque morceau dans un nom nouveau. Un morceau gardé tel quel
/// compte contre la correction : une erreur d'un jour cesse vite d'être proposée.
///
/// Rien n'est appliqué tout seul : ce sont des propositions. Les montants ne sont
/// pas appris, une dette ne se devine pas. Tout reste sur ce téléphone.
class Apprentissage {
  /// [valides] : du plus ancien au plus récent. [clients] : noms déjà dans Carnet.
  Apprentissage(Iterable<NomValide> valides, {this.clients = const []}) {
    valides.forEach(_apprendre);
    for (final c in clients) {
      _motsConnus.addAll(_mots(c).map(cleNom));
    }
  }

  final Iterable<String> clients;

  /// Mots de vrais noms : clients de Carnet, et mots validés par le boutiquier.
  final _motsConnus = <String>{};

  /// Noms entiers : clé de l'écriture entendue -> noms validés, et combien de fois.
  final _noms = <String, Map<String, int>>{};
  final _nomsGardes = <String, int>{};

  /// Un ou deux mots -> ce qui les remplace, et combien de fois.
  final _morceaux = <String, Map<String, int>>{};
  final _morceauxGardes = <String, int>{};

  /// Mots en trop à la fin du nom : « سجل عليه » mal écrit, par exemple.
  final _fins = <String, int>{};
  final _finsGardees = <String, int>{};

  /// Noms à proposer pour [entendu] : d'abord ce que le boutiquier a validé (le plus
  /// récent en tête), puis un client presque pareil, puis les règles du hassaniya.
  /// Vide s'il n'y a rien à demander, aussi quand il garde d'habitude cette écriture.
  List<String> proposer(String entendu) {
    final cle = cleNom(entendu);
    final connus = _noms[cle] ?? const {};
    final gardes = _nomsGardes[cle] ?? 0;
    if (gardes > 0 && connus.values.every((n) => n < gardes)) return const [];
    // Déjà le nom exact d'un client : l'écran demande ensuite si c'est lui.
    final existe = clients.any((c) => cleNom(c) == cle);
    final appris = _appliquer(entendu);
    return {
      ...connus.keys.toList().reversed,
      if (!existe) ...[
        if (appris != entendu) nomPropose(appris) ?? appris,
        ..._clientsProches(entendu),
        ...nomsProposes(entendu),
      ],
    }.where((n) => n != entendu).take(3).toList();
  }

  /// Clients dont le nom ne diffère que par des mots inconnus. « Ahmed » et « Mohamed »
  /// se ressemblent, mais ce sont deux vrais noms : on ne confond pas deux clients.
  Iterable<String> _clientsProches(String entendu) sync* {
    final h = _mots(entendu);
    for (final c in clients) {
      final w = _mots(c);
      if (w.isEmpty || !_proches(h, w, 0.35)) continue;
      final a = _aligner(h, w);
      if (a == null || a.fin > 0) continue;
      final autres = a.groupes.where((g) => _cle(g.h) != _cle(g.w));
      if (autres.every((g) => !g.h.every((m) => _motsConnus.contains(cleNom(m))))) yield c;
    }
  }

  String _appliquer(String entendu) {
    var mots = entendu.split(' ');
    for (var n = 2; n > 0; n--) {
      if (mots.length <= n) continue;
      final fin = _cle(mots.skip(mots.length - n));
      if ((_fins[fin] ?? 0) > (_finsGardees[fin] ?? 0)) {
        mots = mots.sublist(0, mots.length - n);
        break;
      }
    }
    final res = <String>[];
    for (var i = 0; i < mots.length;) {
      var lus = 1;
      var ecrit = mots[i];
      for (final n in [2, 1]) {
        if (i + n > mots.length) continue;
        if (_remplacant(_cle(mots.skip(i).take(n))) case final r?) {
          lus = n;
          ecrit = r;
          break;
        }
      }
      res.add(ecrit);
      i += lus;
    }
    return res.join(' ');
  }

  String? _remplacant(String cle) {
    final r = _morceaux[cle]?.entries.reduce((a, b) => b.value >= a.value ? b : a);
    return r != null && r.value > (_morceauxGardes[cle] ?? 0) ? r.key : null;
  }

  void _apprendre(NomValide v) {
    final h = _mots(v.entendu), w = _mots(v.valide);
    if (h.isEmpty || w.isEmpty) return;
    final a = v.entendu == v.valide
        ? (groupes: [for (final m in h) (h: [m], w: [m])], fin: 0)
        : _aligner(h, w);
    // Trop différent : un autre client a été tapé à la place.
    if (a == null) return;

    _motsConnus.addAll(w.map(cleNom));
    final cle = _cle(h);
    if (v.entendu == v.valide) {
      _plus(_nomsGardes, cle);
    } else {
      _plus(_noms[cle] ??= {}, v.valide);
    }

    final garde = <String?>[]; // mots de h gardés tels quels, null sinon
    for (final g in a.groupes) {
      if (_cle(g.h) == _cle(g.w)) {
        garde.addAll(g.h.map(cleNom));
        continue;
      }
      garde.addAll(g.h.map((_) => null));
      if (_proches(g.h, g.w)) _plus(_morceaux[_cle(g.h)] ??= {}, g.w.join(' '));
    }
    for (var i = 0; i < garde.length; i++) {
      final mot = garde[i];
      if (mot == null) continue;
      _plus(_morceauxGardes, mot);
      if (i > 0 && garde[i - 1] != null) _plus(_morceauxGardes, '${garde[i - 1]} $mot');
    }
    if (a.fin > 0) {
      _plus(_fins, _cle(h.skip(h.length - a.fin)));
    } else {
      for (var n = 1; n <= 2 && n < h.length; n++) {
        _plus(_finsGardees, _cle(h.skip(h.length - n)));
      }
    }
  }

  /// Le dernier compté passe à la fin : à égalité, le plus récent gagne.
  static void _plus<K>(Map<K, int> m, K cle) => m[cle] = (m.remove(cle) ?? 0) + 1;

  static List<String> _mots(String nom) =>
      [for (final m in nom.trim().split(RegExp(r'\s+'))) if (m.isNotEmpty) m];

  static String _cle(Iterable<String> mots) => mots.map(cleNom).join(' ');

  static String _colle(Iterable<String> mots) => _cle(mots).replaceAll(' ', '');

  static bool _proches(Iterable<String> h, Iterable<String> w, [double part = 0.6]) {
    final a = _colle(h), b = _colle(w);
    return _distance(a, b) <= part * max(a.length, b.length);
  }
}

typedef _Groupe = ({List<String> h, List<String> w});

/// Met en face les mots entendus et validés : un mot pour un, ou deux mots collés
/// (ou coupés) par la dictée. [fin] : mots entendus en trop à la fin. Null si les
/// deux noms sont trop différents.
({List<_Groupe> groupes, int fin})? _aligner(List<String> h, List<String> w) {
  ({List<_Groupe> groupes, int fin})? meilleur;
  var cout = double.infinity;
  for (var fin = 0; fin <= 2 && fin < h.length; fin++) {
    // « محمد ولد سالم » raccourci en « محمد » : le père n'est pas un mot en trop.
    if (fin > 0 && h.skip(h.length - fin - 1).any(estFilsDe)) continue;
    final debut = h.sublist(0, h.length - fin);
    if (!Apprentissage._proches(debut, w)) continue;
    final g = _enFace(debut, w);
    if (g == null) continue;
    final c = g.cout + (fin == 0 ? 0 : 2 + fin);
    if (c < cout) {
      cout = c;
      meilleur = (groupes: g.groupes, fin: fin);
    }
  }
  return meilleur;
}

({List<_Groupe> groupes, double cout})? _enFace(List<String> h, List<String> w) {
  const tailles = [(1, 1), (1, 2), (2, 1)];
  // couts[i][j] : le moins cher pour les i premiers mots de h et j premiers de w.
  final couts = [
    for (var i = 0; i <= h.length; i++) List.filled(w.length + 1, double.infinity),
  ];
  final choix = [
    for (var i = 0; i <= h.length; i++) List<(int, int)?>.filled(w.length + 1, null),
  ];
  couts[0][0] = 0;
  for (var i = 1; i <= h.length; i++) {
    for (var j = 1; j <= w.length; j++) {
      for (final (a, b) in tailles) {
        if (a > i || b > j) continue;
        final c = couts[i - a][j - b] +
            _distance(Apprentissage._colle(h.sublist(i - a, i)),
                Apprentissage._colle(w.sublist(j - b, j))) +
            (a + b - 2) * 0.5;
        if (c < couts[i][j]) {
          couts[i][j] = c;
          choix[i][j] = (a, b);
        }
      }
    }
  }
  if (couts[h.length][w.length].isInfinite) return null;
  final groupes = <_Groupe>[];
  var (i, j) = (h.length, w.length);
  while (i > 0) {
    final (a, b) = choix[i][j]!;
    groupes.add((h: h.sublist(i - a, i), w: w.sublist(j - b, j)));
    i -= a;
    j -= b;
  }
  return (groupes: groupes.reversed.toList(), cout: couts[h.length][w.length]);
}

/// Nombre de lettres à changer, ajouter ou enlever pour passer de [a] à [b].
int _distance(String a, String b) {
  var ligne = [for (var j = 0; j <= b.length; j++) j];
  for (var i = 1; i <= a.length; i++) {
    final suite = [i];
    for (var j = 1; j <= b.length; j++) {
      suite.add(min(min(ligne[j], suite[j - 1]) + 1,
          ligne[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)));
    }
    ligne = suite;
  }
  return ligne.last;
}
