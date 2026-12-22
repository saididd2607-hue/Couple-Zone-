import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:couple_zone/models/models.dart';
import 'package:couple_zone/core/strings.dart';

void main() {
  final json = jsonDecode(File('assets/data/content.json').readAsStringSync()) as Map<String, dynamic>;

  test('bundled content has 300+ bilingual activities in 11 categories', () {
    final cats = (json['categories'] as List).map((e) => Category.fromJson(Map<String, dynamic>.from(e))).toList();
    final acts = (json['activities'] as List).map((e) => Activity.fromJson(Map<String, dynamic>.from(e))).toList();
    expect(cats.length, 11);
    expect(acts.length, greaterThanOrEqualTo(300));
    final catIds = cats.map((c) => c.id).toSet();
    for (final a in acts) {
      expect(catIds.contains(a.categoryId), isTrue, reason: a.titleEn);
      expect(a.titleEn.isNotEmpty && a.titleSw.isNotEmpty, isTrue);
      expect(a.descEn.isNotEmpty && a.descSw.isNotEmpty, isTrue);
      expect(a.minutes, inInclusiveRange(1, 1440));
    }
    expect(acts.map((a) => a.id).toSet().length, acts.length);
  });

  test('games parse', () {
    final games = (json['games'] as List).map((e) => GameItem.fromJson(Map<String, dynamic>.from(e))).toList();
    expect(games, isNotEmpty);
    for (final g in games.where((g) => g.type == 'would_you_rather')) {
      expect(g.options.length, 2);
    }
  });

  test('every game type has name, description and how-to in both languages', () {
    for (final t in ['would_you_rather', 'truth_or_dare', 'who_knows', 'guess_my_answer', 'romantic_questions', 'memory_challenge', 'daily']) {
      for (final lang in ['en', 'sw']) {
        expect(Strings.of(lang, 'game_$t'), isNot('game_$t'));
        expect(Strings.of(lang, 'howto_$t'), isNot('howto_$t'));
      }
    }
  });

  test('en and sw key sets match and placeholders substitute', () {
    expect(Strings.enKeys, Strings.swKeys);
    expect(Strings.of('sw', 'hello_name', {'name': 'Amina'}), contains('Amina'));
    expect(Strings.of('en', 'round_of', {'n': '2', 'total': '5'}), 'Round 2 of 5');
  });
}
