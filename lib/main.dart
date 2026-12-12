import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';
import 'firebase_options.dart';
import 'theme.dart';
import 'session.dart';
import 'chime.dart';
import 'order_screen.dart';
import 'orders_screen.dart';
import 'order_detail_screen.dart';
import 'admin_screen.dart';
import 'admin_gate.dart';
import 'menu_manager.dart';
import 'qr_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (kDebugMode) {
    FirebaseFirestore.instance.useFirestoreEmulator('localhost', 8080);
  }
  runApp(const CafeApp());
}

final _router = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) {
        TableSession.adopt(state.uri.queryParameters['table']);
        return const OrderScreen();
      },
    ),
    GoRoute(
      path: '/orders',
      builder: (context, state) {
        TableSession.adopt(state.uri.queryParameters['table']);
        return const OrdersScreen();
      },
    ),
    GoRoute(
      path: '/order/:id',
      builder: (context, state) {
        TableSession.adopt(state.uri.queryParameters['table']);
        return OrderDetailScreen(id: state.pathParameters['id']!);
      },
    ),
    GoRoute(
      path: '/admin',
      builder: (_, _) => const AdminGate(child: AdminScreen()),
    ),
    GoRoute(
      path: '/menu',
      builder: (_, _) => const AdminGate(child: MenuManagerScreen()),
    ),
    // FIX: /qr was the only staff route NOT behind the PIN gate — anyone who
    // knew the URL could open and print every table QR. Client-side gates are
    // cosmetic until Firebase Auth lands, but it should at least be
    // consistent with /admin and /menu.
    GoRoute(
      path: '/qr',
      builder: (_, _) => const AdminGate(child: QrScreen()),
    ),
  ],
);

class CafeApp extends StatelessWidget {
  const CafeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: cafeName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: _router,
      builder: (context, child) => Listener(
        onPointerDown: (_) => unlockAudio(),
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
