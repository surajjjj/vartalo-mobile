/// Everything that changes between brands and servers comes from config/app.json,
/// passed at build time with --dart-define-from-file. See README.md.
class Config {
  static const appName = String.fromEnvironment('APP_NAME', defaultValue: 'Vartalo');
  static const serverUrl = String.fromEnvironment('SERVER_URL');
  static const supportEmail = String.fromEnvironment('SUPPORT_EMAIL');

  /// Shows "Server address" on the login screen. For test builds and self-hosted buyers.
  static const serverEditable = bool.fromEnvironment('SERVER_EDITABLE');

  /// From google-services.json and GoogleService-Info.plist. Empty: no phone notifications.
  /// These values stand in every app and are not secrets.
  static const firebaseProject = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const firebaseSender = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const firebaseAndroidApp = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const firebaseAndroidKey = String.fromEnvironment('FIREBASE_ANDROID_API_KEY');
  static const firebaseIosApp = String.fromEnvironment('FIREBASE_IOS_APP_ID');
  static const firebaseIosKey = String.fromEnvironment('FIREBASE_IOS_API_KEY');
}
