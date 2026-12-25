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

  /// Application Android du projet Firebase carnet-6b31b (notifications au client).
  /// Ces valeurs ne sont pas secrètes : elles sont lisibles dans tout APK publié.
  /// Vides : pas de notification, WhatsApp est proposé.
  static const firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID',
      defaultValue: 'carnet-6b31b');
  static const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID',
      defaultValue: '671629293610');
  static const firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID',
      defaultValue: '1:671629293610:android:5462a5ac2bf5f3d6f52b53');
  static const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY',
      defaultValue: 'AIzaSyCwVfBXLNsie3jUB9qNUFa3YAVrBo1oWmA');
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
