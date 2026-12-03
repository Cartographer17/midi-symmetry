guide_workflow_panel <- function(title, purpose, steps, result, example) {
  bslib::accordion_panel(
    title,
    p(purpose),
    tags$ol(lapply(steps, tags$li)),
    tags$dl(
      tags$dt("What you’ll see"),
      tags$dd(result),
      tags$dt("Example"),
      tags$dd(example)
    )
  )
}

backup_guide_ui <- function(technical_guide) {
  tagList(
    backup_heading("User Guide", "Choose a workflow for steps and an example you can try in the app."),
    bslib::accordion(
      id = "backup_guide_workflows",
      open = "Find and import songs",
      multiple = FALSE,
      guide_workflow_panel(
        "Find and import songs",
        "Choose the piece you want to analyze or load a set of prepared analyses.",
        list(
          "Open Song List. Under Song source, choose Built-in examples. Then choose Examples with histories or Reference corpus in the built-in song list.",
          "To load a collection, choose Prepared collection. Click Load example collection or use Import a prepared collection ZIP to open your own archive.",
          "Click a row or search the Selected song picker. Open Import details to see an import issue."
        ),
        "The list shows ready pieces, and the selected name appears above their results. A collection import reports how many items are ready and how many failed.",
        "Load the example collection and choose symmetric.mid. Expect four ready pieces and one intentional failure."
      ),
      guide_workflow_panel(
        "Analyze symmetry within a song",
        "Compare how strongly rotation and reflection describe the rhythm within a window.",
        list(
          "Select a piece with a state history in Song List, then open Occupation.",
          "Set View to Chart and find a window of interest. Switch to Table to read that window’s bounds, scores, and support fields.",
          "Check the timing label before interpreting the beat grid. An assumed-default grid can limit rotation and reflection interpretation."
        ),
        "A chart and table give one set of measurements per window. The table distinguishes a raw score from support for calling a symmetry active.",
        "For symmetric.mid, reflection stays at 1 across the eight windows. Compare the slightly lower rotation scores."
      ),
      guide_workflow_panel(
        "Examine continuation and change",
        "See how the pattern in one window relates to the previous window.",
        list(
          "Select a prepared piece, then open Continuation.",
          "Choose Chart to follow repetition, transposition, and inversion over time. Switch to Table and check the active transforms and support fields where the lines change.",
          "Use the window number to find the same observation in Transform Results when you want to investigate a break."
        ),
        "The view shows how well each transform fits the move between successive windows. The initial window has no predecessor, so its continuation scores are blank.",
        "For symmetric.mid, repetition stays high after the initial window. Switch to asymmetric.mid to see a less consistent repetition pattern."
      ),
      guide_workflow_panel(
        "Identify and interpret transformation breaking",
        "Locate windows where an expected transform stops fitting and check the evidence behind the score.",
        list(
          "Choose a piece with newer state history and open Transform Results.",
          "Choose a Transformation and set View to Chart or Table. Find a high B value, then inspect C for the strength of the expectation and D for the size of the deviation.",
          "Return to Continuation for melodic transforms or Occupation for rotation and reflection. Check the nearby windows and support before interpreting the peak."
        ),
        "The chart and table show expectation, deviation, and breaking for the chosen transform. A breaking peak describes a change in the expected pattern. Interpreting a song section requires additional evidence.",
        "Choose asymmetric.mid and Repetition. Window 7 has a breaking score of about 0.92 because both expectation and deviation are high."
      ),
      guide_workflow_panel(
        "Compare multiple songs",
        "Compare a measurement across groups or inspect selected pieces side by side.",
        list(
          "Open Analyzer Kit and choose Group distributions. Pick the active dataset, measurement, and groups. Use Filter pieces to narrow the results by title, artist, or ID.",
          "Choose Box plot or Cumulative curve in View. Check the usable counts and medians before comparing groups, then choose Table to inspect the underlying rows.",
          "Add pieces under Pieces to inspect and choose Selected pieces. To return to one piece, select it alone and click Open selected piece."
        ),
        "Each view uses the same comparison rows. Counts include pieces with usable values. A small group gives limited evidence about a wider population.",
        "Use the imported demo and inspect symmetric.mid and asymmetric.mid. For a larger comparison, choose Reference corpus and compare the Rock and Pop groups."
      ),
      guide_workflow_panel(
        "Compare transcriptions of one recording",
        "Check how different saved transcriptions affect the measured structure of the same recording.",
        list(
          "Import a collection with at least two transcriptions of the same recording. The analyses need a shared recording ID and different method labels.",
          "In Analyzer Kit choose Imported collection, Transcription comparisons, and a measurement. Choose Table to check the named methods and the difference.",
          "Check timing and provenance in Combined Data. Compare individual windows only when their time bounds align."
        ),
        "A pair with usable values shows the song-level difference between methods. A missing or ambiguous pair is labeled. Differences show sensitivity to the transcription method.",
        "Compare the cached MT3 and Onsets and Frames versions of the demo’s Bach BWV 850 excerpt using Pitch-class distribution transposition. Their beat grids are assumed, so choose a pitch-class measure for this comparison."
      ),
      guide_workflow_panel(
        "Explore structural measurements and metadata",
        "Look up the values and provenance associated with one selected piece.",
        list(
          "Select the piece in Song List or open it from Analyzer Kit, then open Combined Data.",
          "Under Data to show, choose Structure for measurements, Transform for history and peak scores, or Metadata for source, timing, and method fields.",
          "For a reference piece with older windows, choose Legacy window trajectory. Use View to switch between its chart and table."
        ),
        "The table labels availability. A legacy trajectory has its own chart and table. Newer state and transition history has a separate availability label.",
        "In the Reference corpus, open Bread’s Make It With You and inspect its 12 legacy windows. The newer state and transition history is unavailable for this piece."
      ),
      guide_workflow_panel(
        "Export results and reopen a collection",
        "Save measurements for reuse and keep the importable archive for a later session.",
        list(
          "Choose Table and Download CSV in Occupation or Continuation to export window scores. In Transform Results use Download transform table. In Combined Data use Download CSV, or use Download measurement table in Analyzer Kit for the current question.",
          "Select pieces in Analyzer Kit to enable side-by-side exports or the analysis files archive where available. Keep the original prepared collection ZIP as the copy you can reopen.",
          "In another session, use Song List → Prepared collection → Import a prepared collection ZIP to load that saved collection."
        ),
        "CSV downloads contain measurements. Download analysis files saves selected per-piece files. Reopening a collection requires a prepared collection ZIP and restores its available pieces.",
        "Use Download example ZIP in Song List and import that ZIP through the file picker. Then export a Repetition table for symmetric.mid."
      ),
      guide_workflow_panel(
        "Choose a data source",
        "Pick a source that supplies the kind of evidence you want to inspect.",
        list(
          "Choose Built-in examples → Examples with histories for curated state and transition examples.",
          "Choose Built-in examples → Reference corpus for structural measurements, metadata, and older window trajectories where available.",
          "Choose Prepared collection to browse imported state and transition analyses, including cached transcriptions. The bundled demo works in a standalone Shiny install.",
          "Choose Uploaded MIDI to analyze a single file when Shiny is running with the local Python engine."
        ),
        "The selected piece’s status identifies the window history available. Imported items can also carry method and timing labels. Use the corresponding dataset in Analyzer Kit for comparisons.",
        "Compare symmetric.mid in the prepared demo with Make It With You from the reference corpus. The first has a newer state history and the second has a legacy window trajectory."
      ),
      guide_workflow_panel(
        "Prepare MIDI and audio analyses",
        "Analyze one MIDI locally, or prepare a reusable ZIP of MIDI and audio analyses for import.",
        list(
          tagList("From a local checkout, install the engine with ", tags$code("python -m pip install -e ."), ". For one MIDI, choose Uploaded MIDI in the local app and select a .mid or .midi file."),
          tagList("For a batch, make a jobs CSV with a ", tags$code("path"), " and ", tags$code("source_id"), " for each item. Use ", tags$code("kind=midi"), " for MIDI, ", tags$code("kind=saved_midi"), " for saved transcriptions, and ", tags$code("kind=audio"), " for audio. For saved versions, record the transcription method."),
          tagList("For audio, install Basic Pitch in the same Python environment and supply a compatible ONNX checkpoint. Run the batch locally and add ", tags$code("--basic-pitch-model /path/to/model.onnx"), " for audio inputs.",
            tags$pre(tags$code("midi-symmetry collection-batch --jobs jobs.csv --out-dir collection --zip collection.zip"))),
          "Open the resulting collection.zip through the Prepared collection picker. Live audio processing is unavailable in the hosted app."
        ),
        "Local MIDI upload shows one analyzed piece for the session. Batch preparation writes an importable collection with per-piece results, provenance, and any item failures.",
        tagList("Save these jobs as jobs.csv in the checkout, run the batch, and import the ZIP to inspect both pieces in Analyzer Kit.",
          tags$pre(tags$code("path,source_id,kind\nsamples/symmetric.mid,symmetric,midi\nsamples/asymmetric.mid,asymmetric,midi")))
      )
    ),
    tags$details(
      class = "mt-4 mb-4",
      tags$summary(strong("Methods & Validation")),
      p("Optional technical reference for score definitions, modeling assumptions, validation, and earlier studies."),
      technical_guide,
      tags$details(
        tags$summary("Upload assumptions and limitations"),
        p(researcher_privacy_note()),
        tags$ul(lapply(researcher_limitations(), tags$li))
      )
    )
  )
}
