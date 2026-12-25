import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:powersync_sqlcipher/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../config.dart';
import '../notifications.dart';
import '../profil.dart';
import '../push.dart';
import '../reglages.dart';
import '../suivi_erreurs.dart';
import '../securite.dart';
import 'schema.dart';

/// La base locale, ouverte une fois au démarrage.
late final PowerSyncDatabase db;

const _uuid = Uuid();

/// Identifiant UUID v7 (trié par date), créé sur le téléphone.
/// Une opération renvoyée après une coupure garde le même id : le serveur ne la compte qu'une fois.
String nouvelId() => _uuid.v7();

/// Date et heure actuelles en UTC, au format ISO 8601 attendu par PostgreSQL.
String maintenant() => DateTime.now().toUtc().toIso8601String();

SupabaseClient get supabase => Supabase.instance.client;

String? get utilisateurId => supabase.auth.currentUser?.id;

/// Ouvre la base locale, chiffrée avec SQLCipher.
/// La clé est créée au premier lancement et gardée dans le coffre du téléphone.
Future<void> ouvrirBase() async {
  final dossier = await getApplicationSupportDirectory();
  final chemin = p.join(dossier.path, 'carnet_chiffre.db');

  // Ancienne base non chiffrée (versions de test) : elle est supprimée.
  // Les données reviennent du serveur à la prochaine synchronisation.
  final ancienne = File(p.join(dossier.path, 'carnet.db'));
  if (await ancienne.exists()) {
    for (final suffixe in ['', '-wal', '-shm']) {
      final f = File('${ancienne.path}$suffixe');
      if (await f.exists()) await f.delete();
    }
  }

  // Une base chiffrée sans sa clé (coffre vidé) ne peut plus être lue : on repart de zéro.
  if (!await cleExiste()) {
    for (final suffixe in ['', '-wal', '-shm']) {
      final f = File('$chemin$suffixe');
      if (await f.exists()) await f.delete();
    }
  }

  final cle = await cleDeChiffrement();
  db = PowerSyncDatabase.withFactory(
    PowerSyncSQLCipherOpenFactory(path: chemin, key: cle),
    schema: schema,
  );
  await db.initialize();
}

/// Démarre la synchronisation avec le serveur (à appeler une fois connecté).
Future<void> demarrerSync() async {
  await db.connect(connector: SupabaseConnector());
}

/// Déconnexion : arrête la synchro et efface les données du téléphone.
Future<void> seDeconnecter() async {
  await oublierTelephone();
  // Le choix appartient au compte, pas à la prochaine personne sur ce téléphone.
  await changerNotifCredit(true);
  await db.disconnectAndClear();
  await effacerPin();
  await oublierProfil();
  await annulerRappel();
  await supabase.auth.signOut();
}

/// Relie ce compte aux boutiques où le patron l'a ajouté par son numéro.
Future<void> rejoindreBoutiques() async {
  try {
    await supabase.rpc('rejoindre_boutiques');
  } catch (e) {
    debugPrint('rejoindre_boutiques : $e');
  }
}

/// Fait le lien entre PowerSync et Supabase :
/// - fetchCredentials donne le jeton de connexion Supabase à PowerSync ;
/// - uploadData envoie la file d'attente locale vers Supabase.
class SupabaseConnector extends PowerSyncBackendConnector {
  /// Erreurs qui ne se résoudront pas en réessayant (données refusées, droits).
  /// La ligne est mise de côté dans `erreurs_sync` pour ne pas bloquer la file.
  static final _erreursDefinitives = [
    RegExp(r'^22...$'), // donnée invalide
    RegExp(r'^23...$'), // contrainte non respectée
    RegExp(r'^42501$'), // droits insuffisants (RLS)
    RegExp(r'^P0001$'), // refus d'un déclencheur
  ];

  /// Colonnes booléennes côté PostgreSQL, stockées en 0 / 1 sur le téléphone.
  static const _booleens = {'actif', 'archive'};

  static Map<String, dynamic> _versServeur(Map<String, dynamic>? opData) {
    final donnees = Map<String, dynamic>.of(opData ?? const {});
    for (final cle in _booleens) {
      final v = donnees[cle];
      if (v is num) donnees[cle] = v != 0;
    }
    return donnees;
  }

  @override
  Future<PowerSyncCredentials?> fetchCredentials() async {
    final session = supabase.auth.currentSession;
    if (session == null) return null;
    final expire = session.expiresAt;
    return PowerSyncCredentials(
      endpoint: Config.powersyncUrl,
      token: session.accessToken,
      userId: session.user.id,
      expiresAt: expire == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(expire * 1000),
    );
  }

  @override
  void invalidateCredentials() {
    // Le jeton a expiré : on demande à Supabase d'en générer un nouveau.
    supabase.auth.refreshSession().ignore();
  }

  @override
  Future<void> uploadData(PowerSyncDatabase database) async {
    final transaction = await database.getNextCrudTransaction();
    if (transaction == null) return;

    CrudEntry? enCours;
    try {
      for (final op in transaction.crud) {
        enCours = op;
        final table = supabase.from(op.table);
        switch (op.op) {
          case UpdateType.put:
            final donnees = _versServeur(op.opData);
            donnees['id'] = op.id;
            if (op.table == 'operations') {
              // Ajout seul : si l'opération est déjà sur le serveur, on ne fait rien.
              await table.upsert(donnees, ignoreDuplicates: true);
            } else {
              await table.upsert(donnees);
            }
          case UpdateType.patch:
            await table.update(_versServeur(op.opData)).eq('id', op.id);
          case UpdateType.delete:
            await table.delete().eq('id', op.id);
        }
      }
      await transaction.complete();
    } on PostgrestException catch (e) {
      final code = e.code ?? '';
      if (_erreursDefinitives.any((r) => r.hasMatch(code))) {
        debugPrint('Envoi refusé définitivement ($code) : ${e.message}');
        // Toutes les écritures de la transaction à partir de celle refusée sont
        // abandonnées par complete() : on les garde toutes, avec un résumé lisible,
        // pour que le boutiquier sache exactement quoi ressaisir.
        final ops = transaction.crud;
        final debut = enCours == null ? 0 : ops.indexOf(enCours);
        signalerEnvoiRefuse(
          table: enCours?.table,
          typeOp: enCours?.op.name,
          code: code,
          message: e.message,
          abandonnees: ops.length - (debut < 0 ? 0 : debut),
        );
        for (final op in ops.skip(debut < 0 ? 0 : debut)) {
          await database.execute(
            'INSERT INTO erreurs_sync (id, table_nom, ligne_id, type_op, client_nom, code, message, donnees, cree_le) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [
              nouvelId(),
              op.table,
              op.id,
              op.op.name,
              await _nomClient(database, op),
              code,
              e.message,
              jsonEncode(op.opData),
              maintenant(),
            ],
          );
        }
        await transaction.complete();
      } else {
        // Erreur passagère (réseau, serveur) : PowerSync réessaiera plus tard.
        rethrow;
      }
    }
  }

  /// Nom du client concerné, lu avant que la synchro n'efface la ligne
  /// du téléphone (le serveur ne la connaît pas).
  static Future<String?> _nomClient(PowerSyncDatabase database, CrudEntry op) async {
    final d = op.opData ?? const {};
    if (op.table == 'clients' && d['nom'] is String) return d['nom'] as String;
    final id = switch (op.table) {
      'clients' => op.id,
      'operations' || 'rappels' => d['client_id'],
      _ => null,
    };
    if (id == null) return null;
    final r = await database.getOptional('SELECT nom FROM clients WHERE id = ?', [id]);
    return r?['nom'] as String?;
  }
}
