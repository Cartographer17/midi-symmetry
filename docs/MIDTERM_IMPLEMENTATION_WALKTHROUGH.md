# Implementation walkthrough

This is the code the presentation should show. It connects the mathematical steps to the functions that implement them and to the three tabs a user actually opens. The longer pipeline note is `docs/MIDTERM_DERIVED_DATA_WALKTHROUGH.md`. This file does not restate that note. It also does not change a formula, a threshold, Policy B, or Step 11.

Python measures. R reads the resulting tables and reacts to the selection. Built-in timelines are not rescored when a window is selected.

## Tabs, not namespaced Shiny modules

The three application modules are tabs in one navbar. `shiny/app.R` builds them with `nav_panel` and one `server` function. The app does not wrap those tabs in formal namespaced Shiny modules.

```r
  nav_panel("Overview", overview_tab_ui(analysis)),
  # Module 1 — Local Symmetry Explorer: "What mathematical structure is present here?"
  nav_panel("Symmetry state", state_tab_ui(analysis)),
  # Module 2 — Symmetry Dynamics Explorer: "How does structure evolve through the song?"
  nav_panel("Transitions", transitions_tab_ui(analysis)),
  # Module 3 — Across-Song Relationship Explorer: "What patterns and relationships appear across many songs?"
  nav_panel("Across songs", structural_tab_ui(analysis)),
```

`state_tab_ui`, `transitions_tab_ui`, and `structural_tab_ui` are ordinary functions. They return UI. The calculations they display live in `shiny/R/midterm_modules.R` and are called from the same `server`. The shared window is `pinned_window`. The observers on `input$window_index` and `input$window_index_t` both assign it.

If the course requires formal namespaced Shiny module encapsulation, that requirement is not met by this packaging. The measurements, the tables, and the tab behavior would stay the same under that packaging. This walkthrough describes the code that is here.

## Checked values for `rotation_to_reflection`, window 3

Every number in this section was read from the committed timeline tables before it was used below. The row is `song_id = rotation_to_reflection`, `window_index = 3`, in both of these files:

- `analysis/validation/symmetry_states.csv`
- `analysis/validation/symmetry_transitions.csv`

The copies `shiny/data/validation/symmetry_states.csv` and `shiny/data/validation/symmetry_transitions.csv` match those two rows on every column. The app reads the validation bundle, so the demo and this note are looking at the same stored row.

Occupy and continuation on that state row:

| Field | Stored value |
| --- | --- |
| `start_time`, `end_time` | `17.700000000000003`, `23.600000000000005` |
| `n_notes`, `n_pitched` | `7`, `7` |
| `S_rotation`, `S_reflection` | `0.4285714285714287`, `0.5714285714285715` |
| `occupy_actives` | empty |
| `S_repetition` | `0.3713906763541037` |
| `S_transposition`, `S_inversion` | `0.9284766908852594`, `0.9284766908852594` |
| `transform_actives` | `transposition,inversion` |
| `rotation_support_eligible`, `reflection_support_eligible` | `True`, `True` |

The occupy scores are below `ACTIVE_MIN`. Support for rotation and reflection is still eligible. Empty `occupy_actives` here means the scores did not clear 0.70. It does not mean the window failed the occupy support checks.

Raw source versus activation source, same state row:

| Field | Transposition | Inversion |
| --- | --- | --- |
| Raw score | `0.9284766908852594` | `0.9284766908852594` |
| Raw source | `source_transposition = chroma` | `source_inversion = chroma` |
| Raw parameter | `transposition_k = 3` | `inversion_axis = 11` |
| Activation fit | `0.8571428571428572` | `0.8571428571428572` |
| Activation source | `melody` | `melody` |
| Support reason | `eligible:melody` | `eligible:melody` |
| Chroma support | `False` | `False` |
| Chroma reason | `ineligible:prior_occupied_pitch_classes,current_occupied_pitch_classes` | same |
| Occupied pitch classes | prior `1`, current `2` | same columns |

