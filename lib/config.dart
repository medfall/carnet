/// Valeurs lues dans env.json au moment de la compilation :
/// flutter run --dart-define-from-file=env.json
class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const powersyncUrl = String.fromEnvironment('POWERSYNC_URL');

  /// Adresse Sentry (rapports de plantage). Vide en développement : rien n'est envoyé.
  static const sentryDsn = String.fromEnvironment('SENTRY_DSN');

  /// Canal d'envoi du code de connexion : 'whatsapp' (par défaut) ou 'sms'.
  static const canalCode = String.fromEnvironment('CANAL_CODE', defaultValue: 'whatsapp');
  static bool get codeParWhatsapp => canalCode != 'sms';

  /// Application Android du projet Firebase (notifications au client). Ces valeurs
  /// ne sont pas secrètes. Vides : pas de notification, WhatsApp est proposé.
  static const firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static bool get pushPossible =>
      firebaseProjectId.isNotEmpty &&
      firebaseSenderId.isNotEmpty &&
      firebaseAppId.isNotEmpty &&
      firebaseApiKey.isNotEmpty;

  /// Indicatif de la Mauritanie.
  static const indicatif = '222';

  static bool get estComplete =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty && powersyncUrl.isNotEmpty;
}
