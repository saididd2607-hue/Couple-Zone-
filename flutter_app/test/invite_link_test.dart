import 'package:flutter_test/flutter_test.dart';
import 'package:couple_zone/state/invite_link_controller.dart';

void main() {
  test('parses custom-scheme and landing-page links', () {
    expect(InviteLinkController.parse(Uri.parse('couplezone://invite?code=abcd2345')), 'ABCD2345');
    expect(InviteLinkController.parse(Uri.parse('https://example.com/invite.html?code=ABCD2345')), 'ABCD2345');
  });
  test('rejects malformed or unrelated links', () {
    expect(InviteLinkController.parse(Uri.parse('couplezone://invite?code=short')), isNull);
    expect(InviteLinkController.parse(Uri.parse('couplezone://invite')), isNull);
    expect(InviteLinkController.parse(Uri.parse('https://example.com/other?code=ABCD2345')), isNull);
    expect(InviteLinkController.parse(Uri.parse('io.supabase.couplezone://login-callback/?code=ABCD2345')), isNull);
  });
  test('extractCode accepts a raw code or a pasted link', () {
    expect(InviteLinkController.extractCode(' abcd2345 '), 'ABCD2345');
    expect(InviteLinkController.extractCode('couplezone://invite?code=ABCD2345'), 'ABCD2345');
    expect(InviteLinkController.extractCode('hello world'), isNull);
  });
}
