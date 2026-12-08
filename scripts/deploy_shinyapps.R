#!/usr/bin/env Rscript
# Publish shiny/ to shinyapps.io.
#
# From the repository root, after rsconnect::setAccountInfo(...) on this machine:
#
#   Rscript scripts/deploy_shinyapps.R ACCOUNT APP_NAME
#
# ACCOUNT is the shinyapps.io account name. APP_NAME is the application name.
# This script does not deploy unless both arguments are present.
# It does not create an account and it does not read credentials from the repo.
#
# After a successful publish the public address is:
#
#   https://ACCOUNT.shinyapps.io/APP_NAME/
#
# Until that publish succeeds, the address above is a placeholder, not a live URL.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 2 || any(!nzchar(args))) {
  message("Usage: Rscript scripts/deploy_shinyapps.R ACCOUNT APP_NAME")
  message("Placeholder after a successful publish: https://ACCOUNT.shinyapps.io/APP_NAME/")
  quit(status = 2)
}

if (!requireNamespace("rsconnect", quietly = TRUE)) {
  stop(
    "Install rsconnect on this machine first: install.packages('rsconnect'). ",
    "It is not an application dependency."
  )
}

app_dir <- "shiny"
if (!dir.exists(app_dir)) {
  stop("Run this from the repository root so that shiny/ is the app directory.")
}
if (!file.exists(file.path(app_dir, "data", "songs.csv"))) {
  stop("shiny/data/songs.csv is missing. The deployment directory is not self-contained.")
}
if (!file.exists(file.path(app_dir, "data", "validation", "feature_correlations.csv"))) {
  stop("shiny/data/validation/feature_correlations.csv is missing.")
}
if (!file.exists(file.path(app_dir, "engine", "midi_symmetry", "__main__.py"))) {
  stop("shiny/engine/midi_symmetry is missing. Run: python scripts/sync_shiny_engine.py")
}
if (!file.exists(file.path(app_dir, "requirements.txt"))) {
  stop("shiny/requirements.txt is missing. shinyapps.io installs Python packages from that file.")
}

python <- Sys.which("python3")
if (!nzchar(python)) python <- Sys.which("python")
if (!nzchar(python)) {
  stop(
    "python3 was not found on PATH. ",
    "deployApp needs a Python interpreter so shinyapps.io installs shiny/requirements.txt."
  )
}

account <- args[[1]]
app_name <- args[[2]]
message("Publishing ", app_dir, " to account ", account, " as ", app_name, ".")
message("Python for shinyapps.io: ", python)
message("Placeholder URL: https://", account, ".shinyapps.io/", app_name, "/")

deploy_args <- list(
  appDir = app_dir,
  account = account,
  appName = app_name,
  forceUpdate = TRUE,
  lint = FALSE,
  python = python
)
supported <- names(formals(rsconnect::deployApp))
if (!"python" %in% supported) {
  stop(
    "This rsconnect build cannot publish a Python environment. ",
    "Install a current rsconnect before deploying: install.packages('rsconnect')."
  )
}
if ("forceGeneratePythonEnvironment" %in% supported) {
  deploy_args$forceGeneratePythonEnvironment <- TRUE
}
do.call(rsconnect::deployApp, deploy_args)
