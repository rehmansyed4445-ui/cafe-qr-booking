// ===== FILE: lib\session.dart =====
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'web_storage.dart';

class TableSession {
  static const _kSession = 'onelife.sessionId';
  static const _kTable = 'onelife.table';
  static const _kFromQr = 'onelife.fromQr';
  static const _kSound = 'onelife.soundOn';

  // FIX (B1): identity persisted per TAB. Refresh keeps the same customer
  // (My orders / tracker survive F5); a second tab is still a second customer.
  static String sessionId = _loadOrCreateSession();
  static String table = TabStore.get(_kTable) ?? '1';
  static bool hasActiveQrSession = TabStore.get(_kFromQr) == '1';

  // Sound survives refresh AND is shared across tabs (kitchen preference).
  static bool soundOn = BrowserStore.get(_kSound) != '0';

  static final ValueNotifier<String> sessionKey = ValueNotifier<String>(
    '$table:$sessionId',
  );

  static String get currentKey => '$table:$sessionId';

  static String _loadOrCreateSession() {
    final existing = TabStore.get(_kSession);
    if (existing != null && existing.isNotEmpty) return existing;
    // FIX: old id was Random().nextInt(999999) — two phones at one table
    // could collide. Time + random makes that effectively impossible.
    // Length ~19 chars, well under the rules' 40-char cap.
    final id =
        'sess_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}'
        '_${Random().nextInt(0xFFFFFF).toRadixString(36)}';
    TabStore.set(_kSession, id);
    return id;
  }

  static void _syncKey() {
    final next = currentKey;
    if (sessionKey.value != next) sessionKey.value = next;
  }

  static void adopt(String? fromUrl, {bool fromQr = false}) {
    final t = fromUrl?.trim();
    if (t == null || t.isEmpty) return;
    final clean = t.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    if (clean.isEmpty) return;
    table = clean.length > 8 ? clean.substring(0, 8) : clean;
    TabStore.set(_kTable, table);
    if (fromQr) {
      hasActiveQrSession = true;
      TabStore.set(_kFromQr, '1');
    }
    _syncKey();
  }

  static void setSound(bool on) {
    soundOn = on;
    BrowserStore.set(_kSound, on ? '1' : '0');
  }

  static void endSession() {
    hasActiveQrSession = false;
    TabStore.set(_kFromQr, '0');
    _syncKey();
  }
}
