// ===== FILE: lib\qr_screen.dart =====
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'table_session_service.dart';
import 'theme.dart';

class QrScreen extends StatefulWidget {
  const QrScreen({super.key});

  static const int tableCount = 6;

  @override
  State<QrScreen> createState() => _QrScreenState();
}

class _QrScreenState extends State<QrScreen> {
  // One subscription per State (same pattern as dashboard/menu manager) so
  // flipping a switch doesn't resubscribe Firestore.
  late final Stream<QuerySnapshot> _sessionsStream = FirebaseFirestore.instance
      .collection('table_sessions')
      .snapshots();

  Future<void> _setActive(String table, bool active) async {
    try {
      // Writes {active, sessionId, updatedAt: serverTimestamp()} — matches
      // the firestore.rules shape exactly, so the write passes validation.
      await TableSessionService.setTableActive(table, active: active);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update table $table: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final origin = Uri.base.origin;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Table QR Codes'),
        actions: [
          TextButton.icon(
            onPressed: () => context.go('/admin'),
            icon: const Icon(Icons.dashboard),
            label: const Text('Dashboard'),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _sessionsStream,
        builder: (context, snap) {
          // tableId -> active from the latest snapshot.
          // A table with no document yet simply counts as inactive.
          final activeByTable = <String, bool>{};
          if (snap.hasData) {
            for (final doc in snap.data!.docs) {
              final d = doc.data() as Map<String, dynamic>;
              activeByTable[doc.id] = d['active'] == true;
            }
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: QrScreen.tableCount,
            itemBuilder: (context, i) {
              final table = '${i + 1}';
              final url = '$origin/#/?table=$table';
              final isActive = activeByTable[table] == true;

              return Card(
                margin: const EdgeInsets.only(bottom: 16),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Text(
                            'Table $table',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const Spacer(),
                          Text(
                            isActive ? 'Active' : 'Inactive',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: isActive
                                  ? const Color(0xFF15803D)
                                  : softGrey,
                            ),
                          ),
                          // NEW: customers are blocked until this table's
                          // session doc says active:true — staff flip it here,
                          // right next to the QR they hand out.
                          Switch(
                            value: isActive,
                            onChanged: (v) => _setActive(table, v),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Dim QRs for inactive tables so nobody prints a code
                      // customers can't actually use.
                      Opacity(
                        opacity: isActive ? 1 : 0.35,
                        child: QrImageView(data: url, size: 180),
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        url,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
