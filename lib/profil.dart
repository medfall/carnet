import 'package:shared_preferences/shared_preferences.dart';

/// « Je suis client », retenu pour ne pas reposer la question à chaque
/// ouverture tant qu'aucun boutiquier n'a noté le numéro. Oublié à la
/// déconnexion. Le choix « boutiquier » n'a pas besoin d'être retenu : la
/// boutique créée suffit.
const _cle = 'profil_client';

Future<bool> estProfilClient() async =>
    (await SharedPreferences.getInstance()).getBool(_cle) ?? false;

Future<void> retenirProfilClient() async =>
    (await SharedPreferences.getInstance()).setBool(_cle, true);

Future<void> oublierProfil() async =>
    (await SharedPreferences.getInstance()).remove(_cle);
