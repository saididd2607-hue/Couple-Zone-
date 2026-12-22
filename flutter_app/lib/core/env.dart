/// Build-time configuration. Pass with:
///   flutter run --dart-define-from-file=env.json
/// Only the public ANON key belongs here. Never ship the service-role key.
class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const googleEnabled = bool.fromEnvironment('GOOGLE_AUTH', defaultValue: false);

  /// Must match the intent-filter in AndroidManifest.xml and the Supabase
  /// Auth > URL Configuration > Redirect URLs list.
  static const authRedirect = 'io.supabase.couplezone://login-callback/';

  static bool get isConfigured => supabaseUrl.startsWith('https://') && supabaseAnonKey.length > 20;
}