The displayed `k` and axis belong to the chroma route. That route is not supported. The melody route is the one Policy B activates. `transposition_support_alignment_n` is `7`, `transposition_support_alignment_confidence` is `0.7142857142857143`, and `transposition_support_exact_matches` is `5.0`.

Factorized transition, same window, from `symmetry_transitions.csv`:

| Block | Establishment | Membership | Kept | Lost | Gained |
| --- | --- | --- | --- | --- | --- |
| Occupy | `lost` | `contracted` | empty | `rotation,reflection` | empty |
| Continuation | `remains_established` | `partial_reconfiguration` | `inversion` | `repetition` | `transposition` |

Score deltas on that transition row: `occupy_rotation_score_delta = -0.2987012987012986`, `occupy_reflection_score_delta = -0.33766233766233755`, `continuation_repetition_score_delta = -0.6286093236458963`, `continuation_transposition_score_delta = 0.9284766908852594`, `continuation_inversion_score_delta = -0.07152330911474059`.

The legacy compatibility fields on the same row are `transition_type = transform`, `from_g = repetition`, `to_g = transposition`. That word is not the factorized description. Occupy was lost while continuation stayed established and only partly changed its members.

## Where each kind of data comes from

| Kind | What it is | Where it lives |
| --- | --- | --- |
| Raw MIDI | Timed messages | The file the user points at, or a file already parsed when the committed tables were built |
| In-memory representations | `Note`, histograms, contour, chroma windows | Not written as their own analysis tables |
| Song-level features | The 15 named scores and their components, including `R_s` and `R_b` | `analysis/features/songs.csv` for the corpus. A session `song.csv` for one upload |
| Production windows | Equal-time necklace and generic breaking rows | `analysis/features/windows.csv`, 29,748 rows |
| Local symmetry-state windows | Occupy, continuation, support, and Step 11 factors | 13 timelines × 8 windows in `analysis/validation/symmetry_states.csv` and `symmetry_transitions.csv` |
| Built-in examples | Those 13 timelines, three of them real MIDI ids | The validation CSVs and `shiny/data/validation/` |
| LMD-matched scored corpus | 2,481 MSD track rows, 2,307 distinct `midi_md5` values | `analysis/features/songs.csv` |
| Session upload | One `.mid` or `.midi` file for the current session | Temporary directory only. Not added to the 2,481 rows |

The 2,481 rows are track assignments, not 2,481 unique MIDI hashes. The 29,748 production windows are not Step 10/11 state observations. Local `S_t` is the 104 example-timeline rows, or the eight session rows of an upload.

`export_one_midi` in `src/midi_symmetry/state_export.py` is the entry point for one MIDI file. It is not the last step of a chain that begins at `parse_midi`. The function orchestrates the work. It calls `parse_midi`, then `analyze_notes` for the song-level scores, then `analyze_state_series` for the local windows and the transitions, then `flatten_song`, and then writes the four files.

```python
        scores = analyze_notes(
            notes,
            beats_per_bar=performance.beats_per_bar,
            extra=_analysis_extra(performance),
        )
        states, transitions = analyze_state_series(
            notes,
            beats_per_bar=performance.beats_per_bar,
            n_windows=STATE_N_WINDOWS,
            song_id=sid,
        )
```

```python
    song_row = flatten_song(scores, _identity(performance, path, sid, shown))
```

```python
    _write_song_csv(dest / "song.csv", song_row)
    write_csv(dest / "states.csv", states)
    write_csv(dest / "transitions.csv", transitions)
    write_json(dest / "manifest.json", manifest)
```

`STATE_N_WINDOWS = 8` in that same file. `analyze_state_series` is where the window math runs. It calls `chroma_windows` once for the file and `beat_class_histogram` once for each window. `_window_occupy` scores rotation and reflection from a beat-class histogram and calls `pitch_score`, which uses `pitch_class_histogram`. `_continuation` scores repetition, transposition, and inversion. Its melody route calls `pitch_class_sequence`, which reduces `melody_contour` to pitch class. `_soft_actives` then keeps the active groups. `_build_transitions` calls `_factorized_transition`. `analyze_state_series` returns those transition rows together with the state rows.

