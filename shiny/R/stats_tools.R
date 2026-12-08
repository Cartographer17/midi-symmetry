# Question-led statistical tools for the Analyzer kit.
# These functions call base R and do not impute missing scores as zero.

STATS_HONESTY <- paste(
  "Missing values are dropped. They are not filled in as zero.",
  "Rows that share a MIDI hash are not independent observations.",
  "These are associations. They are not a cause and not a preference.",
  "Genre, popularity, and listening comparisons are exploratory."
)

QUESTION_BRIEFS <- list(
  tagtraum = list(
    answers = "How the selected structural score is distributed across Tagtraum genres in the active filters.",
    when = "Use it on the reference corpus, when genre is the grouping you care about.",
    assumptions = "A missing genre or a missing score is left out. Groups smaller than the stated minimum stay off the boxes. One row per MIDI hash is optional because repeated hashes are not independent.",
    read = "Read the boxes, the group counts, the medians, and the spread. Kruskal-Wallis, one-way ANOVA, and pairwise Wilcoxon tests with Holm adjustment describe the same rows.",
    limits = "This is an exploratory description of the matched rows. It is not a cause and not a preference."
  ),
  association = list(
    answers = "Whether the selected structural score moves with historical listening or popularity.",
    when = "Use it when the active rows carry Taste Profile play counts or MSD song_hotttnesss.",
    assumptions = "Missing listening or popularity stays missing. A log10 scale uses positive play counts only. One row per MIDI hash is optional.",
    read = "Read the scatter and the Pearson and Spearman summaries, each with a confidence interval and the number used.",
    limits = "Play count and hotttnesss are historical proxies. They are not preference and not a cause."
  ),
  transcriptions = list(
    answers = "Where two transcriptions of the same recording differ on the selected measurement.",
    when = "Use it when the active dataset has more than one method for the same recording.",
    assumptions = "A recording with one method is listed and is not given a zero difference. Window numbers are not treated as the same moment.",
    read = "Read the per-recording difference. A paired summary is reported only when at least two finite differences exist.",
    limits = "Disagreement is disagreement. It is not a ground-truth error. The reference corpus has one MIDI per track assignment, so it usually has no paired transcriptions."
  ),
  relationships = list(
    answers = "Which structural measures vary together in the active filters.",
    when = "Use it to look at a pair, then at the correlation matrix and a principal-component view of several measures.",
    assumptions = "A row missing any measure used in the principal components is left out of that view. The matrix reports how many rows had each pair. Scaling is optional and is on by default.",
    read = "Read the scatter for the two selected measures, then the correlations, the loadings, the share of variance, and the scree.",
    limits = "Principal components are an exploratory view of these columns. They are not a cause."
  ),
  adjusted = list(
    answers = "How a relationship looks after accounting for one or two other variables.",
    when = "Use it when you want a linear summary of the selected score against other recorded columns.",
    assumptions = "Rows missing the outcome or a predictor are dropped. An optional log10 transform applies only to positive play counts.",
    read = "Read the number used, the coefficients and their intervals, R-squared, and the residual and quantile-quantile diagnostics.",
    limits = "A linear fit is a summary of these rows. It is not a cause and not a preference."
  ),
  tools = list(
    answers = "A single statistical tool on the same filtered songs as the chart.",
    when = "Use it for a two-group comparison, a multi-group comparison, a correlation, a linear fit, a bootstrap interval, a permutation test, principal components, a chi-square table, or a descriptive summary.",
    assumptions = "Missing values are dropped. One row per MIDI hash is optional and is labeled when it is on.",
    read = "Read n used, n dropped, and the base-R summary for the tool you chose. The export is that summary.",
    limits = "The tools describe the active rows. They do not establish cause or preference."
  )
)

question_brief_ui <- function(preset) {
  brief <- QUESTION_BRIEFS[[preset %||% ""]]
  if (is.null(brief)) return(NULL)
  tags$div(
    id = "question-brief",
    class = "upload-note",
    p(tags$strong("What it answers. "), brief$answers),
    p(tags$strong("When to use it. "), brief$when),
    p(tags$strong("Assumptions. "), brief$assumptions),
    p(tags$strong("How to read the output. "), brief$read),
    p(tags$strong("Limits. "), brief$limits)
  )
}

