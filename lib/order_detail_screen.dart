import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';
import 'cart.dart';
import 'chime.dart';
import 'menu.dart';
import 'order_status.dart';
import 'theme.dart';
import 'session.dart';

class OrderDetailScreen extends StatefulWidget {
  final String id;
  const OrderDetailScreen({super.key, required this.id});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  String? _prev;
  bool _primed = false;

  Future<void> _cancel(DocumentReference ref) async {
    await ref.update({'status': 'cancelled'});
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Order cancelled.'),
        action: SnackBarAction(
          label: 'UNDO',
          onPressed: () => ref.update({'status': 'new'}),
        ),
      ),
    );
  }

  Future<void> _orderAgain(Map<String, dynamic> d) async {
    if (Cart.instance.catalog.isEmpty) {
      final snap = await FirebaseFirestore.instance.collection('menu').get();
      Cart.instance.catalog = {
        for (final doc in snap.docs) doc.id: MenuItem.fromDoc(doc),
      };
    }
    final wanted = <String, int>{};
    var skipped = 0;
    // Null-safe: an order doc with a missing items list must not crash here.
    for (final e in (d['items'] as List?) ?? []) {
      final id = e['id'] as String;
      final m = Cart.instance.catalog[id];
      if (m == null || !m.available) {
        skipped++;
      } else {
        wanted[id] = (e['qty'] as num).toInt();
      }
    }
    if (wanted.isNotEmpty) Cart.instance.addMany(wanted);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          skipped > 0
              ? '${wanted.length} item(s) added; $skipped unavailable.'
              : 'Items added to your cart.',
        ),
      ),
    );
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final ref = FirebaseFirestore.instance.collection('orders').doc(widget.id);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: cream,
        leading: IconButton(
          tooltip: 'Back to my orders',
          icon: const Icon(Icons.arrow_back_rounded, color: espresso),
          onPressed: () => context.go('/orders'),
        ),
        title: Text(
          'Order #${shortRef(widget.id)}',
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
        child: StreamBuilder<DocumentSnapshot>(
          stream: ref.snapshots(),
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: Text(
                  'Could not load order: ${snap.error}',
                  style: const TextStyle(color: softGrey),
                ),
              );
            }
            if (!snap.hasData) {
              return const Center(
                child: CircularProgressIndicator(color: espresso),
              );
            }
            if (!snap.data!.exists) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('🔍', style: TextStyle(fontSize: 44)),
                    const SizedBox(height: 12),
                    const Text(
                      'This order no longer exists.',
                      style: TextStyle(color: softGrey),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => context.go('/'),
                      child: const Text('Back to menu'),
                    ),
                  ],
                ),
              );
            }

            final d = snap.data!.data() as Map<String, dynamic>;
            final status = d['status'] as String? ?? 'new';

            // FIX: refreshing a deep link (/#/order/<id>) used to reset the
            // in-memory table to '1', so "Back to my orders" then showed
            // table 1's history instead of this order's table. Re-adopt the
            // table from the order document itself — a no-op when it is
            // already correct.
            final orderTable = d['table'];
            if (orderTable != null) TableSession.adopt(orderTable.toString());

            if (_primed && _prev != 'ready' && status == 'ready') {
              playReadyChime();
            }
            _prev = status;
            _primed = true;

            final created = (d['createdAt'] as Timestamp?)?.toDate();
            final idx = statusIndex(status);
            final items = (d['items'] as List?) ?? [];

            return Scrollbar(
              thumbVisibility: true,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Table ${d['table']} · ${d['name'] ?? 'Guest'}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                    color: inkBlack,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: statusColor(
                                    status,
                                  ).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  statusLabel(status),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                    color: statusColor(status),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            created != null
                                ? 'Placed at ${fmtTime(created)}'
                                : 'Placing…',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 16),
                          if (status == 'cancelled')
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEE2E2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                'This order was cancelled. Nothing will be prepared.',
                                style: TextStyle(
                                  color: Color(0xFFB91C1C),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            )
                          else
                            for (int i = 0; i < timeline.length; i++)
                              _timelineRow(
                                timeline[i],
                                i,
                                idx,
                                status,
                                i == timeline.length - 1,
                              ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Items',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 10),
                          for (final e in items)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                children: [
                                  Container(
                                    width: 26,
                                    height: 26,
                                    decoration: BoxDecoration(
                                      color: emojiTint,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      '${e['qty']}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                        color: espresso,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      e['name'].toString(),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    money(
                                      (e['price'] as num? ?? 0) *
                                          (e['qty'] as num? ?? 0),
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: terracotta,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const Divider(height: 20),
                          Row(
                            children: [
                              const Text(
                                'Total',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                money((d['total'] as num?) ?? 0),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                  color: inkBlack,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            d['paymentMethod'] == 'online'
                                ? 'Paid by card · ref ${d['txnId'] ?? ''}'
                                : 'Pay at the counter · ${d['paymentStatus'] == 'paid' ? 'settled' : 'pending'}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (status == 'new')
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFDC2626),
                        side: const BorderSide(
                          color: Color(0xFFDC2626),
                          width: 1.4,
                        ),
                      ),
                      onPressed: () => _cancel(ref),
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('Cancel order'),
                    ),
                  if (status == 'preparing' || status == 'ready')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        'The kitchen has started — call staff to make changes.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () => _orderAgain(d),
                    icon: const Icon(Icons.replay_rounded),
                    label: const Text('Order these again'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _timelineRow(String step, int i, int idx, String status, bool last) {
    final done = i <= idx;
    final current = i == idx;
    final color = done ? statusColor(status) : hairline;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: current ? 16 : 12,
              height: current ? 16 : 12,
              margin: const EdgeInsets.only(top: 2),
              decoration: BoxDecoration(
                color: done ? statusColor(status) : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(
                  color: done ? statusColor(status) : softGrey,
                  width: 2,
                ),
              ),
            ),
            if (!last) Container(width: 2, height: 26, color: color),
          ],
        ),
        const SizedBox(width: 12),
        Padding(
          padding: EdgeInsets.only(bottom: last ? 0 : 14),
          child: Text(
            statusLabel(step),
            style: TextStyle(
              fontWeight: current ? FontWeight.w800 : FontWeight.w600,
              fontSize: current ? 15 : 13,
              color: done ? inkBlack : softGrey,
            ),
          ),
        ),
      ],
    );
  }
}
