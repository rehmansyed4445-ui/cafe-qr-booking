// ===== FILE: lib\order_screen.dart =====
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';
import 'cart.dart';
import 'chime.dart';
import 'menu.dart';
import 'order_status.dart';
import 'payment_service.dart';
import 'rating_prompt.dart';
import 'session.dart';
import 'table_session_service.dart';
import 'theme.dart';
import 'package:flutter/services.dart';

class OrderScreen extends StatefulWidget {
  final String? initialTable;
  const OrderScreen({super.key, this.initialTable});

  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  final _search = TextEditingController();
  final _payment = MockPaymentService();

  String _category = 'All';
  bool _placing = false;
  bool _justPlaced = false;
  String? _orderId;
  bool _primed = false;
  final Map<String, String> _prevStatus = {};

  Stream<QuerySnapshot>? _menuStreamCached;
  Stream<QuerySnapshot>? _ordersStreamCached;
  String? _ordersStreamTable;
  Stream<DocumentSnapshot>? _sessionStreamCached;
  String? _sessionStreamTable;
  String? _ordersStreamSession;

  @override
  void initState() {
    super.initState();
    if (widget.initialTable != null && widget.initialTable!.trim().isNotEmpty) {
      TableSession.adopt(widget.initialTable, fromQr: true);
    }
    Cart.instance.addListener(_onCartChanged);
    _menuStreamCached = FirebaseFirestore.instance
        .collection('menu')
        .orderBy('name')
        .snapshots();
  }

  @override
  void dispose() {
    Cart.instance.removeListener(_onCartChanged);
    _search.dispose();
    super.dispose();
  }

  void _onCartChanged() {
    if (mounted) setState(() {});
  }

  Stream<QuerySnapshot> _activeOrdersStream() {
    final t = TableSession.table;
    final s = TableSession.sessionId; // Capture local session
    if (_ordersStreamCached == null ||
        _ordersStreamTable != t ||
        _ordersStreamSession != s) {
      _ordersStreamTable = t;
      _ordersStreamSession = s;
      _ordersStreamCached = FirebaseFirestore.instance
          .collection('orders')
          .where('table', isEqualTo: t)
          .where('sessionId', isEqualTo: s) // FILTER BY DEVICE
          .snapshots();
    }
    return _ordersStreamCached!;
  }

  Stream<DocumentSnapshot> _tableSessionStream() {
    final t = TableSession.table;
    if (_sessionStreamCached == null || _sessionStreamTable != t) {
      _sessionStreamTable = t;
      _sessionStreamCached = TableSessionService.watchTable(t);
    }
    return _sessionStreamCached!;
  }

  void _add(String itemId) {
    Cart.instance.add(itemId);
    playAddTick();
  }

