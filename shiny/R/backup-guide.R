guide_workflow_panel <- function(title, steps, example) {
  bslib::accordion_panel(
    title,
    tags$ol(lapply(steps, tags$li)),
    tags$dl(tags$dt("Example"), tags$dd(example))
  )
}

guide_measurement_group <- function(title, definitions) {
  tagList(
    h3(title, class = "h6 mt-3"),
    div(class = "table-responsive",
      tags$table(class = "table table-sm",
        tags$thead(tags$tr(tags$th(scope = "col", "Name in the app"), tags$th(scope = "col", "What it tells you"))),
        tags$tbody(lapply(names(definitions), function(name) {
          tags$tr(tags$th(scope = "row", name), tags$td(definitions[[name]]))
        }))
      )
    )
  )
}

guide_measurement_key <- function() {
  bslib::accordion_panel(
    "Measurement key",
    p("Start with the number you see. Scores from 0 to 1 measure how closely a specific pattern fits or how strongly it breaks. Each score answers its own question."),
    guide_measurement_group("Song length, timing, and structure", c(
      "Note span" = "Time from the first MIDI note start to the last note end. The app counts quarter-note beats and estimates seconds using one tempo for the whole span.",
      "Analysis tempo and bar length" = "Tempo is the beats per minute used for analysis. A bar is a group of beats. In 4/4 it holds four quarter-note beats. An assumed beat grid means the timing may be unreliable.",
      "MIDI note count and note density" = "Each note counts once, including each note in a chord. Density is the number of notes divided by the span in beats.",
      "Pitch-class distribution" = "A pitch class groups the same named note across octaves, such as all the C notes. The score compares the mix of note names after a shift or mirror. Longer and stronger notes count more.",
      "Sequential and whole-song scores" = "Sequential melodic scores follow the order of the tune’s notes. Whole-song repetition and phrase reflection compare larger regions of the MIDI."
    )),
    guide_measurement_group("Patterns within and between windows", c(
      "Window" = "A short slice of the song’s MIDI timeline. The default divides the note span into eight equal slices. Window 0 is the first. A window number refers to that particular song.",
      "Occupation · Rotation and Reflection" = "Look at when notes start within one window. Rotation slides those positions around a bar. Reflection mirrors them within the bar. Higher fit means the result is closer to the original pattern.",
      "Continuation · Repetition" = "Compares the mix of notes in neighboring windows. A high fit means the two windows use similar notes in similar proportions.",
      "Continuation · Transposition and Inversion" = "Transposition checks whether moving the notes up or down by the same amount gives a match. Inversion checks for a mirror in pitch, like an upward step becoming a downward step of the same size.",
      "Raw fit, Supported, and Active" = "Raw fit shows how closely the pattern matches. For transposition and inversion, the app checks the evidence for the melody and the mix of note names separately. For each pattern, the strongest fit with enough evidence qualifies as active when it reaches the cutoff. The first window has no continuation comparison."
    )),
    guide_measurement_group("When a pattern changes", c(
      "Previous fit (C) and Current mismatch (D)" = "C measures how well the transformation fit in the previous window. D is one minus the current fit. Higher D means the current pattern fits less well.",
      "Breaking (B) and Peak breaking" = "B multiplies C by D. For example, 0.80 × 0.75 gives 0.60. Look for high B where a strong fit becomes weak. Peak breaking is the largest B for that transformation in the song.",
      "Transitions" = "Kept, lost, and gained tell you which active patterns stayed, stopped, or started. Fit change is current minus previous. Recovery and regime change are flagged by rules in the analysis.",
      "Legacy window trajectory" = "The older rhythm and pitch scores summarize patterns within each slice. Older contextual breaking compares the slice with an average of earlier slices. Use Transform Results for the newer, transformation-specific B."
    )),
    guide_measurement_group("Recording and listening data", c(
      "LMD, MSD, and Tagtraum" = "LMD supplies the MIDI used for measurements. MSD supplies recording information, such as artist and year. Tagtraum supplies genre labels.",
      "Song popularity and listening counts" = "MSD song popularity is a historical index. Taste Profile play count totals recorded plays. Listener count counts distinct listeners in that data.",
      "Source, Unavailable, and zero" = "Source tells you where the value came from. Unavailable means the app has no usable value for that row. A recorded zero is a value."
    )),
    guide_measurement_group("Comparing songs in Analyzer Kit", c(
      "Usable rows and distinct MIDI files" = "Usable rows have the needed measurements. Several recording entries can use the same MIDI file, so also check the distinct file count.",
      "Median and middle 50%" = "The median is the middle value after sorting. The middle 50% shows the spread of the central half. Compare both with the group counts.",
      "Pearson r and Spearman ρ" = "Pearson measures a straight-line relationship. Spearman measures whether the values tend to rank in the same or opposite order. Both run from −1 to 1.",
      "Regression estimate and R²" = "An estimate tells you how the model’s answer changes when one input goes up by one unit and the other inputs stay fixed. An R² of 0.40 means the fit accounts for 40% of the variation in this sample."
    ))
  )
}