one_row_per_midi_hash <- function(df, enabled = FALSE) {
  n_before <- if (is.null(df) || !is.data.frame(df)) 0L else nrow(df)
  if (!isTRUE(enabled) || n_before == 0L || !"midi_md5" %in% names(df)) {
    return(list(rows = df, n_before = n_before, n_after = n_before, n_collapsed = 0L, applied = FALSE))
  }
  key <- as.character(df$midi_md5)
  missing <- is.na(key) | !nzchar(key)
  keep <- missing | !duplicated(key)
  rows <- df[keep, , drop = FALSE]
  list(
    rows = rows,
    n_before = n_before,
    n_after = nrow(rows),
    n_collapsed = n_before - nrow(rows),
    applied = TRUE
  )
}

hash_note <- function(collapsed) {
  if (!isTRUE(collapsed$applied) || collapsed$n_collapsed < 1) {
    return("Each row is one track assignment. Repeated MIDI hashes are not independent. Turn on one row per MIDI hash to keep the first row of each hash.")
  }
  sprintf(
    "One row per MIDI hash is on. %d extra rows that shared a hash were set aside. %d rows remain.",
    collapsed$n_collapsed, collapsed$n_after
  )
}

finite_pair <- function(x, y) {
  x <- suppressWarnings(as.numeric(x))
  y <- suppressWarnings(as.numeric(y))
  ok <- is.finite(x) & is.finite(y)
  list(x = x[ok], y = y[ok], n_used = sum(ok), n_dropped = length(ok) - sum(ok))
}

correlation_with_ci <- function(x, y, conf.level = 0.95) {
  pair <- finite_pair(x, y)
  empty <- list(
    ok = FALSE, n_used = pair$n_used, n_dropped = pair$n_dropped,
    pearson = NA_real_, pearson_low = NA_real_, pearson_high = NA_real_, pearson_p = NA_real_,
    spearman = NA_real_, spearman_low = NA_real_, spearman_high = NA_real_, spearman_p = NA_real_,
    reason = "Fewer than three finite pairs."
  )
  if (pair$n_used < 3) return(empty)
  pear <- stats::cor.test(pair$x, pair$y, method = "pearson", conf.level = conf.level)
  spear <- stats::cor.test(pair$x, pair$y, method = "spearman", exact = FALSE)
  rho <- unname(spear$estimate)
  rho <- max(min(rho, 1 - 1e-8), -1 + 1e-8)
  z <- atanh(rho)
  se <- 1 / sqrt(pair$n_used - 3)
  zcrit <- stats::qnorm(1 - (1 - conf.level) / 2)
  band <- tanh(z + c(-1, 1) * zcrit * se)
  list(
    ok = TRUE,
    n_used = pair$n_used,
    n_dropped = pair$n_dropped,
    pearson = unname(pear$estimate),
    pearson_low = unname(pear$conf.int[[1]]),
    pearson_high = unname(pear$conf.int[[2]]),
    pearson_p = unname(pear$p.value),
    spearman = unname(spear$estimate),
    spearman_low = unname(band[[1]]),
    spearman_high = unname(band[[2]]),
    spearman_p = unname(spear$p.value),
    reason = NULL
  )
}

two_group_frame <- function(values, groups, group_a = NULL, group_b = NULL) {
  values <- suppressWarnings(as.numeric(values))
  groups <- as.character(groups)
  ok <- is.finite(values) & !is.na(groups) & nzchar(groups)
  if (!is.null(group_a) && !is.null(group_b) && nzchar(group_a) && nzchar(group_b)) {
    ok <- ok & groups %in% c(group_a, group_b)
    levels <- c(group_a, group_b)
  } else {
    levels <- unique(groups[ok])
  }
  list(
    values = values[ok],
    groups = groups[ok],
    levels = levels,
    n_used = sum(ok),
    n_dropped = length(values) - sum(ok)
  )
}

