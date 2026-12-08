guide_workflow_panel <- function(title, steps, example) {
  bslib::accordion_panel(
    title,
    tags$ol(lapply(steps, tags$li)),
    tags$dl(tags$dt("Example"), tags$dd(example))
  )
}

backup_guide_ui <- function(analysis) {
  counts <- backup_reference_counts(analysis)
  coverage <- reference_history_coverage(analysis$reference_history, analysis$songs)
  tagList(
    backup_heading("User Guide", "Choose a task for steps and an example you can try."),
    bslib::accordion(
      id = "backup_guide_workflows",
      open = "Find or import songs",
      multiple = FALSE,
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
          "For changes over time, open Transform Results and choose a transformation. Check the expectation and deviation at a breaking peak. Use View → Transitions to see retained, lost, or gained groups and stored recovery flags.",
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
          tagList("Choose Uploaded MIDI in Song List for direct MIDI analysis. To run the app locally, install the Python engine from the checkout with ", tags$code("python -m pip install -e ."), "."),
          tagList("For a batch, make a jobs CSV with ", tags$code("path"), ", ", tags$code("source_id"), ", and ", tags$code("kind"), ". Use ", tags$code("midi"), ", ", tags$code("saved_midi"), ", or ", tags$code("audio"), " for the kind. Give versions of one recording the same source ID and distinct ", tags$code("transcription_method"), " labels."),
          tagList(
            "Run the batch command below. For audio, install Basic Pitch in the same Python environment and append ", tags$code("--basic-pitch-model /path/to/model.onnx"), ".",
            tags$pre(tags$code("midi-symmetry collection-batch --jobs jobs.csv --out-dir collection --zip collection.zip"))
          ),
          "Import collection.zip in Shiny. Direct uploads support MIDI. Transcribe audio with the local batch workflow first, then import the ZIP."
        ),
        tagList("Save these jobs as jobs.csv in the checkout to prepare the two included MIDI files.",
          tags$pre(tags$code("path,source_id,kind\nsamples/symmetric.mid,symmetric,midi\nsamples/asymmetric.mid,asymmetric,midi")))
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
