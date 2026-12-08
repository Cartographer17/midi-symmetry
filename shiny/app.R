analysis <- load_analysis()

theme <- bs_theme(
  version = 5,
  bootswatch = "flatly",
  primary = "#1b4f72",
  secondary = "#0e7c66"
)

metric_choices <- setNames(
  METRIC_CATALOG$key,
  sprintf("%d. %s", METRIC_CATALOG$number, METRIC_CATALOG$title)
)
pop_choices <- setNames(POPULARITY_CATALOG$key, POPULARITY_CATALOG$title)

# Attached to the first header tag so htmltools records it before plotly's
# typedarray dependency, which is discovered later in the page tree.
global_shim_dep <- htmltools::htmlDependency(
  name = "plotly-global-shim",
  version = "1.0.0",
  src = c(file = "www"),
  script = "global-shim.js",
  all_files = FALSE
)

# DT 0.31 selects Bootstrap 5 styling from the bslib theme and asks for
# dataTables.bootstrap5.min.css, which that package does not ship. A higher
# version of the same dependency name keeps the scripts and points the
# stylesheet at the CSS that is installed.
dt_bootstrap5_dep <- htmltools::htmlDependency(
  name = "dt-core-bootstrap5",
  version = "1.13.6.1",
  src = c(file = system.file("htmlwidgets/lib/datatables", package = "DT")),
  script = c("js/jquery.dataTables.min.js", "js/dataTables.bootstrap5.min.js"),
  stylesheet = c("css/jquery.dataTables.min.css", "css/jquery.dataTables.extra.css"),
  all_files = FALSE
)

ui <- page_navbar(
  id = "main_nav",
  title = "midi-symmetry",
  selected = "Song list & import",
  theme = theme,
  header = tagList(
    htmltools::attachDependencies(
      tags$head(
        tags$link(rel = "icon", type = "image/x-icon", href = "favicon.ico"),
        tags$link(rel = "stylesheet", type = "text/css", href = "custom.css")
      ),
      list(global_shim_dep, dt_bootstrap5_dep)
    )
  ),
  fillable = FALSE,
  nav_panel("Song list & import", structural_tab_ui(analysis)),
  # Occupation analysis is the Symmetry state timeline for the selected song.
  # Older corpus studies (Legacy Part 1) stay under the User guide.
  nav_panel("Occupation analysis", song_history_ui(analysis)),
  nav_panel("Continuation analysis", continuation_ui(analysis)),
  nav_panel("Transform results", transform_results_ui(analysis)),
  nav_panel("Analyzer kit", analyzer_section_ui(analysis)),
  nav_panel("Combined data viewer", combined_viewer_ui()),
  nav_menu(
    "User guide",
    nav_panel("Demo path", user_guide_ui()),
    nav_panel("Overview", overview_tab_ui(analysis)),
    nav_panel("Validation", verdicts_tab_ui(analysis)),
    nav_panel("Algorithms", algorithms_tab_ui()),
    nav_panel("Scores", scores_tab_ui()),
    nav_panel("Data / popularity", data_tab_ui(analysis)),
    nav_panel("Popularity analysis", layout_sidebar(
      sidebar = sidebar(
        width = 320,
        h5("Explore a pair"),
        selectInput("pop_field", "Popularity / listening", pop_choices, selected = "song_hotttnesss"),
        selectInput("metric", "Score", metric_choices, selected = "rhythmic_reflection_symmetry"),
        radioButtons(
          "unit",
          "Analysis unit",
          choices = c(
            "MSD track (primary)" = "track",
            "MIDI transcription (sensitivity)" = "midi"
          ),
          selected = "track"
        ),
        checkboxInput("fdr_only", "Table: FDR < 0.05 only", FALSE),
        hr(),
        p(
          class = "text-muted",
          style = "font-size: 0.9rem;",
          "Exploratory corpus study only. Primary inference is track-level: sibling MIDI files that match the same MSD id are averaged so they are not treated as independent songs."
        )
      ),
      analysis_tab_ui()
    )),
    nav_panel("Windows (generic B_t)", context_tab_ui(analysis)),
    nav_panel("Studies A–I", studies_tab_ui(analysis))
  ),
  nav_spacer(),
  nav_item(tags$a(
    href = "https://github.com/Cartographer17/midi-symmetry",
    target = "_blank",
    "GitHub"
  ))
)

empty_plot <- function(msg) {
  p <- ggplot() +
    annotate("text", x = 0.5, y = 0.5, label = msg) +
    theme_void()
  ggplotly(p)
}

