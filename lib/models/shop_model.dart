import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

const maxShopPhotoBytes = 192 * 1024;

String shopText(Object? value, [String fallback = '']) =>
    value is String && value.trim().isNotEmpty ? value.trim() : fallback;

double? shopPrice(Object? value) {
  final parsed = value is num
      ? value.toDouble()
      : double.tryParse(shopText(value));
  return parsed != null && parsed.isFinite && parsed >= 0 && parsed <= 10000000
      ? parsed
      : null;
}

String shopPriceLabel(num? price) {
  if (price == null) return 'Price not listed';
  return '₹${price.toDouble().toStringAsFixed(price % 1 == 0 ? 0 : 2)}';
}

class Shop {
  final String id;
  final String name;
  final String description;
  final String imageUrl;
  final Uint8List? imageThumbnail;
  final String ownerId;
  final String category;
  final String location;
  final double? latitude;
  final double? longitude;
  final double? price;
  final Timestamp? createdAt;

  const Shop({
    required this.id,
    required this.name,
    required this.description,
    this.imageUrl = '',
    this.imageThumbnail,
    required this.ownerId,
    required this.category,
    required this.location,
    this.latitude,
    this.longitude,
    this.price,
    this.createdAt,
  });

  bool get hasLocation => latitude != null && longitude != null;

  Map<String, dynamic> toMap() => {
    'name': name,
    'description': description,
    'imageUrl': imageUrl,
    if (imageThumbnail != null) 'imageThumbnail': Blob(imageThumbnail!),
    'ownerId': ownerId,
    'category': category,
    'location': location,
    'latitude': latitude,
    'longitude': longitude,
    'price': price,
    'createdAt': createdAt ?? FieldValue.serverTimestamp(),
  };

  factory Shop.fromDocument(DocumentSnapshot<Map<String, dynamic>> doc) =>
      Shop.fromMap(doc.id, doc.data() ?? const {});

  factory Shop.fromMap(String id, Map<String, dynamic> data) {
    double? coordinate(Object? value, double limit) {
      if (value is! num || !value.isFinite || value.abs() > limit) return null;
      return value.toDouble();
    }

    final image = data['imageThumbnail'];
    final bytes = image is Blob ? image.bytes : null;
    final created = data['createdAt'];
    return Shop(
      id: id,
      name: shopText(data['name'], 'Unnamed shop'),
      description: shopText(data['description']),
      imageUrl: shopText(data['imageUrl']),
      imageThumbnail: bytes != null && bytes.length <= maxShopPhotoBytes
          ? bytes
          : null,
      ownerId: shopText(data['ownerId']),
      category: shopText(data['category'], 'Uncategorised'),
      location: shopText(data['location']),
      latitude: coordinate(data['latitude'], 90),
      longitude: coordinate(data['longitude'], 180),
      price: shopPrice(data['price']),
      createdAt: created is Timestamp ? created : null,
    );
  }
}

enum ShopSort { newest, lowPrice, highPrice }

List<String> shopCategories(Iterable<Shop> shops) {
  final byKey = <String, String>{};
  for (final shop in shops) {
    byKey.putIfAbsent(shop.category.toLowerCase(), () => shop.category);
  }
  return byKey.values.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
}

List<Shop> searchShops(
  Iterable<Shop> shops, {
  String search = '',
  String? category,
  ShopSort sort = ShopSort.newest,
}) {
  final query = search.trim().toLowerCase();
  final categoryKey = category?.toLowerCase();
  final result = shops
      .where(
        (shop) =>
            shop.name.toLowerCase().contains(query) &&
            (categoryKey == null || shop.category.toLowerCase() == categoryKey),
      )
      .toList();
  return result..sort((a, b) {
    if (sort != ShopSort.newest) {
      final aPrice = a.price;
      final bPrice = b.price;
      if ((aPrice == null) != (bPrice == null)) return aPrice == null ? 1 : -1;
      if (aPrice != null && bPrice != null) {
        final order = aPrice.compareTo(bPrice);
        if (order != 0) return sort == ShopSort.lowPrice ? order : -order;
      }
    }
    final newest = (b.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(
      a.createdAt?.millisecondsSinceEpoch ?? 0,
    );
    return newest != 0 ? newest : a.name.compareTo(b.name);
  });
}
