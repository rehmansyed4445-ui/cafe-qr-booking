// ===== FILE: lib\session.dart =====
import 'dart:math';
import 'package:flutter/foundation.dart';

class TableSession {
  static String table = '1';
  // FIX: Generate a unique ID per browser tab so customers only see their own orders
  static String sessionId =
      'sess_${Random().nextInt(999999).toString().padLeft(6, '0')}';
  static bool soundOn = true;
  static bool hasActiveQrSession = false;

  static final ValueNotifier<String> sessionKey = ValueNotifier<String>(
    '1:$sessionId',
  );

  static String get currentKey => '$table:$sessionId';

  static void _syncKey() {
    final next = currentKey;
    if (sessionKey.value != next) sessionKey.value = next;
  }

  static void adopt(
    String? fromUrl, {
    bool fromQr = false,
    String? newSessionId,
  }) {
    final t = fromUrl?.trim();
    if (t == null || t.isEmpty) return;
    final clean = t.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    if (clean.isEmpty) return;
    table = clean.length > 8 ? clean.substring(0, 8) : clean;
    if (fromQr) hasActiveQrSession = true;
    // Ignore server sessionId so we keep our local unique ID
    _syncKey();
  }

  static void setActiveSessionId(String id) {} // Kept for compatibility

  static void endSession() {
    hasActiveQrSession = false;
    _syncKey();
  }
}
