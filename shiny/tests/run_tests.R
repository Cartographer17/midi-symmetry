#!/usr/bin/env Rscript
# Module 1–3 Shiny tests.
# From the repo root: Rscript shiny/tests/run_tests.R

if (!requireNamespace("testthat", quietly = TRUE)) {
  stop("Install testthat before running shiny/tests/run_tests.R")
}

args <- commandArgs(trailingOnly = FALSE)
file_arg <- grep("^--file=", args, value = TRUE)
script_path <- if (length(file_arg)) {
  normalizePath(sub("^--file=", "", file_arg[[1]]))
} else {
  normalizePath("shiny/tests/run_tests.R")
}
test_path <- file.path(dirname(script_path), "testthat")
if (!dir.exists(test_path)) {
  stop("Could not find ", test_path)
}

testthat::test_dir(
  test_path,
  reporter = "summary",
  stop_on_failure = TRUE
)
