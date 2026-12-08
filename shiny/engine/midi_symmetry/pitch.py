"""Pitch symmetry and symmetry-breaking.

Distributional scores use a duration-and-velocity-weighted 12-bin
pitch-class histogram ``h``:

* **Transposition** — best non-zero rotation of ``h`` on Z_12
  (``circular_rotation_break``). Whole-tone and chromatic aggregates
  score high; a single pitch class scores 0.
* **Inversion** — best circular reflection of ``h``. The diatonic
  collection is inversion-symmetric; a {0,1,4} cluster is not.

Sequential scores use the highest-note contour: retrograde palindrome
and retrograde inversion (constant ``p[i] + p[n-1-i]``).

The legacy ``pitch_score()['score']`` value is still a breaking residual
(``0.5 * inversion_break + 0.5 * min(retrograde, RI)``). Overall pitch
symmetry for the 15-metric set also folds in transposition.
"""

from __future__ import annotations

from midi_symmetry.mathutil import (
    circular_reflection_break,
    circular_rotation_break,
    clamp01,
    sequence_l1_break,
)
from midi_symmetry.notes import Note, melody_contour

PITCH_SCALE_SEMITONES = 12.0


def pitch_class_histogram(notes: list[Note] | tuple[Note, ...]) -> list[float]:
    hist = [0.0] * 12
    for note in notes:
        if note.is_drum:
            continue
        hist[note.pitch_class] += note.weight if note.weight > 0 else 1.0
    return hist


def pitch_class_break(notes: list[Note] | tuple[Note, ...]) -> tuple[float, int]:
    return circular_reflection_break(pitch_class_histogram(notes))


def pitch_transposition_break(notes: list[Note] | tuple[Note, ...]) -> tuple[float, int]:
    return circular_rotation_break(pitch_class_histogram(notes))


def retrograde_break(pitches: list[int]) -> float:
    if len(pitches) <= 1:
        return 0.0
    reversed_p = list(reversed(pitches))
    return sequence_l1_break(
        [float(x) for x in pitches],
        [float(x) for x in reversed_p],
        PITCH_SCALE_SEMITONES,
    )


def retrograde_inversion_break(pitches: list[int]) -> float:
    """Mean |p[i] + p[n-1-i] - axis| / 12 using the mean pairwise sum as axis."""
    n = len(pitches)
    if n <= 1:
        return 0.0
    pair_sums = [pitches[i] + pitches[n - 1 - i] for i in range(n)]
    axis = sum(pair_sums) / n
    mean_abs = sum(abs(s - axis) for s in pair_sums) / n
    return clamp01(mean_abs / PITCH_SCALE_SEMITONES)


def pitch_class_sequence(notes: list[Note] | tuple[Note, ...], quantize: float = 32.0) -> list[int]:
    """Ordered PCs of the top-voice contour (highest pitch at each quantized onset)."""
    return [int(p) % 12 for p in melody_contour(notes, quantize=quantize)]


def circular_pc_distance(a: int, b: int) -> int:
    d = abs(int(a) - int(b)) % 12
    return min(d, 12 - d)


def align_melodic_transform(
    x: list[int],
    y: list[int],
    *,
    kind: str,
    allow_identity: bool = True,
) -> dict[str, float | int]:
    """Best k / axis for top-voice contours (highest pitch at each quantized onset)."""
    return _align_transform(x, y, kind=kind, allow_identity=allow_identity)


