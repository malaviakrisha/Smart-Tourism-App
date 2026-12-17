import 'package:flutter/material.dart';

import '../models/shop_model.dart';

class ShopPhoto extends StatelessWidget {
  const ShopPhoto({
    super.key,
    required this.shop,
    required this.height,
    this.width,
  });

  final Shop shop;
  final double height;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Semantics(
      label: 'Shop photo not available',
      child: ColoredBox(
        color: scheme.surfaceContainerHighest,
        child: Center(
          child: Icon(
            Icons.storefront_outlined,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
    final url = Uri.tryParse(shop.imageUrl);
    final bytes = shop.imageThumbnail;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: height,
        width: width ?? double.infinity,
        child: bytes != null && bytes.isNotEmpty
            ? Image.memory(
                bytes,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder,
              )
            : url?.scheme == 'https' && url!.host.isNotEmpty
            ? Image.network(
                url.toString(),
                fit: BoxFit.cover,
                frameBuilder: (context, child, frame, sync) =>
                    sync || frame != null ? child : placeholder,
                errorBuilder: (_, _, _) => placeholder,
              )
            : placeholder,
      ),
    );
  }
}
