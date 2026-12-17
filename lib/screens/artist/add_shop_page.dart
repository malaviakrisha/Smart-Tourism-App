import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../../models/shop_model.dart';
import '../../services/db_service.dart';
import '../../services/listing_photo.dart';
import '../../utils/plan_utils.dart';
import '../maps/pick_location_page.dart';
import 'artist_payment_page.dart';

class AddShopPage extends StatefulWidget {
  const AddShopPage({
    super.key,
    this.artistId,
    this.access,
    this.chooseLocation,
    this.pickPhoto,
    this.saveListing,
  });

  final String? artistId;
  final ArtistDemoAccess? access;
  final Future<LatLng?> Function()? chooseLocation;
  final Future<Uint8List?> Function()? pickPhoto;
  final Future<void> Function(Shop)? saveListing;

  @override
  State<AddShopPage> createState() => _AddShopPageState();
}

class _AddShopPageState extends State<AddShopPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _category = TextEditingController();
  final _description = TextEditingController();
  final _price = TextEditingController();
  LatLng? _location;
  Uint8List? _photo;
  bool _saving = false;
  bool _picking = false;
  String? _notice;
  String? _locationError;

  ArtistDemoAccess get _access => widget.access ?? ArtistDemoAccess.instance();
  String? get _uid => widget.artistId ?? FirebaseAuth.instance.currentUser?.uid;

  @override
  void dispose() {
    for (final controller in [_name, _category, _description, _price]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _choose() async {
    final pick = widget.chooseLocation;
    final location = pick != null
        ? await pick()
        : await Navigator.of(context).push<LatLng>(
            MaterialPageRoute(builder: (_) => const PickLocationPage()),
          );
    if (mounted && location != null) {
      setState(() {
        _location = location;
        _locationError = null;
      });
    }
  }

  Future<void> _pickPhoto() async {
    if (_picking || _saving) return;
    setState(() {
      _picking = true;
      _notice = null;
    });
    try {
      final override = widget.pickPhoto;
      Uint8List? bytes;
      if (override != null) {
        bytes = await override();
      } else {
        final picked = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 1200,
          imageQuality: 82,
        );
        if (picked != null) {
          if (await picked.length() > 8 * 1024 * 1024) {
            throw const FormatException('Choose an image smaller than 8 MB.');
          }
          bytes = await makeShopThumbnail(await picked.readAsBytes());
        }
      }
      if (bytes != null && bytes.length > maxShopPhotoBytes) {
        throw const FormatException('Choose a smaller listing photo.');
      }
      if (mounted && bytes != null) setState(() => _photo = bytes);
    } on FormatException catch (error) {
      if (mounted) setState(() => _notice = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice =
              'Could not open this photo. Try again or continue without one.',
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _submit(String uid) async {
    if (_saving || _picking || _uid != uid || !_access.isActive(uid)) return;
    final validForm = _form.currentState!.validate();
    final point = _location;
    final validLocation =
        point != null &&
        point.latitude.isFinite &&
        point.longitude.isFinite &&
        point.latitude.abs() <= 90 &&
        point.longitude.abs() <= 180;
    setState(() {
      _locationError = validLocation ? null : 'Pick a shop location.';
      _notice = null;
    });
    if (!validForm || !validLocation) return;
    final price = shopPrice(_price.text);
    if (price == null) return;

    final shop = Shop(
      id: '',
      name: _name.text.trim(),
      description: _description.text.trim(),
      category: _category.text.trim(),
      price: price,
      location:
          '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}',
      latitude: point.latitude,
      longitude: point.longitude,
      ownerId: uid,
      imageThumbnail: _photo,
    );
    setState(() => _saving = true);
    try {
      final save = widget.saveListing;
      if (save == null) {
        await DBService().createShop(shop);
      } else {
        await save(shop);
      }
      if (!mounted || _uid != uid) return;
      for (final input in [_name, _category, _description, _price]) {
        input.clear();
      }
      setState(() {
        _location = null;
        _photo = null;
        _notice = 'Shop listed.';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice =
              'Could not list the shop. Your inputs are still here; please retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _required(String? value, String label) =>
      value == null || value.trim().isEmpty ? 'Enter $label.' : null;

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    return Scaffold(
      appBar: AppBar(title: const Text('Add a shop')),
      body: uid == null
          ? const Center(child: Text('Sign in to manage your shops.'))
          : StreamBuilder<bool>(
              stream: _access.watch(uid),
              initialData: _access.isActive(uid),
              builder: (context, access) {
                if (!_access.isActive(uid)) {
                  return ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text(
                        'Demo access is locked',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Simulate payment first to publish a listing. No charge.',
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () {
                          unawaited(
                            Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => const ArtistPaymentPage(),
                              ),
                            ),
                          );
                        },
                        child: const Text('Open demo access'),
                      ),
                    ],
                  );
                }

                final location = _location;
                return Form(
                  key: _form,
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text(
                        'Shop information',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _name,
                        enabled: !_saving,
                        maxLength: 100,
                        decoration: const InputDecoration(
                          labelText: 'Shop name',
                        ),
                        validator: (value) => _required(value, 'a shop name'),
                      ),
                      TextFormField(
                        controller: _category,
                        enabled: !_saving,
                        maxLength: 50,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                        ),
                        validator: (value) => _required(value, 'a category'),
                      ),
                      TextFormField(
                        controller: _description,
                        enabled: !_saving,
                        maxLines: 3,
                        maxLength: 1000,
                        decoration: const InputDecoration(
                          labelText: 'Description',
                        ),
                        validator: (value) => _required(value, 'a description'),
                      ),
                      TextFormField(
                        controller: _price,
                        enabled: !_saving,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Price',
                          prefixText: '₹ ',
                        ),
                        validator: (value) => shopPrice(value) == null
                            ? 'Enter a valid non-negative price.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _choose,
                        icon: const Icon(Icons.place_outlined),
                        label: Text(
                          location == null
                              ? 'Pick shop location'
                              : '${location.latitude.toStringAsFixed(4)}, ${location.longitude.toStringAsFixed(4)}',
                        ),
                      ),
                      if (_locationError != null)
                        Text(
                          _locationError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      const SizedBox(height: 16),
                      if (_photo != null) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.memory(
                            _photo!,
                            height: 140,
                            fit: BoxFit.cover,
                          ),
                        ),
                        TextButton(
                          onPressed: _saving || _picking
                              ? null
                              : () => setState(() => _photo = null),
                          child: const Text('Remove photo'),
                        ),
                      ],
                      OutlinedButton.icon(
                        onPressed: _saving || _picking ? null : _pickPhoto,
                        icon: const Icon(Icons.add_a_photo_outlined),
                        label: Text(
                          _picking
                              ? 'Reading photo…'
                              : _photo == null
                              ? 'Choose a photo (optional)'
                              : 'Replace photo',
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _saving || _picking
                            ? null
                            : () => _submit(uid),
                        child: Text(_saving ? 'Listing shop…' : 'List shop'),
                      ),
                      if (_notice != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(_notice!),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
