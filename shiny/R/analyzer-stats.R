# Descriptive models use the selected cohort and complete cases across all chosen fields.
# Keep the calculation independent of any individual-piece inspection selection.
ANALYZER_STRUCTURE_EXAMPLE <- c("pitch_transpositional_symmetry", "pitch_inversion_symmetry", "sequential_contour_symmetry")

ANALYZER_EXAMPLES <- list(
  structure = list(
    label = "Which measures of song structure move together?",
    question = "correlations", fields = ANALYZER_STRUCTURE_EXAMPLE,
    note = "Compare two measures of the mix of note names with one measure of melody shape. Changing the measurements can change which songs have all the values needed."
  ),
  popularity = list(
    label = "How does song popularity relate to its MIDI pattern and year?",
    question = "regression", outcome = "song_hotttnesss",
    fields = c("pitch_transpositional_symmetry", "year"), scale = "raw",
    note = "Estimate historical MSD song popularity from a MIDI pattern score and release year. The comparison uses songs with all three values."
  ),
  listening = list(
    label = "How do play counts relate to a song’s pattern and length?",
    question = "regression", outcome = "play_count",
    fields = c("pitch_transpositional_symmetry", "duration_seconds"), scale = "log1p",
    note = "Relate Taste Profile plays to a MIDI pattern score and song length. The log scale compresses high play counts."
  )
)

analyzer_stats_fields <- function(frame, reference) {
  fields <- structural_numeric_columns(frame)
  if (reference) fields <- union(fields, intersect(c(REFERENCE_COMPARISON_FIELDS, "year"), names(frame)))
  fields
}

analyzer_stats_sample <- function(frame, keys) {
  if (is.null(frame) || !nrow(frame)) return(list(ok = FALSE, message = "No songs meet the current filters."))
  if (any(!keys %in% names(frame))) return(list(ok = FALSE, message = "Choose measurements available for these songs."))
  qualified <- timing_qualification(frame, keys)
  if (!qualified$interpret) return(list(ok = FALSE, message = qualified$restriction))
  values <- lapply(setNames(keys, keys), function(key) {
    value <- suppressWarnings(as.numeric(as.character(frame[[key]])))
    if (identical(key, "year")) value[is.finite(value) & value <= 0] <- NA_real_
    value
  })
  complete <- Reduce(`&`, lapply(values, is.finite))
  hashes <- frame[["midi_md5"]][complete]
  hashes <- hashes[!is.na(hashes) & nzchar(hashes)]
  rows <- frame[, intersect(c("item_id", "source_id", "display_name", "artist", "title", "group_label", "genre_source",
    "msd_track_id", "msd_song_id", "midi_md5", "timing_source", "result_origin", "bundle_dir", keys), names(frame)), drop = FALSE]
  rows$sample_status <- ifelse(complete, "Included", "Missing selected measurement")
  list(ok = TRUE, data = as.data.frame(values)[complete, , drop = FALSE], rows = rows,
       complete = complete, n = sum(complete), total = nrow(frame),
       hashes = if (length(hashes)) length(unique(hashes)) else NA_integer_,
       known_hashes = length(hashes))
}

analyzer_stats_sources <- function(keys, dataset) {
  if (identical(dataset, "reference")) return(comparison_field_sources(keys))
  label <- if (identical(dataset, "upload")) "Uploaded MIDI (session)" else "Prepared collection"
  rep(label, length(keys))
}

