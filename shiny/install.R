#!/usr/bin/env Rscript
# Install R packages needed to run shiny/ locally.
# Usage (from repo root): Rscript shiny/install.R

pkgs <- c(
  "shiny",
  "bslib",
  "ggplot2",
  "dplyr",
  "tibble",
  "tidyr",
  "readr",
  "jsonlite",
  "DT",
  "plotly",
  "processx",
  "scales"
)

user_lib <- Sys.getenv("R_LIBS_USER", unset = "")
if (!nzchar(user_lib)) {
  user_lib <- file.path(Sys.getenv("HOME"), "R", "library")
}
dir.create(user_lib, recursive = TRUE, showWarnings = FALSE)
.libPaths(c(user_lib, .libPaths()))

installed <- rownames(installed.packages())
need <- setdiff(pkgs, installed)
if (length(need) == 0) {
  message("All Shiny app packages are already installed.")
} else {
  message("Installing: ", paste(need, collapse = ", "))
  install.packages(need, repos = "https://cloud.r-project.org", lib = user_lib)
}

ok <- vapply(pkgs, requireNamespace, logical(1), quietly = TRUE)
if (!all(ok)) {
  missing <- pkgs[!ok]
  stop("Failed to load: ", paste(missing, collapse = ", "))
}
message("Ready. From the repo root run:\n  Rscript -e 'shiny::runApp(\"shiny\", launch.browser = TRUE)'")