Song-level corpus rows were written by the extract path: `extract_tree` calls `flatten_song` and writes `analysis/features/songs.csv`. That file is what Module 3 reads. It does not contain `S_transposition`.

R does not repeat those measurements. For an upload, `run_state_export` in `shiny/R/upload.R` starts the Python CLI and then loads `song.csv`, `states.csv`, `transitions.csv`, and `manifest.json`.

```r
      system2(spec$cmd, args = args, stdout = TRUE, stderr = TRUE, wait = TRUE)
```

`state_export_args` builds the argument vector `state-export`, the MIDI path, `--out-dir`, `--song-id`, and `--display-name`. The executable is `midi-symmetry`, or `python3 -m midi_symmetry` when that console script is not on `PATH`.

## Module 1 — Local Symmetry Explorer

**Research question.** What mathematical structure is present in this window? Occupy and continuation are separate answers.

**Input.** A built-in timeline id and one stored `window_index`, or one uploaded `.mid` / `.midi` file and one of its eight windows. There is no threshold slider.

**Data source.** Built-in: `symmetry_states.csv` in the validation bundle (`analysis/validation/`, then `shiny/data/validation/`). Upload: the session `states.csv` from `export_one_midi`. Selecting a window filters that table. It does not call Python again.

**Computational process.**

1. `parse_midi` pairs note-on and note-off and stores onset and duration in quarter-note beats (`src/midi_symmetry/notes.py`).
2. `_window_occupy` (`src/midi_symmetry/symmetry_state.py`) scores rotation and reflection from the 16-bin beat-class histogram. Support requires rhythm energy, at least three distinct onsets, and at least three occupied beat classes.
3. `_continuation` scores repetition, transposition, and inversion against the previous window. The raw transposition and inversion scores keep the stronger of the melody route and the chroma route. `transposition_k` and `inversion_axis` are the parameters of that raw-best route.
4. `_transform_support` decides whether each route has enough evidence. Melody needs alignment length at least 3, confidence at least 0.50, and at least two exact matches. Chroma needs pitched energy in both windows and at least three occupied pitch classes in each.
5. `_support_first_candidate` is Policy B: among supported routes, keep the strongest. That choice is stored as `transposition_activation_fit` / `transposition_activation_source` and the inversion pair. It does not overwrite `transposition_k`.
6. `_soft_actives` keeps supported groups whose fit is at least `ACTIVE_MIN`. Occupy uses the occupy scores. Continuation uses the activation fits, not the raw-best scores.

**Output.** The five local scores, `occupy_actives`, `transform_actives`, the raw-best `k` and axis, and a reading that says whether that parameter is also the active supported parameter. `module1_window_detail` builds the selected-window table.

**Interpretation.** On the checked window 3 row, occupy is eligible but inactive, and continuation is active as transposition and inversion. The raw source is chroma and the activation source is melody, so the displayed `k` is not the active supported parameter. A song-level mean cannot say that.

Occupy support, inside `_window_occupy`:

```python
    support_checks = (
        ("rhythm_energy", rhythm_energy > 0),
        ("distinct_onsets", n_onsets >= 3),
        ("occupied_beat_classes", n_beat_classes >= 3),
    )
```

The raw-best route is chosen before support. The activation route is chosen only among supported sources:

```python
    if seq_t >= chroma_t:
        t_score, t_src, t_k = seq_t, "melody", int(mel_t["parameter"]) if seq_t > 0 else None
        t_conf = seq_t_conf
    else:
        t_score, t_src, t_k = chroma_t, "chroma", int(tr_k) if chroma_t > 0 else None
        t_conf = chroma_t
```

```python
    t_activation_fit, t_activation_source = _support_first_candidate(
        seq_t,
        chroma_t,
        t_mel_supported,
        t_chroma_supported,
    )
```

Melody and chroma support inside `_transform_support`:

```python
        checks = (
            ("alignment_n", n >= 3),
            ("alignment_confidence", confidence >= 0.50),
            ("exact_matches", n * confidence >= 2),
        )
```

