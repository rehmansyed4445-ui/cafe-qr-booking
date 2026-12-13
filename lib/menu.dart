import 'package:cloud_firestore/cloud_firestore.dart';

class MenuItem {
  final String id;
  final String name;
  final String emoji;
  final double price;
  final String category;
  final bool available;

  const MenuItem(
    this.id,
    this.name,
    this.emoji,
    this.price,
    this.category, [
    this.available = true,
  ]);

  factory MenuItem.fromDoc(DocumentSnapshot doc) {
    final raw = doc.data();
    final d = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
    final price = d['price'] is num
        ? (d['price'] as num).toDouble()
        : double.tryParse('${d['price'] ?? ''}') ?? 0;
    return MenuItem(
      doc.id,
      d['name']?.toString() ?? '?',
      d['emoji']?.toString() ?? '🍽️',
      price,
      d['category']?.toString() ?? 'Other',
      d['available'] == null ? true : d['available'] == true,
    );
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'emoji': emoji,
    'price': price,
    'category': category,
    'available': available,
  };
}

// Used ONCE to seed an empty database via the Menu Manager.
const defaultMenu = [
  MenuItem('esp', 'Espresso', '☕', 3.00, 'Coffee'),
  MenuItem('lat', 'Latte', '☕', 4.50, 'Coffee'),
  MenuItem('cap', 'Cappuccino', '☕', 4.00, 'Coffee'),
  MenuItem('ice', 'Iced Coffee', '🧊', 4.75, 'Coffee'),
  MenuItem('cro', 'Croissant', '🥐', 3.25, 'Food'),
  MenuItem('avo', 'Avocado Toast', '🥑', 7.50, 'Food'),
  MenuItem('san', 'Club Sandwich', '🥪', 8.00, 'Food'),
  MenuItem('pan', 'Pancakes', '🥞', 6.50, 'Food'),
  MenuItem('che', 'Cheesecake', '🍰', 5.00, 'Dessert'),
  MenuItem('coo', 'Cookie', '🍪', 2.00, 'Dessert'),
];
