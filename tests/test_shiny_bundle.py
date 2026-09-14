from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SHINY = ROOT / "shiny"
DATA = SHINY / "data"


def test_shiny_app_files_exist():
    assert (SHINY / "app.R").is_file()
    assert (SHINY / "install.R").is_file()
    assert (SHINY / "README.md").is_file()
    for name in ("00_packages.R", "catalog.R", "load_data.R", "panels.R"):
        assert (SHINY / "R" / name).is_file()


def test_bundled_demo_tables():
    joined = DATA / "joined.csv"
    cors = DATA / "correlations.csv"
    assert joined.is_file()
    assert cors.is_file()
    header = joined.read_text(encoding="utf-8").splitlines()[0]
    for col in (
        "msd_track_id",
        "artist_hotttnesss",
        "artist_familiarity",
        "rhythmic_reflection_symmetry",
        "n_major_breaking_events",
    ):
        assert col in header
    cors_header = cors.read_text(encoding="utf-8").splitlines()[0]
    for col in ("popularity_field", "metric", "n", "pearson_r", "pearson_p_fdr"):
        assert col in cors_header
    n_joined = sum(1 for _ in joined.open()) - 1
    assert n_joined >= 10


def test_readme_points_at_shiny():
    text = (ROOT / "README.md").read_text(encoding="utf-8")
    assert "shiny::runApp" in text
    assert "shiny/install.R" in text