two_group_tests <- function(values, groups, group_a = NULL, group_b = NULL) {
  frame <- two_group_frame(values, groups, group_a, group_b)
  fail <- function(reason) {
    list(ok = FALSE, reason = reason, n_used = frame$n_used, n_dropped = frame$n_dropped)
  }
  if (length(unique(frame$groups)) != 2) return(fail("Exactly two groups with finite scores are required."))
  gf <- factor(frame$groups, levels = frame$levels)
  tt <- stats::t.test(frame$values ~ gf)
  wx <- stats::wilcox.test(frame$values ~ gf, exact = FALSE, conf.int = TRUE)
  means <- tapply(frame$values, gf, mean)
  sds <- tapply(frame$values, gf, stats::sd)
  ns <- tapply(frame$values, gf, length)
  pooled <- sqrt(((ns[[1]] - 1) * sds[[1]]^2 + (ns[[2]] - 1) * sds[[2]]^2) / (sum(ns) - 2))
  d <- unname((means[[1]] - means[[2]]) / pooled)
  list(
    ok = TRUE,
    reason = NULL,
    n_used = frame$n_used,
    n_dropped = frame$n_dropped,
    group_a = frame$levels[[1]],
    group_b = frame$levels[[2]],
    n_a = unname(ns[[1]]),
    n_b = unname(ns[[2]]),
    welch_diff = unname(tt$estimate[[1]] - tt$estimate[[2]]),
    welch_low = unname(tt$conf.int[[1]]),
    welch_high = unname(tt$conf.int[[2]]),
    welch_p = unname(tt$p.value),
    wilcox_diff = unname(wx$estimate),
    wilcox_low = unname(wx$conf.int[[1]]),
    wilcox_high = unname(wx$conf.int[[2]]),
    wilcox_p = unname(wx$p.value),
    cohens_d = d
  )
}

multi_group_tests <- function(values, groups, min_n = 1L) {
  values <- suppressWarnings(as.numeric(values))
  groups <- as.character(groups)
  ok <- is.finite(values) & !is.na(groups) & nzchar(groups)
  n_dropped <- length(values) - sum(ok)
  counts <- table(groups[ok])
  keep <- names(counts)[counts >= min_n]
  ok_g <- groups[ok] %in% keep
  x <- values[ok][ok_g]
  g <- groups[ok][ok_g]
  n_dropped <- n_dropped + sum(!ok_g)
  if (length(unique(g)) < 2) {
    return(list(ok = FALSE, reason = "At least two groups with finite scores are required.", n_used = length(x), n_dropped = n_dropped))
  }
  gf <- factor(g)
  kw <- stats::kruskal.test(x ~ gf)
  anova <- stats::oneway.test(x ~ gf, var.equal = TRUE)
  pw <- stats::pairwise.wilcox.test(x, gf, p.adjust.method = "holm", exact = FALSE)
  mat <- pw$p.value
  pairs <- list()
  if (!is.null(mat)) {
    for (i in seq_len(nrow(mat))) {
      for (j in seq_len(ncol(mat))) {
        val <- mat[i, j]
        if (is.na(val)) next
        pairs[[length(pairs) + 1L]] <- tibble::tibble(
          group_a = colnames(mat)[[j]],
          group_b = rownames(mat)[[i]],
          p_holm = unname(val)
        )
      }
    }
  }
  h <- unname(kw$statistic)
  k <- nlevels(gf)
  eps <- (h - k + 1) / (length(x) - k)
  list(
    ok = TRUE,
    reason = NULL,
    n_used = length(x),
    n_dropped = n_dropped,
    n_groups = k,
    kw_statistic = h,
    kw_p = unname(kw$p.value),
    anova_f = unname(anova$statistic),
    anova_p = unname(anova$p.value),
    epsilon_squared = unname(eps),
    pairwise = if (length(pairs)) dplyr::bind_rows(pairs) else tibble::tibble()
  )
}

