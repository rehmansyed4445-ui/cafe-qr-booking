import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';
import 'chime.dart';
import 'order_status.dart';
import 'session.dart';
import 'theme.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _search = TextEditingController();
  String _filter = 'all';
  bool _newest = true;

  // FIX (perf): the stream used to be recreated in build(), so every
  // keystroke in the search box resubscribed Firestore and flashed the
  // spinner. Cache it, keyed by table in case a fresh QR scan changes it.
  Stream<QuerySnapshot>? _stream;
  String? _streamTable;
  String? _streamSession;

  Stream<QuerySnapshot> _tableOrders() {
    final t = TableSession.table;
    final s = TableSession.sessionId;
    if (_stream == null || _streamTable != t || _streamSession != s) {
      _streamTable = t;
      _streamSession = s;
      _stream = FirebaseFirestore.instance
          .collection('orders')
          .where('table', isEqualTo: t)
          .where('sessionId', isEqualTo: s) // FILTER BY DEVICE
          .snapshots();
    }
    return _stream!;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: cream,
        leading: IconButton(
          tooltip: 'Back to menu',
          icon: const Icon(Icons.arrow_back_rounded, color: espresso),
          onPressed: () => context.go('/'),
        ),
        title: Text(
          'My orders · Table ${TableSession.table}',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: inkBlack,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Home',
            icon: const Icon(Icons.home_rounded, color: espresso),
            onPressed: () => context.go('/'),
          ),
          const SoundToggle(),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search by item or order #…',
                  prefixIcon: const Icon(Icons.search_rounded, color: softGrey),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: softGrey,
                          ),
                          onPressed: () {
                            _search.clear();
                            setState(() {});
                          },
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  _chip('All', 'all'),
                  const SizedBox(width: 8),
                  _chip('Active', 'active'),
                  const SizedBox(width: 8),
                  _chip('Done', 'done'),
                  const Spacer(),
                  IconButton(
                    tooltip: _newest ? 'Newest first' : 'Oldest first',
                    icon: Icon(
                      _newest
                          ? Icons.arrow_downward_rounded
                          : Icons.arrow_upward_rounded,
                      color: espresso,
                      size: 20,
                    ),
                    onPressed: () => setState(() => _newest = !_newest),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: _tableOrders(),
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Center(
                      child: Text(
                        'Could not load orders: ${snap.error}',
                        style: const TextStyle(color: softGrey),
                      ),
                    );
                  }
                  if (!snap.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(color: espresso),
                    );
                  }
                  final q = _search.text.trim().toLowerCase();
                  final docs = snap.data!.docs.where((doc) {
                    final d = doc.data() as Map<String, dynamic>;
                    final s = d['status'] as String? ?? 'new';
                    if (_filter == 'active' && !activeStatuses.contains(s)) {
                      return false;
                    }
                    if (_filter == 'done' && s != 'served') return false;
                    if (q.isEmpty) return true;
                    final items = ((d['items'] as List?) ?? [])
                        .map((e) => e['name'].toString().toLowerCase())
                        .join(' ');
                    return items.contains(q) ||
                        shortRef(doc.id).toLowerCase().contains(q);
                  }).toList();

                  docs.sort((a, b) {
                    final ta = (a.data() as Map)['createdAt'] as Timestamp?;
                    final tb = (b.data() as Map)['createdAt'] as Timestamp?;
                    final da = ta?.toDate() ?? DateTime.now();
                    final db = tb?.toDate() ?? DateTime.now();
                    return _newest ? db.compareTo(da) : da.compareTo(db);
                  });

                  if (docs.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text('🧾', style: TextStyle(fontSize: 44)),
                          const SizedBox(height: 12),
                          Text(
                            q.isNotEmpty || _filter != 'all'
                                ? 'Nothing matches this view.'
                                : 'No orders yet at this table.',
                            style: const TextStyle(color: softGrey),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton(
                            onPressed: () => context.go('/'),
                            child: const Text('Browse the menu'),
                          ),
                        ],
                      ),
                    );
                  }

                  return Scrollbar(
                    thumbVisibility: true,
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: docs.length,
                      itemBuilder: (context, i) => _card(docs[i]),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, String value) {
    final selected = _filter == value;
    return InkWell(
      onTap: () => setState(() => _filter = value),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? espresso : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? espresso : hairline),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13,
            color: selected ? Colors.white : inkBlack,
          ),
        ),
      ),
    );
  }

  Widget _card(QueryDocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    final status = d['status'] as String? ?? 'new';
    final created = (d['createdAt'] as Timestamp?)?.toDate();
    // Null-safe: one bad doc (emulator hand-edit, import) must not
    // red-screen the whole history list.
    final items = ((d['items'] as List?) ?? [])
        .map((e) => '${e['qty']}× ${e['name']}')
        .join('  ·  ');

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => context.go('/order/${doc.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '#${shortRef(doc.id)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: terracotta,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor(status).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      statusLabel(status),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                        color: statusColor(status),
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (created != null)
                    Text(
                      fmtTime(created),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: softGrey,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(items, style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    money((d['total'] as num?) ?? 0),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: inkBlack,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    d['paymentMethod'] == 'online'
                        ? 'Card · paid'
                        : 'Counter · ${d['paymentStatus'] == 'paid' ? 'paid' : 'pending'}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
