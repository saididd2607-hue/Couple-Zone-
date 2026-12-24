/// Build-time configuration. Pass with:
///   flutter run --dart-define-from-file=env.json
/// Only the public ANON key belongs here. Never ship the service-role key.
class Env {
  // Public values (safe to ship): the project URL and the publishable/anon key.
  // Overridden by --dart-define / env.json when provided and non-empty.
  static const _defaultUrl = 'https://uatppfqdxzuwxmtpogmq.supabase.co';
  static const _defaultAnonKey = 'sb_publishable_EFcDTkpSAWpGJ5pcDt-J7w_qp6__NvI';
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: _defaultUrl);
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: _defaultAnonKey);
  /// Optional https landing page for invitation links (see invite-landing/).
  /// Empty = share only the code and the couplezone:// link.
  static const inviteLandingUrl = String.fromEnvironment('INVITE_LANDING_URL');
  static const googleEnabled = bool.fromEnvironment('GOOGLE_AUTH', defaultValue: false);

  /// Must match the intent-filter in AndroidManifest.xml and the Supabase
  /// Auth > URL Configuration > Redirect URLs list.
  static const authRedirect = 'io.supabase.couplezone://login-callback/';

  static bool get isConfigured => supabaseUrl.startsWith('https://') && supabaseAnonKey.length > 20;
}
