import 'dart:js_interop';

@JS('sessionStorage')
external _WebStorage get _session;

@JS('localStorage')
external _WebStorage get _local;

extension type _WebStorage._(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
}

/// Per-TAB storage: survives refresh, isolated between tabs.
/// try/catch: private-mode browsers can throw on storage access — degrade
/// to in-memory behaviour instead of crashing the app.
class TabStore {
  static String? get(String key) {
    try {
      return _session.getItem(key);
    } catch (_) {
      return null;
    }
  }

  static void set(String key, String value) {
    try {
      _session.setItem(key, value);
    } catch (_) {}
  }
}

/// Per-BROWSER storage: shared across all tabs of this site.
class BrowserStore {
  static String? get(String key) {
    try {
      return _local.getItem(key);
    } catch (_) {
      return null;
    }
  }

  static void set(String key, String value) {
    try {
      _local.setItem(key, value);
    } catch (_) {}
  }
}
