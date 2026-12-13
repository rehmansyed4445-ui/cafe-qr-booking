# ☕ Brew & Co. — QR Table Ordering

Real-time dine-in ordering for small cafes. Customers scan a table QR code, browse the menu, add item notes, and send orders to the kitchen. Staff manage a live ticket queue, the menu, and table sessions from a PIN-protected dashboard.

**Live demo:** https://cafe-qr-booking.web.app

## Features

### Customer
- QR-bound table sessions (`?table=N`)
- Live order tracking with audio chimes when an order hits *Ready*
- Per-item notes + validated cart payload before checkout
- Pay-at-counter or simulated online deposit
- Order history isolated per browser session (no cross-customer leakage)

### Staff
- Static PIN gate (demo PIN: `1234`)
- Live kitchen display: status state-machine, waiting-age timer, payment label
- Menu manager: add / delete, sold-out toggle, idempotent default seed
- Table QR generator with active / inactive session switches

## Tech
Flutter Web · Material 3 · GoRouter · Firebase Firestore · Web Audio API (`dart:js_interop`) · `ChangeNotifier`

## Run locally
```bash
flutter pub get
firebase emulators:start      # terminal 1 — local Firestore on :8080
flutter run -d chrome         # terminal 2
```
Open `http://localhost:8081/#/?table=1` — the `?table=` parameter simulates a QR scan.

## Deploy
```bash
flutter build web
firebase deploy --only hosting,firestore:rules
```

## Project structure
| File | Purpose |
| --- | --- |
| `main.dart` | Entry point + GoRouter routes |
| `order_screen.dart` | Customer menu, cart sheet, order placement |
| `admin_screen.dart` | Real-time kitchen dashboard |
| `menu_manager.dart` | Menu CRUD + default seed |
| `qr_screen.dart` | Table QR codes + session activate toggle |
| `order_detail_screen.dart` | Single-order tracker for the customer |
| `orders_screen.dart` | Per-session order history |
| `cart.dart` | Cart state + server-safe payload validation |
| `session.dart` | Table label + per-browser session IDs |
| `chime.dart` | Web Audio beeps (add / ready / new-order) |
| `payment_service.dart` | Mock deposit payment |
| `rating_prompt.dart` | Optional star rating widget |
| `order_status.dart` | Status labels, colors, money/time helpers |
| `theme.dart` | Material 3 theme + brand palette |
| `firestore.rules` | Payload + status state-machine enforcement |

## Security
`firestore.rules` validates every write (field shapes, size caps, allowed status transitions) so malformed data cannot reach the database even without Firebase Auth. The client-side PIN is a UX gate, **not** a security boundary.

## License
MIT — see [LICENSE](LICENSE).