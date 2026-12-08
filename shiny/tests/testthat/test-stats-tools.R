test_that("statistical tools match base R and do not fill in missing values", {
  collapsed <- one_row_per_midi_hash(
    tibble::tibble(
      midi_md5 = c("a", "a", "b", NA_character_),
      score = c(1, 9, 2, 3)
    ),
    TRUE
  )
  expect_equal(collapsed$n_before, 4L)
  expect_equal(collapsed$n_after, 3L)
  expect_equal(collapsed$rows$score, c(1, 2, 3))

  x <- c(1, 2, 3, 4, 5, 6, 8)
  y <- c(2, 1, 4, 3, 7, 8, 9)
  got <- correlation_with_ci(x, y)
  pear <- stats::cor.test(x, y, method = "pearson")
  spear <- stats::cor.test(x, y, method = "spearman", exact = FALSE)
  expect_equal(got$n_used, 7L)
  expect_equal(got$n_dropped, 0L)
  expect_equal(got$pearson, unname(pear$estimate))
  expect_equal(got$pearson_low, unname(pear$conf.int[[1]]))
  expect_equal(got$pearson_high, unname(pear$conf.int[[2]]))
  expect_equal(got$pearson_p, unname(pear$p.value))
  expect_equal(got$spearman, unname(spear$estimate))
  expect_equal(got$spearman_p, unname(spear$p.value))
  rho <- max(min(unname(spear$estimate), 1 - 1e-8), -1 + 1e-8)
  z <- atanh(rho)
  se <- 1 / sqrt(7 - 3)
  band <- tanh(z + c(-1, 1) * stats::qnorm(0.975) * se)
  expect_equal(got$spearman_low, unname(band[[1]]))
  expect_equal(got$spearman_high, unname(band[[2]]))

  missing <- correlation_with_ci(c(1, 2, NA, 4), c(1, 2, 0, 4))
  expect_equal(missing$n_used, 3L)
  expect_equal(missing$n_dropped, 1L)
  expect_equal(missing$pearson, unname(stats::cor.test(c(1, 2, 4), c(1, 2, 4))$estimate))

  values <- c(1, 2, 3, 10, 11, 12)
  groups <- c("A", "A", "A", "B", "B", "B")
  two <- two_group_tests(values, groups, "A", "B")
  gf <- factor(groups, levels = c("A", "B"))
  tt <- stats::t.test(values ~ gf)
  wx <- stats::wilcox.test(values ~ gf, exact = FALSE, conf.int = TRUE)
  expect_equal(two$n_used, 6L)
  expect_equal(two$welch_diff, unname(tt$estimate[[1]] - tt$estimate[[2]]))
  expect_equal(two$welch_low, unname(tt$conf.int[[1]]))
  expect_equal(two$welch_high, unname(tt$conf.int[[2]]))
  expect_equal(two$welch_p, unname(tt$p.value))
  expect_equal(two$wilcox_diff, unname(wx$estimate))
  expect_equal(two$wilcox_low, unname(wx$conf.int[[1]]))
  expect_equal(two$wilcox_p, unname(wx$p.value))

  xv <- c(values, 20, 21)
  gv <- c(groups, "C", "C")
  multi <- multi_group_tests(xv, gv, min_n = 1)
  gfm <- factor(gv)
  kw <- stats::kruskal.test(xv ~ gfm)
  an <- stats::oneway.test(xv ~ gfm, var.equal = TRUE)
  expect_equal(multi$kw_statistic, unname(kw$statistic))
  expect_equal(multi$kw_p, unname(kw$p.value))
  expect_equal(multi$anova_f, unname(an$statistic))
  expect_equal(multi$anova_p, unname(an$p.value))
  pw <- stats::pairwise.wilcox.test(xv, gfm, p.adjust.method = "holm", exact = FALSE)
  expect_equal(
    multi$pairwise$p_holm[multi$pairwise$group_a == "A" & multi$pairwise$group_b == "B"],
    unname(pw$p.value["B", "A"])
  )

  fit_df <- tibble::tibble(y = c(1, 2, 3, 4, 6, NA), x = c(1, 1, 2, 2, 3, 4), z = c(0, 1, 0, 1, 1, 0))
  got_lm <- linear_model_fit(fit_df, "y", c("x", "z"))
  fit <- stats::lm(y ~ x + z, data = fit_df[1:5, ])
  expect_equal(got_lm$n_used, 5L)
  expect_equal(got_lm$n_dropped, 1L)
  expect_equal(got_lm$r_squared, unname(summary(fit)$r.squared))
  expect_equal(unname(got_lm$coefficients$estimate), unname(stats::coef(fit)))
  expect_equal(unname(got_lm$residuals), unname(stats::residuals(fit)))
  expect_equal(unname(got_lm$coefficients$conf_low), unname(stats::confint(fit)[, 1]))

  set.seed(1)
  boot <- bootstrap_difference(values, groups, "A", "B", "median", 80)
  set.seed(1)
  a <- values[groups == "A"]
  b <- values[groups == "B"]
  manual <- replicate(80, stats::median(sample(a, replace = TRUE)) - stats::median(sample(b, replace = TRUE)))
  expect_equal(boot$estimate, stats::median(a) - stats::median(b))
  expect_equal(boot$conf_low, unname(stats::quantile(manual, 0.025, names = FALSE)))
  expect_equal(boot$conf_high, unname(stats::quantile(manual, 0.975, names = FALSE)))

  set.seed(2)
  perm <- permutation_difference(values, groups, "A", "B", 80)
  set.seed(2)
  pooled <- c(a, b)
  draws <- replicate(80, {
    shuffled <- sample(pooled)
    mean(shuffled[seq_len(3)]) - mean(shuffled[-seq_len(3)])
  })
  observed <- mean(a) - mean(b)
  expect_equal(perm$estimate, observed)
  expect_equal(perm$p_value, (sum(abs(draws) >= abs(observed)) + 1) / 81)

  pca_df <- tibble::tibble(a = c(1, 2, 3, 4, 5), b = c(1, 1, 2, 3, 5), c = c(5, 4, 3, 2, 1))
  got_pc <- pca_explore(pca_df, c("a", "b", "c"), TRUE)
  pc <- stats::prcomp(as.data.frame(pca_df), center = TRUE, scale. = TRUE)
  expect_equal(got_pc$n_used, 5L)
  expect_equal(got_pc$n_dropped, 0L)
  expect_equal(got_pc$variance, unname(pc$sdev^2 / sum(pc$sdev^2)))

  chi <- chi_square_symmetry(c(1, 2, 3, 8, 9, 10, NA), c("Rock", "Rock", "Rock", "Pop", "Pop", "Pop", "Pop"))
  finite <- c(1, 2, 3, 8, 9, 10)
  band <- ifelse(finite >= stats::median(finite), "high", "low")
  tab <- table(Group = c("Rock", "Rock", "Rock", "Pop", "Pop", "Pop"), Band = band)
  base <- stats::chisq.test(tab, correct = FALSE)
  expect_equal(chi$n_used, 6L)
  expect_equal(chi$n_dropped, 1L)
  expect_equal(chi$statistic, unname(base$statistic))
  expect_equal(chi$p_value, unname(base$p.value))
})

