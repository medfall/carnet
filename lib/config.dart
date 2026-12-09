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

  /// Indicatif de la Mauritanie.
  static const indicatif = '222';

  static bool get estComplete =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty && powersyncUrl.isNotEmpty;
}
