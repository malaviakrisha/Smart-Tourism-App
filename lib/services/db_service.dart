import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:smart_tourism/models/shop_model.dart';

class DBService {
  static const marketplace = 'marketplace';

  DBService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _shops =>
      _db.collection(marketplace);

  Future<String> createShop(Shop shop) async =>
      (await _shops.add(shop.toMap())).id;

  Stream<List<Shop>> getAllShops() => _shops.snapshots().map(
    (snap) => snap.docs.map(Shop.fromDocument).toList(),
  );

  Stream<List<Shop>> getShopsByOwner(String ownerId) => _shops
      .where('ownerId', isEqualTo: ownerId)
      .snapshots()
      .map((snap) => snap.docs.map(Shop.fromDocument).toList());

  Stream<Shop?> watchShop(String id) => _shops
      .doc(id)
      .snapshots()
      .map((doc) => doc.exists ? Shop.fromDocument(doc) : null);

  Future<void> deleteShop(
    String shopId, {
    required String actorId,
    required bool isAdmin,
  }) => _db.runTransaction((tx) async {
    final ref = _shops.doc(shopId);
    final current = await tx.get(ref);
    if (!current.exists) return;
    if (!isAdmin && current.data()?['ownerId'] != actorId) {
      throw StateError('This listing does not belong to you.');
    }
    tx.delete(ref);
  });
}
