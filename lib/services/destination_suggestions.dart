import 'catalogue_destinations.g.dart';

typedef DestinationSuggestion = ({String title, String region});
String selectedDestination(DestinationSuggestion suggestion) =>
    suggestion.title == suggestion.region
    ? suggestion.title
    : '${suggestion.title}, ${suggestion.region}';

List<DestinationSuggestion> suggestDestination(String input, {int limit = 5}) {
  if (limit <= 0) return const [];
  final words = _words(input);
  if (words.isEmpty) return const [];
  final options = <(int, DestinationSuggestion)>[];
  for (final (title, region) in catalogueDestinations) {
    final primary = _words(title);
    final tokens = {...primary, ..._words(region)};
    if (words.every((word) => tokens.any((token) => token.startsWith(word)))) {
      final same = title == region;
      final inPrimary = words.every(
        (word) => primary.any((token) => token.startsWith(word)),
      );
      final score = inPrimary ? (same ? 0 : (title.length < 20 ? 1 : 2)) : 3;
      options.add((score, (title: title, region: region)));
    }
  }
  options.sort((a, b) {
    final score = a.$1.compareTo(b.$1);
    return score == 0 ? a.$2.title.compareTo(b.$2.title) : score;
  });
  return options.take(limit).map((entry) => entry.$2).toList();
}

List<String> _words(String value) => RegExp('[a-z0-9]+')
    .allMatches(value.toLowerCase())
    .map((entry) => entry.group(0)!)
    .where((word) => word != 'india')
    .toList();
