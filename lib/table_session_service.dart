import 'package:cloud_firestore/cloud_firestore.dart';

class TableSessionService {
  static final CollectionReference _sessions = FirebaseFirestore.instance
      .collection('table_sessions');

  static Stream<DocumentSnapshot> watchTable(String tableId) {
    return _sessions.doc(tableId).snapshots();
  }

  static Future<void> setTableActive(
    String tableId, {
    required bool active,
  }) async {
    final sessionId = active
        ? '${tableId}_${DateTime.now().millisecondsSinceEpoch}'
        : 'closed_${DateTime.now().millisecondsSinceEpoch}';
    await _sessions.doc(tableId).set({
      'active': active,
      'sessionId': sessionId,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
