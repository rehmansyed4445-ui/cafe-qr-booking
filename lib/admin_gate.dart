import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'web_storage.dart';

class AdminSession {
  static const _k = 'onelife.staffUnlocked';

  // FIX: static bool reset on every refresh — staff re-typed the PIN
  // constantly. Per-tab storage survives F5; closing the tab re-locks.
  // DEMO ONLY: the PIN is still client-side. Swap these three members for
  // Firebase Auth custom-claim checks when Auth lands.
  static bool get isUnlocked => TabStore.get(_k) == '1';
  static void unlock() => TabStore.set(_k, '1');
  static void lock() => TabStore.set(_k, '0');
}

class AdminGate extends StatefulWidget {
  final Widget child;
  const AdminGate({super.key, required this.child});

  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  final _pin = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  void _unlock() {
    if (_pin.text == '1234') {
      AdminSession.unlock();
      setState(() {});
    } else {
      setState(() => _error = 'Incorrect PIN.');
      _pin.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (AdminSession.isUnlocked) {
      return widget.child;
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff Access'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.go('/'),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Staff PIN Required',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _pin,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  autofocus: true,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 24, letterSpacing: 8),
                  maxLength: 4,
                  decoration: const InputDecoration(
                    labelText: 'Enter PIN',
                    counterText: '',
                  ),
                  onSubmitted: (_) => _unlock(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xFFDC2626),
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(onPressed: _unlock, child: const Text('Unlock')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
