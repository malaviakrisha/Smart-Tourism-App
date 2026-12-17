import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:smart_tourism/models/itinerary_item.dart';
import 'package:smart_tourism/models/trip_stop.dart';
import 'package:smart_tourism/screens/maps/itinerary_map_page.dart';
import 'package:smart_tourism/services/destination_suggestions.dart';
import 'package:smart_tourism/services/itinerary_cache_service.dart';
import 'package:smart_tourism/services/trip_query.dart';
import 'package:smart_tourism/widgets/travel_landscape.dart';

class ChatbotPage extends StatefulWidget {
  const ChatbotPage({super.key, this.lookup, this.mapBuilder});
  final TripLookup? lookup;
  final Widget Function(Itinerary)? mapBuilder;

  @override
  State<ChatbotPage> createState() => _ChatbotPageState();
}

class _ChatbotPageState extends State<ChatbotPage> {
  final _destination = TextEditingController();
  final _focus = FocusNode();
  final _interests = <String>{};
  final _scroll = ScrollController();
  final _outcome = GlobalKey();
  StreamSubscription<User?>? _authChanges;
  String? _uid;
  String _budget = 'budget';
  int _days = 3;

  bool _loading = false;
  bool _typing = false;
  int _revision = 0;
  String? _inputError;
  String? _requestError;
  TripResult? _result;