```python
        checks = (
            ("prior_pitched_chroma_energy", float(prev.get("pitched_chroma_energy", 0)) > 0),
            ("current_pitched_chroma_energy", float(curr.get("pitched_chroma_energy", 0)) > 0),
            ("prior_occupied_pitch_classes", int(prev.get("n_occupied_pitch_classes", 0)) >= 3),
            ("current_occupied_pitch_classes", int(curr.get("n_occupied_pitch_classes", 0)) >= 3),
        )
```

Activation threshold inside `_soft_actives`. `ACTIVE_MIN = 0.70` is the documented default in `src/midi_symmetry/thresholds.py`. It was not fitted to labels.

```python
    actives = [g for g, s in ranked if s >= ACTIVE_MIN]
    if not ranked or ranked[0][1] < ACTIVE_MIN:
        return [], "none", False, ""
```

The ordered transposition score used by the melody route is in `_align_transform`:

```python
        score = 1.0 - (mean_d / 6.0)
```

What the tab does when the user changes the window. `states_sel` keeps one timeline. `window_state` keeps one row of that timeline. The state plot is `output$state_s_plot`, drawn from `states_sel()`. The selected-window table is `output$state_param_table`, filled by `module1_window_detail(window_state())`.

```r
  states_sel <- reactive({
    if (identical(input$data_source, "upload") && !isTRUE(using_upload())) {
      validate(need(FALSE, upload_waiting_message()))
    }
    st <- active_states()
    req(!is.null(st), nrow(st) > 0)
    dplyr::filter(st, .data$song_id == selected_timeline())
  })
```

```r
  window_state <- reactive({
    st <- states_sel()
    w <- selected_window_index()
    dplyr::filter(st, as.integer(.data$window_index) == as.integer(w))
  })
```

`module1_window_detail` turns that one-row frame into the columns of the selected-window table. Each stored field becomes a `value`, and `detail_reading` writes the sentence in `reading`.

```r
      tibble::tibble(
        group = rep(group, length(fields)),
        field = unname(fields),
        value = unname(vapply(fields, function(f) format_detail_value(f, row[[f]]), character(1))),
        reading = unname(vapply(fields, function(f) detail_reading(f, row), character(1)))
      )
```

`output$state_param_table` renders that frame. The table is the selected row, not a second measurement.

```r
  output$state_param_table <- DT::renderDT({
    detail <- module1_window_detail(window_state())
    DT::datatable(
      detail,
      rownames = FALSE,
      options = list(pageLength = 40, scrollX = TRUE, ordering = FALSE, dom = "t")
    )
  })
```

The score plot uses the whole timeline in `states_sel()`, not only the selected row. It pivots the five `S_` columns to long form and draws one line per component. A later marker rings the selected window.

```r
    long <- st %>%
      select(window_index, all_of(keep)) %>%
      tidyr::pivot_longer(all_of(keep), names_to = "component", values_to = "score") %>%
      mutate(
        split = ifelse(component %in% OCCUPY_KEYS, "Occupy (within-window)", "Continuation vs W_(t-1)"),
        score = as.numeric(score)
      )
```

The reading for a mismatched source is written by `raw_best_reading`:

```r
      ". Raw source is ", raw, " and activation source is ", act,
      ", so this value is not the active supported parameter."
```

`state_tab_ui` is the Module 1 page. Its kicker is `Module 1 · Local Symmetry Explorer`. The window control is `selectInput` with id `window_index`.

## Module 2 — Symmetry Dynamics Explorer

**Research question.** How does that structure change from the previous window, separately for occupy and for continuation?

**Input.** The same timeline and the same `window_index`. `observeEvent` on `input$window_index` and `input$window_index_t` keeps the two selectors on one index.

**Data source.** `symmetry_transitions.csv` for the Step 11 columns, joined to the state row for current membership (`occupy_actives`, `transform_actives`). Upload: the session `transitions.csv` and `states.csv`. R does not recompute the sets.

