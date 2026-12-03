guide_workflow_panel <- function(title, steps, example) {
  bslib::accordion_panel(
    title,
    tags$ol(lapply(steps, tags$li)),
    tags$dl(tags$dt("Example"), tags$dd(example))
  )
}

backup_guide_ui <- function(analysis) {
  counts <- backup_reference_counts(analysis)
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
          "Click a row or use Selected song. The same selection appears when you open its analysis pages."
        ),
        "Load the example collection and select symmetric.mid. The bundle contains four ready analyses and one intentionally invalid MIDI."
      ),
      guide_workflow_panel(
        "Inspect one song",
        list(
          "For a song with state history, use Occupation for rotation and reflection within windows. Use Continuation for repetition, transposition, and inversion between windows.",
          "In Transform Results, choose a Transformation. Find a breaking peak and check the expectation and deviation at that window.",
          "Choose View → Table for exact values. In Occupation or Continuation, click Download CSV to save them. In Combined Data, choose Structure, Transform, or Metadata under Data to show."
        ),
        "Reflection stays at 1 for symmetric.mid. For asymmetric.mid, the Repetition breaking score rises to about 0.92 at window 7."
      ),
      guide_workflow_panel(
        "Compare songs or transcriptions",
        list(
          "In Analyzer Kit, choose the active dataset and a question. For Group distributions, choose a measurement and groups. Use Filter pieces to narrow the results.",
          "Use View to switch among the available displays. Check usable counts before comparing groups. For individual inspection, add entries in Pieces to inspect. Select one entry and click Open selected piece to view its analysis.",
          "For versions of the same recording, choose Transcription comparisons, a measurement, and Table. Use a pitch-class measure if the transcriptions have assumed timing."
        ),
        "Compare Rock and Pop in the Reference corpus. In the bundled collection, compare the cached MT3 and Onsets and Frames versions of Bach’s BWV 850 excerpt with Pitch-class distribution transposition."
      ),
      guide_workflow_panel(
        "Export results and reopen a collection",
        list(
          "Use Download transform table in Transform Results, Download CSV in Combined Data, or Download measurement table for the active Analyzer Kit question.",
          "Select songs in Analyzer Kit to enable side-by-side rows or analysis files where available. Keep the original prepared collection ZIP for reopening.",
          "Use Song List → Prepared collection → Import a prepared collection ZIP to load that archive in another session."
        ),
        "Use Download example ZIP, import it again, and export the Repetition table for symmetric.mid."
      ),
      guide_workflow_panel(
        "Prepare MIDI or audio analyses",
        list(
          tagList("Install the local engine from the checkout with ", tags$code("python -m pip install -e ."), ". For one MIDI, choose Uploaded MIDI in the local app."),
          tagList("For a batch, make a jobs CSV with ", tags$code("path"), ", ", tags$code("source_id"), ", and ", tags$code("kind"), ". Use ", tags$code("midi"), ", ", tags$code("saved_midi"), ", or ", tags$code("audio"), " for the kind. Give versions of one recording the same source ID and distinct ", tags$code("transcription_method"), " labels."),
          tagList(
            "Run the batch command below. For audio, install Basic Pitch in the same Python environment and append ", tags$code("--basic-pitch-model /path/to/model.onnx"), ".",
            tags$pre(tags$code("midi-symmetry collection-batch --jobs jobs.csv --out-dir collection --zip collection.zip"))
          ),
          "Import collection.zip in Shiny. The hosted app supports prepared ZIP import. Live audio transcription and one-file MIDI analysis require local processing."
        ),
        tagList("Save these jobs as jobs.csv in the checkout to prepare the two included MIDI files.",
          tags$pre(tags$code("path,source_id,kind\nsamples/symmetric.mid,symmetric,midi\nsamples/asymmetric.mid,asymmetric,midi")))
      ),
      bslib::accordion_panel(
        "Understand the Reference corpus",
        p("The reference corpus is a stratified sample of Million Song Dataset tracks matched to files from the Lakh MIDI Dataset.",
          sprintf("It contains %s scored track assignments, %s distinct MIDI file hashes, and %s stored windows.",
            counts[["tracks"]], counts[["hashes"]], counts[["windows"]]),
          "Some track assignments share a MIDI file. The structural measurements are derived from MIDI and linked to metadata where available."),
        p("Use it to inspect structural scores, view older rhythm, pitch, and contextual breaking trajectories, compare recordings or groups, and explore relationships between measurements. Prepared collections can supply newer occupation, continuation, and transformation histories. The app labels both history types separately."),
        tags$dl(
          tags$dt("Example"),
          tags$dd("Choose Bread · Make It With You in the Reference corpus, then open Combined Data → Legacy window trajectory to see its 12 stored windows.")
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
