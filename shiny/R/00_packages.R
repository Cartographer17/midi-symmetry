suppressPackageStartupMessages({
  library(shiny)
  library(bslib)
  library(ggplot2)
  library(dplyr)
  library(tibble)
  library(tidyr)
  library(readr)
  # jsonlite stays unattached. Attaching it after shiny masks shiny::validate()
  # with jsonlite::validate(), and need()'s NULL then fails stopifnot(is.character(txt)).
  # Call sites use jsonlite:: prefixes.
  library(DT)
  library(plotly)
  library(scales)
})
