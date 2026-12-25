import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Coffre du téléphone (Keystore Android, Trousseau iOS) :
/// clé de chiffrement de la base et empreinte du code PIN.
const _coffre = FlutterSecureStorage();

const _cleBase = 'cle_base';
const _pinEmpreinte = 'pin_empreinte';
const _pinSel = 'pin_sel';
const _pinEchecs = 'pin_echecs';

/// Nombre d'essais avant la déconnexion forcée.
const essaisPinMax = 5;

/// Longueur du code PIN.
const longueurPin = 4;

String _aleatoire(int octets) {
  final r = Random.secure();
  return base64UrlEncode(List<int>.generate(octets, (_) => r.nextInt(256)));
}

/// Clé SQLCipher de la base locale, créée au premier lancement.
/// Elle ne quitte jamais le téléphone.
Future<String> cleDeChiffrement() async {
  final existante = await _coffre.read(key: _cleBase);
  if (existante != null) return existante;
  final cle = _aleatoire(32);
  await _coffre.write(key: _cleBase, value: cle);
  return cle;
}

/// Change à chaque demande de verrouillage : main.dart redemande alors le code.
final demandeVerrou = ValueNotifier<int>(0);

/// « Se déconnecter » : verrouille et ferme l'appli. La session et les données
/// restent sur le téléphone, seul le code PIN est redemandé au retour.
/// Un iPhone ne laisse pas une appli se fermer : elle reste sur l'écran du code.
Future<void> quitterAppli() async {
  demandeVerrou.value++;
  await SystemNavigator.pop();
}

/// Vrai si une clé existait déjà (la base actuelle est donc chiffrée).
Future<bool> cleExiste() async => await _coffre.read(key: _cleBase) != null;

String _empreinte(String pin, String sel) =>
    sha256.convert(utf8.encode('$sel:$pin')).toString();

Future<bool> pinDefini() async => await _coffre.read(key: _pinEmpreinte) != null;

Future<void> definirPin(String pin) async {
  final sel = _aleatoire(16);
  await _coffre.write(key: _pinSel, value: sel);
  await _coffre.write(key: _pinEmpreinte, value: _empreinte(pin, sel));
  await _coffre.delete(key: _pinEchecs);
}

/// Vérifie le code. Renvoie le nombre d'essais restants (0 = bloqué),
/// ou null si le code est bon.
Future<int?> verifierPin(String pin) async {
  final sel = await _coffre.read(key: _pinSel) ?? '';
  final attendu = await _coffre.read(key: _pinEmpreinte);
  if (attendu != null && _empreinte(pin, sel) == attendu) {
    await _coffre.delete(key: _pinEchecs);
    return null;
  }
  final echecs = int.parse(await _coffre.read(key: _pinEchecs) ?? '0') + 1;
  await _coffre.write(key: _pinEchecs, value: '$echecs');
  return max(0, essaisPinMax - echecs);
}

/// Oublie le code PIN (à la déconnexion). La clé de la base reste.
Future<void> effacerPin() async {
  await _coffre.delete(key: _pinEmpreinte);
  await _coffre.delete(key: _pinSel);
  await _coffre.delete(key: _pinEchecs);
}