linear_model_fit <- function(df, outcome, predictors, log_predictors = character()) {
  predictors <- unique(predictors[nzchar(predictors %||% "")])
  if (!length(predictors) || !nzchar(outcome %||% "") || !outcome %in% names(df)) {
    return(list(ok = FALSE, reason = "Choose an outcome and at least one predictor that exist on this dataset.", n_used = 0L, n_dropped = nrow(df)))
  }
  work <- df
  n_before <- nrow(work)
  if ("year" %in% names(work)) {
    year <- suppressWarnings(as.numeric(work$year))
    work$year <- ifelse(is.finite(year) & year > 0, year, NA_real_)
  }
  for (col in intersect(log_predictors, predictors)) {
    vals <- suppressWarnings(as.numeric(work[[col]]))
    logged <- ifelse(is.finite(vals) & vals > 0, log10(vals), NA_real_)
    work[[col]] <- logged
  }
  keep_cols <- c(outcome, predictors)
  prepared <- work
  ok <- rep(TRUE, nrow(prepared))
  for (col in keep_cols) {
    if (!col %in% names(prepared)) {
      return(list(ok = FALSE, reason = paste("Missing column:", col), n_used = 0L, n_dropped = n_before))
    }
    vals <- suppressWarnings(as.numeric(prepared[[col]]))
    prepared[[col]] <- vals
    ok <- ok & is.finite(vals)
  }
  used <- prepared[ok, keep_cols, drop = FALSE]
  if (nrow(used) < length(predictors) + 2L) {
    return(list(
      ok = FALSE,
      reason = "Not enough finite rows for this linear fit.",
      n_used = nrow(used),
      n_dropped = n_before - nrow(used)
    ))
  }
  fit <- stats::lm(stats::reformulate(predictors, response = outcome), data = used)
  sm <- summary(fit)
  ci <- tryCatch(stats::confint(fit), error = function(e) NULL)
  if (is.null(ci)) {
    ci <- cbind(rep(NA_real_, nrow(sm$coefficients)), rep(NA_real_, nrow(sm$coefficients)))
    rownames(ci) <- rownames(sm$coefficients)
  }
  coefs <- sm$coefficients
  table <- tibble::tibble(
    term = rownames(coefs),
    estimate = coefs[, "Estimate"],
    std_error = coefs[, "Std. Error"],
    conf_low = ci[, 1],
    conf_high = ci[, 2],
    p_value = coefs[, "Pr(>|t|)"]
  )
  list(
    ok = TRUE,
    reason = NULL,
    n_used = nrow(used),
    n_dropped = n_before - nrow(used),
    r_squared = unname(sm$r.squared),
    adj_r_squared = unname(sm$adj.r.squared),
    formula = fitted_formula_text(outcome, predictors, log_predictors),
    coefficients = table,
    fitted = unname(stats::fitted(fit)),
    residuals = unname(stats::residuals(fit)),
    outcome = outcome,
    predictors = predictors
  )
}

fitted_formula_text <- function(outcome, predictors, log_predictors = character()) {
  terms <- vapply(predictors, function(name) {
    if (identical(name, "log_play_count") || name %in% log_predictors) {
      if (identical(name, "log_play_count") || identical(name, "play_count")) return("log10(play_count)")
      return(paste0("log10(", name, ")"))
    }
    name
  }, character(1))
  paste(outcome, "~", paste(terms, collapse = " + "))
}

bootstrap_difference <- function(values, groups, group_a, group_b, statistic = c("median", "mean"), R = 2000L) {
  statistic <- match.arg(statistic)
  frame <- two_group_frame(values, groups, group_a, group_b)
  a <- frame$values[frame$groups == group_a]
  b <- frame$values[frame$groups == group_b]
  fun <- if (identical(statistic, "median")) stats::median else mean
  if (length(a) < 2 || length(b) < 2) {
    return(list(ok = FALSE, reason = "Each group needs at least two finite scores.", n_used = frame$n_used, n_dropped = frame$n_dropped))
  }
  estimate <- fun(a) - fun(b)
  R <- as.integer(R)
  diffs <- numeric(R)
  for (i in seq_len(R)) {
    diffs[[i]] <- fun(sample(a, replace = TRUE)) - fun(sample(b, replace = TRUE))
  }
  band <- stats::quantile(diffs, c(0.025, 0.975), names = FALSE)
  list(
    ok = TRUE,
    reason = NULL,
    statistic = statistic,
    estimate = estimate,
    conf_low = unname(band[[1]]),
    conf_high = unname(band[[2]]),
    R = R,
    n_used = frame$n_used,
    n_dropped = frame$n_dropped,
    n_a = length(a),
    n_b = length(b)
  )
}

permutation_difference <- function(values, groups, group_a, group_b, R = 2000L) {
  frame <- two_group_frame(values, groups, group_a, group_b)
  a <- frame$values[frame$groups == group_a]
  b <- frame$values[frame$groups == group_b]
  if (length(a) < 2 || length(b) < 2) {
    return(list(ok = FALSE, reason = "Each group needs at least two finite scores.", n_used = frame$n_used, n_dropped = frame$n_dropped))
  }
  observed <- mean(a) - mean(b)
  pooled <- c(a, b)
  n_a <- length(a)
  R <- as.integer(R)
  draws <- numeric(R)
  for (i in seq_len(R)) {
    shuffled <- sample(pooled)
    draws[[i]] <- mean(shuffled[seq_len(n_a)]) - mean(shuffled[-seq_len(n_a)])
  }
  p <- (sum(abs(draws) >= abs(observed)) + 1) / (R + 1)
  list(
    ok = TRUE,
    reason = NULL,
    estimate = observed,
    p_value = p,
    R = R,
    n_used = frame$n_used,
    n_dropped = frame$n_dropped,
    n_a = n_a,
    n_b = length(b)
  )
}

