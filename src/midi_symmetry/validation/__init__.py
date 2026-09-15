"""Experimental validation suite for Part 1 symmetry metrics.

Production feature definitions (the 15-score surface, equal-weight
``R_s`` / ``P_s``, and mean-of-prior-windows contextual breaking) are
not changed here. New predictors, surprise scores, and sensitivity
sweeps are compared *beside* those baselines.

Schema note: this package is validation-only. Song/window extract
columns are unchanged (schema 0.6). Experimental columns live only
under ``analysis/validation/``.
"""

from midi_symmetry.validation.constants import VALIDATION_SEED

__all__ = ["VALIDATION_SEED"]
