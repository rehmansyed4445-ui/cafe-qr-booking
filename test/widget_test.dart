import 'package:flutter_test/flutter_test.dart';
import 'package:cafe_qr_booking/menu.dart';

void main() {
  test('MenuItem round-trips through toMap', () {
    const item = MenuItem('x', 'Latte', '☕', 4.5, 'Coffee');
    final map = item.toMap();
    expect(map['name'], 'Latte');
    expect(map['price'], 4.5);
    expect(map['available'], true);
  });

  test('default menu has unique ids and positive prices', () {
    final ids = defaultMenu.map((m) => m.id).toSet();
    expect(ids.length, defaultMenu.length);
    for (final m in defaultMenu) {
      expect(m.price, greaterThan(0));
    }
  });
}
