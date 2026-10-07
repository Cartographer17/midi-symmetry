# Load the Shiny app once for testServer and for UI/HTML checks.
# Working directory is shiny/ so load_analysis() finds analysis/.

shiny_dir <- normalizePath(file.path(testthat::test_path(), "..", ".."), mustWork = TRUE)
setwd(shiny_dir)

r_files <- sort(list.files("R", pattern = "[.][Rr]$", full.names = TRUE))
for (f in r_files) {
  sys.source(f, envir = globalenv(), keep.source = FALSE)
}
sys.source("app.R", envir = globalenv(), keep.source = FALSE)
