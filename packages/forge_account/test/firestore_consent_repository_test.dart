import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_account/src/data/firestore_consent_repository.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late FirestoreConsentRepository repository;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    repository = FirestoreConsentRepository(
      firestore,
      collection: 'users',
      field: 'settings.analyticsConsent',
    );
  });

  test('not answered without a user document or a boolean', () async {
    expect((await repository.watchConsent('u1').first).consent, isNull);
    await firestore.collection('users').doc('u1').set({
      'settings': {'analyticsConsent': 'yes'},
    });
    expect((await repository.watchConsent('u1').first).consent, isNull);
  });

  test('saves into settings without touching the rest', () async {
    await firestore.collection('users').doc('u1').set({
      'profile': {'goal': 'get_stronger'},
      'settings': {'weightUnit': 'lb'},
    });

    expect((await repository.saveConsent('u1', true)).isOk, isTrue);

    final doc = await firestore.collection('users').doc('u1').get();
    expect(doc.data(), {
      'profile': {'goal': 'get_stronger'},
      'settings': {'weightUnit': 'lb', 'analyticsConsent': true},
    });
    expect((await repository.watchConsent('u1').first).consent, isTrue);
  });

  test('follows changes', () async {
    final answers = expectLater(
      repository.watchConsent('u1').map((stored) => stored.consent),
      emitsInOrder([null, true, false]),
    );
    await pumpEventQueue();
    await repository.saveConsent('u1', true);
    await pumpEventQueue();
    await repository.saveConsent('u1', false);
    await answers;
  });

  test('a user only reads their own', () async {
    await repository.saveConsent('u2', true);
    expect((await repository.watchConsent('u1').first).consent, isNull);
  });

  test('a top-level field is written and read as well', () async {
    final top = FirestoreConsentRepository(
      firestore,
      collection: 'people',
      field: 'consent',
    );
    await firestore.collection('people').doc('u1').set({'name': 'A'});
    expect((await top.saveConsent('u1', false)).isOk, isTrue);
    final doc = await firestore.collection('people').doc('u1').get();
    expect(doc.data(), {'name': 'A', 'consent': false});
    expect((await top.watchConsent('u1').first).consent, isFalse);
  });
}
