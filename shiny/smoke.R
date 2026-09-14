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
  cat(sprintf(
    "smoke ok: %s tracks, %s MIDI rows, data_dir=%s\n",
    analysis$n_tracks, analysis$n_midi, analysis$data_dir
  ))
})
