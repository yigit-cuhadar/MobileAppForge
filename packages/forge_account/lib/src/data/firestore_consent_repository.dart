import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_firebase/forge_firebase.dart';

import '../domain/consent_repository.dart';

/// The answer at the dotted [field] of `{collection}/{uid}`, written with
/// a merge so the document's other fields, the rest of a map [field] lies
/// in included, stay as they are.
class FirestoreConsentRepository implements ConsentRepository {
  FirestoreConsentRepository(
    this._firestore, {
    required this.collection,
    required String field,
  }) : _path = field.split('.');

  final FirebaseFirestore _firestore;
  final String collection;
  final List<String> _path;

  @override
  Stream<StoredConsent> watchConsent(String uid) => _user(uid)
      // A cached snapshot is followed by the server's, which says whether
      // a missing answer is really missing.
      .snapshots(includeMetadataChanges: true)
      .map((snap) {
        // Anything but a boolean reads as not answered.
        Object? consent = snap.data();
        for (final key in _path) {
          consent = consent is Map ? consent[key] : null;
        }
        return (
          consent: consent is bool ? consent : null,
          fromServer: !snap.metadata.isFromCache,
        );
      })
      .distinct()
      .transform(
        StreamTransformer.fromHandlers(
          handleError: (error, stack, sink) {
            final failure =
                mapFirebaseError(error) ?? UnknownFailure('$error', error);
            Log.e('consent', failure.message, error, stack);
            sink.addError(failure, stack);
          },
        ),
      );

  @override
  Future<Result<void>> saveConsent(String uid, bool consent) => guard(() {
    Object value = consent;
    for (final key in _path.skip(1).toList().reversed) {
      value = {key: value};
    }
    return _user(uid).set({_path.first: value}, SetOptions(merge: true));
  }, mapper: mapFirebaseError);

  DocumentReference<Map<String, dynamic>> _user(String uid) =>
      _firestore.collection(collection).doc(uid);
}
