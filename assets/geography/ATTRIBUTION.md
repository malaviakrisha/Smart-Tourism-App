# Offline India state boundaries

Data: [geoBoundaries Open](https://www.geoboundaries.org/), India ADM1
(`IND-ADM1-93758946`); primary source:
[DataMeet India community](https://projects.datameet.org/maps/states/).
License: [Creative Commons Attribution 2.5 India](https://creativecommons.org/licenses/by/2.5/in/).
[Snapshot metadata](https://www.geoboundaries.org/api/current/gbOpen/IND/ADM1/).

Pinned simplified geometry:
[geoBoundaries-IND-ADM1_simplified.geojson](https://www.geoboundaries.org/data/snapshots/1c423398df24ddf6e730b116567d2181c9782778d0459c3f3b76ca2f9f12b6bc/gbOpen/IND/ADM1/geoBoundaries-IND-ADM1_simplified.geojson).
SHA-256: `c9a7c06e804b1c9693953d2be6375f26f452ba5ae799a9d407641bcd71b3f2f5`.

Changes: two display names expanded, coordinates rounded to five decimal places,
and rings packed into a compact JSON representation. Regenerate with
`python tool/build_india_region_index.py /path/to/source.geojson`.
For itinerary consistency only, not an official boundary or address service.
Unmapped, ambiguous and near-boundary pins are treated as unverified.
