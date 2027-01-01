import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Monnaie dans laquelle le boutiquier tape et lit les montants sur ce téléphone.
/// Les boutiquiers comptent en MRO (ancienne ouguiya), les banques en MRU.
///
/// La base, le serveur et les calculs restent TOUJOURS en MRU (colonnes `*_mru`) :
/// une dette garde sa valeur si on change de monnaie ou si un autre téléphone
/// utilise l'autre, et un paiement bancaire se fait avec le montant enregistré,
/// sans conversion. On convertit seulement ici, à la saisie et à l'affichage.
enum Monnaie {
  mro('MRO', 10),
  mru('MRU', 1);

  const Monnaie(this.code, this.parMru);

  final String code;

  /// Combien il en faut pour faire 1 MRU.
  final int parMru;

  /// Montant saisi -> MRU. Null s'il ne fait pas un nombre entier de MRU
  /// (1 505 MRO) : la plus petite pièce courante vaut 1 MRU, soit 10 MRO.
  int? versMru(int saisi) => saisi % parMru == 0 ? saisi ~/ parMru : null;

  int depuisMru(int montantMru) => montantMru * parMru;
}

final monnaie = ValueNotifier<Monnaie>(Monnaie.mro);

Future<void> chargerMonnaie() async {
  final code = (await SharedPreferences.getInstance()).getString('monnaie');
  monnaie.value = code == Monnaie.mru.code ? Monnaie.mru : Monnaie.mro;
}

Future<void> changerMonnaie(Monnaie m) async {
  monnaie.value = m;
  await (await SharedPreferences.getInstance()).setString('monnaie', m.code);
}
