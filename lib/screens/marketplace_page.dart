import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/shop_model.dart';
import '../services/db_service.dart';
import '../widgets/shop_photo.dart';
import 'artist/add_shop_page.dart';
import 'artist/shop_details_page.dart';

class MarketplacePage extends StatefulWidget {
  const MarketplacePage({super.key, required this.role, this.watchListings});
  final String role;
  final Stream<List<Shop>> Function()? watchListings;

  @override
  State<MarketplacePage> createState() => _MarketplacePageState();
}

class _MarketplacePageState extends State<MarketplacePage> {
  final _search = TextEditingController();
  String? _uid;
  String? _category;
  ShopSort _sort = ShopSort.newest;
  Stream<List<Shop>>? _listings;
  final Set<String> _deleting = {};

  bool get _artist => widget.role == 'artist';
  bool get _admin => widget.role == 'admin';

  @override
  void initState() {
    super.initState();
    if (widget.watchListings == null) {
      _uid = FirebaseAuth.instance.currentUser?.uid;
    }
    _listings = _watch();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Stream<List<Shop>>? _watch() {
    if (widget.watchListings case final watch?) return watch();
    final uid = _uid;
    if (uid == null) return null;
    final store = DBService();
    return _artist ? store.getShopsByOwner(uid) : store.getAllShops();
  }

  Future<void> _delete(Shop shop) async {
    final uid = _uid;
    if (uid == null ||
        _deleting.contains(shop.id) ||
        (!_admin && !(_artist && shop.ownerId == uid))) {
      return;
    }
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove listing?'),
        content: Text('“${shop.name}” will be removed from the marketplace.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep listing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted ||
        approved != true ||
        FirebaseAuth.instance.currentUser?.uid != uid) {
      return;
    }
    setState(() => _deleting.add(shop.id));
    try {
      await DBService().deleteShop(shop.id, actorId: uid, isAdmin: _admin);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not remove the listing. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _deleting.remove(shop.id));
    }
  }

  void _clear() => setState(() {
    _search.clear();
    _category = null;
    _sort = ShopSort.newest;
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_artist ? 'My shops' : 'Marketplace')),
    floatingActionButton: _artist && _uid != null
        ? FloatingActionButton.extended(
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const AddShopPage())),
            icon: const Icon(Icons.add),
            label: const Text('Add a shop'),
          )
        : null,
    body: _listings == null
        ? const Center(child: Text('Sign in to browse shops.'))
        : StreamBuilder<List<Shop>>(
            stream: _listings,
            builder: (context, snap) {
              if (snap.hasError) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Could not load the marketplace.'),
                      TextButton(
                        onPressed: () => setState(() => _listings = _watch()),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                );
              }
              final shops = snap.data;
              if (shops == null) {
                return const Center(
                  child: CircularProgressIndicator(
                    semanticsLabel: 'Loading shops',
                  ),
                );
              }
              final categories = shopCategories(shops);
              final activeCategory = categories.contains(_category)
                  ? _category
                  : null;
              final filtered = searchShops(
                shops,
                search: _search.text,
                category: activeCategory,
                sort: _sort,
              );
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 95),
                itemCount: filtered.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Search shop names',
                            prefixIcon: Icon(Icons.search),
                          ),
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          key: ValueKey(('category', activeCategory)),
                          initialValue: activeCategory ?? '',
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('All categories'),
                            ),
                            for (final cat in categories)
                              DropdownMenuItem(
                                value: cat,
                                child: Text(
                                  cat,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (value) => setState(
                            () => _category = value == '' ? null : value,
                          ),
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<ShopSort>(
                          key: ValueKey(_sort),
                          initialValue: _sort,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Sort by',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: ShopSort.newest,
                              child: Text('Newest first'),
                            ),
                            DropdownMenuItem(
                              value: ShopSort.lowPrice,
                              child: Text('Lowest price'),
                            ),
                            DropdownMenuItem(
                              value: ShopSort.highPrice,
                              child: Text('Highest price'),
                            ),
                          ],
                          onChanged: (value) =>
                              setState(() => _sort = value ?? ShopSort.newest),
                        ),
                        if (_search.text.isNotEmpty ||
                            activeCategory != null ||
                            _sort != ShopSort.newest)
                          TextButton(
                            onPressed: _clear,
                            child: const Text('Clear filters'),
                          ),
                        if (filtered.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Text(
                              shops.isEmpty
                                  ? 'No shops listed yet.'
                                  : 'No shops match those filters.',
                            ),
                          ),
                        const SizedBox(height: 12),
                      ],
                    );
                  }
                  final shop = filtered[index - 1];
                  final removable =
                      _uid != null &&
                      (_admin || (_artist && shop.ownerId == _uid));
                  return Card(
                    child: ListTile(
                      leading: ShopPhoto(shop: shop, height: 50, width: 50),
                      title: Text(
                        shop.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${shop.category} · ${shopPriceLabel(shop.price)}',
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ShopDetailsPage(shopId: shop.id),
                        ),
                      ),
                      trailing: removable
                          ? IconButton(
                              tooltip: 'Remove listing',
                              onPressed: _deleting.contains(shop.id)
                                  ? null
                                  : () => _delete(shop),
                              icon: const Icon(Icons.delete_outline),
                            )
                          : null,
                    ),
                  );
                },
              );
            },
          ),
  );
}