analyzer_regression <- function(frame, outcome, predictors, scale, dataset) {
  predictors <- unique(predictors %||% character())
  if (length(outcome) != 1L || !nzchar(outcome) || length(predictors) < 1L || length(predictors) > 4L) {
    return(list(ok = FALSE, message = "Choose one measurement to estimate and one to four measurements to use."))
  }
  same_score <- vapply(predictors, function(predictor) {
    comparison_equivalent(outcome, predictor) || !is.null(explicit_identity_formula(outcome, predictor))
  }, logical(1))
  if (any(same_score)) return(list(ok = FALSE, message = "Choose measurements defined separately from the one you want to estimate."))
  keys <- c(outcome, predictors)
  sample <- analyzer_stats_sample(frame, keys)
  if (!sample$ok) return(sample)
  if (sample$n < length(predictors) + 2L) {
    sample$ok <- FALSE
    sample$message <- sprintf("At least %d songs need all selected measurements for this comparison.", length(predictors) + 2L)
    return(sample)
  }
  y <- sample$data[[outcome]]
  if (identical(scale, "log1p")) {
    if (any(y < 0)) return(list(ok = FALSE, message = "Choose Original units for a measurement with negative values."))
    y <- log1p(y)
  } else {
    scale <- "raw"
  }
  if (length(unique(y)) < 2L) {
    sample$ok <- FALSE
    sample$message <- "The measurement to estimate has the same value for every song used."
    return(sample)
  }
  design <- cbind("(Intercept)" = 1, as.matrix(sample$data[predictors]))
  fit <- stats::lm.fit(design, y)
  if (fit$rank < ncol(design)) {
    sample$ok <- FALSE
    sample$message <- "Some measurements repeat the same information or have the same value for every song used. Remove one."
    return(sample)
  }
  total_variation <- sum((y - mean(y))^2)
  sample$r_squared <- 1 - sum(fit$residuals^2) / total_variation
  sample$rows$observed <- rep(NA_real_, sample$total)
  sample$rows$fitted <- rep(NA_real_, sample$total)
  sample$rows$residual <- rep(NA_real_, sample$total)
  sample$rows$observed[sample$complete] <- y
  sample$rows$fitted[sample$complete] <- fit$fitted.values
  sample$rows$residual[sample$complete] <- fit$residuals
  sample$rows$outcome_measurement <- outcome
  sample$rows$outcome_source <- analyzer_stats_sources(outcome, dataset)
  sample$rows$outcome_scale <- scale
  sample$rows$predictor_measurements <- paste(predictors, collapse = " | ")
  sample$rows$predictor_sources <- paste(analyzer_stats_sources(predictors, dataset), collapse = " | ")
  sample$outcome <- outcome
  sample$scale <- scale
  sample$table <- tibble::tibble(
    outcome_measurement = outcome, outcome_source = analyzer_stats_sources(outcome, dataset), outcome_scale = scale,
    term = c("(Intercept)", predictors), term_source = c(NA_character_, analyzer_stats_sources(predictors, dataset)),
    estimate = unname(fit$coefficients), r_squared = sample$r_squared,
    complete_rows = sample$n, cohort_rows = sample$total, distinct_midi_hashes = sample$hashes
  )
  sample
}

analyzer_correlations <- function(frame, keys, method, dataset) {
  keys <- unique(keys %||% character())
  if (length(keys) < 2L || length(keys) > 6L) return(list(ok = FALSE, message = "Choose two to six measurements."))
  sample <- analyzer_stats_sample(frame, keys)
  if (!sample$ok) return(sample)
  if (sample$n < 3L) {
    sample$ok <- FALSE
    sample$message <- "At least three songs need all selected measurements for this comparison."
    return(sample)
  }
  constant <- vapply(sample$data, function(x) length(unique(x)) < 2L, logical(1))
  if (any(constant)) {
    sample$ok <- FALSE
    sample$message <- sprintf("Remove %s. These measurements have the same value for every song used.",
      paste(comparison_measurement_titles(keys[constant]), collapse = ", "))
    return(sample)
  }
  method <- if (identical(method, "spearman")) "spearman" else "pearson"
  sample$matrix <- stats::cor(sample$data, method = method)
  index <- which(upper.tri(sample$matrix), arr.ind = TRUE)
  x <- keys[index[, 1]]
  y <- keys[index[, 2]]
  equivalent <- mapply(function(a, b) comparison_equivalent(a, b) || !is.null(explicit_identity_formula(a, b)), x, y)
  sample$table <- tibble::tibble(
    x_measurement = x, x_source = analyzer_stats_sources(x, dataset),
    y_measurement = y, y_source = analyzer_stats_sources(y, dataset),
    method = method, correlation = sample$matrix[index],
    interpretation = ifelse(equivalent, "Linked by definition", "Descriptive association"),
    complete_rows = sample$n, cohort_rows = sample$total, distinct_midi_hashes = sample$hashes
  )
  sample$rows$measurements <- paste(keys, collapse = " | ")
  sample$rows$measurement_sources <- paste(analyzer_stats_sources(keys, dataset), collapse = " | ")
  sample$rows$method <- method
  sample$method <- method
  sample
}

