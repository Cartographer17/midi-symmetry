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

ui <- page_navbar(
  title = "midi-symmetry",
  theme = theme,
  header = tags$head(
    tags$link(rel = "stylesheet", type = "text/css", href = "custom.css")
  ),
  fillable = FALSE,
  nav_panel("The data", data_tab_ui(analysis)),
  nav_panel("Algorithms", algorithms_tab_ui()),
  nav_panel("The 15 scores", scores_tab_ui()),
  nav_panel("Windows", context_tab_ui(analysis)),
  nav_panel(
    "Analysis",
    layout_sidebar(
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
          "Primary inference is track-level: sibling MIDI files that match the same MSD id are averaged so they are not treated as independent songs."
        )
      ),
      analysis_tab_ui()
    )
  ),
  nav_panel("Studies A–I", studies_tab_ui(analysis)),
  nav_spacer(),
  nav_item(tags$a(
    href = "https://github.com/Cartographer17/midi-symmetry",
    target = "_blank",
    "GitHub"
  ))
)

server <- function(input, output, session) {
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
      p <- ggplot() +
        annotate("text", x = 0.5, y = 0.5, label = "No paired points for this field") +
        theme_void()
      return(ggplotly(p))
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
      filter = "top",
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

  output$window_table <- DT::renderDT({
    req(analysis$windows)
    show <- analysis$windows
    keep <- intersect(
      c(
        "msd_track_id", "midi_md5", "window_index", "start_time", "end_time",
        "rhythm_symmetry", "pitch_symmetry", "established_pattern_confidence",
        "contextual_breaking", "rhythm_contextual_breaking", "pitch_contextual_breaking"
      ),
      names(show)
    )
    DT::datatable(show[, keep, drop = FALSE], rownames = FALSE, filter = "top",
                  options = list(pageLength = 12, scrollX = TRUE))
  })

  output$study_A <- DT::renderDT({
    req(analysis$studies$A)
    DT::datatable(analysis$studies$A, rownames = FALSE, options = list(pageLength = 12, scrollX = TRUE))
  })
  output$study_B <- DT::renderDT({
    req(analysis$studies$B)
    DT::datatable(analysis$studies$B, rownames = FALSE, filter = "top", options = list(pageLength = 10, scrollX = TRUE))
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
}

shinyApp(ui, server)
