"""Search over the existing catalogue: no geocoding or network calls."""

import re

from app.services.catalogue import TOURISM_DATA

# Display only place labels already identifiable in the original names. Use the
# same matcher for server queries and for the generated, offline client index.
_LOCALITIES = (
    "Kedarnath", "Badrinath", "Rishikesh", "Nainital", "Mussoorie",
    "Haridwar", "Auli", "Dehradun", "Chopta", "Ranikhet", "Hemkund Sahib",
    "Alleppey", "Munnar", "Kovalam", "Thekkady", "Kochi", "Varkala",
    "Old Goa", "Anjuna", "Jaipur", "Udaipur", "Jodhpur", "Jaisalmer",
    "Pushkar", "Mumbai", "Aurangabad", "Lonavala", "Madurai", "Chennai",
    "Ooty", "Mysore", "Hampi", "Coorg", "Manali", "Shimla", "Spiti Valley",
    "Srinagar", "Gulmarg", "Darjeeling", "Khajuraho",
)


def location_words(value: str) -> set[str]:
    return set(re.findall(r"\w+", value.casefold())) - {"india", "and", "the"}


def match_destination(destination: str) -> list[dict]:
    query = location_words(destination)
    if not query:
        return []
    matches = [
        place for place in TOURISM_DATA
        if query <= location_words(f"{place['name']} {place['region']}")
    ]
    # Generic terms such as "beach" can otherwise match multiple states.
    return matches if len({place["region"] for place in matches}) == 1 else []


def destination_index() -> list[tuple[str, str]]:
    regions = sorted({place["region"] for place in TOURISM_DATA})
    suggestions = {(region, region) for region in regions}
    for name in _LOCALITIES:
        matches = match_destination(name)
        if matches:
            suggestions.add((name, matches[0]["region"]))
    # Include full attraction names, even where the name has no city suffix.
    suggestions.update((place["name"], place["region"]) for place in TOURISM_DATA)
    return sorted(suggestions, key=lambda row: (row[0].casefold(), row[1]))