**Computational process.** `_build_transitions` calls `_factorized_transition` twice. Occupy compares `occupy_actives`. Continuation compares `transform_actives`, and the continuation block is unobserved at window 0. After those factors, `_transition_type` writes the legacy `transition_type`, `from_g`, and `to_g`. The legacy call uses `_cont_map`, which is confidence-gated. The factorized continuation score deltas use `_raw_cont_map`.

**Output.** `step11_strip_data` shapes one occupy row and one continuation row per window: establishment, membership change, kept, lost, gained, and score deltas. `step11_strip_plot` draws that strip and marks the selected window. `output$trans_step11_plot` prints that plot. `step11_table_frame` fills `output$trans_step11_table`. The legacy strip is `output$trans_type_plot`, labeled compatibility.

**Interpretation.** Kept, lost, and gained are set differences of the active groups. Establishment says whether the block is present at all. Membership says whether the set expanded, contracted, or was reconfigured. Those are not the legacy word. On the checked window 3 row, occupy is `lost` / `contracted` while continuation is `remains_established` / `partial_reconfiguration`. The compatibility word `transform` only names the continuation projection from repetition to transposition.

Set operations and membership inside `_factorized_transition`:

```python
        prior_set = set(prior)
        current_set = set(current)
        kept = prior_set & current_set
        lost = prior_set - current_set
        gained = current_set - prior_set
```

```python
        if not lost and not gained:
            membership = "none"
        elif not lost:
            membership = "expanded"
        elif not gained:
            membership = "contracted"
        elif kept:
            membership = "partial_reconfiguration"
        else:
            membership = "total_reconfiguration"
```

The two calls inside `_build_transitions`. Continuation is observed only for `t > 0`, and its first comparable prior is `t > 1`:

```python
            **_factorized_transition(
                "occupy",
                OCCUPY_GROUPS,
                prior_occ,
                cur_occ,
                _occupy_map(prev) if prev else None,
                _occupy_map(row),
            ),
            **_factorized_transition(
                "continuation",
                CONTINUATION_GROUPS,
                prior_cont if t > 1 else [],
                cur_cont if t > 0 else [],
                _raw_cont_map(prev) if t > 1 else None,
                _raw_cont_map(row),
                observed=t > 0,
            ),
```

`OCCUPY_GROUPS = ("rotation", "reflection")` and `CONTINUATION_GROUPS = ("repetition", "transposition", "inversion")`.

The legacy word is a separate projection. The comment in `_build_transitions` calls it the compatibility projection, not the scientific result, and the next line is the call:

```python
        # legacy compatibility projection, not the scientific result.
        ttype, g_from, g_to = _transition_type(prior_cont, cur_cont, prior_cs, cur_cs)
```

R only displays those stored columns. `transitions_tab_ui` is the Module 2 page (`Module 2 · Symmetry Dynamics Explorer`). `step11_table_frame` copies the same stored fields into `output$trans_step11_table`. The strip is built first.

`step11_strip_data` makes one visualization row per block. The arguments name the transition columns. `blank_group` turns a blank active set into the label `(empty)`, so an empty occupy cell stays visible.

```r
    tibble::tibble(
      window_index = suppressWarnings(as.integer(transitions$window_index)),
      block = block,
      current_membership_field = membership_field,
      current_membership = blank_group(current),
      establishment = ifelse(is.na(establishment) | !nzchar(establishment), "—", establishment),
      membership_change = ifelse(is.na(change) | !nzchar(change), "—", change),
      kept_groups = blank_group(col_or_na(transitions, kept)),
      lost_groups = blank_group(col_or_na(transitions, lost)),
      gained_groups = blank_group(col_or_na(transitions, gained)),
      score_deltas = deltas
    )
```

Occupy and continuation are two calls of that builder. The strings are the CSV fields.

```r
  occupy <- one_block(
    "Occupy", "occupy_actives", occ_act,
    "occupy_establishment_change", "occupy_membership_change",
    "occupy_kept_groups", "occupy_lost_groups", "occupy_gained_groups",
    delta_text(c("occupy_rotation_score_delta", "occupy_reflection_score_delta"))
  )
  continuation <- one_block(
    "Continuation", "transform_actives", tr_act,
    "continuation_establishment_change", "continuation_membership_change",
    "continuation_kept_groups", "continuation_lost_groups", "continuation_gained_groups",
    delta_text(c(
      "continuation_repetition_score_delta",
      "continuation_transposition_score_delta",
      "continuation_inversion_score_delta"
    ))
  )
```

