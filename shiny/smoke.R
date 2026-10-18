# Load bundled tables without launching the HTTP server.
# Run: Rscript shiny/smoke.R

local({
  app_dir <- if (dir.exists("shiny")) "shiny" else "."
  old <- setwd(app_dir)
  on.exit(setwd(old), add = TRUE)
  r_dir <- "R"
  r_files <- sort(list.files(r_dir, pattern = "[.][Rr]$", full.names = TRUE))
  for (f in r_files) sys.source(f, envir = globalenv(), keep.source = FALSE)
  analysis <- load_analysis()
  stopifnot(analysis$n_tracks >= 1)
  stopifnot(analysis$n_midi >= analysis$n_tracks)
  stopifnot(nrow(analysis$correlations) >= 15)
  stopifnot(all(METRIC_CATALOG$key %in% names(analysis$tracks)))

  v <- analysis$validation
  stopifnot(!is.null(v$states), nrow(v$states) >= 8)
  stopifnot(all(c("S_rotation", "S_reflection", "S_repetition", "S_transposition", "S_inversion") %in% names(v$states)))
  stopifnot(all(c("B_rotation", "B_repetition", "B_transposition") %in% names(v$states)))
  stopifnot(!is.null(v$transitions), nrow(v$transitions) >= 8)
  stopifnot("transition_type" %in% names(v$transitions))
  types <- unique(v$transitions$transition_type)
  stopifnot(any(types == "preservation"))
  stopifnot(!is.null(v$periodicity), "mean_extra_vs_previous" %in% names(v$periodicity))
  stopifnot(!is.null(v$verdicts), nrow(v$verdicts) >= 10)
  stopifnot(any(v$verdicts$kind == "core"))
  stopifnot(any(v$verdicts$kind == "drop"))
  stopifnot(all(c("melodic_transposition_symmetry", "melodic_inversion_symmetry") %in% SEQUENTIAL_CATALOG$key))
  stopifnot("preservation_aaaa" %in% v$states$song_id)
  stopifnot("transform_sequence" %in% v$states$song_id)

  aaaa <- v$states[v$states$song_id == "preservation_aaaa", ]
  tseq <- v$states[v$states$song_id == "transform_sequence", ]
  stopifnot(nrow(aaaa) >= 4, nrow(tseq) >= 4)
  # Continuation should distinguish AAAA (repetition) from T_k (transposition)
  # after warmup; occupy rotation may be saturated on both.
  aaaa_rep <- mean(as.numeric(aaaa$S_repetition[aaaa$window_index >= 2]), na.rm = TRUE)
  tseq_rep <- mean(as.numeric(tseq$S_repetition[tseq$window_index >= 2]), na.rm = TRUE)
  tseq_t <- mean(as.numeric(tseq$S_transposition[tseq$window_index >= 2]), na.rm = TRUE)
  stopifnot(aaaa_rep > 0.8)
  stopifnot(tseq_t > tseq_rep)

  pngs <- file.path("www", "timelines", "preservation_aaaa.png")
  stopifnot(file.exists(pngs))

  # Module 1–3 display helpers. These checks read stored columns; they do not rescore.
  stopifnot(!is.null(analysis$songs), nrow(analysis$songs) >= 100)
  struct_cols <- structural_numeric_columns(analysis$songs)
  stopifnot("rhythmic_rotational_symmetry" %in% struct_cols)
  stopifnot("R_s" %in% struct_cols, "R_b" %in% struct_cols)
  stopifnot(!"song_hotttnesss" %in% struct_cols)
  stopifnot(!"msd_track_id" %in% struct_cols)
  stopifnot(all(STEP11_FIELDS %in% names(v$transitions)))
  stopifnot(!is.null(algebraic_identity_note("R_b", "R_s", analysis$feature_correlations)))
  stopifnot(is.null(algebraic_identity_note(
    "rhythmic_rotational_symmetry", "pitch_transpositional_symmetry", analysis$feature_correlations
  )))
  mismatch <- v$states[v$states$song_id == "rotation_to_reflection" & v$states$window_index == 3, ]
  stopifnot(nrow(mismatch) == 1)
  k_reading <- module1_window_detail(mismatch)
  k_txt <- k_reading$reading[k_reading$field == "transposition_k"]
  stopifnot(length(k_txt) == 1)
  stopifnot(grepl("not the active supported parameter", k_txt, fixed = TRUE))
  stopifnot(!grepl("this value is the active supported parameter", k_txt, fixed = TRUE))

  stopifnot(grepl("system2", paste(deparse(run_state_export), collapse = "\n"), fixed = TRUE))
  stopifnot(grepl("current Shiny session", researcher_privacy_note(), fixed = TRUE))
  stopifnot(any(grepl("one uploaded MIDI", researcher_limitations(), ignore.case = TRUE)))
  base_stats <- structural_association(
    analysis$songs, "rhythmic_rotational_symmetry", "pitch_transpositional_symmetry"
  )
  stopifnot(base_stats$n == 2481)
  decoy <- analysis$songs[1, , drop = FALSE]
  decoy$rhythmic_rotational_symmetry <- 999
  decoy$pitch_transpositional_symmetry <- -999
  again <- corpus_association_ignoring_overlay(
    analysis$songs, decoy, "rhythmic_rotational_symmetry", "pitch_transpositional_symmetry"
  )
  stopifnot(identical(again$n, base_stats$n))
  stopifnot(identical(again$pearson, base_stats$pearson))
  stopifnot(!is.null(uploaded_overlay_point(
    decoy, "rhythmic_rotational_symmetry", "pitch_transpositional_symmetry", "Uploaded MIDI"
  )))

  sys.source("app.R", envir = globalenv())
  stopifnot(inherits(shiny_app, "shiny.appobj"))
  stopifnot(grepl("Built-in examples", paste(as.character(ui), collapse = "\n"), fixed = TRUE))
  stopifnot(grepl("Uploaded MIDI", paste(as.character(ui), collapse = "\n"), fixed = TRUE))

  bin <- Sys.which("midi-symmetry")
  if (nzchar(bin)) {
    sample <- normalizePath(file.path(getwd(), "..", "samples", "symmetric.mid"), mustWork = FALSE)
    if (!file.exists(sample)) {
      sample <- normalizePath(file.path(getwd(), "samples", "symmetric.mid"), mustWork = FALSE)
    }
    if (file.exists(sample)) {
      out <- tempfile("smoke-state-export-")
      dir.create(out)
      exported <- run_state_export(sample, out, "symmetric", "symmetric.mid")
      if (!isTRUE(exported$ok)) {
        message("smoke upload failed: ", exported$message)
        spec <- midi_symmetry_command()
        message("command: ", if (is.null(spec)) "(none)" else spec$cmd)
        raw <- tryCatch(
          system2(
            spec$cmd,
            args = state_export_args(spec$prefix, sample, out, "symmetric", "symmetric.mid"),
            stdout = TRUE,
            stderr = TRUE
          ),
          error = function(e) structure(paste("system2 error:", conditionMessage(e)), status = NA_integer_)
        )
        message("status: ", paste(attr(raw, "status"), collapse = ","))
        message("output:\n", paste(as.character(raw), collapse = "\n"))
      }
      stopifnot(isTRUE(exported$ok))
      stopifnot(nrow(exported$bundle$states) == 8)
      stopifnot(nrow(exported$bundle$song) == 1)
      unlink(out, recursive = TRUE)
      cat("smoke upload: state-export ok for samples/symmetric.mid\n")
    }
  } else {
    cat("smoke note: midi-symmetry was not on PATH; the upload CLI was not executed.\n")
  }

  cat(sprintf(
    paste0(
      "smoke ok: %s tracks, %s MIDI rows, data_dir=%s\n",
      "validation: %s S_t rows, %s songs, %s transitions, verdicts=%s, dir=%s\n"
    ),
    analysis$n_tracks, analysis$n_midi, analysis$data_dir,
    nrow(v$states), length(unique(v$states$song_id)), nrow(v$transitions),
    nrow(v$verdicts), v$dir
  ))
})