def _align_transform(
    x: list[int],
    y: list[int],
    *,
    kind: str,
    allow_identity: bool,
) -> dict[str, float | int]:
    """Best k (transpose) or axis a (invert) for y_i ≈ T(x_i) on Z_12."""
    n = min(len(x), len(y))
    empty = {
        "score": 1.0 if n <= 1 else 0.0,
        "parameter": 0,
        "n": n,
        "confidence": 0.0,
        "mean_pc_distance": 0.0,
        "kind": kind,
    }
    if n < 2:
        return empty
    xs, ys = x[:n], y[:n]
    best: dict[str, float | int] | None = None
    params = range(12)
    for p in params:
        if kind == "transpose" and (not allow_identity) and p == 0:
            continue
        dists = []
        for i in range(n):
            pred = (xs[i] + p) % 12 if kind == "transpose" else (p - xs[i]) % 12
            dists.append(circular_pc_distance(pred, ys[i]))
        mean_d = sum(dists) / n
        score = 1.0 - (mean_d / 6.0)
        exact = sum(1 for d in dists if d == 0) / n
        cand = {
            "score": float(score),
            "parameter": int(p),
            "n": n,
            "confidence": float(exact),
            "mean_pc_distance": float(mean_d),
            "kind": kind,
        }
        if best is None or cand["score"] > best["score"] or (
            cand["score"] == best["score"] and cand["confidence"] > best["confidence"]
        ):
            best = cand
    return best or empty