analyzer_stats_summary <- function(result, reference) {
  tagList(
    if (!is.null(result$n)) p(class = "backup-note", sprintf(
      "%s of %s %s have all the measurements needed for this comparison.%s",
      format(result$n, big.mark = ","), format(result$total, big.mark = ","),
      if (reference) "reference entries" else "songs",
      if (isTRUE(result$ok) && result$n < result$total) " The download also lists songs left out for missing data." else ""
    )),
    if (!is.na(result$hashes %||% NA_integer_)) p(class = "backup-note", sprintf(
      "%s distinct MIDI files among %s entries with a recorded file ID.%s",
      format(result$hashes, big.mark = ","), format(result$known_hashes, big.mark = ","),
      if (result$hashes < result$known_hashes) " Some entries share a MIDI file." else ""
    )),
    if (isTRUE(result$ok) && !is.null(result$r_squared)) {
      p(class = "backup-note", sprintf("R² = %.3f. The model accounts for %.1f%% of how much the result varies across these songs. Choose Table for estimates.",
        result$r_squared, 100 * result$r_squared))
    },
    if (isTRUE(result$ok) && !is.null(result$matrix)) {
      p(class = "backup-note",
        "Positive values mean the measurements tend to rise together. Negative values mean one tends to fall as the other rises.",
        "Every pair uses the same songs. Measurements linked by definition can have a perfect correlation."
      )
    },
    if (!isTRUE(result$ok)) p(class = "caveat", result$message)
  )
}

analyzer_stats_plot <- function(result, reference) {
  if (!is.null(result$matrix)) {
    labels <- comparison_axis_titles(colnames(result$matrix), reference)
    caption <- if (identical(result$method, "spearman")) "Spearman ρ" else "Pearson r"
    chart <- plotly::plot_ly(
      x = labels, y = labels, z = result$matrix, type = "heatmap", zmin = -1, zmax = 1,
      colorscale = list(list(0, "#984419"), list(0.5, "#f9f7f3"), list(1, "#176562")),
      colorbar = list(title = caption), hovertemplate = paste0("%{x}<br>%{y}<br>", caption, ": %{z:.3f}<extra></extra>")
    )
    return(plotly::layout(chart, xaxis = list(automargin = TRUE, tickangle = -25), yaxis = list(automargin = TRUE)))
  }
  label <- comparison_axis_titles(result$outcome, reference)
  if (identical(result$scale, "log1p")) label <- paste0("log(1 + ", label, ")")
  rows <- result$rows[result$complete, , drop = FALSE]
  line <- range(c(rows$observed, rows$fitted))
  chart <- plotly::plot_ly(rows, x = ~fitted, y = ~observed, type = "scatter", mode = "markers",
    text = rows$display_name, hovertemplate = "%{text}<br>Estimated %{x:.3f}<br>Actual %{y:.3f}<extra></extra>",
    marker = list(color = "#176562", opacity = 0.5))
  plotly::layout(chart, xaxis = list(title = paste("Estimated", label)), yaxis = list(title = paste("Actual", label)),
    shapes = list(list(type = "line", x0 = line[[1]], x1 = line[[2]], y0 = line[[1]], y1 = line[[2]],
      line = list(color = "#744234", dash = "dot"))))
}

filter_reference_cohort <- function(frame, genre, listening, popularity, year_min, year_max) {
  keep <- rep(TRUE, nrow(frame))
  genre <- genre %||% ""
  if (nzchar(genre)) {
    keep <- keep & frame$genre_source %in% "tagtraum_cd2" & research_value_recorded(frame$genre)
    if (!identical(genre, "__recorded__")) keep <- keep & frame$genre %in% genre
  }
  if (isTRUE(listening)) keep <- keep & is.finite(frame$play_count) & is.finite(frame$n_listeners)
  if (isTRUE(popularity)) keep <- keep & is.finite(frame$song_hotttnesss)
  for (limit in list(list(value = year_min, compare = `>=`), list(value = year_max, compare = `<=`))) {
    if (length(limit$value) == 1L && is.finite(limit$value)) {
      keep <- keep & research_value_recorded(frame$year, "year") & limit$compare(frame$year, limit$value)
    }
  }
  frame[which(keep), , drop = FALSE]
}

