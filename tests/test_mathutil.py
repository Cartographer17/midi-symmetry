from midi_symmetry.mathutil import (
    circular_reflection_break,
    circular_rotation_break,
    cosine_similarity,
    count_threshold_runs,
    l1_normalize,
    population_variance,
)


def test_uniform_histogram_is_reflection_symmetric():
    residual, _axis = circular_reflection_break([1.0] * 12)
    assert residual == 0.0


def test_uniform_histogram_is_rotationally_symmetric():
    residual, _shift = circular_rotation_break([1.0] * 12)
    assert residual == 0.0


def test_single_bin_is_symmetric_around_itself():
    hist = [0.0] * 12
    hist[0] = 1.0
    residual, axis = circular_reflection_break(hist)
    assert residual == 0.0
    assert axis == 0


def test_single_bin_is_not_rotationally_symmetric():
    hist = [0.0] * 12
    hist[0] = 1.0
    residual, _shift = circular_rotation_break(hist)
    assert residual == 1.0


def test_periodic_bins_are_rotationally_symmetric():
    hist = [0.0] * 16
    for i in (0, 4, 8, 12):
        hist[i] = 1.0
    residual, shift = circular_rotation_break(hist)
    assert residual == 0.0
    assert shift in {4, 8, 12}


def test_adjacent_pair_has_a_zero_residual_axis():
    hist = [0.0] * 12
    hist[0] = 1.0
    hist[1] = 1.0
    residual, _axis = circular_reflection_break(hist)
    assert residual == 0.0


def test_asymmetric_trichord_is_positive():
    hist = [0.0] * 12
    hist[0] = hist[1] = hist[4] = 1.0
    residual, _axis = circular_reflection_break(hist)
    assert residual > 0.2


def test_l1_normalize_empty():
    assert l1_normalize([0.0, 0.0]) == [0.0, 0.0]


def test_cosine_identical_and_orthogonal():
    assert cosine_similarity([1.0, 0.0], [1.0, 0.0]) == 1.0
    assert cosine_similarity([1.0, 0.0], [0.0, 1.0]) == 0.0
    assert cosine_similarity([0.0, 0.0], [0.0, 0.0]) == 1.0


def test_population_variance_and_runs():
    assert population_variance([1.0, 1.0, 1.0]) == 0.0
    assert population_variance([0.0, 1.0]) == 0.25
    assert count_threshold_runs([0.1, 0.6, 0.7, 0.2, 0.9, 0.1], 0.5) == 2
    assert count_threshold_runs([0.1, 0.2], 0.5) == 0


def test_uniform_histogram_is_reflection_symmetric():
    residual, _axis = circular_reflection_break([1.0] * 12)
    assert residual == 0.0


def test_single_bin_is_symmetric_around_itself():
    hist = [0.0] * 12
    hist[0] = 1.0
    residual, axis = circular_reflection_break(hist)
    assert residual == 0.0
    assert axis == 0


def test_adjacent_pair_has_a_zero_residual_axis():
    hist = [0.0] * 12
    hist[0] = 1.0
    hist[1] = 1.0
    residual, _axis = circular_reflection_break(hist)
    assert residual == 0.0


def test_asymmetric_trichord_is_positive():
    hist = [0.0] * 12
    hist[0] = hist[1] = hist[4] = 1.0
    residual, _axis = circular_reflection_break(hist)
    assert residual > 0.2


def test_l1_normalize_empty():
    assert l1_normalize([0.0, 0.0]) == [0.0, 0.0]


def test_cosine_identical_and_orthogonal():
    assert cosine_similarity([1.0, 0.0], [1.0, 0.0]) == 1.0
    assert cosine_similarity([1.0, 0.0], [0.0, 1.0]) == 0.0
    assert cosine_similarity([0.0, 0.0], [0.0, 0.0]) == 1.0
