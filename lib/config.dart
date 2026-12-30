/// Everything that changes between brands and servers comes from config/app.json,
/// passed at build time with --dart-define-from-file. See README.md.
class Config {
  static const appName = String.fromEnvironment('APP_NAME', defaultValue: 'Vartalo');
  static const serverUrl = String.fromEnvironment('SERVER_URL');
  static const supportEmail = String.fromEnvironment('SUPPORT_EMAIL');

  /// Shows "Server address" on the login screen. For test builds and self-hosted buyers.
  static const serverEditable = bool.fromEnvironment('SERVER_EDITABLE');
}