Each cell’s text is the short establishment label and the short membership-change label.

```r
  out$cell_label <- paste(
    short_label(out$establishment, ESTABLISHMENT_SHORT),
    short_label(out$membership_change, MEMBERSHIP_CHANGE_SHORT),
    sep = "\n"
  )
```

`step11_strip_plot` maps that frame onto tiles. Window index is the x position, the block name is the y position, and membership change is the fill. The cell text is `cell_label`.

```r
  p <- ggplot2::ggplot(strip, ggplot2::aes(
    x = window_index, y = block, fill = membership_change
  )) +
    ggplot2::geom_tile(color = "white", linewidth = 0.4, width = 0.94, height = 0.82) +
    ggplot2::geom_text(
      ggplot2::aes(label = cell_label, color = label_color),
      size = 2.6, lineheight = 0.95, show.legend = FALSE
    ) +
```

The selected window is a vertical line on that same x scale.

```r
    p <- p + ggplot2::geom_vline(
      xintercept = sel[[1]],
      color = "#922b21",
      linetype = "dotted",
      linewidth = 0.7
    )
```

## Module 3 — Across-Song Relationship Explorer

**Research question.** How do two song-level structural measurements vary together across the scored corpus? This is not a local `S_t` question, and it is not a popularity model.

**Input.** Two column names chosen from `input$struct_x` and `input$struct_y`. The default pair in `structural_tab_ui` is `rhythmic_rotational_symmetry` and `pitch_transpositional_symmetry`. Popularity fields are not on this picker.

**Data source.** Python already computed the song-level numbers. `structural_song_frame` returns `analysis$songs`, loaded from `analysis/features/songs.csv` (2,481 MSD track rows, 2,307 distinct MIDI hashes). R computes Pearson `r`, Spearman rho, and `N` from the finite pairs. An upload adds a session song row from `analyze_notes` / `flatten_song` inside `export_one_midi`. That row is not appended to `analysis$songs`.

**Computational process.**

1. `structural_numeric_columns` drops identifiers, paths, genre, year, and popularity (`STRUCTURAL_EXCLUDE`), then drops columns that are not numeric or that have fewer than two distinct finite values.
2. `structural_points` coerces the two chosen columns to numeric and drops rows where either value is not finite.
3. `structural_association` returns correlations only when at least three finite pairs remain. Otherwise `pearson` and `spearman` are missing.
4. `corpus_association_ignoring_overlay` calls `structural_association` on the corpus frame and does not use the uploaded song. `structural_stats` in `shiny/app.R` is that call. The uploaded point is drawn later by `uploaded_overlay_point` inside `output$struct_scatter`.
5. `algebraic_identity_note` warns when the pair is on the explicit identity list or flagged in `feature_correlations.csv`. The list includes `R_b` with `R_s` and the formula `R_b = 1 - R_s`.

**Output.** A scatter of corpus points, the three statistics, an identity warning when the pair is an identity, and, after an upload, a distinguished point plus `uploaded_summary_card`. The point is excluded from `N`, `r`, and rho. `structural_tab_ui` is the page (`Module 3 · Across-Song Relationship Explorer`).

**Interpretation.** A correlation here describes the 2,481 track rows. It does not say that one symmetry causes another. An algebraic identity is the same measurement written twice, so a correlation of −1 on `R_b` versus `R_s` is the definition, not a finding. Leaving the uploaded song out of the correlation keeps the corpus estimate stable no matter which file was opened in the session.

Why a column is offered:

```r
    if (length(unique(vals)) >= 2) keep <- c(keep, col)
```

Why a row is dropped from the plotted pairs:

```r
  dplyr::filter(out, is.finite(.data$x), is.finite(.data$y))
```