pca_explore <- function(df, columns, scale = TRUE) {
  columns <- unique(columns[columns %in% names(df)])
  if (length(columns) < 2) {
    return(list(ok = FALSE, reason = "Choose at least two measurements.", n_used = 0L, n_dropped = if (is.null(df)) 0L else nrow(df)))
  }
  mat <- as.data.frame(lapply(df[columns], function(col) suppressWarnings(as.numeric(col))), check.names = FALSE)
  ok <- stats::complete.cases(mat)
  used <- mat[ok, , drop = FALSE]
  keep <- vapply(used, function(col) length(unique(col[is.finite(col)])) >= 2, logical(1))
  used <- used[, keep, drop = FALSE]
  if (ncol(used) < 2 || nrow(used) < 3) {
    return(list(ok = FALSE, reason = "Not enough complete rows for principal components.", n_used = nrow(used), n_dropped = nrow(df) - sum(ok)))
  }
  pc <- stats::prcomp(used, center = TRUE, scale. = isTRUE(scale))
  variance <- pc$sdev^2
  share <- variance / sum(variance)
  loadings <- as.data.frame(pc$rotation, check.names = FALSE)
  loadings$measurement <- rownames(pc$rotation)
  scores <- as.data.frame(pc$x[, seq_len(min(2, ncol(pc$x))), drop = FALSE])
  list(
    ok = TRUE,
    reason = NULL,
    n_used = nrow(used),
    n_dropped = nrow(df) - nrow(used),
    scaled = isTRUE(scale),
    variance = unname(share),
    loadings = loadings,
    scores = scores,
    columns = colnames(used)
  )
}

correlation_matrix_table <- function(df, columns) {
  columns <- unique(columns[columns %in% names(df)])
  if (length(columns) < 2) {
    return(list(ok = FALSE, reason = "Choose at least two measurements.", pairs = tibble::tibble(), n_used = 0L, n_dropped = nrow(df)))
  }
  rows <- list()
  for (i in seq_along(columns)) {
    for (j in seq_along(columns)) {
      if (j <= i) next
      assoc <- correlation_with_ci(df[[columns[[i]]]], df[[columns[[j]]]])
      rows[[length(rows) + 1L]] <- tibble::tibble(
        x = columns[[i]],
        y = columns[[j]],
        n_used = assoc$n_used,
        n_dropped = assoc$n_dropped,
        pearson = assoc$pearson,
        pearson_low = assoc$pearson_low,
        pearson_high = assoc$pearson_high,
        spearman = assoc$spearman,
        spearman_low = assoc$spearman_low,
        spearman_high = assoc$spearman_high
      )
    }
  }
  list(ok = TRUE, reason = NULL, pairs = dplyr::bind_rows(rows), n_used = NA_integer_, n_dropped = NA_integer_)
}

chi_square_symmetry <- function(values, groups) {
  values <- suppressWarnings(as.numeric(values))
  groups <- as.character(groups)
  ok <- is.finite(values) & !is.na(groups) & nzchar(groups)
  if (sum(ok) < 4 || length(unique(groups[ok])) < 2) {
    return(list(ok = FALSE, reason = "Chi-square needs two categories and enough finite scores.", n_used = sum(ok), n_dropped = length(values) - sum(ok)))
  }
  med <- stats::median(values[ok])
  band <- ifelse(values[ok] >= med, "high", "low")
  tab <- table(Group = groups[ok], Band = band)
  if (nrow(tab) < 2 || ncol(tab) < 2) {
    return(list(ok = FALSE, reason = "The median split did not produce two bands.", n_used = sum(ok), n_dropped = length(values) - sum(ok), median = med))
  }
  test <- stats::chisq.test(tab, correct = FALSE)
  list(
    ok = TRUE,
    reason = NULL,
    n_used = sum(ok),
    n_dropped = length(values) - sum(ok),
    median = med,
    statistic = unname(test$statistic),
    p_value = unname(test$p.value),
    df = unname(test$parameter),
    table = as.data.frame(tab)
  )
}

