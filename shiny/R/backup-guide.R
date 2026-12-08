guide_steps <- function(steps) tags$ol(lapply(steps, tags$li))

guide_workflow_panel <- function(title, steps, example) {
  bslib::accordion_panel(title, guide_steps(steps), p(strong("Try this. "), example))
}

guide_measurement_group <- function(title, definitions) {
  tagList(
    h3(title, class = "h6 mt-3"),
    div(class = "table-responsive",
      tags$table(class = "table table-sm",
        tags$thead(tags$tr(tags$th(scope = "col", "Name in the app"), tags$th(scope = "col", "How to read it"))),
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
    guide_measurement_group("Time and notes", c(
      "Window" = "A slice of the MIDI timeline. The first slice is Window 0. By default the app divides the song’s note span into eight equal windows.",
      "Beat, bar, and tempo" = "A beat is the unit used to count musical time. Explorer uses quarter-note beats. Bars group them into a repeating cycle. A bar in 4/4 has four beats. Tempo is how many beats pass in a minute.",
      "Note span and density" = "Note span runs from the first note start to the last note end. The seconds estimate uses one tempo. Density divides the number of notes by the span in beats. Each note in a chord counts separately.",
      "Pitch-class distribution" = "The mix of note names across all octaves. For example, a low C and a high C both count as C. Sequential melodic scores also use the order of the notes."
    )),
    guide_measurement_group("Patterns and fit", c(
      "Occupation" = "Checks when notes start within one window. Rotation slides their positions around the bar. Reflection mirrors those positions.",
      "Continuation" = "Compares a window with the one before it. Repetition compares the mix of note names. Transposition tests an even shift up or down. Inversion tests a mirror, such as an upward step becoming a downward step of the same size.",
      "Fit, Supported, and Active" = "Fit is how closely a pattern matches, from 0 to 1. Supported means the app found enough evidence to use the fit. Active means a supported fit reached the cutoff. The default cutoff is 0.70.",
      "Raw-best fit" = "The highest numerical match before checking evidence. For transposition and inversion, it can come from a different comparison than the supported fit. Check the supported fit before interpreting the raw-best shift or mirror."
    )),
    guide_measurement_group("Changes between windows", c(
      "Previous fit (C), Current mismatch (D), and Breaking (B)" = "C is how well the pattern fit before. D is one minus how well it fits now. B multiplies them. For example, 0.80 × 0.75 gives 0.60. Breaking can be high even for an inactive pattern. Window 0 has no earlier window to compare.",
      "Peak breaking and Transitions" = "Peak breaking is the highest B for that pattern in the song. Transitions lists active patterns that stayed, stopped, or started. A negative fit change means the score fell. Recovery flags point to patterns that returned soon after they stopped.",
      "Earlier window scores" = "The reference song collection also has older rhythm and pitch scores. Its contextual breaking compares a window with a summary of earlier windows. Transform Results shows the newer, pattern-by-pattern breaking scores."
    )),
    guide_measurement_group("Comparisons across songs", c(
      "Usable rows and distinct MIDI files" = "Usable rows have the required measurements. Several song entries can share the same MIDI, so check how many distinct files are included too.",
      "Median and middle 50%" = "The median is the middle value after sorting. The middle 50% shows the spread of the central half.",
      "Pearson and Spearman correlation" = "Both range from −1 to 1. Positive values mean larger results tend to go together. Negative values mean one tends to get smaller as the other gets larger. Pearson looks for a straight-line relationship. Spearman compares the ranks.",
      "Regression estimate and R²" = "An estimate gives the fitted change when one input goes up by one unit and the others stay fixed. An R² of 0.40 means the model fits 40% of the variation among the songs used. An association alone cannot tell you what caused it."
    ))
  )
}

guide_reference_collection <- function(analysis) {
  counts <- backup_reference_counts(analysis)
  coverage <- reference_history_coverage(analysis$reference_history, analysis$songs)
  bslib::accordion_panel(
    "Understand the Reference song collection",
    p(sprintf(
      "Explorer uses %s recorded song entries linked to %s distinct MIDI files from LMD-matched. The collection has %s earlier window scores. Some recordings share a MIDI file and its measurements.",
      counts[["tracks"]], counts[["hashes"]], counts[["windows"]]
    )),
    div(class = "table-responsive",
      tags$table(class = "table table-sm",
        tags$thead(tags$tr(tags$th("Source"), tags$th("What it provides"), tags$th("Entries with data"))),
        tags$tbody(
          tags$tr(tags$th(scope = "row", REFERENCE_SOURCE_NAMES[["lmd"]]),
            tags$td("MIDI note files used for rhythm, pitch, and window measurements."), tags$td(counts[["tracks"]])),
          tags$tr(tags$th(scope = "row", REFERENCE_SOURCE_NAMES[["msd"]]),
            tags$td("Recording IDs, artist, title, year, and a historical song popularity score."),
            tags$td(paste(counts[["popularity"]], "with song popularity"))),
          tags$tr(tags$th(scope = "row", REFERENCE_SOURCE_NAMES[["tagtraum"]]),
            tags$td("Genre labels for recordings."), tags$td(counts[["genre"]])),
          tags$tr(tags$th(scope = "row", REFERENCE_SOURCE_NAMES[["taste"]]),
            tags$td("Historical total plays and distinct listeners."), tags$td(counts[["listening"]]))
        )
      )
    ),
    p("Choose Show in Song List to browse the linked fields. Combined Data names the source of each value. The sources cover different songs. Unavailable means a field has no recorded value. A recorded zero is a value."),
    p("For example, Melanie C · If That Were Me (Acoustic Version) has 46 recorded plays, 14 listeners, and a recorded song popularity score of zero."),
    if (coverage[["files"]] > 0L) p(sprintf(
      "Newer window results and transitions are available for %s song entries using %s distinct MIDI files. Combined Data keeps the earlier scores available too.",
      format(coverage[["tracks"]], big.mark = ","), format(coverage[["files"]], big.mark = ",")
    )),
    p("The hand-built MIDI examples and the two saved Bach transcriptions are separate examples. The full source collection has 45,129 distinct MIDI files with existing links to recordings.",
      tags$a("LMD-matched source and documentation", href = "https://colinraffel.com/projects/lmd/"))
  )
}

backup_guide_ui <- function(analysis) {
  tagList(
    backup_heading("User Guide", "Follow the example first, then open a topic for more help."),
    h2("Start here", class = "h5"),
    guide_steps(list(
      tagList(strong("Song List. "), "Choose Prepared collection, click Load example collection, and pick symmetric.mid under Selected song."),
      tagList(strong("Occupation. "), "Choose Table under View to see Reflection at 1.00 in every window, meaning the note starts match when mirrored in each slice."),
      tagList(strong("Continuation. "), "Keep the same song and choose Table to see Repetition at 1.00 from Window 1 onward, meaning neighboring windows use the same mix of notes."),
      tagList(strong("Transform Results. "), "Choose Repetition under Pattern to follow and see that Breaking stays at zero after the first window. Click Download transform table to save the results."),
      tagList(strong("Analyzer Kit. "), "Choose Imported collection and How do transcriptions differ? to compare how two models turned the same Bach recording into MIDI notes."),
      tagList(strong("Combined Data. "), "Choose MIDI measurements under Data to show to see the selected song’s note span, tempo, and note count together.")
    )),
    bslib::accordion(
      id = "backup_guide_workflows",
      open = FALSE,
      multiple = FALSE,
      guide_workflow_panel(
        "Find or import songs",
        list(
          "In Song List, choose Built-in examples. Choose Examples with detailed results to try a few songs or Reference song collection to search by artist or title.",
          "Choose Prepared collection to load a saved ZIP under Import a prepared collection ZIP. Open Import details if any item fails.",
          "Choose Uploaded MIDI to analyze up to five .mid or .midi files at a time, up to 5 MiB each. A MIDI file contains notes and timing instructions. Successful analyses stay in this session.",
          "Click a row or use Selected song. Occupation and Continuation each offer Table and Download CSV for detailed scores."
        ),
        "Find Bread · Make It With You in the Reference song collection. Choose Earlier window scores in Combined Data to see its 12 earlier windows. Its Listening counts are unavailable."
      ),
      guide_workflow_panel(
        "Find where a pattern changes",
        list(
          "In Transform Results, choose a Pattern to follow and look for a high Breaking score. Switch View to Table to compare Previous fit and Current mismatch at that window.",
          "Set View to Transitions to see which supported patterns stayed active, stopped, or started. Check this view alongside a breaking peak to tell whether an active pattern dropped out.",
          "In Combined Data, use MIDI measurements for length, timing, and note counts, Pattern changes for the song’s highest Breaking scores, or Song details for information about the recording and its MIDI."
        ),
        "In the bundled collection, pick asymmetric.mid and choose Repetition in Transform Results. Window 7 has a Breaking score of about 0.92. In the built-in example Real MIDI TRLLLJH12903CC3D7C, the Transitions table shows transposition stopping at Window 3 and returning at Window 4."
      ),
      guide_workflow_panel(
        "Compare songs or transcriptions",
        list(
          "In Analyzer Kit, choose a Song source. Choose How do scores differ between groups? to compare the spread of a score, or Do two measurements move together? to plot one measurement against another.",
          "Use Filter reference songs to narrow the reference list. Check how many usable rows and different MIDI files the result includes. To look up a result, add entries in Songs to inspect and click Open selected song.",
          "Choose What do the listening records show? and use Listening measure to switch among song popularity, plays, and listeners.",
          "To compare versions of one recording, load the example collection and choose Imported collection in Analyzer Kit. Choose How do transcriptions differ?, a measurement, and View → Table.",
          "Open Start with an example and choose How does song popularity relate to its MIDI pattern and year? Click Use this example and choose Table. Download rows used in the analysis lets you check which songs contributed."
        ),
        "Compare Rock and Pop using Tagtraum genre A and B. Then try the bundled MT3 and Onsets and Frames versions of Bach’s BWV 850 excerpt with Pitch-class distribution transposition. That comparison uses note names and works without knowing the recording’s beat grid."
      ),
      guide_workflow_panel(
        "Analyze your own MIDI or audio",
        list(
          "For MIDI, use Song List → Uploaded MIDI. For a recording, use Audio recordings if your installation offers live models. Transcription estimates notes from sound so the app can analyze them as MIDI.",
          "Open Analysis settings before you start. Window layout divides the song into equal sections or uses a fixed number of quarter-note beats per window. Fixed windows start at the first note, and the last may be shorter. Upload or reanalysis allows up to 128 windows per song.",
          "Rhythm bins per bar groups note starts into 16 positions by default. Choose 48 to distinguish finer timing, including beats split in threes. Minimum fit to activate defaults to 0.70. Minimum melodic exact-match fraction defaults to 0.50, so at least half the aligned melody notes must match for that evidence check.",
          "Add up to five recordings. Choose MT3 for recordings with several instruments, Onsets and Frames for piano, or both to compare their estimates. Click Transcribe and analyze. Check the beat grid source before interpreting timing scores. Audio results use assumed beats and bars.",
          "Select a result to see its analysis. The settings apply to newly analyzed windows. Saved results keep their original settings."
        ),
        "Use Download example MIDI and upload that file with the defaults. Then choose 8-beat windows and 48 rhythm bins and click Reanalyze selected MIDI. In Occupation → Table, compare the original eight windows with the seven fixed windows."
      ),
      guide_workflow_panel(
        "Export results and reopen a collection",
        list(
          "In Transform Results, choose Download transform table, or switch to Transitions and choose Download transitions CSV. In Combined Data, choose the data you want and click Download CSV.",
          "In Analyzer Kit, use Download measurement table for the current question or Download side-by-side rows for selected songs. Save files from Uploaded MIDI before ending the session.",
          "To reopen a collection, keep its original ZIP or use Download prepared collection ZIP after audio analysis. Go to Song List → Prepared collection → Import a prepared collection ZIP."
        ),
        "Click Download example ZIP in Song List, import that ZIP, and export the Repetition table for symmetric.mid."
      ),
      guide_measurement_key(),
      guide_reference_collection(analysis)
    ),
    tags$details(
      class = "mt-4 mb-4",
      tags$summary(strong("Methods & Validation")),
      p("Optional details on how scores are calculated and what has been checked."),
      backup_methods_ui()
    )
  )
}
