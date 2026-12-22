import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:couple_zone/core/utils.dart';

void main() {
  group('validators', () {
    test('email', () {
      expect(validateEmail(''), 'v_required');
      expect(validateEmail('not-an-email'), 'v_email');
      expect(validateEmail('a@b'), 'v_email');
      expect(validateEmail(' love@example.com '), isNull);
    });
    test('password', () {
      expect(validatePassword(''), 'v_required');
      expect(validatePassword('abc1'), 'v_password_short');
      expect(validatePassword('abcdefgh'), 'v_password_weak');
      expect(validatePassword('12345678'), 'v_password_weak');
      expect(validatePassword('abcdefg1'), isNull);
    });
    test('required', () {
      expect(validateRequired('  '), 'v_required');
      expect(validateRequired('x'), isNull);
    });
  });

  group('stableHash', () {
    test('is deterministic and non-negative', () {
      final a = stableHash('couple-2026-12-20');
      expect(a, stableHash('couple-2026-12-20'));
      expect(a, isNonNegative);
      expect(stableHash('a'), isNot(stableHash('b')));
    });
  });

  test('randomToken has requested length', () {
    expect(randomToken(16).length, 16);
    expect(randomToken(16), isNot(randomToken(16)));
  });

  test('hexColor parses and falls back', () {
    expect(hexColor('#FF0000'), const Color(0xFFFF0000));
    expect(hexColor('nope'), isNotNull);
  });
}
