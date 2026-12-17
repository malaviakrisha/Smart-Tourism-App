"""Read vendor slots; planning never writes inventory or reserves a place."""
import logging
import os
from collections.abc import Iterable

from google.cloud import firestore

from app.core.config import settings

logger = logging.getLogger(__name__)
Slot = tuple[str, str]


class FirestoreWrapper:
    def __init__(self):
        self.db = None

    def check_vendor_slots(self, slots: Iterable[Slot]) -> dict[Slot, bool | None]:
        """True = recorded slot open, False = closed/full, None = unverified."""
        statuses: dict[Slot, bool | None] = dict.fromkeys(slots)
        if not statuses or os.getenv("SMART_TOURISM_CHECK_AVAILABILITY") != "1":
            return statuses

        try:
            if self.db is None:
                self.db = firestore.Client(project=settings.FIREBASE_PROJECT_ID)
            documents = {}
            for name, time in statuses:
                shop = name.lower().replace(",", "").replace(" ", "_").strip()
                if shop and time and "/" not in shop and "/" not in time:
                    ref = self.db.collection("vendors").document(shop).collection("slots").document(time)
                    documents.setdefault(ref, []).append((name, time))
            if documents:
                # At most one bounded, read-only batch for the itinerary. Docs
                # can be returned out of order and missing docs are unverified.
                for snapshot in self.db.get_all(
                    list(documents), field_paths=["is_operational", "available_slots"],
                    timeout=2.0, retry=None,
                ):
                    if snapshot is None or not snapshot.exists:
                        continue
                    data = snapshot.to_dict() or {}
                    active = data.get("is_operational")
                    capacity = data.get("available_slots")
                    if active is False or (type(capacity) is int and capacity == 0):
                        availability = False
                    elif active is True and type(capacity) is int and capacity > 0:
                        availability = True
                    else:
                        availability = None
                    for slot in documents.get(snapshot.reference, []):
                        statuses[slot] = availability
        except Exception:
            # If the batch fails, don't interpret the partial stream as an
            # authoritative availability result.
            logger.warning("Vendor availability could not be checked.")
            return dict.fromkeys(statuses)
        return statuses


firestore_wrapper = FirestoreWrapper()


def check_vendor_slots(slots: Iterable[Slot]) -> dict[Slot, bool | None]:
    return firestore_wrapper.check_vendor_slots(slots)
