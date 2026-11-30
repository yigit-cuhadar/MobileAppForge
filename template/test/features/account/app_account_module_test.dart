import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_account/forge_account.dart';
import 'package:{{APP_NAME}}/features/account/account_module.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late FirestoreConsentRepository consent;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    consent = FirestoreConsentRepository(
      firestore,
      collection: AppAccountModule.consentCollection,
      field: AppAccountModule.consentField,
    );
  });

  test('consent is read and written in the settings map of the user '
      'document, as the rules allow', () async {
    await consent.saveConsent('u1', false);
    final doc = await firestore.collection('users').doc('u1').get();
    expect(doc.data(), {
      'settings': {'analyticsConsent': false},
    });
    expect((await consent.watchConsent('u1').first).consent, isFalse);

    final rules = File('firestore.rules').readAsStringSync();
    expect(
      rules,
      contains('match /${AppAccountModule.consentCollection}/{uid} {'),
    );
    expect(rules, contains("data.keys().hasOnly(['settings'])"));
    expect(
      rules,
      contains("data.settings.keys().hasOnly(['analyticsConsent'])"),
    );
  });

  test('consent is opt-in, the same for telemetry and the switch', () {
    expect(AppAccountModule.collectUnanswered, isFalse);
    expect(
      File('lib/app/bootstrap.dart').readAsStringSync(),
      contains('collectUnanswered: AppAccountModule.collectUnanswered,'),
    );
  });
  // functions:start

  test('the delete function is the one the functions export', () {
    expect(
      File('functions/src/index.ts').readAsStringSync(),
      contains('export const ${AppAccountModule.deleteFunction} ='),
    );
  });
  // functions:end
}
