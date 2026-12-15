import 'dart:js_interop';

@JS('document')
external _Document get _document;

@JS('window.open')
external JSObject? _openWindow(String url, String target);

extension type _Document._(JSObject _) implements JSObject {
  external JSObject createElement(String tag);
  external set title(String value);
}

extension type _Anchor._(JSObject _) implements JSObject {
  external set href(String value);
  external set download(String value);
  external void click();
}

extension type _PrintWindow._(JSObject _) implements JSObject {
  external _PrintDoc get document;
}

extension type _PrintDoc._(JSObject _) implements JSObject {
  external void write(String html);
  external void close();
}

/// Unread-count badge on the browser tab: "(2) Live Orders".
void setTabTitle(String title) {
  try {
    _document.title = title;
  } catch (_) {}
}

/// Downloads a data: URL under [filename]. Works in Chrome/Edge/Firefox
/// without attaching the anchor to the DOM (demo browsers).
void downloadDataUrl(String filename, String dataUrl) {
  final a = _Anchor._(_document.createElement('a'));
  a.href = dataUrl;
  a.download = filename;
  a.click();
}

/// Client-side file export (CSV etc.) — no server needed.
/// Uri.encodeComponent escapes commas/quotes/newlines/₹ safely.
void downloadText(String filename, String text, {String mime = 'text/csv'}) {
  downloadDataUrl(
    filename,
    'data:$mime;charset=utf-8,${Uri.encodeComponent(text)}',
  );
}

/// IMPORTANT: call this SYNCHRONOUSLY inside the tap handler, BEFORE any
/// await — popup blockers only allow window.open inside a live user gesture.
/// Returns null when the popup was blocked.
PrintTab? openPrintTab() {
  final w = _openWindow('', '_blank');
  return w == null ? null : PrintTab._(w);
}

class PrintTab {
  final JSObject _win;
  PrintTab._(this._win);

  /// Write a full HTML document. Give it `<body onload="window.print()">`
  /// so the tab prints itself once images (data URLs) are in.
  void write(String html) {
    final w = _PrintWindow._(_win);
    w.document.write(html);
    w.document.close();
  }
}
