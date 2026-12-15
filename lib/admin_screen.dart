import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';
import 'admin_gate.dart';
import 'chime.dart';
import 'order_status.dart';
import 'theme.dart';
import 'web_tools.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  // FIX (B4): unbounded stream read the ENTIRE order history on every open.
  // 60 newest tickets is plenty for a live board; the Today strip below uses
  // its own ranged query so KPIs stay complete regardless of this cap.
  late final Stream<QuerySnapshot> _stream = FirebaseFirestore.instance
      .collection('orders')
      .orderBy('createdAt', descending: true)
      .limit(60)
      .snapshots();

  // FIX (midnight): late-final captured start-of-today ONCE — a dashboard
  // left open overnight reported yesterday. Cached per-DATE instead; the
  // 30s ticker's setState rebuilds and picks up the new day automatically.
  Stream<QuerySnapshot>? _todayStream;
  DateTime? _todayFor;

  Stream<QuerySnapshot> _todayOrders() {
    final day = _startOfToday();
    if (_todayStream == null || _todayFor != day) {
      _todayFor = day;
      _todayStream = FirebaseFirestore.instance
          .collection('orders')
          .where('createdAt', isGreaterThanOrEqualTo: day)
          .orderBy('createdAt', descending: true)
          .snapshots();
    }
    return _todayStream!;
  }

  late final Stream<QuerySnapshot> _tablesStream = FirebaseFirestore.instance
      .collection('table_sessions')
      .snapshots();

  late final Stream<QuerySnapshot> _ratingsStream = FirebaseFirestore.instance
      .collection('ratings')
      .orderBy('createdAt', descending: true)
      .limit(1)
      .snapshots();

  Map<String, String> _prevStatus = {};
  bool _primed = false;
  bool _hideDone = false; // NEW: kitchen board can hide served/cancelled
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
    setTabTitle(cafeName); // clear the "(n) Live Orders" badge
    super.dispose();
  }

  DateTime _startOfToday() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  String _span(Duration d) {
    if (d.isNegative) return 'just now';
    if (d.inMinutes < 1) return '<1m';
    if (d.inMinutes < 60) return '${d.inMinutes}m';
    if (d.inHours < 24) return '${d.inHours}h ${d.inMinutes % 60}m';
    return '${d.inDays}d';
  }

  String _age(DateTime? created) =>
      created == null ? '…' : _span(DateTime.now().difference(created));

  String _payLabel(Map<String, dynamic> d) {
    final method = d['paymentMethod'] as String? ?? 'counter';
    final payStatus = d['paymentStatus'] as String? ?? 'pending';
    if (method == 'online') return 'paid online';
    return payStatus == 'paid' ? 'paid at counter' : 'TO PAY';
  }

  // NEW (B9): one funnel for every write — failures surface as snackbars.
  Future<void> _guarded(Future<void> Function() op, String label) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await op();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('$label failed: $e')));
    }
  }

  // NEW: lifecycle timestamps ride along with the status change (the
  // updated firestore.rules allow exactly these keys). They freeze the
  // ticket's age AND feed the Avg-prep KPI.
  Future<void> _setStatus(DocumentReference ref, String v) => _guarded(
    () => ref.update({
      'status': v,
      if (v == 'served') 'servedAt': FieldValue.serverTimestamp(),
      if (v == 'cancelled') 'cancelledAt': FieldValue.serverTimestamp(),
    }),
    'Status update',
  );

  // NEW: day-end CSV, generated client-side from today's ranged query.
  // \uFEFF BOM so Excel opens UTF-8 (₹, ×, —) correctly.
  Future<void> _exportCsv() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final snap = await FirebaseFirestore.instance
          .collection('orders')
          .where('createdAt', isGreaterThanOrEqualTo: _startOfToday())
          .orderBy('createdAt', descending: true)
          .get();
      if (snap.docs.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(content: Text('No orders today to export.')),
        );
        return;
      }
      String esc(String s) => '"${s.replaceAll('"', '""')}"';
      final rows = <String>[
        'time,table,name,phone,items,total,method,payment,status',
      ];
      for (final doc in snap.docs) {
        final d = doc.data();
        final created = (d['createdAt'] as Timestamp?)?.toDate();
        final items = ((d['items'] as List?) ?? [])
            .map((e) {
              final note = (e['note'] as String?)?.trim() ?? '';
              final base = '${e['qty']}x ${e['name']}';
              return note.isEmpty ? base : '$base ($note)';
            })
            .join('; ');
        rows.add(
          [
            created != null ? fmtTime(created) : '',
            esc('${d['table'] ?? ''}'),
            esc('${d['name'] ?? ''}'),
            esc('${d['phone'] ?? ''}'),
            esc(items),
            ((d['total'] as num?) ?? 0).toStringAsFixed(2),
            '${d['paymentMethod'] ?? 'counter'}',
            '${d['paymentStatus'] ?? 'pending'}',
            '${d['status'] ?? 'new'}',
          ].join(','),
        );
      }
      final n = DateTime.now();
      final date =
          '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
      downloadText('onelife-sales-$date.csv', '\uFEFF${rows.join('\n')}');
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    // FIX (B5): icon+label buttons overflowed the AppBar on phones.
    final compact = MediaQuery.of(context).size.width < 640;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Orders'),
        actions: [
          if (compact)
            IconButton(
              tooltip: 'Menu manager',
              icon: const Icon(Icons.restaurant_menu),
              onPressed: () => context.go('/menu'),
            )
          else
            TextButton.icon(
              onPressed: () => context.go('/menu'),
              icon: const Icon(Icons.restaurant_menu),
              label: const Text('Menu'),
            ),
          if (compact)
            IconButton(
              tooltip: 'Table QRs',
              icon: const Icon(Icons.qr_code),
              onPressed: () => context.go('/qr'),
            )
          else
            TextButton.icon(
              onPressed: () => context.go('/qr'),
              icon: const Icon(Icons.qr_code),
              label: const Text('Table QRs'),
            ),
          // Overflow keeps the AppBar tidy at every width.
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) {
              if (v == 'export') _exportCsv();
              if (v == 'toggleDone') setState(() => _hideDone = !_hideDone);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'export',
                child: Text('Export today (CSV)'),
              ),
              PopupMenuItem(
                value: 'toggleDone',
                child: Text(_hideDone ? 'Show completed' : 'Hide completed'),
              ),
            ],
          ),
          IconButton(
            tooltip: 'Lock staff area',
            icon: const Icon(Icons.lock_outline_rounded),
            onPressed: () {
              AdminSession.lock();
              context.go('/');
            },
          ),
          const SoundToggle(),
        ],
        bottom: _todayStrip(),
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

          // Beep once per ticket entering 'new'. FIX: _prevStatus used to
          // grow forever; rebuilt from THIS snapshot so memory is bounded
          // by the 60-doc limit.
          final seen = <String, String>{};
          var newCount = 0;
          for (final doc in raw) {
            final d = doc.data() as Map<String, dynamic>;
            final s = d['status'] as String? ?? 'new';
            if (_primed && s == 'new' && _prevStatus[doc.id] != 'new') {
              playNewOrderBeep();
            }
            if (s == 'new') newCount++;
            seen[doc.id] = s;
          }
          _prevStatus = seen;
          _primed = true;

          // Unread badge on the browser tab — staff notice new tickets
          // even while looking at another tab.
          setTabTitle(newCount > 0 ? '($newCount) Live Orders' : 'Live Orders');

          // Nulls (server timestamp in flight) sort FIRST = newest.
          final docs = [...raw]
            ..sort((a, b) {
              final ta = (a.data() as Map)['createdAt'] as Timestamp?;
              final tb = (b.data() as Map)['createdAt'] as Timestamp?;
              if (ta == null && tb == null) return 0;
              if (ta == null) return -1;
              if (tb == null) return 1;
              return tb.toDate().compareTo(ta.toDate());
            });

          final visible = _hideDone
              ? docs.where((doc) {
                  final s = (doc.data() as Map)['status'] as String? ?? 'new';
                  return s != 'served' && s != 'cancelled';
                }).toList()
              : docs;

          if (visible.isEmpty) {
            return const Center(
              child: Text(
                'All caught up — no active tickets.\n'
                'Use ⋮ → Show completed to see history.',
                textAlign: TextAlign.center,
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: visible.length,
            itemBuilder: (context, i) {
              final doc = visible[i];
              final d = doc.data() as Map<String, dynamic>;
              return _ticket(d, doc);
            },
          );
        },
      ),
    );
  }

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

  PreferredSizeWidget _todayStrip() {
    return PreferredSize(
      preferredSize: const Size.fromHeight(88), // was 76 — pairs with _statTile
      child: StreamBuilder<QuerySnapshot>(
        stream: _todayOrders(),
        builder: (context, snap) {
          int count = 0;
          double collected = 0, toCollect = 0;
          int prepN = 0;
          Duration prepSum = Duration.zero;
          if (snap.hasData) {
            for (final doc in snap.data!.docs) {
              count++;
              final d = doc.data() as Map<String, dynamic>;
              final status = d['status'] as String? ?? 'new';
              if (status == 'cancelled') continue;
              final t = (d['total'] as num? ?? 0).toDouble();
              final paid =
                  d['paymentMethod'] == 'online' ||
                  d['paymentStatus'] == 'paid';
              if (paid) {
                collected += t;
              } else {
                toCollect += t;
              }
              final created = (d['createdAt'] as Timestamp?)?.toDate();
              final served = (d['servedAt'] as Timestamp?)?.toDate();
              if (status == 'served' &&
                  created != null &&
                  served != null &&
                  !served.isBefore(created)) {
                prepN++;
                prepSum += served.difference(created);
              }
            }
          }
          return SizedBox(
            height: 88, // must match preferredSize exactly
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                _statTile('Orders today', snap.hasError ? '—' : '$count'),
                _statTile(
                  'Collected today',
                  snap.hasError ? '—' : money(collected),
                  valueColor: terracotta,
                ),
                _statTile(
                  'To collect',
                  snap.hasError ? '—' : money(toCollect),
                  valueColor: const Color(0xFFB45309),
                ),
                _statTile(
                  'Avg prep',
                  prepN == 0 ? '—' : _span(prepSum ~/ prepN),
                  valueColor: const Color(0xFF2563EB),
                ),
                _openTablesTile(),
                _latestRatingTile(),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _openTablesTile() {
    return StreamBuilder<QuerySnapshot>(
      stream: _tablesStream,
      builder: (context, snap) {
        int open = 0;
        if (snap.hasData) {
          for (final doc in snap.data!.docs) {
            if ((doc.data() as Map)['active'] == true) open++;
          }
        }
        return _statTile('Open tables', snap.hasError ? '—' : '$open');
      },
    );
  }

  Widget _latestRatingTile() {
    return StreamBuilder<QuerySnapshot>(
      stream: _ratingsStream,
      builder: (context, snap) {
        if (snap.hasError || !snap.hasData || snap.data!.docs.isEmpty) {
          return _statTile('Latest rating', '—');
        }
        final d = snap.data!.docs.first.data() as Map<String, dynamic>;
        final stars = ((d['stars'] as num?)?.toInt() ?? 0).clamp(0, 5);
        final s = '★' * stars + '☆' * (5 - stars);
        return _statTile(
          'Latest rating',
          s,
          valueColor: const Color(0xFFE8A317),
        );
      },
    );
  }

  Widget _statTile(String label, String value, {Color? valueColor}) {
    return Container(
      constraints: const BoxConstraints(minWidth: 150),
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: softGrey,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          // FIX (6px overflow): 76px strip left 38px for ~44px of text.
          // Now 88px strip + 8px padding = 54px budget. scaleDown also
          // stops big totals (₹12,345.00) wrapping at narrow tile widths.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: valueColor ?? inkBlack,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ticket(Map<String, dynamic> d, QueryDocumentSnapshot doc) {
    final status = d['status'] as String? ?? 'new';
    final created = (d['createdAt'] as Timestamp?)?.toDate();
    final name = (d['name'] as String?)?.trim();
    final orderNote = (d['orderNote'] as String?)?.trim() ?? '';
    final phone = ((d['phone'] as String?) ?? '').trim();

    // FIX (B8): "waiting 3h" kept ticking on served/cancelled tickets.
    // Freeze the clock at the lifecycle timestamp when we have it.
    String wait;
    if (status == 'served' || status == 'cancelled') {
      final end =
          ((status == 'served' ? d['servedAt'] : d['cancelledAt'])
                  as Timestamp?)
              ?.toDate();
      wait = (created != null && end != null)
          ? 'took ${_span(end.difference(created))}'
          : (status == 'served' ? 'served' : 'cancelled');
    } else {
      wait = 'waiting ${_age(created)}';
    }

    // FIX: served-but-unpaid tickets showed done_all with no menu, so the
    // bill could never be settled. Keep the menu alive while payment is
    // pending; only fully-done tickets get the static icon.
    final canPay =
        (d['paymentStatus'] as String? ?? 'pending') == 'pending' &&
        status != 'cancelled';
    final steps = _nextSteps(status);

    final itemLines = ((d['items'] as List?) ?? []).map((e) {
      final note = (e['note'] as String?)?.trim() ?? '';
      final base = '${e['qty']}× ${e['name']}';
      return note.isEmpty ? base : '$base  —  $note';
    }).toList();

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: statusColor(status),
              child: Text(
                d['table']?.toString() ?? '?',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Table ${d['table'] ?? '?'} · '
                          '${money((d['total'] as num?) ?? 0)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      // NEW: unmissable flag on untouched tickets.
                      if (status == 'new')
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: terracotta,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'NEW',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      if (steps.isEmpty && !canPay)
                        const Icon(Icons.done_all, color: Colors.grey)
                      else
                        PopupMenuButton<String>(
                          onSelected: (v) => v == 'pay'
                              ? _guarded(
                                  () => doc.reference.update({
                                    'paymentStatus': 'paid',
                                  }),
                                  'Mark paid',
                                )
                              : _setStatus(doc.reference, v),
                          itemBuilder: (_) => [
                            ...steps,
                            if (canPay)
                              const PopupMenuItem(
                                value: 'pay',
                                child: Text('Mark paid'),
                              ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  for (final line in itemLines)
                    Text(
                      line,
                      style: const TextStyle(fontSize: 14, color: inkBlack),
                    ),
                  if (orderNote.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF3E0),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFFB74D)),
                      ),
                      child: Text(
                        '📝 $orderNote',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF9A3412),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    '${(name == null || name.isEmpty) ? 'Guest' : name}'
                    '${phone.isNotEmpty ? ' · 📱 $phone' : ''}'
                    ' · ${created != null ? fmtTime(created) : '…'}'
                    ' · $wait'
                    ' · ${statusLabel(status)} · ${_payLabel(d)}',
                    style: const TextStyle(fontSize: 12, color: softGrey),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
