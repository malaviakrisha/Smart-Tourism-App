import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../models/booking_model.dart';
import '../../models/shop_model.dart';
import '../../services/booking_service.dart';
import '../../services/db_service.dart';
import '../../widgets/booking_visit_dialog.dart';
import '../../widgets/shop_photo.dart';
import '../user/itinerary/select_itinerary_sheet.dart';

class ShopDetailsPage extends StatefulWidget {
  const ShopDetailsPage({super.key, required this.shopId, this.watchListing});
  final String shopId;
  final Stream<Shop?> Function()? watchListing;

  @override
  State<ShopDetailsPage> createState() => _ShopDetailsPageState();
}

class _ShopDetailsPageState extends State<ShopDetailsPage> {
  late Stream<Shop?> _listing;
  String? _uid;
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _profile;
  Stream<List<Booking>>? _bookingStream;
  bool _requesting = false;
  bool _choosingVisit = false;
  bool _submitted = false;
  int _countAtSend = 0;
  String? _notice;

  Stream<Shop?> _watchListing() =>
      widget.watchListing?.call() ?? DBService().watchShop(widget.shopId);

  @override
  void initState() {
    super.initState();
    _listing = _watchListing();
    if (widget.watchListing == null) {
      _uid = FirebaseAuth.instance.currentUser?.uid;
      final uid = _uid;
      if (uid != null) {
        _profile = FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .snapshots();
        _bookingStream = BookingService().watchForShop(uid, widget.shopId);
      }
    }
  }

  bool _isCurrent(String uid) =>
      mounted && FirebaseAuth.instance.currentUser?.uid == uid;

  Future<void> _scheduleAndRequest(
    Shop shop,
    String uid,
    int count,
    bool declinedOnly,
  ) async {
    if (_choosingVisit || _requesting || !_isCurrent(uid)) return;
    setState(() => _choosingVisit = true);
    try {
      final visit = await showDialog<BookingVisit>(
        context: context,
        builder: (_) => BookingVisitDialog(shopName: shop.name),
      );
      if (visit == null || !_isCurrent(uid)) return;
      if (declinedOnly) _submitted = false;
      await _request(uid, count, visit);
    } finally {
      if (mounted) setState(() => _choosingVisit = false);
    }
  }

  Future<void> _request(String uid, int count, BookingVisit visit) async {
    if (_requesting || _submitted || !_isCurrent(uid)) return;
    setState(() {
      _requesting = true;
      _notice = null;
      _countAtSend = count;
    });
    try {
      final sent = await BookingService().request(
        travellerId: uid,
        shopId: widget.shopId,
        visit: visit,
        isCurrent: () => _isCurrent(uid),
      );
      if (_isCurrent(uid)) {
        setState(() {
          _submitted = true;
          _notice = sent
              ? 'Booking request sent: ${bookingVisitLabel(context, visit)}.'
              : 'A request already exists for this shop.';
        });
      }
    } on BookingFailure catch (error) {
      if (_isCurrent(uid)) setState(() => _notice = error.message);
    } catch (_) {
      if (_isCurrent(uid)) {
        setState(
          () =>
              _notice = 'Could not send the request. Reconnect and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  Widget _touristActions(Shop shop, String uid) => StreamBuilder<List<Booking>>(
    stream: _bookingStream,
    builder: (context, snap) {
      final rows = snap.data;
      final status = Booking.activeStatus(rows ?? const []);
      // A declined record in the live snapshot brings back the retry button.
      final declinedOnly =
          rows != null &&
          rows.length > _countAtSend &&
          rows.any((row) => row.status == 'rejected') &&
          status == null;
      final label = switch (status) {
        'accepted' => 'Booking accepted',
        'pending' => 'Request pending',
        _ => _requesting ? 'Sending request…' : 'Request booking',
      };
      final canRequest =
          rows != null &&
          !snap.hasError &&
          status == null &&
          (!_submitted || declinedOnly) &&
          !_choosingVisit &&
          !_requesting &&
          shop.ownerId.isNotEmpty &&
          shop.ownerId != uid;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (snap.hasError)
            const Text(
              'Booking status is unavailable. Reopen this shop to try again.',
            )
          else if (rows == null)
            const Text('Checking booking status…')
          else
            FilledButton.icon(
              onPressed: canRequest
                  ? () => _scheduleAndRequest(
                      shop,
                      uid,
                      rows.length,
                      declinedOnly,
                    )
                  : null,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(label),
            ),
          if (_notice != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(liveRegion: true, child: Text(_notice!)),
            ),
          if (shop.hasLocation && shop.price != null)
            OutlinedButton.icon(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                useSafeArea: true,
                isScrollControlled: true,
                builder: (_) => SelectItinerarySheet(
                  shopId: shop.id,
                  shopData: shop.toMap(),
                ),
              ),
              icon: const Icon(Icons.map_outlined),
              label: const Text('Add to itinerary'),
            ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Shop details')),
    body: StreamBuilder<Shop?>(
      stream: _listing,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load this shop.'),
                TextButton(
                  onPressed: () => setState(() => _listing = _watchListing()),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Center(
            child: CircularProgressIndicator(semanticsLabel: 'Loading shop'),
          );
        }
        final shop = snap.data;
        if (shop == null) {
          return const Center(child: Text('This shop is no longer available.'));
        }
        final styles = Theme.of(context).textTheme;
        final uid = _uid;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ShopPhoto(shop: shop, height: 185),
            const SizedBox(height: 16),
            Text(shop.name, style: styles.headlineSmall),
            const SizedBox(height: 4),
            Text('${shop.category} · ${shopPriceLabel(shop.price)}'),
            if (shop.location.isNotEmpty) Text(shop.location),
            const SizedBox(height: 14),
            Text(
              shop.description.isEmpty
                  ? 'No description yet.'
                  : shop.description,
            ),
            const SizedBox(height: 16),
            if (uid != null)
              StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: _profile,
                builder: (context, profile) {
                  if (profile.hasError) {
                    return const Text('Could not confirm booking access.');
                  }
                  if (profile.data?.data()?['role'] != 'tourist' ||
                      !_isCurrent(uid)) {
                    return const SizedBox.shrink();
                  }
                  return _touristActions(shop, uid);
                },
              ),
          ],
        );
      },
    ),
  );
}
