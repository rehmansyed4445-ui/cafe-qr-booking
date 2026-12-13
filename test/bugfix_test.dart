// Regression tests for the pure-logic bug fixes.
// Run with: flutter test
import 'package:flutter_test/flutter_test.dart';
import 'package:cafe_qr_booking/cart.dart';
import 'package:cafe_qr_booking/order_status.dart';
import 'package:cafe_qr_booking/session.dart';

void main() {
  group('shortRef', () {
    test('uses the first 6 chars uppercased', () {
      expect(shortRef('abcdefgh1234'), 'ABCDEF');
    });

    test('does not crash on short or empty ids (hand-written docs)', () {
      expect(shortRef('abc12'), 'ABC12');
      expect(shortRef(''), '');
    });
  });

  group('TableSession.adopt', () {
    test('accepts sane table labels', () {
      TableSession.adopt(' 12 ');
      expect(TableSession.table, '12');
      TableSession.adopt('12A');
      expect(TableSession.table, '12A');
    });

    test('ignores empty/null so the current table is never clobbered', () {
      TableSession.adopt('');
      expect(TableSession.table, '12A');
      TableSession.adopt(null);
      expect(TableSession.table, '12A');
    });

    test('strips garbage characters from tampered QR values', () {
      TableSession.adopt('<script>');
      expect(TableSession.table, 'script');
    });

    test('caps length at 8 characters', () {
      TableSession.adopt('1234567890');
      expect(TableSession.table, '12345678');
    });
  });

  group('Cart.addMany', () {
    setUp(() {
      Cart.instance.clear();
      Cart.instance.catalog = {};
    });

    test('adds positive quantities', () {
      Cart.instance.addMany({'a': 2, 'b': 1});
      expect(Cart.instance.qtyOf('a'), 2);
      expect(Cart.instance.qtyOf('b'), 1);
      expect(Cart.instance.count, 3);
    });

    test('ignores zero/negative quantities from bad order data', () {
      Cart.instance.addMany({'a': 0, 'b': -3});
      expect(Cart.instance.isEmpty, isTrue);
      expect(Cart.instance.count, 0);
    });
  });

  group('status helpers', () {
    test('statusIndex places every known status', () {
      expect(statusIndex('new'), 0);
      expect(statusIndex('preparing'), 1);
      expect(statusIndex('ready'), 2);
      expect(statusIndex('served'), 3);
      expect(statusIndex('cancelled'), -1);
    });

    test('money formats to two decimals', () {
      expect(money(4.5), '\$4.50');
      expect(money(0), '\$0.00');
    });
  });
}
