import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'firebase_options.dart';
import 'order_screen.dart';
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
      builder: (context, state) =>
          OrderScreen(tableNumber: state.uri.queryParameters['table'] ?? '1'),
    ),
    GoRoute(
      path: '/admin',
      builder: (_, _) => const AdminGate(child: AdminScreen()),
    ),
    GoRoute(
      path: '/menu',
      builder: (_, _) => const AdminGate(child: MenuManagerScreen()),
    ),
    GoRoute(path: '/qr', builder: (_, _) => const QrScreen()),
  ],
);

class CafeApp extends StatelessWidget {
  const CafeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Cafe QR Ordering',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.brown),
        useMaterial3: true,
      ),
      routerConfig: _router,
    );
  }
}