register_analyzer_stats <- function(input, output, session, dataset_frame, filtered_rows, preset_name) {
  dataset <- reactive(input$cmp_dataset %||% "reference")
  reference <- reactive(identical(dataset(), "reference"))
  current_example <- reactiveVal(NULL)
  observeEvent(dataset_frame(), {
    fields <- analyzer_stats_fields(dataset_frame(), reference())
    labels <- setNames(fields, comparison_axis_titles(fields, reference()))
    preferred <- intersect(ANALYZER_STRUCTURE_EXAMPLE, fields)
    default_outcome <- head(c(intersect("song_hotttnesss", fields), preferred, fields), 1L)
    default_predictors <- head(setdiff(c(preferred, fields), default_outcome), 1L)
    default_matrix <- head(unique(c(preferred, fields)), 3L)
    outcome <- intersect(input$cmp_reg_outcome, fields)
    predictors <- intersect(input$cmp_reg_predictors, fields)
    matrix_fields <- intersect(input$cmp_matrix_fields, fields)
    updateSelectInput(session, "cmp_reg_outcome", choices = labels,
      selected = if (length(outcome)) outcome else default_outcome)
    updateSelectizeInput(session, "cmp_reg_predictors", choices = labels,
      selected = if (length(predictors)) predictors else default_predictors)
    updateSelectizeInput(session, "cmp_matrix_fields", choices = labels,
      selected = if (length(matrix_fields) >= 2L) matrix_fields else default_matrix)
  }, ignoreNULL = FALSE)

  observeEvent(input$cmp_apply_example, {
    key <- input$cmp_research_example %||% ""
    if (!reference() || !key %in% names(ANALYZER_EXAMPLES)) return()
    example <- ANALYZER_EXAMPLES[[key]]
    current_example(example)
    updateSelectInput(session, "cmp_preset", selected = example$question)
    updateSelectInput(session, "cmp_view", selected = "chart")
    if (identical(example$question, "regression")) {
      updateSelectInput(session, "cmp_reg_outcome", selected = example$outcome)
      updateSelectizeInput(session, "cmp_reg_predictors", selected = example$fields)
      updateSelectInput(session, "cmp_reg_scale", selected = example$scale)
    } else {
      updateSelectizeInput(session, "cmp_matrix_fields", selected = example$fields)
      updateSelectInput(session, "cmp_matrix_method", selected = "pearson")
    }
  })

  output$cmp_research_context <- renderUI({
    example <- current_example()
    if (!reference() || is.null(example) || !identical(example$question, preset_name())) return(NULL)
    if (identical(example$question, "regression")) {
      if (!identical(input$cmp_reg_outcome, example$outcome) || !setequal(input$cmp_reg_predictors, example$fields) ||
          !identical(input$cmp_reg_scale, example$scale)) return(NULL)
    } else if (!setequal(input$cmp_matrix_fields, example$fields)) {
      return(NULL)
    }
    p(class = "backup-note", strong(example$label), example$note)
  })

  result <- reactive({
    frame <- filtered_rows()
    if (identical(dataset(), "upload") && NROW(frame) < 3L) {
      return(list(ok = FALSE, total = NROW(frame), message = "Choose at least three analyzed MIDI files for this tool."))
    }
    if (identical(preset_name(), "regression")) {
      return(analyzer_regression(frame, input$cmp_reg_outcome, input$cmp_reg_predictors,
        input$cmp_reg_scale, dataset()))
    }
    analyzer_correlations(frame, input$cmp_matrix_fields, input$cmp_matrix_method, dataset())
  })
  output$cmp_stats_summary <- renderUI(analyzer_stats_summary(result(), reference()))
  output$cmp_stats_ready <- renderText({
    as.character(preset_name() %in% c("regression", "correlations") && isTRUE(result()$ok))
  })
  outputOptions(output, "cmp_stats_ready", suspendWhenHidden = FALSE)
  output$cmp_stats_table <- DT::renderDT({
    selected <- result()
    shiny::req(isTRUE(selected$ok))
    rows <- selected$table
    if (!is.null(selected$r_squared)) {
      names <- comparison_axis_titles(rows$term, reference())
      names[rows$term == "(Intercept)"] <- "Estimate when all inputs are zero"
      shown <- tibble::tibble(Measurement = names, Estimate = rows$estimate)
    } else {
      shown <- tibble::tibble(
        Measurement = comparison_axis_titles(rows$x_measurement, reference()),
        `Compared with` = comparison_axis_titles(rows$y_measurement, reference()),
        Correlation = rows$correlation, Interpretation = rows$interpretation
      )
    }
    backup_table(shown)
  })
  output$cmp_stats_plot <- plotly::renderPlotly({
    selected <- result()
    shiny::req(isTRUE(selected$ok))
    analyzer_stats_plot(selected, reference())
  })
  output$cmp_dl_fit_rows <- downloadHandler(
    filename = function() paste0(preset_name(), "_cohort.csv"),
    content = function(file) {
      selected <- result()
      shiny::validate(shiny::need(isTRUE(selected$ok), selected$message %||% "There are no analysis rows to download."))
      readr::write_csv(selected$rows[, setdiff(names(selected$rows), "bundle_dir"), drop = FALSE], file)
      refuse_empty_download(file)
    }
  )
  list(result = result)
}
