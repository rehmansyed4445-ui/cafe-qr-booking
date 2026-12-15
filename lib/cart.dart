import 'package:flutter/foundation.dart';
import 'session.dart';

class ValidatedCartPayload {
  final List lineItems;
  final double computedTotal;

  const ValidatedCartPayload({
    required this.lineItems,
    required this.computedTotal,
  });
}

class Cart extends ChangeNotifier {
  Cart._() {
    _scopedKey = TableSession.currentKey;
    TableSession.sessionKey.addListener(_onSessionChanged);
  }

  static final Cart instance = Cart._();

  late String _scopedKey;
  Map<String, dynamic> catalog = {};
  final Map<String, int> _items = {};
  final Map<String, String> _itemNotes = {};

  void _onSessionChanged() {
    final nextKey = TableSession.currentKey;
    if (nextKey != _scopedKey) {
      _scopedKey = nextKey;
      _items.clear();
      _itemNotes.clear();
      notifyListeners();
    }
  }

  void ensureScopedToCurrentSession() {
    _onSessionChanged();
  }

  Map<String, int> get items {
    ensureScopedToCurrentSession();
    return Map.unmodifiable(_items);
  }

  bool get isEmpty {
    ensureScopedToCurrentSession();
    return _items.isEmpty;
  }

  int get count {
    ensureScopedToCurrentSession();
    var totalQty = 0;
    for (final qty in _items.values) {
      if (qty > 0) totalQty += qty;
    }
    return totalQty;
  }

  double get total {
    ensureScopedToCurrentSession();
    var sum = 0.0;
    for (final entry in _items.entries) {
      final menuItem = catalog[entry.key];
      if (menuItem == null || !menuItem.available || entry.value <= 0) {
        continue;
      }
      sum += (menuItem.price as num).toDouble() * entry.value;
    }
    return sum;
  }

  int qtyOf(String itemId) {
    ensureScopedToCurrentSession();
    return _items[itemId] ?? 0;
  }

  String noteOf(String itemId) {
    ensureScopedToCurrentSession();
    return _itemNotes[itemId] ?? '';
  }

  void setItemNote(String itemId, String note) {
    ensureScopedToCurrentSession();
    final trimmed = note.trim();
    final capped = trimmed.length > 120 ? trimmed.substring(0, 120) : trimmed;
    if (capped.isEmpty) {
      _itemNotes.remove(itemId);
    } else {
      _itemNotes[itemId] = capped;
    }
    notifyListeners();
  }

  void add(String itemId) {
    ensureScopedToCurrentSession();
    final menuItem = catalog[itemId];
    if (menuItem != null && !menuItem.available) return;
    final current = _items[itemId] ?? 0;
    if (current >= 99) return;
    _items[itemId] = current + 1;
    notifyListeners();
  }

  void addMany(Map<String, int> entries) {
    ensureScopedToCurrentSession();
    var changed = false;
    for (final entry in entries.entries) {
      final itemId = entry.key;
      final qty = entry.value;
      if (qty <= 0) continue;
      final menuItem = catalog[itemId];
      if (menuItem != null && !menuItem.available) continue;
      final current = _items[itemId] ?? 0;
      final next = current + qty;
      _items[itemId] = next > 99 ? 99 : next;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void remove(String itemId) {
    ensureScopedToCurrentSession();
    final current = _items[itemId] ?? 0;
    if (current <= 1) {
      _items.remove(itemId);
      _itemNotes.remove(itemId);
    } else {
      _items[itemId] = current - 1;
    }
    notifyListeners();
  }

  void clear() {
    _scopedKey = TableSession.currentKey;
    _items.clear();
    _itemNotes.clear();
    notifyListeners();
  }

  /// Removes unavailable or missing catalog items and returns their IDs.
  List<String> pruneUnavailable() {
    ensureScopedToCurrentSession();
    final removed = <String>[];
    final keys = List<String>.from(_items.keys);
    for (final id in keys) {
      final menuItem = catalog[id];
      // FIX (B2): `menuItem == null` (doc deleted from /menu) used to slip
      // through — ghost quantity in the pill, dead-end at checkout.
      if (menuItem == null || !menuItem.available || (_items[id] ?? 0) <= 0) {
        _items.remove(id);
        _itemNotes.remove(id);
        removed.add(id);
      }
    }
    if (removed.isNotEmpty) {
      notifyListeners();
    }
    return removed;
  }

  /// Builds validated line items and server-consistent total for Firestore.
  /// Returns null if any item is missing, unavailable, or invalid.
  ValidatedCartPayload? buildValidatedPayload() {
    ensureScopedToCurrentSession();
    pruneUnavailable();
    if (_items.isEmpty) return null;

    final rawList = [];
    var computedTotal = 0.0;

    for (final entry in _items.entries) {
      final menuItem = catalog[entry.key];
      final qty = entry.value;
      if (menuItem == null || !menuItem.available) return null;
      final itemName = (menuItem.name as String).trim();
      if (itemName.isEmpty || itemName.length > 60) {
        return null;
      }
      final itemPrice = (menuItem.price as num).toDouble();
      if (itemPrice < 0 || itemPrice > 10000) return null;
      if (qty < 1 || qty > 99) return null;

      final rawNote = (_itemNotes[entry.key] ?? '').trim();
      final safeNote = rawNote.length > 120
          ? rawNote.substring(0, 120)
          : rawNote;

      rawList.add({
        'id': menuItem.id,
        'name': itemName,
        'price': itemPrice,
        'qty': qty,
        'note': safeNote,
      });
      computedTotal += itemPrice * qty;
    }

    if (rawList.isEmpty || computedTotal <= 0 || computedTotal > 100000) {
      return null;
    }

    return ValidatedCartPayload(
      lineItems: rawList,
      computedTotal: computedTotal,
    );
  }
}