  static const _tierNames = {
    'budget': 'Budget',
    'moderate': 'Moderate',
    'luxury': 'Luxury',
  };
  static const _stopBudget = {
    'budget': '₹3,000',
    'moderate': '₹10,000',
    'luxury': '₹30,000',
  };
  static const _interestNames = {
    'nature': 'Nature',
    'adventure': 'Adventure',
    'spiritual': 'Spiritual',
    'leisure': 'Leisure',
  };

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
    if (widget.lookup == null && Firebase.apps.isNotEmpty) {
      _uid = FirebaseAuth.instance.currentUser?.uid;
      _authChanges = FirebaseAuth.instance.authStateChanges().listen((user) {
        if (!mounted || user?.uid == _uid) return;
        _uid = user?.uid;
        _change(() {
          _destination.clear();
          _typing = false;
          _interests.clear();
        });
      });
    }
  }

  void _focusChanged() {
    if (!_focus.hasFocus && _typing && mounted) {
      setState(() => _typing = false);
    }
  }

  @override
  void dispose() {
    _authChanges?.cancel();
    _focus.removeListener(_focusChanged);
    _focus.dispose();
    _destination.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _change(VoidCallback update) {
    setState(() {
      update();
      _revision++;
      _loading = false;
      _result = null;
      _inputError = null;
      _requestError = null;
    });
  }

  void _choose(String value) {
    _change(() {
      _destination.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
      _typing = false;
    });
    _focus.unfocus();
  }

  void _clearFilters() => _change(_interests.clear);

  Future<void> _generate() async {
    if (_loading) return;
    final entered = _destination.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (entered.isEmpty || entered.length > 100) {
      setState(
        () => _inputError = entered.isEmpty
            ? 'Enter a destination.'
            : 'Use 100 characters or fewer.',
      );
      return;
    }
    _focus.unfocus();
    final query = TripQuery(
      destination: entered,
      budgetTier: _budget,
      durationDays: _days,
      interests: _interests.toList(),
    );
    final revision = ++_revision;
    bool current() => mounted && revision == _revision;
    setState(() {
      _loading = true;
      _result = null;
      _requestError = null;
      _inputError = null;
      _typing = false;
    });
    try {
      final lookup =
          widget.lookup ?? ItineraryCacheService.instance.getItinerary;
      final result = await lookup(query, current);
      if (current()) {
        setState(() => _result = result);
        _revealOutcome(current);
      }
    } catch (error) {
      if (current()) {
        setState(
          () => _requestError = error is TripFailure
              ? error.message
              : 'Could not load this trip. Please try again.',
        );
        _revealOutcome(current);
      }
    } finally {
      if (current()) setState(() => _loading = false);
    }
  }

  void _revealOutcome(bool Function() current) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _outcome.currentContext;
      if (current() && target != null) {
        unawaited(
          Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 180),
            alignment: 0.08,
            curve: Curves.easeOut,
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Plan a trip')),
      body: SafeArea(
        top: false,
        child: ListView(
          controller: _scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildSearch(context),
                    const SizedBox(height: 14),
                    SizedBox(key: _outcome, height: 0),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Column(
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 12),
                            Text('Finding places for your trip…'),
                          ],
                        ),
                      )
                    else if (_requestError != null)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _requestError!,
                                key: const Key('trip-request-error'),
                              ),
                              TextButton.icon(
                                onPressed: _generate,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (result != null)
                      _presentPlan(context, result)
                    else if (!_focus.hasFocus)
                      const Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 4,
                        ),
                        child: Text(
                          'Choose a destination to see matching attractions, times and costs.',
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearch(BuildContext context) {
    final theme = Theme.of(context);
    final schemes = theme.colorScheme;
    final options = _typing && _focus.hasFocus
        ? suggestDestination(_destination.text, limit: 4)
        : const <DestinationSuggestion>[];
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ExcludeSemantics(child: TravelLandscape(height: 62)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Where to?', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 4),
                const Text('Plan with 48 curated attractions across India.'),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('trip-destination'),
                  controller: _destination,
                  focusNode: _focus,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => unawaited(_generate()),
                  decoration: InputDecoration(
                    labelText: 'City or region',
                    hintText: 'e.g. Kerala or Rishikesh',
                    errorText: _inputError,
                    prefixIcon: const Icon(Icons.place_outlined),
                    suffixIcon: _destination.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _choose('');
                              _focus.requestFocus();
                            },
                            icon: const Icon(Icons.clear),
                            tooltip: 'Clear destination',
                          ),
                  ),
                  onChanged: (_) => _change(() => _typing = true),
                ),
                if (_destination.text.trim().isEmpty)
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final example in const ['Kerala', 'Goa', 'Jaipur'])
                        ActionChip(
                          key: ValueKey('trip-example-$example'),
                          onPressed: () => _choose(example),
                          label: Text(example),
                        ),
                    ],
                  ),
                if (options.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: schemes.outlineVariant),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          for (final suggestion in options)
                            ListTile(
                              dense: true,
                              leading: Icon(
                                suggestion.title == suggestion.region
                                    ? Icons.landscape_outlined
                                    : Icons.place_outlined,
                              ),
                              title: Text(suggestion.title),
                              subtitle: Text(
                                suggestion.title == suggestion.region
                                    ? 'Region'
                                    : suggestion.region,
                              ),
                              onTap: () =>
                                  _choose(selectedDestination(suggestion)),
                            ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    SizedBox(
                      width: 140,
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _budget,
                        decoration: const InputDecoration(
                          labelText: 'Budget tier',
                        ),
                        items: [
                          for (final entry in _tierNames.entries)
                            DropdownMenuItem(
                              value: entry.key,
                              child: Text(entry.value),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) _change(() => _budget = value);
                        },
                      ),
                    ),
                    SizedBox(
                      width: 130,
                      child: DropdownButtonFormField<int>(
                        isExpanded: true,
                        initialValue: _days,
                        decoration: const InputDecoration(
                          labelText: 'Duration',
                        ),
                        items: [
                          for (var day = 1; day <= 14; day++)
                            DropdownMenuItem(
                              value: day,
                              child: Text(day == 1 ? '1 Day' : '$day Days'),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) _change(() => _days = value);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Up to ${_stopBudget[_budget]} for attraction stops, not per day.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Text('Interests (optional)', style: theme.textTheme.titleSmall),
                Text(
                  'We prioritize these without hiding other matching places.',
                  style: theme.textTheme.bodySmall,
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final interest in _interestNames.entries)
                      FilterChip(
                        label: Text(interest.value),
                        selected: _interests.contains(interest.key),
                        onSelected: (selected) => _change(() {
                          if (selected) {
                            _interests.add(interest.key);
                          } else {
                            _interests.remove(interest.key);
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _loading ? null : _generate,
                    icon: const Icon(Icons.route_outlined),
                    label: const Text('Generate Route Itinerary'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _presentPlan(BuildContext context, TripResult result) {
    final Itinerary trip = result.trip;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final stops = TripStop.inOrder(trip.checkpoints.map(TripStop.checkpoint));
    final byDay = <int?, List<TripStop>>{};
    for (final stop in stops) {
      (byDay[stop.day] ??= []).add(stop);
    }
    final noMatch = stops.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (result.fromCache)
          Card(
            color: colors.tertiaryContainer,
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Saved copy from the last 24 hours. Reconnect for updates.',
              ),
            ),
          ),
        Card(
          color: colors.primaryContainer,
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Trip to ${trip.destination}',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: colors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 6),
                if (noMatch)
                  const Text('No matching stops')
                else if (!trip.isValid)
                  const Text('Partial plan'),
                if (!noMatch)
                  Text(
                    '${trip.durationDays} days · ${formatTripPrice(trip.totalCost)} estimated for attractions',
                  ),
              ],
            ),
          ),
        ),
        if (!trip.isValid)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final error in trip.validationErrors)
                  Padding(padding: const EdgeInsets.all(4), child: Text(error)),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () {
                        _focus.requestFocus();
                        _scroll.animateTo(
                          0,
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOut,
                        );
                      },
                      child: const Text('Change destination'),
                    ),
                    if (_interests.isNotEmpty)
                      TextButton(
                        onPressed: _clearFilters,
                        child: const Text('Clear filters'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        if (!noMatch) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              result.fromCache
                  ? 'Opening times and availability are not live in a saved copy.'
                  : trip.availabilityNote ??
                        'Opening times and availability were not confirmed. Nothing is booked.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          if (stops.any((stop) => stop.hasCoordinates))
            OutlinedButton.icon(
              icon: const Icon(Icons.map_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      widget.mapBuilder?.call(trip) ??
                      ItineraryMapPage.generated(itinerary: trip),
                ),
              ),
              label: const Text('View stops on map'),
            ),
          const SizedBox(height: 8),
          for (final day in byDay.entries) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                day.key == null
                    ? 'Stops without a scheduled day'
                    : 'Day ${day.key}',
                style: theme.textTheme.titleMedium,
              ),
            ),
            for (final stop in day.value)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.place_outlined),
                  title: Text(stop.name),
                  subtitle: Text(
                    '${stop.timeLabel} · ${formatTripPrice(stop.amount)}',
                  ),
                ),
              ),
          ],
        ],
      ],
    );
  }
}