def _best_self_alignment(seq: list[int], kind: str) -> dict[str, float | int]:
    """Compare substantial prefixes/suffixes; keep the strongest non-trivial match.

    Short perfect subsequences are ignored (``n_align >= n/2``) so one local
    repeat cannot mask a broken sequence. Identity transposition (k=0) is
    scored then discarded: a repeated untransposed motif is not a sequence.
    """
    n = len(seq)
    empty = {
        "score": 1.0 if n <= 1 else 0.0,
        "parameter": 0,
        "n": 0,
        "confidence": 0.0,
        "mean_pc_distance": 0.0,
        "kind": kind,
        "lag": 0,
        "alignment": "none",
    }
    if n < 4:
        return empty
    min_len = max(2, n // 2)
    candidates: list[dict[str, float | int]] = []

    def _consider(left: list[int], right: list[int], lag: int, alignment: str) -> None:
        if len(left) < min_len or len(right) < min_len:
            return
        # Allow k=0 so we can tell a repeat from a sequence, then zero it.
        hit = dict(_align_transform(left, right, kind=kind, allow_identity=True))
        if kind == "transpose" and int(hit["parameter"]) == 0:
            hit["score"] = 0.0
            hit["identity_preferred"] = True
        hit["lag"] = lag
        hit["alignment"] = alignment
        candidates.append(hit)

    half = n // 2
    if half >= 2:
        _consider(seq[:half], seq[half : 2 * half], half, "halves")
    for length in range(min_len, n // 2 + 1):
        _consider(seq[:length], seq[length : 2 * length], length, "adjacent_statement")
    for lag in range(2, n // 2 + 1):
        _consider(seq[:-lag], seq[lag:], lag, "self_lag")
    if not candidates:
        return empty
    return max(
        candidates,
        key=lambda c: (float(c["score"]), int(c["n"]), float(c["confidence"])),
    )


def melodic_transform_score(notes: list[Note] | tuple[Note, ...]) -> dict[str, float | int]:
    """Sequence-aware transposition and inversion (order preserved).

    Transposition searches non-zero ``k ∈ Z_12`` so ``y_i ≈ x_i + k``.
    Inversion searches axis ``a`` so ``y_i ≈ a - x_i (mod 12)``.
    Identity transposition (k=0) is excluded so a repeated untransposed
    motif is not called a sequence. A shuffled copy of the same pitch-class
    multiset does not keep this score.
    """
    seq = pitch_class_sequence(notes)
    tr = _best_self_alignment(seq, "transpose")
    inv = _best_self_alignment(seq, "invert")
    return {
        "melodic_transposition_symmetry": float(tr["score"]),
        "melodic_transposition_k": int(tr["parameter"]),
        "melodic_transposition_n": int(tr["n"]),
        "melodic_transposition_confidence": float(tr["confidence"]),
        "melodic_transposition_lag": int(tr.get("lag") or 0),
        "melodic_transposition_alignment": str(tr.get("alignment") or "none"),
        "melodic_inversion_symmetry": float(inv["score"]),
        "melodic_inversion_axis": int(inv["parameter"]),
        "melodic_inversion_n": int(inv["n"]),
        "melodic_inversion_confidence": float(inv["confidence"]),
        "melodic_inversion_lag": int(inv.get("lag") or 0),
        "melodic_inversion_alignment": str(inv.get("alignment") or "none"),
        "melodic_sequence_length": len(seq),
    }


def sequential_pitch_break(notes: list[Note] | tuple[Note, ...]) -> dict[str, float]:
    contour = melody_contour(notes)
    retro = retrograde_break(contour)
    ri = retrograde_inversion_break(contour)
    return {
        "melodic_retrograde": retro,
        "melodic_retrograde_inversion": ri,
        "melodic_best": min(retro, ri),
        "contour_length": float(len(contour)),
    }


def pitch_score(notes: list[Note] | tuple[Note, ...]) -> dict[str, float | int]:
    pitched = [n for n in notes if not n.is_drum]
    empty = {
        "score": 0.0,
        "pitch_class_inversion": 0.0,
        "best_inversion_axis": 0,
        "transpositional_break": 0.0,
        "best_transposition": 0,
        "melodic_retrograde": 0.0,
        "melodic_retrograde_inversion": 0.0,
        "melodic_best": 0.0,
        "contour_length": 0,
        "inversion_symmetry": 1.0,
        "transpositional_symmetry": 1.0,
        "sequential_symmetry": 1.0,
        "overall_symmetry": 1.0,
        "overall_breaking": 0.0,
        "pitch_class_transposition_distribution_similarity": 1.0,
        "pitch_class_inversion_distribution_similarity": 1.0,
        "melodic_transposition_symmetry": 1.0,
        "melodic_transposition_k": 0,
        "melodic_transposition_n": 0,
        "melodic_transposition_confidence": 0.0,
        "melodic_transposition_lag": 0,
        "melodic_transposition_alignment": "none",
        "melodic_inversion_symmetry": 1.0,
        "melodic_inversion_axis": 0,
        "melodic_inversion_n": 0,
        "melodic_inversion_confidence": 0.0,
        "melodic_inversion_lag": 0,
        "melodic_inversion_alignment": "none",
        "melodic_sequence_length": 0,
    }
    if not pitched:
        return empty
    pc_break, axis = pitch_class_break(pitched)
    t_break, t_shift = pitch_transposition_break(pitched)
    sequential = sequential_pitch_break(pitched)
    melody = melodic_transform_score(pitched)
    score = 0.5 * pc_break + 0.5 * sequential["melodic_best"]
    inversion_symmetry = 1.0 - pc_break
    transpositional_symmetry = 1.0 - t_break
    sequential_symmetry = 1.0 - sequential["melodic_best"]
    overall_symmetry = (
        inversion_symmetry + transpositional_symmetry + sequential_symmetry
    ) / 3.0
    return {
        "score": score,
        "pitch_class_inversion": pc_break,
        "best_inversion_axis": axis,
        "transpositional_break": t_break,
        "best_transposition": t_shift,
        "melodic_retrograde": sequential["melodic_retrograde"],
        "melodic_retrograde_inversion": sequential["melodic_retrograde_inversion"],
        "melodic_best": sequential["melodic_best"],
        "contour_length": int(sequential["contour_length"]),
        "inversion_symmetry": inversion_symmetry,
        "transpositional_symmetry": transpositional_symmetry,
        "sequential_symmetry": sequential_symmetry,
        "overall_symmetry": overall_symmetry,
        "overall_breaking": 1.0 - overall_symmetry,
        # Canonical distributional names (schema 0.8). Values equal the aliases.
        "pitch_class_transposition_distribution_similarity": transpositional_symmetry,
        "pitch_class_inversion_distribution_similarity": inversion_symmetry,
        **melody,
    }
