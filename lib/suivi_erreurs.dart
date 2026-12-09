import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'config.dart';

/// Lance l'appli. Si SENTRY_DSN a été fourni à la compilation, les plantages
/// sont envoyés à Sentry ; sinon (développement) rien n'est envoyé.
Future<void> lancerAvecSuivi(FutureOr<void> Function() appli) async {
  if (Config.sentryDsn.isEmpty) {
    await appli();
    return;
  }
  await SentryFlutter.init(
    (o) {
      o.dsn = Config.sentryDsn;
      o.environment = kReleaseMode ? 'production' : 'dev';
      // Vie privée : ni adresse IP, ni capture d'écran, ni arbre des widgets
      // (ils montreraient les noms des clients et les montants).
      o.sendDefaultPii = false;
      o.attachScreenshot = false;
      o.attachViewHierarchy = false;
      o.beforeSend = nettoyerEvenement;
      o.beforeBreadcrumb = nettoyerFilAriane;
    },
    appRunner: appli,
  );
}

/// Signale à Sentry un envoi refusé définitivement par le serveur.
/// On n'envoie que la table, le type d'opération, le code d'erreur et le nombre
/// d'écritures abandonnées : jamais les données (nom du client, montant, téléphone).
void signalerEnvoiRefuse({
  String? table,
  String? typeOp,
  required String code,
  String? message,
  int abandonnees = 1,
}) {
  if (Config.sentryDsn.isEmpty) return;
  Sentry.captureMessage(
    'Envoi refusé : ${table ?? '?'} ($code)',
    level: SentryLevel.warning,
    withScope: (scope) {
      scope.setTag('table', table ?? '?');
      scope.setTag('type_op', typeOp ?? '?');
      scope.setTag('code', code);
      scope.setContexts('refus', {'message': masquer(message), 'ecritures_abandonnees': abandonnees});
    },
  );
}

// Suites de 3 chiffres ou plus : numéros de téléphone, montants, codes reçus.
final _chiffres = RegExp(r'\d{3,}');
// Valeurs citées par Postgres, par exemple « Key (telephone)=(22212345678) ».
final _valeursSql = RegExp(r'=\([^)]*\)');

/// Retire d'un texte ce qui pourrait désigner un client ou un montant.
String? masquer(String? texte) =>
    texte?.replaceAll(_valeursSql, '=(…)').replaceAll(_chiffres, '#');

/// Nettoie un rapport d'erreur avant son envoi à Sentry.
SentryEvent? nettoyerEvenement(SentryEvent e, Hint hint) {
  e.user = null;
  e.request = null;
  e.serverName = null;
  final message = e.message;
  if (message != null) {
    message.formatted = masquer(message.formatted)!;
    message.template = masquer(message.template);
    message.params = null;
  }
  for (final x in e.exceptions ?? const <SentryException>[]) {
    x.value = masquer(x.value);
  }
  return e;
}

/// Nettoie le « fil d'Ariane » (ce qui s'est passé juste avant l'erreur).
Breadcrumb? nettoyerFilAriane(Breadcrumb? b, Hint hint) {
  if (b == null) return null;
  // Les debugPrint de l'appli peuvent contenir des numéros de téléphone.
  if (b.category == 'console') return null;
  b.message = masquer(b.message);
  final data = b.data;
  if (data != null) {
    b.data = data.map((k, v) => MapEntry(k, v is String ? masquer(v) : v));
  }
  return b;
}
