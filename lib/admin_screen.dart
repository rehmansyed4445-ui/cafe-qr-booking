import 'dart:async';
import 'admin_gate.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';

import 'chime.dart';
import 'order_status.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  // FIX (perf): this stream used to be created inline in build(), so every
  // rebuild (each status update, each 30s tick, each sheet opening) made a
  // brand-new Firestore subscription — loading flash + extra reads. Create
  // it once per State.
  late final Stream<QuerySnapshot> _stream = FirebaseFirestore.instance
      .collection('orders')
      .orderBy('createdAt', descending: true)
      .snapshots();

  final Map<String, String> _prevStatus = {};
  bool _primed = false;

  // Waiting age is computed from the wall clock, so tickets need a periodic
  // repaint even when no Firestore snapshot arrives.
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _age(DateTime? created) {
    if (created == null) return '…';
    final d = DateTime.now().difference(created);
    if (d.isNegative) return 'just now'; // server clock a touch ahead
    if (d.inMinutes < 1) return '<1m';
    if (d.inMinutes < 60) return '${d.inMinutes}m';
    if (d.inHours < 24) return '${d.inHours}h ${d.inMinutes % 60}m';
    return '${d.inDays}d';
  }

  // FIX (correctness): the old ticket hard-coded "· paid" for EVERY order,
  // so staff could never tell which counter orders were still unpaid.
  String _payLabel(Map<String, dynamic> d) {
    final method = d['paymentMethod'] as String? ?? 'counter';
    final payStatus = d['paymentStatus'] as String? ?? 'pending';
    if (method == 'online') return 'paid online';
    return payStatus == 'paid' ? 'paid at counter' : 'TO PAY';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Orders'),
        actions: [
          TextButton.icon(
            onPressed: () => context.go('/menu'),
            icon: const Icon(Icons.restaurant_menu),
            label: const Text('Menu'),
          ),
          TextButton.icon(
            onPressed: () => context.go('/qr'),
            icon: const Icon(Icons.qr_code),
            label: const Text('Table QRs'),
          ),
          // NEW: Lock button to reset the static session
          IconButton(
            tooltip: 'Lock staff area',
            icon: const Icon(Icons.lock_outline_rounded),
            onPressed: () {
              AdminSession.isUnlocked = false;
              context.go('/');
            },
          ),
          const SoundToggle(),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _stream,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final raw = snap.data!.docs;
          if (raw.isEmpty) {
            return const Center(
              child: Text(
                'No orders yet.\nPlace one from the customer page!',
                textAlign: TextAlign.center,
              ),
            );
          }

          // NEW (roadmap item #1): beep once when a ticket first appears as
          // "new" (or returns to "new" after a customer UNDO). Backlog that
          // is already on screen when the dashboard opens stays silent.
          for (final doc in raw) {
            final d = doc.data() as Map<String, dynamic>;
            final s = d['status'] as String? ?? 'new';
            if (_primed && s == 'new' && _prevStatus[doc.id] != 'new') {
              playNewOrderBeep();
            }
            _prevStatus[doc.id] = s;
          }
          _primed = true;

          // FIX (sorting): orders written a moment ago have a null createdAt
          // (server timestamp still in flight). Firestore sorts nulls LAST in
          // a descending query, so brand-new tickets popped up at the BOTTOM.
          // Re-sort locally, nulls (i.e. newest) first.
          final docs = [...raw]
            ..sort((a, b) {
              final ta = (a.data() as Map)['createdAt'] as Timestamp?;
              final tb = (b.data() as Map)['createdAt'] as Timestamp?;
              if (ta == null && tb == null) return 0;
              if (ta == null) return -1;
              if (tb == null) return 1;
              return tb.toDate().compareTo(ta.toDate());
            });

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final doc = docs[i];
              final d = doc.data() as Map<String, dynamic>;
              return _ticket(d, doc);
            },
          );
        },
      ),
    );
  }

  // Only legal next steps in the workflow new→preparing→ready→served, so one
  // stray tap can't skip kitchen stages (the old menu offered every status
  // from any ticket).
  List<PopupMenuEntry<String>> _nextSteps(String status) {
    final next = switch (status) {
      'new' => const ['preparing', 'cancelled'],
      'preparing' => const ['ready', 'cancelled'],
      'ready' => const ['served', 'cancelled'],
      _ => const <String>[],
    };
    return [
      for (final v in next)
        PopupMenuItem(
          value: v,
          child: Text(v == 'cancelled' ? 'Cancel order' : 'Mark $v'),
        ),
    ];
  }

  Widget _ticket(Map<String, dynamic> d, QueryDocumentSnapshot doc) {
    final status = d['status'] as String? ?? 'new';
    // Null-safe: one hand-edited/bad doc must not red-screen the whole list.
    final items = ((d['items'] as List?) ?? [])
        .map((e) => '${e['qty']}× ${e['name']}')
        .join(', ');
    // serverTimestamp arrives a moment after the local write — null-safe
    final created = (d['createdAt'] as Timestamp?)?.toDate();
    final name = (d['name'] as String?)?.trim();
    final subtitle =
        '${(name == null || name.isEmpty) ? 'Guest' : name} · $items\n'
        '${created != null ? fmtTime(created) : '…'}'
        ' · waiting ${_age(created)}'
        ' · ${statusLabel(status)} · ${_payLabel(d)}';

    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: statusColor(status),
          child: Text(
            d['table']?.toString() ?? '?',
            style: const TextStyle(color: Colors.white),
          ),
        ),
        title: Text(
          'Table ${d['table'] ?? '?'} · ${money((d['total'] as num?) ?? 0)}',
        ),
        subtitle: Text(subtitle, maxLines: 3, overflow: TextOverflow.ellipsis),
        isThreeLine: true,
        trailing: status == 'served' || status == 'cancelled'
            ? const Icon(Icons.done_all, color: Colors.grey)
            : PopupMenuButton<String>(
                onSelected: (v) => doc.reference.update({'status': v}),
                itemBuilder: (_) => _nextSteps(status),
              ),
      ),
    );
  }
}