descriptive_summary <- function(df, columns) {
  columns <- unique(columns[columns %in% names(df)])
  if (!length(columns)) {
    return(list(ok = FALSE, reason = "No measurements were selected.", table = tibble::tibble(), n_used = 0L, n_dropped = 0L))
  }
  rows <- lapply(columns, function(col) {
    vals <- suppressWarnings(as.numeric(df[[col]]))
    finite <- vals[is.finite(vals)]
    tibble::tibble(
      measurement = col,
      n_used = length(finite),
      n_dropped = sum(!is.finite(vals)),
      median = if (length(finite)) stats::median(finite) else NA_real_,
      iqr = if (length(finite) >= 2) stats::IQR(finite) else NA_real_,
      mean = if (length(finite)) mean(finite) else NA_real_,
      sd = if (length(finite) >= 2) stats::sd(finite) else NA_real_
    )
  })
  table <- dplyr::bind_rows(rows)
  list(ok = TRUE, reason = NULL, table = table, n_used = sum(table$n_used), n_dropped = sum(table$n_dropped))
}

joint_structure <- function(df, preferred = character(), scale = TRUE) {
  cols <- structural_numeric_columns(df)
  cols <- unique(c(preferred[preferred %in% cols], cols))
  cols <- head(cols, 8)
  list(
    correlations = correlation_matrix_table(df, cols),
    pca = pca_explore(df, cols, scale = isTRUE(scale)),
    columns = cols
  )
}

cohort_preset <- function(df, question) {
  ids <- preset_ids(df)
  list(
    ok = !is.null(df) && nrow(df) > 0,
    message = if (is.null(df) || !nrow(df)) "No rows are in the active filters." else NULL,
    question = question,
    guidance = "The chart, the summary, and the export use this filtered cohort. Missing values are dropped from the calculation and are not filled in as zero.",
    rows = if (is.null(df)) tibble::tibble() else df,
    plot_ids = ids,
    table_ids = ids,
    download_ids = ids
  )
}

association_outcome_label <- function(outcome) {
  switch(
    outcome %||% "log_play",
    log_play = "log10 play count",
    play_count = "play count",
    hotttnesss = "song_hotttnesss",
    listeners = "listener count",
    "listening or popularity"
  )
}

with_scatter <- function(result, x, y, x_label, y_label) {
  result$scatter_x <- x
  result$scatter_y <- y
  result$scatter_x_label <- x_label
  result$scatter_y_label <- y_label
  result
}

association_vectors <- function(df, measurement, outcome = "log_play") {
  score <- if (!is.null(df) && measurement %in% names(df)) suppressWarnings(as.numeric(df[[measurement]])) else numeric()
  plays <- if (!is.null(df) && "play_count" %in% names(df)) suppressWarnings(as.numeric(df$play_count)) else rep(NA_real_, length(score))
  y <- switch(
    outcome %||% "log_play",
    play_count = plays,
    hotttnesss = if (!is.null(df) && "song_hotttnesss" %in% names(df)) suppressWarnings(as.numeric(df$song_hotttnesss)) else rep(NA_real_, length(score)),
    listeners = if (!is.null(df) && "n_listeners" %in% names(df)) suppressWarnings(as.numeric(df$n_listeners)) else rep(NA_real_, length(score)),
    ifelse(is.finite(plays) & plays > 0, log10(plays), NA_real_)
  )
  list(score = score, outcome = y)
}

stats_result_table <- function(result) {
  if (is.null(result) || !isTRUE(result$ok)) return(tibble::tibble())
  if (!is.null(result$table) && is.data.frame(result$table)) return(result$table)
  if (!is.null(result$coefficients)) return(result$coefficients)
  if (!is.null(result$pairs) && is.data.frame(result$pairs)) return(result$pairs)
  if (!is.null(result$pairwise)) return(result$pairwise)
  if (!is.null(result$loadings)) return(result$loadings)
  scalars <- result[vapply(result, function(x) length(x) == 1 && (is.numeric(x) || is.character(x)), logical(1))]
  if (!length(scalars)) return(tibble::tibble())
  tibble::as_tibble(scalars)
}

fmt_stats_num <- function(x) {
  if (is.null(x) || length(x) != 1 || !is.finite(x)) return("unavailable")
  format(round(x, 4), nsmall = 4, scientific = FALSE)
}

