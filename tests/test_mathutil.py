from midi_symmetry.mathutil import circular_reflection_break, cosine_similarity, l1_normalize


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