  void _openCart() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ReviewSheet(onConfirm: _placeOrder),
    );
  }

  Future<void> _placeOrder(
    String name,
    String phone,
    String orderNote,
    String method,
  ) async {
    if (_placing) return;

    final removed = Cart.instance.pruneUnavailable();
    if (removed.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${removed.length} unavailable item(s) removed from your cart.',
          ),
        ),
      );
    }

    final payload = Cart.instance.buildValidatedPayload();
    if (payload == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please add valid items to your cart.')),
        );
      }
      return;
    }

    final cleanOrderNote = orderNote.trim().length > 200
        ? orderNote.trim().substring(0, 200)
        : orderNote.trim();

    setState(() => _placing = true);

    try {
      String txn = '';
      String paymentStatus = 'pending';

      if (method == 'online') {
        final res = await _payment.payDeposit(payload.computedTotal);
        if (!res.success) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(res.error ?? 'Payment failed.')),
          );
          return;
        }
        txn = res.transactionId;
        paymentStatus = 'paid';
      }

      final ref = await FirebaseFirestore.instance.collection('orders').add({
        'table': TableSession.table,
        'sessionId': TableSession.sessionId,
        'name': name,
        'phone': phone,
        'orderNote': cleanOrderNote,
        'items': payload.lineItems,
        'total': payload.computedTotal,
        'status': 'new',
        'paymentMethod': method,
        'paymentStatus': paymentStatus,
        'txnId': txn,
        'createdAt': FieldValue.serverTimestamp(),
      });

      Cart.instance.clear();
      if (!mounted) return;
      setState(() {
        _justPlaced = true;
        _orderId = ref.id;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not place order: $e')));
    } finally {
      if (mounted) {
        setState(() => _placing = false);
      }
    }
  }

  Widget _chip(String label, {bool dark = false}) => Container(
    margin: const EdgeInsets.only(left: 8),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: dark ? const Color(0x28FFFFFF) : hairline,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: dark ? Colors.white : inkBlack,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
    ),
  );

  Widget _emojiTile(String emoji, double size) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: emojiTint,
      borderRadius: BorderRadius.circular(size * 0.28),
    ),
    alignment: Alignment.center,
    child: Text(emoji, style: TextStyle(fontSize: size * 0.5)),
  );

  Widget _outsideSessionGuard(BuildContext context, {String? reason}) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: const BoxDecoration(
                      color: emojiTint,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.qr_code_scanner_rounded,
                      size: 36,
                      color: espresso,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Active table QR required',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    reason ??
                        'Scan the QR code at an active table in $cafeName to place dine-in orders.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => context.go('/orders'),
                        icon: const Icon(Icons.receipt_long_rounded, size: 18),
                        label: const Text('Table orders'),
                      ),
                      const SizedBox(width: 10),
                      TextButton(
                        onPressed: () => context.go('/admin'),
                        child: const Text('Staff login'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const RatingPromptCard(
                    title: 'Outside or wrapping up?',
                    subtitle:
                        'Rate your experience with $cafeName or leave a quick note.',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: _tableSessionStream(),
      builder: (context, snap) {
        if (snap.hasError) {
          return _outsideSessionGuard(
            context,
            reason:
                'Unable to verify Table ${TableSession.table} session right now.',
          );
        }
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator(color: espresso)),
          );
        }

        final rawData = snap.data?.data();
        final docData = rawData is Map<String, dynamic>
            ? rawData
            : <String, dynamic>{};
        final serverActive = docData['active'] == true;

        if (!TableSession.hasActiveQrSession || !serverActive) {
          return _outsideSessionGuard(
            context,
            reason: !TableSession.hasActiveQrSession
                ? 'Please scan a table QR code to start a dine-in session.'
                : 'Table ${TableSession.table} does not currently have an active dine-in session.',
          );
        }
        if (_justPlaced) return _success();

        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                _hero(),
                _searchBar(),
                // FIX: Constrain the tracker height so it never pushes the
                // menu off-screen when an order is placed.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: _tracker(),
                  ),
                ),
                Expanded(child: _menu()),
              ],
            ),
          ),
          bottomNavigationBar: _cartBar(),
        );
      },
    );
  }

  Widget _hero() => Container(
    margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(
        colors: [espresso, espressoSoft],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                cafeName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            const SoundToggle(onDark: true),
            _chip('Table ${TableSession.table}', dark: true),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Expanded(
              child: Text(
                cafeTagline,
                style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 14),
              ),
            ),
            TextButton.icon(
              onPressed: () => context.go('/orders'),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              icon: const Icon(Icons.receipt_long_rounded, size: 18),
              label: const Text(
                'My orders',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _searchBar() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
    child: TextField(
      controller: _search,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: 'Search the menu…',
        prefixIcon: const Icon(Icons.search_rounded, color: softGrey),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close_rounded, color: softGrey),
                onPressed: () {
                  _search.clear();
                  setState(() {});
                },
              ),
      ),
    ),
  );

  Widget _tracker() {
    return StreamBuilder<QuerySnapshot>(
      stream: _activeOrdersStream(),
      builder: (context, snap) {
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(
              'Live status unavailable: ${snap.error}',
              style: const TextStyle(color: softGrey, fontSize: 12),
            ),
          );
        }
        if (!snap.hasData || snap.data!.docs.isEmpty) {
          _primed = true;
          return const SizedBox.shrink();
        }
        // Filter active statuses locally to avoid Firestore composite index errors
        final activeDocs = snap.data!.docs.where((doc) {
          final s = (doc.data() as Map)['status'] as String? ?? 'new';
          return activeStatuses.contains(s);
        }).toList();

        if (activeDocs.isEmpty) {
          _primed = true;
          return const SizedBox.shrink();
        }

        final all = [...activeDocs]
          ..sort((a, b) {
            final ta = (a.data() as Map)['createdAt'] as Timestamp?;
            final tb = (b.data() as Map)['createdAt'] as Timestamp?;
            return (tb?.toDate() ?? DateTime.now()).compareTo(
              ta?.toDate() ?? DateTime.now(),
            );
          });

        for (final doc in all) {
          final s = (doc.data() as Map)['status'] as String? ?? 'new';
          if (_primed && _prevStatus[doc.id] != 'ready' && s == 'ready') {
            playReadyChime();
          }
          _prevStatus[doc.id] = s;
        }
        _primed = true;

        final docs = all.where((doc) {
          final c = (doc.data() as Map)['createdAt'] as Timestamp?;
          if (c == null) return true;
          return DateTime.now().difference(c.toDate()) <
              const Duration(hours: 2);
        }).toList();

        if (docs.isEmpty) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.receipt_long_rounded,
                    size: 16,
                    color: softGrey,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Your orders',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => context.go('/orders'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 32),
                    ),
                    child: const Text('View all'),
                  ),
                ],
              ),
              for (final doc in docs.take(2))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _trackerCard(doc),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _trackerCard(QueryDocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    final status = d['status'] as String? ?? 'new';
    final idx = statusIndex(status);
    final items = ((d['items'] as List?) ?? [])
        .map((e) => '${e['qty']}× ${e['name']}')
        .join('  ·  ');
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => context.go('/order/${doc.id}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          // FIX (B7): the stripe Container had width but no height; under
          // CrossAxisAlignment.start + unbounded height it collapsed to 0px.
          // IntrinsicHeight + stretch sizes it to the card's content height.
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 4,
                  decoration: BoxDecoration(
                    color: statusColor(status),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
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
                          const Spacer(),
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: statusColor(status),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            statusLabel(status),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: statusColor(status),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: softGrey,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        items,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (int i = 0; i < 3; i++)
                            Expanded(
                              child: Container(
                                height: 5,
                                margin: EdgeInsets.only(right: i < 2 ? 4 : 0),
                                decoration: BoxDecoration(
                                  color: i <= idx
                                      ? statusColor(status)
                                      : hairline,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _menu() {
    return StreamBuilder<QuerySnapshot>(
      stream: _menuStreamCached,
      builder: (context, snap) {
        Widget notice(String t) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              t,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: softGrey,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        );

        if (snap.hasError) return notice('Menu error: ${snap.error}');
        if (!snap.hasData) return notice('Loading menu…');

        List<MenuItem> all;
        try {
          all = snap.data!.docs.map(MenuItem.fromDoc).toList();
        } catch (e) {
          return notice('Bad menu document: $e');
        }
        Cart.instance.catalog = {for (final m in all) m.id: m};

        final available = all.where((m) => m.available).toList();
        if (available.isEmpty) {
          return notice(
            'Menu is being prepared.\nPlease check back in a moment.',
          );
        }

        final q = _search.text.trim().toLowerCase();
        final items = available.where((m) {
          if (_category != 'All' && m.category != _category) return false;
          if (q.isEmpty) return true;
          return m.name.toLowerCase().contains(q) ||
              m.category.toLowerCase().contains(q);
        }).toList();

        final categories = ['All', ...available.map((m) => m.category).toSet()];
        // FIX: if the last item in the selected category sold out, the chip
        // vanished but the filter stayed — an unexplained empty menu.
        if (_category != 'All' && !categories.contains(_category)) {
          _category = 'All';
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final c in categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _filterChip(
                        c,
                        _category == c,
                        () => setState(() => _category = c),
                      ),
                    ),
                ],
              ),
            ),
            if (items.isEmpty) notice('Nothing matches your search.'),
            for (final m in items) _itemCard(m),
          ],
        );
      },
    );
  }

  Widget _filterChip(String label, bool selected, VoidCallback onTap) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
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

  Widget _itemCard(MenuItem m) {
    final qty = Cart.instance.qtyOf(m.id);
    final note = Cart.instance.noteOf(m.id);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            _emojiTile(m.emoji, 52),
            const SizedBox(width: 28),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: inkBlack,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    money(m.price),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: terracotta,
                    ),
                  ),
                  if (note.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      'Note: $note',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            qty == 0
                ? OutlinedButton(
                    onPressed: () => _add(m.id),
                    child: const Text('Add'),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _roundBtn(Icons.remove, () => Cart.instance.remove(m.id)),
                      SizedBox(
                        width: 14,
                        child: Text(
                          '$qty',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: inkBlack,
                          ),
                        ),
                      ),
                      _roundBtn(Icons.add, () => _add(m.id)),
                    ],
                  ),
          ],
        ),
      ),
    );
  }

  Widget _roundBtn(IconData icon, VoidCallback onTap) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(999),
    child: Padding(
      padding: const EdgeInsets.all(6),
      child: Icon(icon, size: 22, color: espresso),
    ),
  );

  Widget _cartBar() => SafeArea(
    child: AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.4),
            end: Offset.zero,
          ).animate(anim),
          child: child,
        ),
      ),
      child: Cart.instance.isEmpty
          ? const SizedBox.shrink(key: ValueKey('empty'))
          : Padding(
              key: const ValueKey('pill'),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _placing ? null : _openCart,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: const LinearGradient(
                        colors: [espresso, espressoSoft],
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 18,
                          offset: Offset(0, 6),
                          spreadRadius: -2,
                        ),
                      ],
                    ),
                    child: _placing
                        ? Row(
                            children: const [
                              Expanded(
                                child: Text(
                                  'Placing order…',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              Container(
                                width: 30,
                                height: 30,
                                decoration: const BoxDecoration(
                                  color: Color(0x33FFFFFF),
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '${Cart.instance.count}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text(
                                  'Review your order',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                money(Cart.instance.total),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
    ),
  );

  Widget _success() => Scaffold(
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: const BoxDecoration(
                    color: successTint,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.check_rounded,
                    color: Color(0xFF15803D),
                    size: 52,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Order placed!',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  'Table ${TableSession.table} · the kitchen is on it.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: hairline),
                  ),
                  child: Text(
                    'Order #${shortRef(_orderId!)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: terracotta,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: () => context.go('/order/$_orderId'),
                  icon: const Icon(Icons.timeline_rounded),
                  label: const Text('Track this order'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () {
                    // FIX: Clear the search text and reset category to 'All'
                    // so they don't return to an empty filtered view.
                    _search.clear();
                    setState(() {
                      _justPlaced = false;
                      _orderId = null;
                      _category = 'All';
                    });
                  },
                  child: const Text('Back to menu'),
                ),
                const SizedBox(height: 24),
                const RatingPromptCard(
                  title: 'Enjoying your visit so far?',
                  subtitle: 'Optional quick rating for the cafe team.',
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _ReviewSheet extends StatefulWidget {
  final Future<void> Function(
    String name,
    String phone,
    String orderNote,
    String method,
  )
  onConfirm;
  const _ReviewSheet({required this.onConfirm});

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _orderNote = TextEditingController();
  String _method = 'counter';
  String? _err;

  @override
  void initState() {
    super.initState();
    Cart.instance.addListener(_onCart);
  }

  @override
  void dispose() {
    Cart.instance.removeListener(_onCart);
    _name.dispose();
    _phone.dispose();
    _orderNote.dispose();
    super.dispose();
  }

  void _onCart() {
    if (mounted) setState(() {});
  }

  Future<void> _editItemNote(String itemId, String itemName) async {
    final controller = TextEditingController(
      text: Cart.instance.noteOf(itemId),
    );
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Note for $itemName'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 120,
          decoration: const InputDecoration(
            hintText: 'e.g. Oat milk, less ice, no sugar',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (saved != null) {
      Cart.instance.setItemNote(itemId, saved);
    }
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _err = 'Enter your name.');
      return;
    }

    // Optional field: empty is allowed. If present it MUST normalize to a
    // valid 10-digit Indian mobile; we store the CLEAN 10 digits so the
    // kitchen ticket (and later WhatsApp) get a canonical value.
    final rawPhone = _phone.text.trim();
    String phone = '';
    if (rawPhone.isNotEmpty) {
      final norm = normalizeIndianPhone(rawPhone);
      if (norm == null) {
        setState(() => _err = 'Enter a valid 10-digit Indian mobile number.');
        return;
      }
      phone = norm;
    }

    Navigator.pop(context);
    widget.onConfirm(name, phone, _orderNote.text.trim(), _method);
  }

  @override
  Widget build(BuildContext context) {
    final cart = Cart.instance;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0x33000000),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  'Your order',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: hairline,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Table ${TableSession.table}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            for (final e in cart.items.entries)
              if (cart.catalog[e.key] != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: emojiTint,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              cart.catalog[e.key]!.emoji,
                              style: const TextStyle(fontSize: 20),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  cart.catalog[e.key]!.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${money(cart.catalog[e.key]!.price)} each',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.remove_circle_outline,
                              color: espresso,
                            ),
                            onPressed: () => cart.remove(e.key),
                          ),
                          Text(
                            '${e.value}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.add_circle_outline,
                              color: espresso,
                            ),
                            onPressed: () {
                              cart.add(e.key);
                              playAddTick();
                            },
                          ),
                          SizedBox(
                            width: 64,
                            child: Text(
                              money(cart.catalog[e.key]!.price * e.value),
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: terracotta,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 52, top: 2),
                        child: InkWell(
                          onTap: () =>
                              _editItemNote(e.key, cart.catalog[e.key]!.name),
                          child: Text(
                            cart.noteOf(e.key).isEmpty
                                ? '+ Add item note / customization'
                                : 'Note: ${cart.noteOf(e.key)} (edit)',
                            style: TextStyle(
                              fontSize: 12,
                              color: cart.noteOf(e.key).isEmpty
                                  ? softGrey
                                  : terracotta,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            const Divider(height: 24),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: 'Your name *',
                hintText: 'e.g. Ahmed',
                counterText: '',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              maxLength: 16,
              inputFormatters: [
                // Permissive on purpose: a pasted "+91 98765 43210" must
                // reach the normalizer. digitsOnly would strip the +91/spaces
                // at keystroke and the normalizer's prefix logic never runs.
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\(\)\s]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Phone (optional)',
                hintText: 'e.g. 98765 43210',
                counterText: '',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _orderNote,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Kitchen / order note (optional)',
                hintText: 'e.g. Serve together, allergy note',
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'How would you like to pay?',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _payChoice(
                    'counter',
                    'Pay at counter',
                    Icons.storefront_rounded,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _payChoice(
                    'online',
                    'Pay now',
                    Icons.credit_card_rounded,
                  ),
                ),
              ],
            ),

            if (_method == 'online') ...[
              const SizedBox(height: 6),
              Text(
                'Demo payment — no real charge.'
                '${MockPaymentService.failNextPayment ? ' (next attempt will decline)' : ''}',
                style: const TextStyle(fontSize: 11, color: softGrey),
              ),
            ],

            if (_err != null) ...[
              const SizedBox(height: 10),
              Text(
                _err!,
                style: const TextStyle(
                  color: Color(0xFFDC2626),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                const Text(
                  'Total',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
                const Spacer(),
                Text(
                  money(cart.total),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: inkBlack,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: cart.isEmpty ? null : _submit,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: Text(
                _method == 'online'
                    ? 'Pay ${money(cart.total)} & place order'
                    : 'Send order to kitchen',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _payChoice(String value, String label, IconData icon) {
    final selected = _method == value;
    return InkWell(
      onTap: () => setState(() => _method = value),
      // DEMO CONTROL (presenter only): long-press "Pay now" to arm a
      // one-shot decline, so you can show the failure path live.
      onLongPress: value == 'online'
          ? () {
              MockPaymentService.failNextPayment =
                  !MockPaymentService.failNextPayment;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    MockPaymentService.failNextPayment
                        ? 'Demo: the next online payment will DECLINE.'
                        : 'Demo: online payment will succeed.',
                  ),
                ),
              );
              setState(() {});
            }
          : null,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? espresso : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? espresso : hairline, width: 1.4),
        ),
        child: Column(
          children: [
            Icon(icon, color: selected ? Colors.white : espresso, size: 22),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: selected ? Colors.white : inkBlack,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Returns a normalized 10-digit Indian mobile (e.g. "9876543210"), or null
/// if the input isn't a valid Indian mobile. Strips +91 / 91 / leading 0 and
/// spaces/dashes/parens so a pasted contact value still validates.
String? normalizeIndianPhone(String raw) {
  var digits = raw.replaceAll(RegExp(r'[\s\-\(\)]'), '');
  if (digits.startsWith('+91')) {
    digits = digits.substring(3);
  } else if (digits.startsWith('91') && digits.length == 12) {
    digits = digits.substring(2);
  } else if (digits.startsWith('0') && digits.length == 11) {
    digits = digits.substring(1);
  }
  if (!RegExp(r'^[6-9]\d{9}$').hasMatch(digits)) return null;
  return digits;
}
