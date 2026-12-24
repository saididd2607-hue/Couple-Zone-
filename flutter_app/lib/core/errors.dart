import 'package:supabase_flutter/supabase_flutter.dart';
import 'utils.dart';

/// Maps any exception to a translation key (starting with `err_`) or, for
/// messages written by our own SQL functions, to the raw readable message.
String errorKey(Object e) {
  if (isNetworkError(e)) return 'err_network';
  if (e is AuthException) {
    final m = e.message.toLowerCase();
    if (m.contains('token has expired') || m.contains('otp') || m.contains('invalid token')) return 'err_otp_invalid';
    if (m.contains('invalid login')) return 'err_invalid_login';
    if (m.contains('not confirmed')) return 'err_email_not_confirmed';
    if (m.contains('already registered') || m.contains('already been registered')) return 'err_already_registered';
    if (m.contains('rate limit') || m.contains('too many')) return 'err_rate_limit';
    if (m.contains('password') && m.contains('characters')) return 'v_password_short';
    return 'err_generic';
  }
  if (e is PostgrestException) {
    final m = e.message;
    if (m.contains('Invalid or expired invitation code')) return 'err_invite_invalid';
    if (m.contains('cannot accept your own')) return 'err_invite_own';
    if (m.contains('Too many attempts')) return 'err_invite_throttle';
    if (m.contains('already belong')) return 'err_already_in_couple';
    if (m.contains('Leave your current couple')) return 'err_already_in_couple';
    if (m.contains('already complete')) return 'err_couple_full';
    if (e.code == '42501') return 'err_not_allowed';
    return 'err_generic';
  }
  if (e is StorageException) return 'err_upload';
  return 'err_generic';
}
