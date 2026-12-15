import 'dart:js_interop';
import 'package:flutter/material.dart';
import 'session.dart';
import 'theme.dart';

@JS('AudioContext')
external JSFunction? get _audioCtor;

@JS('AudioContext')
extension type _Ctx._(JSObject _) implements JSObject {
  external factory _Ctx();
  external double get currentTime;
  external String get state;
  external JSPromise<JSAny?> resume();
  external _Osc createOscillator();
  external _Gain createGain();
  external JSObject get destination;
}

extension type _Osc._(JSObject _) implements JSObject {
  external set type(String value);
  external _Param get frequency;
  external void connect(JSObject node);
  external void start();
  external void stop(double when);
}

extension type _Gain._(JSObject _) implements JSObject {
  external _Param get gain;
  external void connect(JSObject node);
}

extension type _Param._(JSObject _) implements JSObject {
  external void setValueAtTime(double value, double when);
  external void exponentialRampToValueAtTime(double value, double when);
}

_Ctx? _ctx;

// Browsers block audio until a user gesture; called on first pointer down.
void unlockAudio() {
  if (_ctx != null) return;
  try {
    if (_audioCtor == null) return; // unsupported browser: stay silent
    _ctx = _Ctx();
  } catch (_) {}
}

void _tone(double freq, double at, double dur, double peak) {
  final ctx = _ctx;
  if (ctx == null || !TableSession.soundOn) return;
  try {
    if (ctx.state == 'suspended') ctx.resume();
    final o = ctx.createOscillator();
    final g = ctx.createGain();
    o.type = 'sine';
    o.frequency.setValueAtTime(freq, at);
    g.gain.setValueAtTime(0.0001, at);
    g.gain.exponentialRampToValueAtTime(peak, at + 0.02);
    g.gain.exponentialRampToValueAtTime(0.0001, at + dur);
    o.connect(g);
    g.connect(ctx.destination);
    o.start();
    o.stop(at + dur + 0.05);
  } catch (_) {}
}

void playAddTick() {
  final ctx = _ctx;
  if (ctx == null) return;
  _tone(660, ctx.currentTime, 0.09, 0.05);
}

void playReadyChime() {
  final ctx = _ctx;
  if (ctx == null) return;
  final t = ctx.currentTime;
  _tone(880, t, 0.45, 0.10);
  _tone(1174.66, t + 0.16, 0.55, 0.10);
}

// NEW (roadmap item #1): staff-side alert for a brand-new kitchen ticket.
// A rising C-E-G arpeggio, deliberately distinct from the customer's
// two-note "ready" chime so staff can tell the two apart by ear.
// Slightly louder peak (0.12) — it has to cut through kitchen noise.
void playNewOrderBeep() {
  final ctx = _ctx;
  if (ctx == null) return;
  final t = ctx.currentTime;
  _tone(523.25, t, 0.14, 0.12);
  _tone(659.25, t + 0.14, 0.14, 0.12);
  _tone(783.99, t + 0.28, 0.24, 0.12);
}

class SoundToggle extends StatefulWidget {
  final bool onDark;
  const SoundToggle({super.key, this.onDark = false});

  @override
  State<SoundToggle> createState() => _SoundToggleState();
}

class _SoundToggleState extends State<SoundToggle> {
  @override
  Widget build(BuildContext context) {
    final on = TableSession.soundOn;
    return IconButton(
      tooltip: on ? 'Sound on — tap to mute' : 'Muted — tap to unmute',
      icon: Icon(
        on ? Icons.volume_up_rounded : Icons.volume_off_rounded,
        color: widget.onDark ? Colors.white : (on ? espresso : softGrey),
      ),
      onPressed: () {
        // Persisted: a muted kitchen stays muted after refresh.
        setState(() => TableSession.setSound(!on));
        if (TableSession.soundOn) {
          unlockAudio();
          playAddTick();
        }
      },
    );
  }
}
