import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
// functions:start
import 'package:{{APP_NAME}}/app/functions_region.dart';
// functions:end
import 'package:{{APP_NAME}}/features/feedback/feedback_module.dart';

/// The values the app hands forge_support and forge_account, against the
/// rules and functions that must agree with them.
void main() {
  final rules = File('firestore.rules').readAsStringSync();

  test('feedback lives where the rules look, from the sources they accept', () {
    expect(FeedbackModule.path('u1'), 'users/u1/${FeedbackModule.collection}');
    final users = rules.indexOf('match /users/{uid} {');
    final feedback = rules.indexOf(
      'match /${FeedbackModule.collection}/{id} {',
    );
    expect(users, isNot(-1));
    expect(feedback, greaterThan(users));
    final accepted = RegExp(r'data\.source in \[([^\]]*)\]')
        .firstMatch(rules)!
        .group(1)!;
    expect([
      for (final quoted in accepted.split(','))
        quoted.trim().replaceAll("'", ''),
    ], FeedbackModule.sources);
  });
  // functions:start

  test('Apple revocation uses the iOS bundle id as its client', () {
    final bundle = RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);')
        .allMatches(
          File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync(),
        )
        .map((match) => match.group(1)!)
        .firstWhere((id) => !id.endsWith('.RunnerTests'));
    expect(
      File('functions/src/config.ts').readAsStringSync(),
      contains('clientId: "$bundle",'),
    );
  });

  test('callables are called in the region the functions run in', () {
    expect(
      File('functions/src/config.ts').readAsStringSync(),
      contains('export const REGION = "$functionsRegion";'),
    );
  });
  // functions:end
}
