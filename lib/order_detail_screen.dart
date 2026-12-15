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
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.update({
        'status': 'cancelled',
        'cancelledAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('Could not cancel: $e')));
      return;
    }
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Order cancelled.'),
        action: SnackBarAction(
          label: 'UNDO',
          onPressed: () async {
            try {
              // Rules allow cancelled→new with cancelledAt REMOVED.
              await ref.update({
                'status': 'new',
                'cancelledAt': FieldValue.delete(),
              });
            } catch (e) {
              if (!mounted) return;
              messenger.showSnackBar(
                SnackBar(content: Text('Undo failed: $e')),
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _orderAgain(Map<String, dynamic> d) async {
    final messenger = ScaffoldMessenger.of(context);
    if (Cart.instance.catalog.isEmpty) {
      try {
        final snap = await FirebaseFirestore.instance.collection('menu').get();
        Cart.instance.catalog = {
          for (final doc in snap.docs) doc.id: MenuItem.fromDoc(doc),
        };
      } catch (e) {
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(content: Text('Could not load the menu: $e')),
        );
        return;
      }
    }
    final wanted = <String, int>{};
    var skipped = 0;
    // FIX (B3): safe casts — one imported/hand-edited order doc must not
    // red-screen this button. Duplicate ids accumulate instead of overwriting.
    for (final e in (d['items'] as List?) ?? []) {
      final id = e is Map ? e['id'] as String? : null;
      final qty = e is Map ? ((e['qty'] as num?)?.toInt() ?? 0) : 0;
      final m = id == null ? null : Cart.instance.catalog[id];
      if (m == null || !m.available || qty <= 0) {
        skipped++;
      } else {
        wanted[id!] = (wanted[id] ?? 0) + qty; // addMany caps at 99
      }
    }
    if (!mounted) return;
    if (wanted.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('None of those items are available right now.'),
        ),
      );
      return; // stay here instead of dumping the user on an empty menu
    }
    Cart.instance.addMany(wanted);
    messenger.showSnackBar(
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
            // Only adopt on an actual change — adopt now writes sessionStorage,
            // so don't do it on every snapshot of every rebuild.
            if (orderTable != null &&
                orderTable.toString() != TableSession.table) {
              TableSession.adopt(orderTable.toString());
            }

            if (_primed && _prev != 'ready' && status == 'ready') {
              playReadyChime();
            }
            _prev = status;
            _primed = true;

            final created = (d['createdAt'] as Timestamp?)?.toDate();
            final idx = statusIndex(status);
            final items = (d['items'] as List?) ?? [];
            final orderNote = (d['orderNote'] as String?)?.trim() ?? '';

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
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          e['name'].toString(),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (((e['note'] as String?)?.trim() ??
                                                '')
                                            .isNotEmpty)
                                          Text(
                                            'Note: ${e['note']}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: softGrey,
                                            ),
                                          ),
                                      ],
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
                          if (orderNote.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF3E0),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFFFFB74D),
                                ),
                              ),
                              child: Text(
                                '📝 $orderNote',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF9A3412),
                                ),
                              ),
                            ),
                          ],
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