stats_result_ui <- function(result, scope_text = NULL, hash_text = NULL) {
  bits <- list(
    if (!is.null(scope_text)) p(id = "stats-scope", scope_text),
    if (!is.null(hash_text)) p(id = "stats-hash", hash_text),
    p(class = "text-muted", STATS_HONESTY)
  )
  if (is.null(result) || !isTRUE(result$ok)) {
    return(tagList(bits, p(class = "caveat", result$reason %||% "This comparison could not be computed.")))
  }
  used <- sprintf("n used = %s. n dropped = %s.", result$n_used %||% "unavailable", result$n_dropped %||% "unavailable")
  detail <- if (!is.null(result$pearson)) {
    tags$ul(
      tags$li(used),
      tags$li(sprintf("Pearson r = %s, interval [%s, %s].", fmt_stats_num(result$pearson), fmt_stats_num(result$pearson_low), fmt_stats_num(result$pearson_high))),
      tags$li(sprintf("Spearman rho = %s, Fisher interval [%s, %s].", fmt_stats_num(result$spearman), fmt_stats_num(result$spearman_low), fmt_stats_num(result$spearman_high)))
    )
  } else if (!is.null(result$welch_diff)) {
    tags$ul(
      tags$li(used),
      tags$li(sprintf(
        "Welch t difference (%s minus %s) = %s, interval [%s, %s], p = %s. Cohen's d = %s.",
        result$group_a, result$group_b, fmt_stats_num(result$welch_diff),
        fmt_stats_num(result$welch_low), fmt_stats_num(result$welch_high),
        fmt_stats_num(result$welch_p), fmt_stats_num(result$cohens_d)
      )),
      tags$li(sprintf(
        "Wilcoxon rank-sum location shift = %s, interval [%s, %s], p = %s.",
        fmt_stats_num(result$wilcox_diff), fmt_stats_num(result$wilcox_low),
        fmt_stats_num(result$wilcox_high), fmt_stats_num(result$wilcox_p)
      ))
    )
  } else if (!is.null(result$kw_statistic)) {
    tagList(
      tags$ul(
        tags$li(used),
        tags$li(sprintf("Kruskal-Wallis = %s, p = %s. Epsilon-squared = %s.", fmt_stats_num(result$kw_statistic), fmt_stats_num(result$kw_p), fmt_stats_num(result$epsilon_squared))),
        tags$li(sprintf("One-way ANOVA F = %s, p = %s.", fmt_stats_num(result$anova_f), fmt_stats_num(result$anova_p)))
      ),
      if (!is.null(result$pairwise) && nrow(result$pairwise)) DT::datatable(result$pairwise, rownames = FALSE, options = list(pageLength = 8, dom = "t"))
    )
  } else if (!is.null(result$r_squared)) {
    tagList(
      tags$ul(
        tags$li(used),
        tags$li(sprintf("R-squared = %s. Adjusted R-squared = %s.", fmt_stats_num(result$r_squared), fmt_stats_num(result$adj_r_squared)))
      ),
      if (!is.null(result$formula)) p(id = "lm-formula", tags$code(result$formula)),
      DT::datatable(result$coefficients, rownames = FALSE, options = list(pageLength = 8, dom = "t"))
    )
  } else if (!is.null(result$variance)) {
    tagList(
      p(used),
      p(sprintf("Share of variance, first components: %s. Scaling is %s.", paste(vapply(head(result$variance, 4), fmt_stats_num, character(1)), collapse = ", "), if (isTRUE(result$scaled)) "on" else "off")),
      DT::datatable(result$loadings, rownames = FALSE, options = list(pageLength = 8, scrollX = TRUE, dom = "t"))
    )
  } else if (!is.null(result$statistic) && !is.null(result$table)) {
    tagList(
      tags$ul(
        tags$li(used),
        tags$li(sprintf("Chi-square = %s on %s df, p = %s. The split is the median %s. High means at or above that median.", fmt_stats_num(result$statistic), result$df, fmt_stats_num(result$p_value), fmt_stats_num(result$median)))
      ),
      DT::datatable(result$table, rownames = FALSE, options = list(pageLength = 8, dom = "t"))
    )
  } else if (!is.null(result$conf_low) && !is.null(result$estimate)) {
    tags$ul(tags$li(used), tags$li(sprintf("%s difference = %s, bootstrap interval [%s, %s] from %s resamples.", result$statistic %||% "mean", fmt_stats_num(result$estimate), fmt_stats_num(result$conf_low), fmt_stats_num(result$conf_high), result$R %||% "")))
  } else if (!is.null(result$p_value) && !is.null(result$estimate)) {
    tags$ul(tags$li(used), tags$li(sprintf("Mean difference = %s. Permutation p = %s from %s shuffles.", fmt_stats_num(result$estimate), fmt_stats_num(result$p_value), result$R %||% "")))
  } else if (!is.null(result$table)) {
    tagList(p(used), DT::datatable(result$table, rownames = FALSE, options = list(pageLength = 8, scrollX = TRUE, dom = "t")))
  } else {
    p(used)
  }
  tagList(bits, detail)
}