server <- function(input, output, session) {
  tryCatch(check_engine_once(), error = function(e) message("unavailable: ", conditionMessage(e)))
  upload_api <- register_researcher_upload(input, output, session)
  using_upload <- upload_api$using_upload
  upload_state <- upload_api$upload_state
  collection_api <- register_collection(input, output, session, analysis)

  observeEvent(input$go_continuation, {
    updateNavbarPage(session, "main_nav", selected = "Continuation analysis")
  }, ignoreInit = TRUE)
  observeEvent(input$go_song_history, {
    updateNavbarPage(session, "main_nav", selected = "Occupation analysis")
  }, ignoreInit = TRUE)

  output$window_detail_reading <- renderUI({
    if (identical(collection_api$collection_state$history_focus, "trajectory")) {
      rows <- collection_api$collection_state$trajectory
      n_flag <- if (is.null(rows) || !nrow(rows) || !"onset_note" %in% names(rows)) 0L else sum(grepl("without supporting", rows$onset_note))
      return(p(sprintf("%s windows have a symmetry reading without supporting note onsets.", n_flag)))
    }
    st <- window_state()
    if (is.null(st) || !nrow(st)) return(p("Select a window in Song history. That window stays selected here."))
    p(sprintf(
      "Window %s of the open piece. The Song history timeline uses this same window.",
      selected_window_index()
    ))
  })

  cors_active <- reactive({
    if (identical(input$unit, "midi") && nrow(analysis$correlations_midi) > 0) {
      analysis$correlations_midi
    } else {
      analysis$correlations
    }
  })

  points_active <- reactive({
    rows <- if (identical(input$unit, "midi")) {
      analysis$joined %>% mutate(n_midis = 1L)
    } else {
      analysis$tracks
    }
    req(input$metric, input$pop_field)
    paired_points(rows, input$metric, input$pop_field)
  })

  selected_stat <- reactive({
    stat_row(cors_active(), input$pop_field, input$metric)
  })

  output$kpi_n <- renderText({
    as.character(nrow(points_active()))
  })
  output$kpi_r <- renderText(fmt_num(selected_stat()$pearson_r[1]))
  output$kpi_rho <- renderText(fmt_num(selected_stat()$spearman_rho[1]))
  output$kpi_fdr <- renderText(fmt_p(selected_stat()$pearson_p_fdr[1]))

  output$stat_blurb <- renderUI({
    s <- selected_stat()
    if (nrow(s) == 0 || is.na(s$n[1]) || s$n[1] < 8) {
      return(div(
        class = "caveat",
        p(
          strong("Not enough paired observations."),
          " This popularity field is missing for the selected unit. ",
          tags$code("song_hotttnesss"),
          " is joined from ", tags$code("msd_summary_file.h5"),
          " when present (Echo Nest often left it missing). Taste Profile ",
          tags$code("play_count"), " is a separate song-level listening join."
        )
      ))
    }
    fam <- METRIC_CATALOG$family[match(input$metric, METRIC_CATALOG$key)]
    tagList(
      p(
        strong(metric_label(input$metric)), " vs ",
        strong(popularity_label(input$pop_field)),
        sprintf(" (%s family).", tolower(fam))
      ),
      tags$ul(
        tags$li(sprintf("N = %s paired observations.", s$n[1])),
        tags$li(HTML(sprintf(
          "Pearson <em>r</em> = %s, two-sided Fisher-z <em>p</em> = %s, Bonferroni = %s, BH-FDR (15 tests in this field) = %s.",
          fmt_num(s$pearson_r[1]), fmt_p(s$pearson_p[1]),
          fmt_p(s$pearson_p_bonferroni[1]), fmt_p(s$pearson_p_fdr[1])
        ))),
        tags$li(HTML(sprintf(
          "Spearman ρ = %s (FDR <em>p</em> = %s).",
          fmt_num(s$spearman_rho[1]), fmt_p(s$spearman_p_fdr[1])
        ))),
        tags$li(sprintf(
          "OLS: popularity ≈ %s + %s × score (R² = %s).",
          fmt_num(s$ols_intercept[1]), fmt_num(s$ols_slope[1]), fmt_num(s$ols_r2[1])
        )),
        tags$li(sprintf(
          "Partial Pearson r controlling for MSD year (when year > 0): %s.",
          fmt_num(s$partial_r_given_year[1])
        ))
      )
    )
  })

  output$scatter <- renderPlotly({
    pts <- points_active()
    if (nrow(pts) < 3) {
      return(empty_plot("No paired points for this field"))
    }
    hover <- paste0(
      ifelse(is.na(pts$artist), "", pts$artist),
      ifelse(is.na(pts$title), "", paste0(" — ", pts$title)),
      "\n", pts$msd_track_id,
      "\nMIDIs: ", pts$n_midis
    )
    p <- ggplot(pts, aes(x = x, y = y)) +
      geom_point(aes(size = n_midis, text = hover), alpha = 0.65, color = "#1b4f72") +
      geom_smooth(method = "lm", formula = y ~ x, se = TRUE, color = "#c0392b", linewidth = 0.7, alpha = 0.2) +
      scale_size_continuous(range = c(1.6, 6), guide = "none") +
      labs(
        x = metric_label(input$metric),
        y = popularity_label(input$pop_field)
      ) +
      theme_minimal(base_size = 13) +
      theme(panel.grid.minor = element_blank())
    ggplotly(p, tooltip = "text") %>% layout(margin = list(t = 24))
  })

  output$heatmap <- renderPlotly({
    heat <- analysis$correlations %>%
      mutate(
        metric = factor(metric, levels = METRIC_CATALOG$key, labels = METRIC_CATALOG$title),
        field = popularity_label(popularity_field),
        fill = ifelse(is.na(pearson_r) | n == 0, NA_real_, pearson_r),
        tip = paste0(
          field, " × ", as.character(metric),
          "\nr = ", fmt_num(pearson_r),
          "\nFDR p = ", fmt_p(pearson_p_fdr),
          "\nN = ", n
        )
      )
    p <- ggplot(heat, aes(x = metric, y = field, fill = fill, text = tip)) +
      geom_tile(color = "white", linewidth = 0.4) +
      scale_fill_gradient2(
        name = "Pearson r",
        low = "#1b4f72", mid = "#f7f7f7", high = "#c0392b",
        midpoint = 0, limits = c(-1, 1), na.value = "#d5d8dc"
      ) +
      labs(x = NULL, y = NULL, title = "Track-level Pearson r (grey = no data)") +
      theme_minimal(base_size = 12) +
      theme(
        axis.text.x = element_text(angle = 55, hjust = 1, size = 9),
        panel.grid = element_blank()
      )
    ggplotly(p, tooltip = "text") %>% layout(margin = list(b = 140, t = 40))
  })

  output$corr_table <- DT::renderDT({
    tab <- cors_active()
    if (isTRUE(input$fdr_only)) {
      tab <- dplyr::filter(tab, !is.na(pearson_p_fdr), pearson_p_fdr < 0.05)
    }
    tab <- tab %>%
      mutate(
        score = metric_label(metric),
        popularity = popularity_label(popularity_field)
      ) %>%
      select(
        popularity, score, n,
        pearson_r, pearson_p, pearson_p_fdr, pearson_p_bonferroni,
        spearman_rho, spearman_p_fdr,
        ols_slope, ols_r2, partial_r_given_year
      )
    DT::datatable(
      tab,
      rownames = FALSE,
      options = list(pageLength = 15, scrollX = TRUE)
    ) %>%
      DT::formatRound(
        c("pearson_r", "spearman_rho", "ols_slope", "ols_r2", "partial_r_given_year"),
        3
      ) %>%
      DT::formatSignif(
        c("pearson_p", "pearson_p_fdr", "pearson_p_bonferroni", "spearman_p_fdr"),
        3
      )
  })

  output$highlights <- renderUI({
    rows <- analysis$correlations %>% filter(n >= 8, !is.na(pearson_r))
    zero <- analysis$correlations %>%
      group_by(popularity_field) %>%
      summarise(n = max(n, na.rm = TRUE), .groups = "drop") %>%
      filter(!is.finite(n) | n < 8)
    extra <- lapply(zero$popularity_field, function(field) {
      tags$li(tags$code(field), ": not enough paired observations to estimate correlations.")
    })
    items <- list()
    if (nrow(rows) > 0) {
      by_field <- split(rows, rows$popularity_field)
      items <- lapply(names(by_field), function(field) {
        block <- by_field[[field]]
        strongest <- block[which.max(abs(block$pearson_r)), ]
        n_sig <- sum(block$pearson_p_fdr < 0.05, na.rm = TRUE)
        tags$li(
          tags$code(field),
          sprintf(" (N = %s): strongest |r| is ", strongest$n),
          tags$code(strongest$metric),
          sprintf(
            " at r = %s (FDR p = %s). %s / %s metrics are FDR < 0.05 within this field.",
            fmt_num(strongest$pearson_r), fmt_p(strongest$pearson_p_fdr),
            n_sig, nrow(block)
          )
        )
      })
    }
    tags$ul(c(extra, items))
  })

  output$window_kpis <- renderUI({
    windows <- reference_windows()
    if (is.null(windows) || !nrow(windows)) {
      return(p(class = "caveat", "No window table is bundled."))
    }
    bslib::layout_column_wrap(
      width = 1 / 3,
      kpi_card("Windows loaded", nrow(windows)),
      kpi_card("Unique files", length(unique(windows$midi_md5))),
      kpi_card("Mean B_t", sprintf("%.3f", mean(windows$contextual_breaking, na.rm = TRUE)))
    )
  })

  output$window_table <- DT::renderDT({
    show <- reference_windows()
    shiny::validate(shiny::need(!is.null(show) && nrow(show) > 0, "No window table is bundled."))
    keep <- intersect(
      c(
        "msd_track_id", "midi_md5", "window_index", "start_time", "end_time",
        "rhythm_symmetry", "pitch_symmetry", "established_pattern_confidence",
        "contextual_breaking", "rhythm_contextual_breaking", "pitch_contextual_breaking"
      ),
      names(show)
    )
    DT::datatable(show[, keep, drop = FALSE], rownames = FALSE,
                  options = list(pageLength = 12, scrollX = TRUE))
  })

  output$study_A <- DT::renderDT({
    req(analysis$studies$A)
    DT::datatable(analysis$studies$A, rownames = FALSE, options = list(pageLength = 12, scrollX = TRUE))
  })
  output$study_B <- DT::renderDT({
    req(analysis$studies$B)
    DT::datatable(analysis$studies$B, rownames = FALSE, options = list(pageLength = 10, scrollX = TRUE))
  })
  output$study_D <- DT::renderDT({
    req(analysis$studies$D)
    DT::datatable(analysis$studies$D, rownames = FALSE, options = list(scrollX = TRUE))
  })
  output$study_F <- DT::renderDT({
    req(analysis$studies$F)
    DT::datatable(analysis$studies$F, rownames = FALSE, options = list(scrollX = TRUE))
  })
  output$study_I <- DT::renderDT({
    req(analysis$studies$I)
    DT::datatable(analysis$studies$I, rownames = FALSE, options = list(scrollX = TRUE))
  })

  observeEvent(input$timeline_id, {
    if (!is.null(input$timeline_id_t) && !identical(input$timeline_id_t, input$timeline_id)) {
      updateSelectInput(session, "timeline_id_t", selected = input$timeline_id)
    }
  }, ignoreInit = TRUE)
  observeEvent(input$timeline_id_t, {
    if (!is.null(input$timeline_id) && !identical(input$timeline_id, input$timeline_id_t)) {
      updateSelectInput(session, "timeline_id", selected = input$timeline_id_t)
    }
  }, ignoreInit = TRUE)

  opened_collection_active <- reactive({
    st <- collection_api$collection_state
    isTRUE(st$opened) &&
      identical(st$history_focus, "states") &&
      !is.null(st$states) &&
      nrow(st$states) > 0 &&
      !identical(input$data_source, "builtin") &&
      !identical(input$data_source, "upload")
  })

  active_states <- reactive({
    if (isTRUE(using_upload())) return(upload_state$states)
    if (isTRUE(opened_collection_active()) || isTRUE(collection_api$using_item())) {
      return(collection_api$collection_state$states)
    }
    analysis$validation$states
  })

  active_transitions <- reactive({
    if (isTRUE(using_upload())) return(upload_state$transitions)
    if (isTRUE(opened_collection_active()) || isTRUE(collection_api$using_item())) {
      return(collection_api$collection_state$transitions)
    }
    analysis$validation$transitions
  })

  selected_timeline <- reactive({
    if (identical(input$data_source, "upload")) {
      if (!isTRUE(using_upload())) return(NA_character_)
      id <- upload_state$song_id
      if (is.null(id) || !nzchar(id)) return(NA_character_)
      return(as.character(id))
    }
    if (identical(input$data_source, "collection") || isTRUE(opened_collection_active())) {
      if (!isTRUE(collection_api$collection_state$opened)) return(NA_character_)
      id <- collection_api$collection_state$song_id
      if (is.null(id) || !nzchar(id)) return(NA_character_)
      return(as.character(id))
    }
    id <- input$timeline_id
    if (is.null(id) || !nzchar(id)) id <- input$timeline_id_t
    if (is.null(id) || !nzchar(id)) id <- "preservation_aaaa"
    id
  })

  upload_waiting_message <- reactive({
    if (!is.null(upload_state$message) && nzchar(upload_state$message)) {
      return(upload_state$message)
    }
    "Choose one or more .mid or .midi files."
  })

  prepared_waiting_message <- reactive({
    if (!is.null(collection_api$collection_state$open_message) && nzchar(collection_api$collection_state$open_message)) {
      return(collection_api$collection_state$open_message)
    }
    "Open one ready item from Song list & import."
  })

  states_sel <- reactive({
    collection_api$collection_state$generation
    collection_api$collection_state$opened_item_id
    if (identical(input$data_source, "upload") && !isTRUE(using_upload())) {
      shiny::validate(shiny::need(FALSE, upload_waiting_message()))
    }
    if (identical(input$data_source, "collection") && !isTRUE(collection_api$using_item())) {
      shiny::validate(shiny::need(FALSE, prepared_waiting_message()))
    }
    st <- active_states()
    req(!is.null(st), nrow(st) > 0)
    dplyr::filter(st, .data$song_id == selected_timeline())
  })

  trans_sel <- reactive({
    if (identical(input$data_source, "upload") && !isTRUE(using_upload())) {
      shiny::validate(shiny::need(FALSE, upload_waiting_message()))
    }
    if (identical(input$data_source, "collection") && !isTRUE(collection_api$using_item())) {
      shiny::validate(shiny::need(FALSE, prepared_waiting_message()))
    }
    tr <- active_transitions()
    req(!is.null(tr), nrow(tr) > 0)
    dplyr::filter(tr, .data$song_id == selected_timeline())
  })

  # Plotted window. A timeline change pins this to the first stored
  # window_index. A later window_index choice (Module 1 or Module 2) updates it.
  pinned_window <- reactiveVal(NA_integer_)
  resetting_window <- reactiveVal(FALSE)

  # Module 1 window selector follows the selected timeline and defaults to
  # the first window_index stored for that timeline. Module 2 uses the same
  # window (window_index_t is kept in sync).
  observeEvent(list(selected_timeline(), upload_state$generation, collection_api$collection_state$generation), {
    st <- active_states()
    if (is.null(st) || nrow(st) == 0) return()
    id <- selected_timeline()
    if (length(id) != 1 || is.na(id) || !nzchar(id)) return()
    wins <- window_choice_values(st$window_index[st$song_id == id])
    first <- if (length(wins)) wins[[1]] else NULL
    pinned_window(if (length(wins)) as.integer(first) else NA_integer_)
    resetting_window(TRUE)
    updateSelectInput(session, "window_index", choices = wins, selected = first)
    updateSelectInput(session, "window_index_t", choices = wins, selected = first)
    resetting_window(FALSE)
  }, ignoreInit = FALSE)

  observeEvent(input$window_index, {
    if (isTRUE(isolate(resetting_window()))) return()
    if (!identical(as.character(input$window_index_t), as.character(input$window_index))) {
      updateSelectInput(session, "window_index_t", selected = input$window_index)
    }
    w <- suppressWarnings(as.integer(input$window_index))
    if (length(w) == 1 && !is.na(w)) pinned_window(w)
  }, ignoreInit = TRUE)
  observeEvent(input$window_index_t, {
    if (isTRUE(isolate(resetting_window()))) return()
    if (!identical(as.character(input$window_index), as.character(input$window_index_t))) {
      updateSelectInput(session, "window_index", selected = input$window_index_t)
    }
    w <- suppressWarnings(as.integer(input$window_index_t))
    if (length(w) == 1 && !is.na(w)) pinned_window(w)
  }, ignoreInit = TRUE)

  selected_window_index <- reactive({
    st <- states_sel()
    wins <- suppressWarnings(as.integer(st$window_index))
    w <- pinned_window()
    if (length(w) != 1 || is.na(w) || !(w %in% wins)) {
      return(first_window_index(wins))
    }
    as.integer(w)
  })

  window_state <- reactive({
    st <- states_sel()
    w <- selected_window_index()
    dplyr::filter(st, as.integer(.data$window_index) == as.integer(w))
  })

  output$module1_upload_context <- renderUI({
    if (isTRUE(using_upload())) {
      return(module1_file_context(
        upload_state$display_name,
        upload_state$song,
        upload_state$manifest,
        window_state(),
        origin = upload_state$origin
      ))
    }
    if (isTRUE(collection_api$using_item())) {
      st <- collection_api$collection_state
      return(module1_file_context(
        st$display_name,
        st$song,
        st$manifest,
        window_state(),
        origin = st$origin,
        timing_source = st$timing_source
      ))
    }
    if (identical(input$data_source, "collection")) {
      return(p("Open one ready item from Song list & import."))
    }
    NULL
  })

  output$module2_upload_context <- renderUI({
    if (isTRUE(using_upload())) {
      return(module1_file_context(
        upload_state$display_name,
        upload_state$song,
        upload_state$manifest,
        window_state(),
        origin = upload_state$origin
      ))
    }
    if (isTRUE(collection_api$using_item())) {
      st <- collection_api$collection_state
      return(module1_file_context(
        st$display_name,
        st$song,
        st$manifest,
        window_state(),
        origin = st$origin,
        timing_source = st$timing_source
      ))
    }
    if (identical(input$data_source, "collection")) {
      return(p("Open one ready item from Song list & import."))
    }
    NULL
  })

  output$timeline_blurb <- renderUI({
    if (identical(input$data_source, "upload") || identical(input$data_source, "collection")) return(NULL)
    tid <- selected_timeline()
    meta <- TIMELINE_CATALOG[match(tid, TIMELINE_CATALOG$id), ]
    if (nrow(meta) == 0 || is.na(meta$id[1])) {
      return(p(class = "text-muted", input$timeline_id))
    }
    tagList(
      p(strong(meta$kind)),
      p(meta$expected)
    )
  })

  output$state_nwin <- renderText({
    as.character(nrow(states_sel()))
  })
  output$state_nact <- renderText({
    st <- states_sel()
    if (!"n_active" %in% names(st)) return("—")
    fmt_num(mean(as.numeric(st$n_active), na.rm = TRUE), 2)
  })
  output$state_dom <- renderText({
    st <- states_sel()
    if (!"dominant_g" %in% names(st) || nrow(st) == 0) return("—")
    tab <- sort(table(st$dominant_g), decreasing = TRUE)
    names(tab)[1]
  })
  output$state_amb <- renderText({
    st <- states_sel()
    if (!"ambiguous" %in% names(st)) return("—")
    as.character(sum(as_flag(st$ambiguous), na.rm = TRUE))
  })

  output$state_s_plot <- renderPlotly({
    st <- states_sel()
    # Scores and the 0.70 activation rule stay the stored CSV values.
    # state_score_plotly only draws those columns and the selected window.
    plotted <- state_score_plotly(st, selected_window_index())
    if (is.null(plotted)) return(empty_plot("No S_t columns"))
    plotted
  })

  output$state_active_plot <- renderPlotly({
    st <- states_sel()
    occ <- expand_group_col(st, "occupy_actives", "group")
    trn <- expand_group_col(st, "transform_actives", "group")
    if (nrow(occ) == 0 && nrow(trn) == 0) {
      allg <- expand_group_col(st, "active_groups", "group")
      if (nrow(allg) == 0) return(empty_plot("No active groups"))
      allg$split <- "active"
      tiles <- allg
    } else {
      if (nrow(occ) > 0) occ$split <- "occupy"
      if (nrow(trn) > 0) trn$split <- "continuation"
      tiles <- dplyr::bind_rows(occ, trn)
    }
    tiles$group <- factor(tiles$group, levels = STATE_GROUPS)
    p <- ggplot(tiles, aes(x = window_index, y = group, fill = split, text = paste(split, group))) +
      geom_tile(color = "white", width = 0.9, height = 0.8) +
      scale_fill_manual(values = c(occupy = "#5dade2", continuation = "#0e7c66", active = "#1b4f72")) +
      scale_x_continuous(breaks = unique(st$window_index)) +
      labs(x = "window", y = NULL, fill = "active set") +
      theme_minimal(base_size = 13) +
      theme(panel.grid = element_blank())
    ggplotly(p, tooltip = "text") %>% layout(margin = list(t = 24))
  })

  output$state_param_table <- DT::renderDT({
    detail <- module1_window_detail(window_state())
    DT::datatable(
      detail,
      rownames = FALSE,
      options = list(pageLength = 40, scrollX = TRUE, ordering = FALSE, dom = "t")
    )
  })

  output$trans_type_plot <- renderPlotly({
    tr <- trans_sel()
    if (!"transition_type" %in% names(tr)) return(empty_plot("No transitions"))
    tr$transition_type <- factor(tr$transition_type, levels = TRANSITION_TYPE_CATALOG$key)
    p <- ggplot(tr, aes(x = window_index, y = 1, fill = transition_type,
                        text = paste0(transition_type, "\n", from_g, " → ", to_g))) +
      geom_tile(color = "white", height = 0.8) +
      scale_fill_manual(
        values = c(
          preservation = "#0e7c66", weakening = "#d4a017", breaking = "#c0392b",
          transform = "#6c3483", new_established = "#1b4f72", unestablished = "#95a5a6"
        ),
        drop = FALSE
      ) +
      scale_x_continuous(breaks = unique(tr$window_index)) +
      scale_y_continuous(breaks = NULL) +
      labs(x = "window", y = NULL, fill = "type") +
      theme_minimal(base_size = 13) +
      theme(panel.grid = element_blank())
    # Legacy / compatibility strip. transition_type is not a Step 11 factor.
    mark_selected_window(ggplotly(p, tooltip = "text") %>% layout(margin = list(t = 36)), selected_window_index())
  })

  output$trans_b_plot <- renderPlotly({
    st <- states_sel()
    keep <- intersect(B_G_KEYS, names(st))
    if (length(keep) == 0) return(empty_plot("No B_g columns"))
    long <- st %>%
      arrange(suppressWarnings(as.integer(window_index))) %>%
      select(window_index, all_of(keep)) %>%
      tidyr::pivot_longer(all_of(keep), names_to = "group", values_to = "B") %>%
      mutate(
        group = sub("^B_", "", group),
        B = as.numeric(B)
      )
    # group = group: the tooltip text is discrete, and without an explicit
    # group ggplot2 connects equal formatted B values instead of consecutive windows.
    p <- ggplot(long, aes(
      x = window_index, y = B, color = group, group = group,
      text = paste0("B_", group, " = ", fmt_num(B))
    )) +
      geom_line(linewidth = 0.9) +
      geom_point(size = 2) +
      labs(x = "window", y = "B_g,t = C·D", color = "g") +
      theme_minimal(base_size = 13) +
      theme(panel.grid.minor = element_blank())
    ggplotly(p, tooltip = "text") %>% layout(margin = list(t = 24))
  })

  output$timeline_png <- renderUI({
    if (identical(input$data_source, "upload") || identical(input$data_source, "collection")) {
      return(p(
        "Committed example plots stay with the built-in timelines. ",
        "The strips and tables above are the selected analysis."
      ))
    }
    tid <- selected_timeline()
    src <- timeline_png_src(tid)
    tags$img(src = src, alt = tid, style = "max-width: 100%; border: 1px solid #d5d8dc;")
  })

  output$timeline_md <- renderText({
    if (identical(input$data_source, "upload") || identical(input$data_source, "collection")) {
      return("No committed markdown note for this analysis.")
    }
    tid <- selected_timeline()
    md <- read_timeline_md(analysis, tid)
    if (is.null(md)) return("No committed markdown note for this timeline.")
    md
  })

  output$synth_table <- DT::renderDT({
    syn <- analysis$validation$synthetics
    req(!is.null(syn))
    show <- syn
    if ("expected" %in% names(show)) {
      show <- dplyr::filter(show, !is.na(expected), expected != "")
    }
    DT::datatable(show, rownames = FALSE, options = list(pageLength = 10, scrollX = TRUE))
  })

  output$periodicity_plot <- renderPlotly({
    per <- analysis$validation$periodicity
    req(!is.null(per), nrow(per) > 0)
    per <- per %>% mutate(
      extra = as.numeric(.data$mean_extra_vs_previous),
      k = as.numeric(.data$n_windows),
      axis = as.character(.data$axis)
    )
    p <- ggplot(per, aes(x = source, y = extra, color = axis, shape = factor(k),
                         text = paste0(source, " K=", k, " ", axis,
                                       "\nextra=", fmt_num(extra),
                                       "\nmode lag=", mode_lag))) +
      geom_hline(yintercept = 0, color = "#95a5a6") +
      geom_point(size = 2.4, position = position_dodge(width = 0.4)) +
      labs(x = NULL, y = "extra vs previous-window", color = "axis", shape = "K") +
      theme_minimal(base_size = 12) +
      theme(axis.text.x = element_text(angle = 40, hjust = 1), panel.grid.minor = element_blank())
    ggplotly(p, tooltip = "text") %>% layout(margin = list(b = 80, t = 24))
  })

  output$generic_table <- DT::renderDT({
    g <- analysis$validation$vs_generic
    req(!is.null(g))
    DT::datatable(g, rownames = FALSE, options = list(pageLength = 8, scrollX = TRUE)) %>%
      DT::formatRound(intersect(c(
        "pearson_vs_typed_change", "spearman_vs_typed_change",
        "mean_previous_window_error", "mean_B_max", "frac_preservation", "frac_typed"
      ), names(g)), 3)
  })

  output$trans_step11_plot <- renderPlot({
    print(step11_strip_plot(step11_strip_data(trans_sel(), states_sel(), selected_window_index())))
  })

  output$trans_step11_caption <- renderUI({
    strip <- step11_strip_data(trans_sel(), states_sel(), selected_window_index())
    if (nrow(strip) == 0) return(NULL)
    sel <- strip[strip$selected %in% TRUE, , drop = FALSE]
    if (nrow(sel) == 0) sel <- strip
    bits <- vapply(seq_len(nrow(sel)), function(i) {
      paste0(
        "<strong>", sel$block[[i]], "</strong> window ", sel$window_index[[i]],
        ": CURRENT MEMBERSHIP (", sel$current_membership_field[[i]], ") ",
        sel$current_membership[[i]],
        "; MEMBERSHIP CHANGE ", sel$membership_change[[i]],
        " (", sel$establishment[[i]], ")"
      )
    }, character(1))
    HTML(paste0("<p class=\"ms-prose mb-0\">", paste(bits, collapse = "<br>"), "</p>"))
  })

  output$trans_step11_table <- DT::renderDT({
    tr <- trans_sel()
    tab <- as_text_columns(step11_table_frame(tr, active_states()))
    highlight_window_dt(
      DT::datatable(
        tab,
        rownames = FALSE,
        filter = "top",
        options = list(pageLength = 8, scrollX = TRUE)
      ),
      selected_window_index()
    )
  })

  output$trans_table <- DT::renderDT({
    show <- trans_sel()
    # Legacy / compatibility diagnostics, including transition_type.
    highlight_window_dt(
      DT::datatable(
        as_text_columns(legacy_transition_table(show)),
        rownames = FALSE,
        filter = "top",
        options = list(pageLength = 8, scrollX = TRUE)
      ),
      selected_window_index()
    )
  })

  structural_frame <- reactive({
    structural_song_frame(analysis)
  })

  output$struct_identity_warning <- renderUI({
    req(input$struct_x, input$struct_y)
    identity_warning_ui(algebraic_identity_note(
      input$struct_x, input$struct_y, analysis$feature_correlations
    ))
  })

  structural_stats <- reactive({
    req(input$struct_x, input$struct_y)
    corpus_association_ignoring_overlay(
      collection_api$analyzer_rows(),
      if (isTRUE(using_upload())) upload_state$song else NULL,
      input$struct_x,
      input$struct_y
    )
  })

  output$struct_n <- renderText(as.character(structural_stats()$n))
  output$struct_r <- renderText(fmt_num(structural_stats()$pearson))
  output$struct_rho <- renderText(fmt_num(structural_stats()$spearman))

  output$struct_blurb <- renderUI({
    s <- structural_stats()
    tagList(
      tags$ul(
        tags$li(sprintf("Scope: active filters. N = %s finite pairs.", s$n)),
        tags$li(HTML(sprintf("Pearson <em>r</em> = %s.", fmt_num(s$pearson)))),
        tags$li(HTML(sprintf("Spearman ρ = %s.", fmt_num(s$spearman))))
      ),
      if (isTRUE(using_upload())) {
        p(
          class = "upload-note mb-0",
          "These N, r, and rho values are the original corpus only. The uploaded MIDI is not included."
        )
      }
    )
  })

  output$struct_overlay_note <- renderUI({
    if (!isTRUE(using_upload())) return(NULL)
    req(input$struct_x, input$struct_y)
    ov <- uploaded_overlay_point(
      upload_state$song,
      input$struct_x,
      input$struct_y,
      upload_point_label(upload_state$display_name)
    )
    if (is.null(ov)) {
      return(p(
        class = "upload-note",
        "The uploaded summary does not have both selected structural fields as finite numbers, so no overlay point is drawn. Corpus N, r, and rho are unchanged."
      ))
    }
    p(
      class = "upload-note",
      "The distinguished point is ", tags$strong(ov$label),
      ". It is excluded from corpus N, Pearson r, and Spearman rho."
    )
  })

  output$uploaded_song_summary <- renderUI({
    if (!isTRUE(using_upload())) return(NULL)
    uploaded_summary_card(
      upload_state$song,
      upload_state$display_name,
      input$struct_x,
      input$struct_y
    )
  })

  output$struct_scatter <- renderPlotly({
    req(input$struct_x, input$struct_y)
    plotted <- tryCatch({
    pts <- structural_points(collection_api$analyzer_rows(), input$struct_x, input$struct_y)
    if (nrow(pts) < 3) return(empty_plot("Not enough finite pairs for this structural pair"))
    bits <- rep("", nrow(pts))
    add_bit <- function(acc, values) {
      values <- as.character(values)
      values[is.na(values)] <- ""
      ifelse(nzchar(acc) & nzchar(values), paste(acc, values, sep = "\n"), paste0(acc, values))
    }
    if ("artist" %in% names(pts)) bits <- add_bit(bits, pts$artist)
    if ("title" %in% names(pts)) bits <- add_bit(bits, pts$title)
    if ("msd_track_id" %in% names(pts)) bits <- add_bit(bits, pts$msd_track_id)
    if ("song_id" %in% names(pts)) bits <- add_bit(bits, pts$song_id)
    pts$hover <- bits
    p <- ggplot(pts, aes(x = x, y = y, text = hover)) +
      geom_point(alpha = 0.45, color = "#0e7c66", size = 1.5) +
      labs(x = input$struct_x, y = input$struct_y) +
      theme_minimal(base_size = 13) +
      theme(panel.grid.minor = element_blank())
    if (isTRUE(using_upload())) {
      ov <- uploaded_overlay_point(
        upload_state$song,
        input$struct_x,
        input$struct_y,
        upload_point_label(upload_state$display_name)
      )
      if (!is.null(ov)) {
        overlay_df <- tibble::tibble(x = ov$x, y = ov$y, hover = ov$label)
        p <- p + geom_point(
          data = overlay_df,
          aes(x = x, y = y, text = hover),
          inherit.aes = FALSE,
          shape = 23,
          size = 5,
          stroke = 1.1,
          color = "#6c3483",
          fill = "#f5b041"
        )
      }
    }
    ggplotly(p, tooltip = "text") %>% layout(margin = list(t = 24))
    }, error = function(e) empty_plot("This comparison could not be drawn."))
  })

  output$overview_verdicts <- renderUI({
    ver <- analysis$validation$verdicts
    if (is.null(ver) || nrow(ver) == 0) return(NULL)
    bslib::layout_column_wrap(
      width = 1 / 4,
      !!!lapply(c("core", "useful", "exploratory", "drop"), function(kind) {
        n <- sum(ver$kind == kind, na.rm = TRUE)
        kpi_card(toupper(kind), as.character(n), "constructs")
      })
    )
  })

  output$verdict_cards <- renderUI({
    ver <- analysis$validation$verdicts
    if (is.null(ver) || nrow(ver) == 0) {
      return(div(class = "caveat", p("No verdicts.csv — using FINDINGS excerpt only.")))
    }
    cards <- lapply(seq_len(nrow(ver)), function(i) {
      row <- ver[i, ]
      bslib::card(
        bslib::card_body(
          span(class = verdict_chip_class(row$kind), row$decision),
          h4(row$construct),
          p(class = "mb-0", row$why)
        )
      )
    })
    bslib::layout_column_wrap(width = 1 / 2, !!!cards)
  })

  output$pitch_seq_table <- DT::renderDT({
    ps <- analysis$validation$pitch_seq
    req(!is.null(ps))
    show <- ps
    if ("row_type" %in% names(show)) {
      show <- dplyr::filter(show, row_type == "score")
    }
    keep <- intersect(
      c(
        "name", "note", "melodic_transposition_symmetry", "melodic_transposition_k",
        "melodic_transposition_confidence", "melodic_inversion_symmetry",
        "melodic_inversion_axis", "melodic_inversion_confidence",
        "pitch_class_transposition_distribution_similarity",
        "pitch_class_inversion_distribution_similarity"
      ),
      names(show)
    )
    DT::datatable(show[, keep, drop = FALSE], rownames = FALSE, options = list(scrollX = TRUE, pageLength = 8))
  })

  output$bg_table <- DT::renderDT({
    bg <- analysis$validation$breaking
    req(!is.null(bg))
    DT::datatable(bg, rownames = FALSE, options = list(pageLength = 8, scrollX = TRUE)) %>%
      DT::formatRound(intersect(c("mean_C", "mean_D", "mean_B", "max_B"), names(bg)), 3)
  })

  output$multimidi_table <- DT::renderDT({
    mm <- analysis$validation$multimidi
    req(!is.null(mm))
    show <- mm
    if ("feature" %in% names(show)) {
      show <- dplyr::filter(show, is.na(feature) | feature != "_stratum_size")
    }
    DT::datatable(show, rownames = FALSE, options = list(pageLength = 12, scrollX = TRUE)) %>%
      DT::formatRound(intersect(c("icc", "within_var", "between_var", "median_abs_diff"), names(show)), 3)
  })
}

shiny_app <- shinyApp(ui, server)
shiny_app