test_that("regression diagnostics render and the engine reason is the last traceback line", {
  fit <- linear_model_fit(
    tibble::tibble(y = 1:20, play_count = 1:20, log_play_count = log10(1:20)),
    "y",
    c("log_play_count", "play_count")
  )
  expect_equal(fit$formula, "y ~ log10(play_count) + play_count")
  qq <- plotly::plotly_build(qq_plot(fit))
  resid <- plotly::plotly_build(residual_plot(fit))
  point_count <- function(built) {
    traces <- if (is.list(built) && !is.null(built$x) && !is.null(built$x$data)) {
      built$x$data
    } else {
      fig <- jsonlite::fromJSON(paste(as.character(built), collapse = "\n"), simplifyDataFrame = FALSE)
      if (!is.null(fig$data)) fig$data else fig$x$data
    }
    sum(lengths(lapply(traces, function(tr) tr$x)))
  }
  expect_gte(point_count(qq), 2)
  expect_gte(point_count(resid), 2)

  lines <- c(
    "Traceback (most recent call last):",
    "  File \"midi_symmetry/__init__.py\", line 3, in <module>",
    "ModuleNotFoundError: No module named 'mido'"
  )
  expect_equal(python_exception_line(lines), "ModuleNotFoundError: No module named 'mido'")
  expect_false(grepl("line 3", python_exception_line(lines), fixed = TRUE))
  expect_false(grepl("Traceback", engine_unavailable_message(python_exception_line(lines)), fixed = TRUE))

  testServer(server, {
    session$setInputs(
      data_source = "builtin",
      cmp_dataset = "reference",
      cmp_preset = "adjusted",
      cmp_measurement = "pitch_transpositional_symmetry",
      adjust_x = "log_play_count",
      adjust_z = "song_hotttnesss",
      cmp_query = ""
    )
    session$flushReact()
    session$flushReact()
    html <- paste(as.character(output$stats_block), collapse = "\n")
    expect_match(html, "pitch_transpositional_symmetry ~ log10(play_count) + song_hotttnesss", fixed = TRUE)
    qq_out <- output$stats_plot_extra
    expect_false(grepl("This plot could not be drawn", paste(as.character(qq_out), collapse = "\n"), fixed = TRUE))
    expect_gte(point_count(qq_out), 100)
    expect_gte(point_count(output$stats_plot), 100)

    session$setInputs(cmp_preset = "association", assoc_outcome = "log_play")
    session$flushReact()
    session$flushReact()
    expect_gte(point_count(output$stats_plot), 900)
    assoc_html <- paste(as.character(output$stats_block), collapse = "\n")
    expect_match(assoc_html, "n used = 951", fixed = TRUE)

    session$setInputs(cmp_genre = "Rock", cmp_has_listening = TRUE, cmp_has_hotttnesss = FALSE)
    session$flushReact()
    session$flushReact()
    session$setInputs(cmp_preset = "adjusted", adjust_x = "play_count", adjust_z = "")
    session$flushReact()
    session$flushReact()
    rock_qq <- output$stats_plot_extra
    expect_false(grepl("This plot could not be drawn", paste(as.character(rock_qq), collapse = "\n"), fixed = TRUE))
    expect_gte(point_count(rock_qq), 100)
    rock_html <- paste(as.character(output$stats_block), collapse = "\n")
    expect_match(rock_html, "pitch_transpositional_symmetry ~ play_count", fixed = TRUE)
    expect_match(rock_html, "n used = 168", fixed = TRUE)

    session$setInputs(cmp_preset = "tagtraum")
    session$flushReact()
    session$flushReact()
    genre_html <- paste(as.character(output$preset_tagtraum), collapse = "\n")
    expect_match(genre_html, "tagtraum-summary", fixed = TRUE)
    expect_match(genre_html, "Median", fixed = TRUE)
    expect_match(genre_html, "Rock (n=168)", fixed = TRUE)

    session$setInputs(cmp_preset = "transcriptions")
    session$flushReact()
    session$flushReact()
    paired <- paste(as.character(output$paired_summary), collapse = "\n")
    expect_match(paired, "Pairs used:", fixed = TRUE)
    expect_match(paired, "Pairs unavailable:", fixed = TRUE)
    expect_match(paired, "Mean difference for this measurement:", fixed = TRUE)
    expect_match(paired, "Median difference for this measurement:", fixed = TRUE)
  })
})
