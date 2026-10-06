"""Named current thresholds; these values are documented, not fitted.

``ACTIVE_MIN``, ``WEAK_DROP``, ``AMBIGUITY_GAP``, ``RECOVERY_HORIZON``,
``PERSISTENCE_MIN``, ``CONFIDENCE_GATE``, and ``AMBIGUITY_FLOOR`` are used by
the symmetry-state classifier. ``BROKEN_MAX`` is intentionally unread.
The ``LABEL_*`` cuts are used only by the legacy ``states.label_step`` display
labels.
"""

ACTIVE_MIN = 0.70
WEAK_DROP = 0.12
BROKEN_MAX = 0.45
AMBIGUITY_GAP = 0.10
RECOVERY_HORIZON = 2
PERSISTENCE_MIN = 3
CONFIDENCE_GATE = 0.50
AMBIGUITY_FLOOR = 0.65

LABEL_NEW_CONFIDENCE_MIN = 0.05
LABEL_LOW_MAX = 0.25
LABEL_PRESERVED_DEVIATION_MAX = 0.20
LABEL_OTHER_CONFIDENCE_MIN = 0.40
LABEL_BROKEN_DEVIATION_MIN = 0.45
LABEL_ESTABLISHED_CONFIDENCE_MIN = 0.55
