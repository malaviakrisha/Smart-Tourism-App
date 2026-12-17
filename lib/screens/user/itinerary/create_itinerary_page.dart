import 'package:flutter/material.dart';

import '../../../services/itinerary_cache_service.dart';

class CreateItineraryPage extends StatefulWidget {
  const CreateItineraryPage({super.key, this.save});
  final Future<void> Function(String)? save;

  @override
  State<CreateItineraryPage> createState() => _CreateItineraryPageState();
}

class _CreateItineraryPageState extends State<CreateItineraryPage> {
  final _title = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_saving) return;
    final text = _title.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Enter a trip name.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final save =
          widget.save ??
          ItineraryCacheService.instance.queueOfflineItineraryCreation;
      await save(text);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save this trip. Check your account and retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New trip')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _title,
            enabled: !_saving,
            maxLength: 120,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Trip name',
              hintText: 'Weekend in Kochi',
            ),
          ),
          const Text(
            'Saved on this device first. It will sync with your account when you reconnect.',
          ),
          if (_error != null)
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _create,
            child: Text(_saving ? 'Saving…' : 'Save trip'),
          ),
        ],
      ),
    ),
  );
}
