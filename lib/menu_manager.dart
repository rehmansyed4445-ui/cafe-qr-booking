import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';
import 'menu.dart';

class MenuManagerScreen extends StatefulWidget {
  const MenuManagerScreen({super.key});

  @override
  State<MenuManagerScreen> createState() => _MenuManagerScreenState();
}

class _MenuManagerScreenState extends State<MenuManagerScreen> {
  // FIX (perf): created once per State — rebuilding used to resubscribe the
  // menu listener on every tap (sold-out toggles flashed the whole list).
  late final Stream<QuerySnapshot> _menuStream = FirebaseFirestore.instance
      .collection('menu')
      .snapshots();

  bool _seeding = false;

  // Latest category list, refreshed inside the stream builder so the FAB
  // can hand it to the "Add item" sheet.
  List<String> _categories = const [];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Menu Manager'),
        actions: [
          TextButton.icon(
            onPressed: () => context.go('/admin'),
            icon: const Icon(Icons.dashboard),
            label: const Text('Dashboard'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddSheet(context),
        icon: const Icon(Icons.add),
        label: const Text('Add item'),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _menuStream,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Menu is empty.'),
                  const SizedBox(height: 12),
                  // FIX: no double-tap guard + random doc ids meant a quick
                  // double-click seeded the 10-item default menu twice.
                  FilledButton(
                    // Disable while seeding.
                    onPressed: _seeding ? null : _seed,
                    child: Text(_seeding ? 'Loading…' : 'Load default menu'),
                  ),
                ],
              ),
            );
          }
          final byId = {for (final d in docs) d.id: d};
          final items = docs.map(MenuItem.fromDoc).toList()
            ..sort((a, b) {
              // Sort by category, then by name within a category — the old
              // version left within-category order up to Firestore.
              final c = a.category.compareTo(b.category);
              return c != 0 ? c : a.name.compareTo(b.name);
            });
          _categories = items.map((m) => m.category).toSet().toList();
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final m = items[i];
              final doc = byId[m.id]!;
              return Card(
                child: ListTile(
                  leading: Text(m.emoji, style: const TextStyle(fontSize: 28)),
                  title: Text(m.name),
                  subtitle: Text(
                    '${m.category} · \$${m.price.toStringAsFixed(2)}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: m.available
                            ? 'Mark sold out'
                            : 'Mark available',
                        icon: Icon(
                          m.available
                              ? Icons.check_circle
                              : Icons.remove_circle_outline,
                        ),
                        color: m.available ? Colors.green : Colors.grey,
                        onPressed: () =>
                            doc.reference.update({'available': !m.available}),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline),
                        color: Colors.red,
                        onPressed: () => doc.reference.delete(),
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

  // FIX: seeding with fixed ids ('esp', 'lat', …) is idempotent — a double
  // tap or a re-seed after wiping the menu can never create duplicates, and
  // the ids also survive across emulator/cloud reseeds.
  Future<void> _seed() async {
    if (_seeding) return;
    setState(() => _seeding = true);
    try {
      final coll = FirebaseFirestore.instance.collection('menu');
      final batch = FirebaseFirestore.instance.batch();
      for (final m in defaultMenu) {
        batch.set(coll.doc(m.id), m.toMap());
      }
      await batch.commit();
    } finally {
      if (mounted) setState(() => _seeding = false);
    }
  }

  void _showAddSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _AddItemSheet(categories: _categories),
    );
  }
}

// FIX: the old sheet was built inline in a StatelessWidget — its four
// TextEditingControllers were never disposed (a small leak every time the
// sheet was opened) and nothing validated the input: an empty name or an
// unparsable price was saved silently (0.00 items, blank rows).
class _AddItemSheet extends StatefulWidget {
  final List<String> categories;
  const _AddItemSheet({required this.categories});

  @override
  State<_AddItemSheet> createState() => _AddItemScreenState();
}

class _AddItemScreenState extends State<_AddItemSheet> {
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _emoji = TextEditingController(text: '🍽️');
  final _category = TextEditingController(text: 'Food');
  String? _err;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _emoji.dispose();
    _category.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final price = double.tryParse(_price.text.trim());

    // Match the typed category against an existing one case-insensitively so
    // "food" can never fork the customer's category chips into "Food"/"food".
    var category = _category.text.trim();
    if (category.isEmpty) category = 'Other';
    for (final c in widget.categories) {
      if (c.toLowerCase() == category.toLowerCase()) {
        category = c;
        break;
      }
    }
    final emoji = _emoji.text.trim().isEmpty ? '🍽️' : _emoji.text.trim();

    if (name.isEmpty) {
      setState(() => _err = 'Give the item a name.');
      return;
    }
    if (price == null || price < 0) {
      setState(() => _err = 'Enter a valid price, e.g. 4.50');
      return;
    }

    setState(() {
      _saving = true;
      _err = null;
    });
    try {
      await FirebaseFirestore.instance.collection('menu').add({
        'name': name,
        'emoji': emoji,
        'price': price,
        'category': category,
        'available': true,
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      // FIX: a failed write used to leave the button looking dead with no
      // explanation.
      if (mounted) {
        setState(() {
          _saving = false;
          _err = 'Could not save: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('New menu item', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            // Only digits and dots can be typed; "4,50" / "4.5O" typos die here.
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            decoration: const InputDecoration(labelText: 'Price (e.g. 4.50)'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _emoji,
                  maxLength: 4,
                  decoration: const InputDecoration(
                    labelText: 'Emoji',
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _category,
                  decoration: InputDecoration(
                    labelText: 'Category',
                    helperText: widget.categories.isEmpty
                        ? null
                        : 'Existing: ${widget.categories.join(', ')}',
                  ),
                ),
              ),
            ],
          ),
          if (_err != null) ...[
            const SizedBox(height: 10),
            Text(
              _err!,
              style: const TextStyle(
                color: Color(0xFFDC2626),
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
          const SizedBox(height: 16),
          // Disabled while saving — no accidental double writes.
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save item'),
          ),
        ],
      ),
    );
  }
}
