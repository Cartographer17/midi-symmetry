from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SHINY = ROOT / "shiny"
DATA = SHINY / "data"
VAL = DATA / "validation"


def test_shiny_app_files_exist():
    assert (SHINY / "app.R").is_file()
    assert (SHINY / "install.R").is_file()
    assert (SHINY / "README.md").is_file()
    assert (SHINY / "smoke.R").is_file()
    for name in (
        "00_packages.R",
        "catalog.R",
        "load_data.R",
        "panels.R",
        "context_panels.R",
        "state_panels.R",
        "upload.R",
    ):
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


def test_bundled_validation_tables():
    required = (
        "symmetry_states.csv",
        "symmetry_transitions.csv",
        "state_transition_synthetics.csv",
        "periodicity_analysis.csv",
        "conditional_multimidi_reliability.csv",
        "state_vs_generic_change.csv",
        "transformation_breaking.csv",
        "pitch_sequence_validation.csv",
        "verdicts.csv",
        "FINDINGS_EXCERPT.md",
    )
    for name in required:
        path = VAL / name
        assert path.is_file(), name
    states_header = (VAL / "symmetry_states.csv").read_text(encoding="utf-8").splitlines()[0]
    for col in (
        "S_rotation",
        "S_reflection",
        "S_repetition",
        "S_transposition",
        "S_inversion",
        "active_groups",
        "B_repetition",
        "transposition_k",
        "periodicity_lag",
    ):
        assert col in states_header, col
    trans_header = (VAL / "symmetry_transitions.csv").read_text(encoding="utf-8").splitlines()[0]
    for col in (
        "transition_type",
        "from_g",
        "to_g",
        "B_max",
        "temporary_break",
        "material_recovered",
        "regime_change",
    ):
        assert col in trans_header, col
    verdicts = (VAL / "verdicts.csv").read_text(encoding="utf-8")
    assert "CORE / READY" in verdicts
    assert "DROP / COMPAT ONLY" in verdicts
    assert "periodicity_lag" in verdicts
    excerpt = (VAL / "FINDINGS_EXCERPT.md").read_text(encoding="utf-8")
    assert "Occupy vs continuation" in excerpt
    assert "B_g,t" in excerpt


def test_timeline_artifacts_bundled():
    png_dir = SHINY / "www" / "timelines"
    assert (png_dir / "preservation_aaaa.png").is_file()
    assert (png_dir / "transform_sequence.png").is_file()
    assert (png_dir / "transient_break.png").is_file()
    md_dir = VAL / "example_timelines"
    assert (md_dir / "preservation_aaaa.md").is_file()
    plots = SHINY / "www" / "validation_plots"
    assert (plots / "pitch_sequence.png").is_file()
    assert (plots / "transformation_breaking.png").is_file()


def test_catalog_and_app_teach_state_story():
    catalog = (SHINY / "R" / "catalog.R").read_text(encoding="utf-8")
    assert "melodic_transposition_symmetry" in catalog
    assert "pitch_class_transposition_distribution_similarity" in catalog
    assert "DROP / COMPAT ONLY" in catalog
    app = (SHINY / "app.R").read_text(encoding="utf-8")
    assert 'nav_panel("Occupation"' in app
    assert 'nav_panel("Continuation"' in app
    assert 'nav_panel("Transform Results"' in app
    assert 'nav_panel("User Guide"' in app
    assert 'nav_panel("Validation"' not in app
    guide = (SHINY / "R" / "backup-guide.R").read_text(encoding="utf-8")
    assert 'tags$summary(strong("Methods & Validation"))' in guide
    assert "backup_methods_ui()" in guide
    methods = (SHINY / "R" / "backup-methods.R").read_text(encoding="utf-8")
    assert "B = C × D" in methods
    assert "Older reference trajectories" in methods
    readme = (SHINY / "README.md").read_text(encoding="utf-8")
    assert "Reference corpus" in readme
    assert "Legacy window trajectory" in readme
    smoke = (SHINY / "smoke.R").read_text(encoding="utf-8")
    assert "S_repetition" in smoke
    assert "transform_sequence" in smoke


def test_readme_points_at_shiny():
    text = (ROOT / "README.md").read_text(encoding="utf-8")
    assert "shiny::runApp" in text
    assert "shiny/install.R" in text
    assert "MIDI Symmetry Explorer" in text
