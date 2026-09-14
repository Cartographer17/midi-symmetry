import math

from midi_symmetry.statsutil import (
    benjamini_hochberg,
    bonferroni,
    fisher_z_pvalue,
    ols_slope,
    partial_correlation,
    pearson_r,
    spearman_rho,
)


def test_pearson_perfect_and_none():
    x = [float(i) for i in range(20)]
    y = [2 * v + 1 for v in x]
    r = pearson_r(x, y)
    assert r is not None and r > 0.999
    assert pearson_r([1.0] * 10, y[:10]) is None


def test_spearman_monotonic():
    x = [float(i) for i in range(15)]
    y = [v * v for v in x]
    rho = spearman_rho(x, y)
    assert rho is not None and rho > 0.999


def test_fisher_p_tiny_for_strong_r():
    p = fisher_z_pvalue(0.9, 40)
    assert p is not None and p < 1e-10
    assert fisher_z_pvalue(0.0, 40) > 0.5
    assert fisher_z_pvalue(0.2, 3) is None


def test_ols_slope():
    x = [float(i) for i in range(10)]
    y = [3 * v + 2 for v in x]
    fit = ols_slope(x, y)
    assert fit["slope"] is not None and abs(fit["slope"] - 3) < 1e-9
    assert fit["intercept"] is not None and abs(fit["intercept"] - 2) < 1e-9
    assert fit["r2"] is not None and fit["r2"] > 0.999


def test_partial_correlation_removes_confounder():
    z = [float(i) for i in range(40)]
    x = [zi + (1.0 if i % 2 == 0 else -1.0) for i, zi in enumerate(z)]
    y = [zi + (1.0 if i % 3 == 0 else -0.4) for i, zi in enumerate(z)]
    raw = pearson_r(x, y)
    part = partial_correlation(x, y, z)
    assert raw is not None and part is not None
    assert abs(part) < abs(raw)


def test_fdr_and_bonferroni():
    p = [0.001, 0.02, 0.5, None]
    bon = bonferroni(p)
    assert bon[0] == 0.003
    assert bon[3] is None
    fdr = benjamini_hochberg([0.01, 0.04, 0.5])
    assert fdr[0] <= fdr[1] <= fdr[2]
    assert fdr[2] <= 1.0
    assert math.isclose(fdr[0], 0.03)  # 0.01 * 3 / 1
