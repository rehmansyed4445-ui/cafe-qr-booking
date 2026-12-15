import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';
import 'menu.dart';
import 'order_status.dart';
import 'theme.dart'; // espresso (edit button) — imports aren't transitive

class MenuManagerScreen extends StatefulWidget {
  const MenuManagerScreen({super.key});

  @override
  State<MenuManagerScreen> createState() => _MenuManagerScreenState();
}

class _MenuManagerScreenState extends State<MenuManagerScreen> {
  late final Stream<QuerySnapshot> _menuStream = FirebaseFirestore.instance
      .collection('menu')
      .snapshots();

  bool _seeding = false;
  List<String> _categories = const [];

  // NEW (B9): every write goes through here — a denied rule or network blip
  // shows a snackbar instead of a button that silently looks dead.
  Future<void> _guarded(Future<void> Function() op, String label) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await op();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('$label failed: $e')));
    }
  }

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
        onPressed: () => _showItemSheet(),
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
                  FilledButton(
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
                  subtitle: Text('${m.category} · ${money(m.price)}'),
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
                        onPressed: () => _guarded(
                          () =>
                              doc.reference.update({'available': !m.available}),
                          'Availability update',
                        ),
                      ),
                      // NEW: edit in place — same doc id, so past orders'
                      // "Order these again" links keep working.
                      IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit_outlined),
                        color: espresso,
                        onPressed: () =>
                            _showItemSheet(existing: m, docId: doc.id),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline),
                        color: Colors.red,
                        onPressed: () => _deleteWithUndo(doc, m),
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

  // NEW (B8): delete used to be instant and unrecoverable — one stray tap
  // killed a live item mid-service. UNDO re-sets the SAME doc id.
  Future<void> _deleteWithUndo(QueryDocumentSnapshot doc, MenuItem m) async {
    final messenger = ScaffoldMessenger.of(context);
    final backup = m.toMap();
    final ref = doc.reference;
    try {
      await ref.delete();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('Delete failed: $e')));
      return;
    }
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text('${m.name} deleted.'),
        action: SnackBarAction(
          label: 'UNDO',
          onPressed: () => _guarded(() => ref.set(backup), 'Restore'),
        ),
      ),
    );
  }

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
    } catch (e) {
      // FIX: seed errors used to escape as unhandled async errors.
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not seed menu: $e')));
      }
    } finally {
      if (mounted) setState(() => _seeding = false);
    }
  }

  void _showItemSheet({MenuItem? existing, String? docId}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) =>
          _ItemSheet(categories: _categories, existing: existing, docId: docId),
    );
  }
}

const List<String> _emojiChoices = [
  '☕',
  '🍵',
  '🥤',
  '🧃',
  '🥐',
  '🥖',
  '🥑',
  '🥪',
  '🥞',
  '🧇',
  '🍰',
  '🍪',
  '🍫',
  '🥗',
  '🍟',
  '🌶️',
  '🍋',
  '🥥',
  '🍓',
  '🍺',
];

// Was _AddItemSheet. Now doubles as the EDIT sheet: pass [existing] + [docId]
// to update in place; omit both to add. Controllers are seeded from the item.
class _ItemSheet extends StatefulWidget {
  final List<String> categories;
  final MenuItem? existing;
  final String? docId;
  const _ItemSheet({required this.categories, this.existing, this.docId});

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _price = TextEditingController(
    text: widget.existing == null
        ? ''
        : widget.existing!.price.toStringAsFixed(2),
  );
  late final TextEditingController _emoji = TextEditingController(
    text: widget.existing?.emoji ?? '🍽️',
  );
  late final TextEditingController _category = TextEditingController(
    text: widget.existing?.category ?? 'Food',
  );

  String? _err;
  bool _saving = false;

  bool get _isEdit => widget.docId != null;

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
    // FIX: cap matches cart validation AND firestore.rules (<= 10000) —
    // an ₹11000 item used to save fine but could never be ordered.
    if (price == null || price < 0 || price > 10000) {
      setState(() => _err = 'Enter a price between 0 and 10000, e.g. 180.00');
      return;
    }

    setState(() {
      _saving = true;
      _err = null;
    });
    try {
      // Rules require ALL five keys on update too (hasAll), so the edit
      // payload carries `available` from the existing item.
      final data = {
        'name': name,
        'emoji': emoji,
        'price': price,
        'category': category,
        'available': _isEdit ? widget.existing!.available : true,
      };
      final coll = FirebaseFirestore.instance.collection('menu');
      if (_isEdit) {
        await coll.doc(widget.docId).update(data);
      } else {
        await coll.add(data);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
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
          Text(
            _isEdit ? 'Edit ${widget.existing!.name}' : 'New menu item',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 60,
            decoration: const InputDecoration(
              labelText: 'Name',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            maxLength: 10,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            decoration: const InputDecoration(
              labelText: 'Price (e.g. 180.00)',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _emoji,
                  maxLength: 8,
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
                  maxLength: 40,
                  decoration: InputDecoration(
                    labelText: 'Category',
                    counterText: '',
                    helperText: widget.categories.isEmpty
                        ? null
                        : 'Existing: ${widget.categories.join(', ')}',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final e in _emojiChoices)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      onTap: () => setState(() => _emoji.text = e),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF6EADD),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(e, style: const TextStyle(fontSize: 22)),
                      ),
                    ),
                  ),
              ],
            ),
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
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(
              _saving ? 'Saving…' : (_isEdit ? 'Save changes' : 'Save item'),
            ),
          ),
        ],
      ),
    );
  }
}
