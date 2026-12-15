// ===== FILE: lib\qr_screen.dart =====
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'table_session_service.dart';
import 'theme.dart';
import 'web_storage.dart';
import 'web_tools.dart';

class QrScreen extends StatefulWidget {
  const QrScreen({super.key});

  @override
  State<QrScreen> createState() => _QrScreenState();
}

class _QrScreenState extends State<QrScreen> {
  static const _kCount = 'onelife.tableCount';

  // FIX: tableCount was hardcoded 6 — "we have 12 tables" meant a code
  // change. Persisted stepper instead (1..40).
  int _tables = (int.tryParse(BrowserStore.get(_kCount) ?? '') ?? 6).clamp(
    1,
    40,
  );

  late final Stream<QuerySnapshot> _sessionsStream = FirebaseFirestore.instance
      .collection('table_sessions')
      .snapshots();

  void _setCount(int n) {
    setState(() => _tables = n.clamp(1, 40));
    BrowserStore.set(_kCount, '$_tables');
  }

  Future<void> _setActive(String table, bool active) async {
    try {
      await TableSessionService.setTableActive(table, active: active);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update table $table: $e')),
      );
    }
  }

  // Renders the QR with the SAME painter the screen uses, so the printed
  // code is pixel-identical to the on-screen one. Espresso-on-white keeps
  // scan contrast high while matching the brand.
  // Renders the QR with the SAME painter style the screen uses, so the
  // printed code matches the on-screen one. Espresso-on-white keeps scan
  // contrast high while matching the brand.
  Future<String> _qrPngDataUrl(String data) async {
    final painter = QrPainter(
      data: data,
      version: QrVersions.auto,
      gapless: true,
      // qr_flutter 4.x API: `color`/`emptyColor` are deprecated — module
      // and eye colors now live in these style objects.
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: Color(0xFF2B2622),
      ),
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: Color(0xFF2B2622),
      ),
    );
    // FIX: toImageData() already returns PNG-encoded ByteData in
    // qr_flutter 4.x — calling .toByteData() on it was a double-encode
    // on a type that doesn't have that method.
    final bytes = await painter.toImageData(480);
    final b64 = base64Encode(
      bytes!.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    return 'data:image/png;base64,$b64';
  }

  Future<void> _download(String table, String url) async {
    try {
      final png = await _qrPngDataUrl(url);
      downloadDataUrl(
        '$cafeName-table-$table-qr.png'.replaceAll(' ', '-'),
        png,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Download failed: $e')));
    }
  }

  Future<void> _printAll() async {
    // MUST open the tab synchronously in the tap handler (popup blockers),
    // THEN await the image rendering, THEN write the HTML.
    final tab = openPrintTab();
    if (tab == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Allow pop-ups for this site, then tap Print again.'),
        ),
      );
      return;
    }
    try {
      final origin = Uri.base.origin;
      final cells = <String>[];
      for (int i = 1; i <= _tables; i++) {
        final url = '$origin/#/?table=$i';
        final png = await _qrPngDataUrl(url);
        cells.add(
          '<div class="cell">'
          '<div class="cafe">$cafeName</div>'
          '<h2>Table $i</h2>'
          '<img src="$png" width="220" height="220"/>'
          '<p>Scan to order &amp; pay</p>'
          '<small>$url</small>'
          '</div>',
        );
      }
      // Flutter's canvas prints blank — real HTML in a fresh tab is the
      // reliable way. onload fires after the data-URL images are in.
      tab.write(
        '<!doctype html><html><head><title>$cafeName — Table QRs</title>'
        '<style>'
        'body{font-family:Segoe UI,Arial,sans-serif;margin:24px;color:#2B2622;}'
        '.cell{display:inline-block;width:44%;margin:1%;padding:18px;'
        'border:1px dashed #999;border-radius:12px;text-align:center;'
        'page-break-inside:avoid;vertical-align:top;}'
        '.cafe{font-size:13px;letter-spacing:2px;text-transform:uppercase;'
        'color:#6E655D;}'
        'h2{margin:6px 0 12px;font-size:26px;}'
        'p{font-weight:600;margin:10px 0 4px;}'
        'small{color:#6E655D;word-break:break-all;}'
        '</style></head>'
        '<body onload="window.print()">${cells.join()}</body></html>',
      );
    } catch (e) {
      tab.write('<p>Could not build the QR sheet: $e</p>');
    }
  }

  @override
  Widget build(BuildContext context) {
    final origin = Uri.base.origin;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Table QR Codes'),
        actions: [
          IconButton(
            tooltip: 'Print all QRs',
            icon: const Icon(Icons.print_rounded),
            onPressed: _printAll,
          ),
          TextButton.icon(
            onPressed: () => context.go('/admin'),
            icon: const Icon(Icons.dashboard),
            label: const Text('Dashboard'),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'QRs are permanent — use the switch to open/close a table.',
                    style: TextStyle(fontSize: 12, color: softGrey),
                  ),
                ),
                IconButton(
                  tooltip: 'Fewer tables',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: _tables > 1 ? () => _setCount(_tables - 1) : null,
                ),
                Text(
                  '$_tables tables',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                IconButton(
                  tooltip: 'More tables',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: _tables < 40 ? () => _setCount(_tables + 1) : null,
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _sessionsStream,
              builder: (context, snap) {
                final activeByTable = <String, bool>{};
                if (snap.hasData) {
                  for (final doc in snap.data!.docs) {
                    final d = doc.data() as Map<String, dynamic>;
                    activeByTable[doc.id] = d['active'] == true;
                  }
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _tables,
                  itemBuilder: (context, i) {
                    final table = '${i + 1}';
                    final url = '$origin/#/?table=$table';
                    final isActive = activeByTable[table] == true;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 16),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Table $table',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const Spacer(),
                                IconButton(
                                  tooltip: 'Download PNG',
                                  icon: const Icon(Icons.download_rounded),
                                  color: espresso,
                                  onPressed: () => _download(table, url),
                                ),
                                Text(
                                  isActive ? 'Active' : 'Inactive',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: isActive
                                        ? const Color(0xFF15803D)
                                        : softGrey,
                                  ),
                                ),
                                Switch(
                                  value: isActive,
                                  onChanged: (v) => _setActive(table, v),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Opacity(
                              opacity: isActive ? 1 : 0.35,
                              child: QrImageView(data: url, size: 180),
                            ),
                            const SizedBox(height: 8),
                            SelectableText(
                              url,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