Why the upload does not change the estimate. `corpus_association_ignoring_overlay` drops the upload argument and calls `structural_association` on the corpus only.

```r
corpus_association_ignoring_overlay <- function(corpus, upload_song, x, y) {
  structural_association(corpus, x, y)
}
```

`structural_association` is the Pearson and Spearman calculation. It uses the finite pairs from `structural_points`. With fewer than three pairs both correlations are missing. Otherwise both are `stats::cor`.

```r
structural_association <- function(df, x, y) {
  pts <- structural_points(df, x, y)
  n <- nrow(pts)
  if (n < 3) {
    return(list(n = n, pearson = NA_real_, spearman = NA_real_))
  }
  list(
    n = n,
    pearson = suppressWarnings(stats::cor(pts$x, pts$y, method = "pearson")),
    spearman = suppressWarnings(stats::cor(pts$x, pts$y, method = "spearman"))
  )
}
```

`structural_stats` is the reactive that runs that calculation for the two selected columns. The three `renderText` outputs print `n`, `pearson`, and `spearman` from the returned list.

```r
  structural_stats <- reactive({
    req(input$struct_x, input$struct_y)
    corpus_association_ignoring_overlay(
      structural_frame(),
      if (isTRUE(using_upload())) upload_state$song else NULL,
      input$struct_x,
      input$struct_y
    )
  })
```

```r
  output$struct_n <- renderText(as.character(structural_stats()$n))
  output$struct_r <- renderText(fmt_num(structural_stats()$pearson))
  output$struct_rho <- renderText(fmt_num(structural_stats()$spearman))
```

The identity the warning is for:

```r
    "R_b", "R_s",
    "R_b = 1 - R_s",
```

`algebraic_identity_note` returns that formula, and `identity_warning_ui` prints it under the heading `Algebraic identity, not a discovery.`

## Demonstration procedure

Run the app from the repository root after `pip install -e .` and `Rscript shiny/install.R`:

```bash
Rscript -e 'shiny::runApp("shiny", launch.browser = TRUE)'
```

Leave **Data source** on **Built-in examples**.

1. Open **Symmetry state**. Choose timeline `rotation_to_reflection` and window `3`. Read the five scores and the empty occupy actives against the checked table above. In the selected-window table, read `transposition_k` and `inversion_axis`. The reading column should say the raw source is chroma and the activation source is melody, and that the value is not the active supported parameter.
2. Open **Transitions** without changing the window. The selector stays on 3. Read occupy `lost` / `contracted` and continuation `remains_established` / `partial_reconfiguration`. Then read the legacy strip: `transform`, labeled compatibility.
3. Open **Across songs**. Leave the default pair and read `N`, Pearson `r`, and Spearman rho. Then set X to `R_b` and Y to `R_s` and read the identity warning. That pair is not a result.

Optional upload, after that path, not instead of it. Set **Data source** to **Uploaded MIDI** and choose `samples/symmetric.mid`. Move `window_index` across 0–7 on **Symmetry state**, then open **Transitions** and confirm the window index did not reset. On **Across songs**, the corpus `N`, `r`, and rho stay the corpus values. The file is a distinguished point and a summary card. Download `uploaded_symmetry_states.csv` and `uploaded_symmetry_transitions.csv` if you want the session tables.

Say the limits while the upload is on screen: one file, eight equal-time windows, one `beats_per_bar` for the whole file, fixed thresholds, no perceptual claim, and no join to popularity or genre.

## Fallback when a live upload fails

The built-in path does not need Python at click time. If the upload control errors, stay on **Built-in examples** and repeat steps 1–3. The same window 3 numbers are in `analysis/validation/symmetry_states.csv` and `analysis/validation/symmetry_transitions.csv`. The slide figures, if a screen is needed without the app, are `analysis/midterm/figures/h1_slide_occupy_vs_continuation.png`, `analysis/midterm/figures/h2_occupy_vs_continuation.png`, and `analysis/midterm/figures/h3_algebraic_identity_Rb_Rs.png`.

Do not treat the 23/23 synthetic legacy compatibility oracle as evidence that a listener would name this window `transform`.