backup_guide_ui <- function(analysis) {
  counts <- backup_reference_counts(analysis)
  coverage <- reference_history_coverage(analysis$reference_history, analysis$songs)
  tagList(
    backup_heading("User Guide", "Find a measurement in the key or choose a task to try."),
    bslib::accordion(
      id = "backup_guide_workflows",
      open = "Find or import songs",
      multiple = FALSE,
      guide_measurement_key(),
      guide_workflow_panel(
        "Find or import songs",
        list(
          "Open Song List. Choose Built-in examples to browse curated analyses with histories or search the Reference corpus.",
          "Choose Prepared collection, then Load example collection or Import a prepared collection ZIP. Open Import details if an item fails.",
          "Choose Uploaded MIDI to analyze up to five .mid or .midi files at a time (5 MiB per file). Successful songs stay available throughout the session, including under Uploaded MIDI (session) in Analyzer Kit.",
          "Click a row or use Selected song. The same selection appears when you open its analysis pages."
        ),
        "Load the example collection and select symmetric.mid. The bundle contains four ready analyses and one intentionally invalid MIDI."
      ),
      guide_workflow_panel(
        "Inspect one song",
        list(
          "For local symmetry, open Occupation or Continuation for a song with state history. Choose View → Table for exact scores, support, and the stored shifts and axes. Download CSV to keep the details.",
          "For changes over time, open Transform Results and choose a transformation. Check the previous fit and current mismatch at a breaking peak. Use View → Transitions to see which patterns stayed, stopped, or started.",
          "In Combined Data, choose Structure, Transform, or Metadata. Reference tracks with older windows offer Legacy window trajectory."
        ),
        "Reflection stays at 1 for symmetric.mid. For asymmetric.mid, the Repetition breaking score rises to about 0.92 at window 7. In the built-in Real MIDI TRLLLJH12903CC3D7C example, transposition drops out at window 3 and returns at window 4."
      ),
      guide_workflow_panel(
        "Compare songs or transcriptions",
        list(
          "For across-song comparisons, open Analyzer Kit and choose the active dataset and a question. For Group distributions, choose a measurement and groups. On the Reference corpus, use Tagtraum genre A and B. Use Filter pieces to narrow the results.",
          "Use View to switch among the available displays. Check usable counts before comparing groups. For individual inspection, add entries in Pieces to inspect. Select one entry and click Open selected piece to view its analysis.",
          "For the Reference corpus, use Measurement relationships to pair an LMD score with a metadata or listening measure. In Listening proxies, use Listening measure to choose between MSD song popularity and the two Taste Profile counts.",
          "For versions of the same recording, choose Transcription comparisons, a measurement, and Table. Use a pitch-class measure if the transcriptions have assumed timing."
        ),
        "Compare Rock and Pop in the Reference corpus. In the bundled collection, compare the cached MT3 and Onsets and Frames versions of Bach’s BWV 850 excerpt with Pitch-class distribution transposition."
      ),
      guide_workflow_panel(
        "Ask a statistical question",
        list(
          "In Analyzer Kit, choose a dataset. Use Filter reference cohort to narrow by genre, recorded data coverage, or year. Every result for that dataset uses the same filters.",
          "Open Start from a research question and choose an example, or select Linear regression or Correlation matrix and choose your own measurements.",
          "Check the usable row and MIDI hash counts. Use Table for coefficients or correlations. Download cohort rows to inspect which observations entered the result."
        ),
        "Choose How does MSD song popularity vary with MIDI structure and year? Open Table to see the fitted coefficients, then download the cohort rows to check missing values."
      ),
      guide_workflow_panel(
        "Export results and reopen a collection",
        list(
          "Use Download transform table or Download transitions CSV in Transform Results, Download CSV in Combined Data, or Download measurement table for the active Analyzer Kit question.",
          "Select songs in Analyzer Kit to enable side-by-side rows or analysis files where available. Keep the original prepared collection ZIP for reopening.",
          "For an uploaded MIDI, return to Song List, select the song, and use the analysis ZIP or CSV buttons to keep its results before the session ends.",
          "Use Song List → Prepared collection → Import a prepared collection ZIP to load that archive in another session."
        ),
        "Use Download example ZIP, import it again, and export the Repetition table for symmetric.mid."
      ),
      guide_workflow_panel(
        "Prepare MIDI or audio analyses",
        list(
          "Choose Uploaded MIDI for files that already contain notes. For audio, choose Audio recordings and add up to five whole recordings on an installation with a transcription model configured.",
          "Open Song List → Analysis settings before running a new analysis. Choose the number of equal windows or a fixed length in quarter-note beats. Fixed-length windows start at the first note, and the final window can be shorter.",
          "Rhythm bins group note starts by position in the bar. Choose 16 bins per bar (default) or 48. The default activation cutoff is 0.70. The default melodic exact-match share is 0.50, meaning half the aligned note pairs must match. These settings apply to the newer histories you generate. Stored reference and prepared analyses keep their recorded settings.",
          "Choose MT3 for recordings with several instruments, or Onsets and Frames for piano. Choose both to compare their estimates for the same recording, then click Transcribe and analyze.",
          "Select a result for the usual analysis tabs. The models estimate the notes and their timing. The analysis uses an assumed beat grid, so some beat and bar comparisons are limited.",
          "Download the prepared collection ZIP to keep the generated MIDI and its analysis. Import that ZIP into another session or an installation without live audio models."
        ),
        "Analyze the same MIDI with the defaults, then with 8-beat windows and 48 bins. Open Occupation → Table and compare the window boundaries and fits."
      ),
      bslib::accordion_panel(
        "Understand the Reference corpus",
        p(tags$a("LMD-matched", href = "https://colinraffel.com/projects/lmd/"),
          "contains 45,129 distinct MIDI files with existing links to Million Song Dataset recordings.",
          sprintf("Explorer uses a scored sample of those links with %s MSD track assignments, %s distinct MIDI file hashes, and %s older window observations.",
            counts[["tracks"]], counts[["hashes"]], counts[["windows"]]),
          "Assignments that share a MIDI hash reuse the same MIDI note events."),
        div(class = "table-responsive",
          tags$table(class = "table table-sm",
            tags$thead(tags$tr(tags$th("Source"), tags$th("What it supplies"), tags$th("Coverage in the reference corpus"))),
            tags$tbody(
              tags$tr(tags$th(scope = "row", REFERENCE_SOURCE_NAMES[["lmd"]]),
                tags$td("Matched MIDI files used to calculate structural scores and window histories."),
                tags$td("All scored track assignments")),
              tags$tr(tags$th(scope = "row", REFERENCE_SOURCE_NAMES[["msd"]]),
                tags$td("Track and song IDs, artist, title, year, and historical song popularity (song hotttnesss)."),
                tags$td(sprintf("%s tracks with song popularity", counts["popularity"]))),
              tags$tr(tags$th(scope = "row", REFERENCE_SOURCE_NAMES[["tagtraum"]]), tags$td("Genre annotations linked by MSD track ID."),
                tags$td(sprintf("%s tracks with genre", counts["genre"]))),
              tags$tr(tags$th(scope = "row", REFERENCE_SOURCE_NAMES[["taste"]]),
                tags$td("Historical play and listener counts joined through MSD song ID."),
                tags$td(sprintf("%s tracks with listening counts", counts["listening"])))
            )
          )
        ),
        p("The sources are joined on the same track assignments, with different coverage for each field. Unavailable means the field has no recorded value. A recorded zero is a value."),
        p("Use Show in Song List to browse the four sources. Combined Data labels each field’s source and availability, and its reference CSVs include both MSD IDs and the selected MIDI hash. Analyzer relationship CSVs identify both plotted fields and their sources."),
        if (coverage[["files"]] > 0L) p(sprintf(
          "Explorer also has newer state and transition histories for %s MIDI hashes and %s track assignments. Each distinct file was verified by hash and analyzed once. Older reference windows remain in Combined Data.",
          format(coverage[["files"]], big.mark = ","), format(coverage[["tracks"]], big.mark = ",")
        )),
        p("The built-in midterm validation set contains 104 state rows and 104 transition rows across 13 example timelines, including three real MIDI pieces. The prepared collection contains separate synthetic MIDI and cached MAESTRO transcription examples."),
        tags$dl(
          tags$dt("Example"),
          tags$dd("Choose Bread · Make It With You and open Combined Data → Legacy window trajectory to see 12 stored windows. Its listening counts are unavailable."),
          tags$dd("Melanie C · If That Were Me (Acoustic Version) has 46 Taste Profile plays and 14 listeners. Its recorded MSD song popularity is zero.")
        )
      )
    ),
    tags$details(
      class = "mt-4 mb-4",
      tags$summary(strong("Methods & Validation")),
      p("Optional reference for what the scores measure, how they are produced, and how to interpret them."),
      backup_methods_ui()
    )
  )
}