residual_plot <- function(result) {
  if (is.null(result) || !isTRUE(result$ok) || is.null(result$residuals)) {
    return(ggplot2::ggplot() + ggplot2::theme_void())
  }
  frame <- tibble::tibble(fitted = result$fitted, residual = result$residuals)
  ggplot2::ggplot(frame, ggplot2::aes(x = fitted, y = residual)) +
    ggplot2::geom_point(alpha = 0.45) +
    ggplot2::geom_hline(yintercept = 0) +
    ggplot2::labs(title = "Residuals against fitted values", x = "Fitted", y = "Residual") +
    ggplot2::theme_minimal(base_size = 12)
}

qq_plot <- function(result) {
  if (is.null(result) || !isTRUE(result$ok) || is.null(result$residuals)) {
    return(ggplot2::ggplot() + ggplot2::theme_void())
  }
  resid <- result$residuals[is.finite(result$residuals)]
  if (length(resid) < 2) return(ggplot2::ggplot() + ggplot2::theme_void())
  # ggplot2::stat_qq does not survive plotly::ggplotly (it looks for a missing x).
  theor <- stats::qqnorm(resid, plot.it = FALSE)
  frame <- tibble::tibble(theoretical = theor$x, residual = theor$y)
  probs <- c(0.25, 0.75)
  y <- stats::quantile(resid, probs, names = FALSE)
  x <- stats::qnorm(probs)
  slope <- diff(y) / diff(x)
  intercept <- y[[1]] - slope * x[[1]]
  ggplot2::ggplot(frame, ggplot2::aes(x = theoretical, y = residual)) +
    ggplot2::geom_point(alpha = 0.45) +
    ggplot2::geom_abline(intercept = intercept, slope = slope) +
    ggplot2::labs(title = "Residual quantile-quantile plot", x = "Theoretical quantile", y = "Residual") +
    ggplot2::theme_minimal(base_size = 12)
}

association_scatter_plot <- function(result) {
  x <- result$scatter_x
  y <- result$scatter_y
  if (is.null(x) || is.null(y) || !length(x)) {
    return(ggplot2::ggplot() + ggplot2::theme_void())
  }
  ok <- is.finite(x) & is.finite(y)
  frame <- tibble::tibble(x = x[ok], y = y[ok])
  if (!nrow(frame)) {
    return(ggplot2::ggplot() + ggplot2::labs(title = "No finite pairs to draw.") + ggplot2::theme_void())
  }
  ggplot2::ggplot(frame, ggplot2::aes(x = x, y = y)) +
    ggplot2::geom_point(alpha = 0.35) +
    ggplot2::labs(
      title = sprintf("Scope: active filters. N = %d points.", nrow(frame)),
      x = result$scatter_x_label %||% "Score",
      y = result$scatter_y_label %||% "Listening or popularity"
    ) +
    ggplot2::theme_minimal(base_size = 12)
}

scree_plot <- function(result) {
  if (is.null(result) || !isTRUE(result$ok) || is.null(result$variance)) {
    return(ggplot2::ggplot() + ggplot2::theme_void())
  }
  frame <- tibble::tibble(component = seq_along(result$variance), share = result$variance)
  ggplot2::ggplot(frame, ggplot2::aes(x = component, y = share)) +
    ggplot2::geom_col() +
    ggplot2::labs(title = "Share of variance", x = "Component", y = "Share") +
    ggplot2::theme_minimal(base_size = 12)
}

biplot_plot <- function(result) {
  if (is.null(result) || !isTRUE(result$ok) || is.null(result$scores) || ncol(result$scores) < 2) {
    return(ggplot2::ggplot() + ggplot2::theme_void())
  }
  frame <- result$scores
  names(frame)[1:2] <- c("pc1", "pc2")
  ggplot2::ggplot(frame, ggplot2::aes(x = pc1, y = pc2)) +
    ggplot2::geom_point(alpha = 0.4) +
    ggplot2::labs(title = "Principal-component view", x = "Component 1", y = "Component 2") +
    ggplot2::theme_minimal(base_size = 12)
}
