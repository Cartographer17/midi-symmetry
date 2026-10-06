"""Optional equivalence checks; these do not replace the stdlib implementation."""

import math

import pytest

np = pytest.importorskip("numpy")
scipy_stats = pytest.importorskip("scipy.stats")
sm = pytest.importorskip("statsmodels.api")
multipletests = pytest.importorskip("statsmodels.stats.multitest").multipletests

from midi_symmetry.statsutil import (  # noqa: E402
    benjamini_hochberg,
    bonferroni,
    fisher_z_pvalue,
    ols_slope,
    partial_correlation,
    pearson_r,
    spearman_rho,
)


PAIRS = (
    ([float(i) for i in range(20)], [2.0 * i + 1.0 for i in range(20)]),
    ([0.0, 1.0, 2.0, 3.0, 4.0], [3.0, -1.0, 4.0, 1.0, 5.0]),
    ([1.0, 1.0, 2.0, 3.0, 3.0], [5.0, 4.0, 4.0, 2.0, 1.0]),
    ([0.0, 1.0, math.nan, 3.0, 4.0], [4.0, 2.0, 9.0, 1.0, 0.0]),
)


def _finite_pair(x, y):
    return (
        [a for a, b in zip(x, y) if math.isfinite(a) and math.isfinite(b)],
        [b for a, b in zip(x, y) if math.isfinite(a) and math.isfinite(b)],
    )


@pytest.mark.parametrize(("x", "y"), PAIRS)
def test_pearson_statistic_matches_scipy(x, y):
    xs, ys = _finite_pair(x, y)
    assert pearson_r(x, y) == pytest.approx(
        scipy_stats.pearsonr(xs, ys).statistic,
        abs=1e-12,
    )


@pytest.mark.parametrize(("x", "y"), PAIRS)
def test_spearman_statistic_matches_scipy_default_ties(x, y):
    xs, ys = _finite_pair(x, y)
    assert spearman_rho(x, y) == pytest.approx(
        scipy_stats.spearmanr(xs, ys).statistic,
        abs=1e-12,
    )


def test_fisher_z_formula_matches_and_differs_from_scipy_t_test():
    r, n = 0.42, 30
    z = math.atanh(r) * math.sqrt(n - 3)
    local_fisher = math.erfc(abs(z) / math.sqrt(2.0))
    ours = fisher_z_pvalue(r, n)
    assert ours == pytest.approx(local_fisher, abs=1e-12)

    # scipy.stats.pearsonr uses a t/beta-tail test, not this Fisher-z test.
    t_stat = r * math.sqrt((n - 2) / (1.0 - r * r))
    scipy_t_pvalue = 2.0 * scipy_stats.t.sf(abs(t_stat), n - 2)
    assert abs(ours - scipy_t_pvalue) > 1e-4


def test_ols_intercept_slope_and_r2_match_statsmodels():
    x = np.asarray([0.0, 1.0, 2.0, 3.0, 4.0, 5.0])
    y = np.asarray([1.0, 2.4, 4.8, 5.9, 8.2, 9.7])
    ours = ols_slope(x.tolist(), y.tolist())
    fit = sm.OLS(y, sm.add_constant(x)).fit()
    assert ours["intercept"] == pytest.approx(fit.params[0], abs=1e-12)
    assert ours["slope"] == pytest.approx(fit.params[1], abs=1e-12)
    assert ours["r2"] == pytest.approx(fit.rsquared, abs=1e-12)


def test_partial_correlation_matches_three_pearson_formula():
    x = np.asarray([1.0, 2.0, 4.0, 3.0, 6.0, 8.0, 7.0])
    y = np.asarray([2.0, 1.0, 5.0, 4.0, 7.0, 7.5, 9.0])
    z = np.asarray([0.0, 1.0, 1.5, 3.0, 4.0, 5.0, 6.0])
    corr = np.corrcoef(np.vstack([x, y, z]))
    rxy, rxz, ryz = corr[0, 1], corr[0, 2], corr[1, 2]
    expected = (rxy - rxz * ryz) / math.sqrt(
        (1.0 - rxz * rxz) * (1.0 - ryz * ryz)
    )
    assert partial_correlation(x, y, z) == pytest.approx(expected, abs=1e-12)


def test_multiple_testing_adjustments_match_statsmodels_with_none():
    pvalues = [0.001, 0.02, 0.5, None, 0.9]
    present = [p for p in pvalues if p is not None]
    expected_bh = multipletests(present, method="fdr_bh")[1]
    expected_bon = multipletests(present, method="bonferroni")[1]
    expected_bh = iter(expected_bh)
    expected_bon = iter(expected_bon)
    for ours, expected in (
        (benjamini_hochberg(pvalues), [None if p is None else next(expected_bh) for p in pvalues]),
        (bonferroni(pvalues), [None if p is None else next(expected_bon) for p in pvalues]),
    ):
        for actual, reference in zip(ours, expected):
            if reference is None:
                assert actual is None
            else:
                assert actual == pytest.approx(reference, abs=1e-12)
