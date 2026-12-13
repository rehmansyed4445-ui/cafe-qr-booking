import 'package:flutter/material.dart';
import 'theme.dart';

const activeStatuses = ['new', 'preparing', 'ready'];
const timeline = ['new', 'preparing', 'ready', 'served'];

Color statusColor(String s) => switch (s) {
  'new' => terracotta,
  'preparing' => const Color(0xFF2563EB),
  'ready' => const Color(0xFF15803D),
  'cancelled' => const Color(0xFFDC2626),
  _ => softGrey,
};

String statusLabel(String s) => switch (s) {
  'new' => 'Order placed',
  'preparing' => 'Preparing',
  'ready' => 'Ready!',
  'served' => 'Served',
  'cancelled' => 'Cancelled',
  _ => s,
};

int statusIndex(String s) => switch (s) {
  'new' => 0,
  'preparing' => 1,
  'ready' => 2,
  'served' => 3,
  _ => -1,
};

// FIX: Firestore auto-ids are 20 chars, but ids written by hand (emulator
// UI, imports, future admin tools) can be shorter — substring() used to
// throw a RangeError that red-screened whatever list was rendering.
String shortRef(String id) =>
    (id.length <= 6 ? id : id.substring(0, 6)).toUpperCase();

String money(num v) => '\$${v.toStringAsFixed(2)}';
String fmtTime(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
