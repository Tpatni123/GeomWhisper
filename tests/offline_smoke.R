#!/usr/bin/env Rscript

cat("=== GeomWhisper offline smoke test ===\n\n")

assert_true <- function(condition, message) {
  if (!isTRUE(condition)) stop(message, call. = FALSE)
}

source("global.R", chdir = TRUE)

cat("Loaded global helpers from global.R\n")

cat("Checking provider labels...\n")
assert_true(identical(provider_label("openai"), "OpenAI"), "provider_label('openai') failed")
assert_true(identical(provider_label("ollama"), "Ollama (local)"), "provider_label('ollama') failed")

cat("Checking web-search provider capabilities...\n")
assert_true(web_search_supported("openai"), "OpenAI should support web search")
assert_true(web_search_supported("anthropic"), "Anthropic should support web search")
assert_true(web_search_supported("google"), "Google should support web search")
assert_true(!web_search_supported("ollama"), "Ollama should remain local-only")

sentinel_tool <- structure(list(name = "update_plot"), class = "sentinel_tool")
plain_tools <- build_request_tools("ollama", sentinel_tool, web_search_enabled = FALSE)
assert_true(length(plain_tools) == 1L, "Plain requests should contain only update_plot")
assert_true(identical(plain_tools[[1]], sentinel_tool), "Plain tool selection changed update_plot")
unsupported_error <- tryCatch(
  {
    build_request_tools("ollama", sentinel_tool, web_search_enabled = TRUE)
    NULL
  },
  error = function(e) conditionMessage(e)
)
assert_true(
  identical(unsupported_error, "Web search is not supported for provider: ollama"),
  "Ollama web-search requests should fail clearly"
)

cat("Checking native web-search tool construction...\n")
for (provider in c("openai", "anthropic", "google")) {
  tools <- build_request_tools(provider, sentinel_tool, web_search_enabled = TRUE)
  assert_true(length(tools) == 2L, paste(provider, "should receive plot and web-search tools"))
  assert_true(identical(tools[[1]], sentinel_tool), paste(provider, "lost the update_plot tool"))
  assert_true(
    inherits(tools[[2]], "ellmer::ToolBuiltIn"),
    paste(provider, "did not receive an ellmer built-in web-search tool")
  )
}

cat("Checking filename normalization...\n")
assert_true(
  identical(make_r_varname("01 lung-data.csv"), "_01_lung_data"),
  "make_r_varname() did not normalize the filename as expected"
)

cat("Checking null-coalescing helper...\n")
assert_true(identical(NULL %||% "fallback", "fallback"), "%||% fallback behavior failed")
assert_true(identical("value" %||% "fallback", "value"), "%||% non-null behavior failed")

cat("Checking valid ggplot evaluation...\n")
valid_result <- safe_eval_plot(
  "library(ggplot2)\np <- ggplot(mtcars, aes(x = wt, y = mpg)) + geom_point()"
)
assert_true(isTRUE(valid_result$success), "safe_eval_plot() should succeed for a valid ggplot")
assert_true(inherits(valid_result$plot, "ggplot"), "safe_eval_plot() did not return a ggplot object")

cat("Checking invalid plot evaluation...\n")
invalid_result <- safe_eval_plot("1 + 1")
assert_true(!isTRUE(invalid_result$success), "safe_eval_plot() should fail for non-plot code")
assert_true(
  grepl("ggplot object", invalid_result$error, fixed = TRUE),
  "safe_eval_plot() did not return the expected diagnostic for non-plot code"
)

cat("Checking render warning capture...\n")
capture_warnings <- function(plot) {
  file <- tempfile(fileext = ".png")
  grDevices::png(file)
  on.exit({ grDevices::dev.off(); unlink(file) })
  print_plot_with_warnings(plot)
}
clean_plot <- ggplot(mtcars, aes(wt, mpg)) + geom_point()
assert_true(length(capture_warnings(clean_plot)) == 0L,
            "A clean plot should render without warnings")
missing_plot <- ggplot(data.frame(x = c(1, NA, 3), y = 1:3), aes(x, y)) + geom_point()
missing_warnings <- capture_warnings(missing_plot)
assert_true(any(grepl("Removed", missing_warnings, fixed = TRUE)),
            "print_plot_with_warnings() did not capture ggplot's missing-value warning")
assert_true(!any(grepl(intToUtf8(27), missing_warnings, fixed = TRUE)),
            "Captured warnings should not contain terminal styling codes")
deprecated_plot <- ggplot(mtcars, aes(wt, mpg, size = cyl)) + geom_line()
assert_true(length(capture_warnings(deprecated_plot)) > 0L &&
              length(capture_warnings(deprecated_plot)) > 0L,
            "Deprecation warnings should be reported every time the plot is drawn")

cat("Checking warning classification...\n")
classified <- classify_plot_warnings(c(
  "Removed 16 rows containing missing values or values outside the scale range (`geom_point()`).",
  "font family not found in Windows font database",
  "Ignoring unknown parameters: `colour_typo`",
  "Something unexpected happened"
))
assert_true(identical(classified$important, c(FALSE, TRUE, TRUE, TRUE)),
            "Removed rows should be routine; font, ignored, and unknown warnings should be important")
assert_true(all(nzchar(classified$note)), "Every warning should have a plain-language note")

cat("Checking evaluation-time warnings are kept...\n")
ignored <- eval_multi_plots(
  "library(ggplot2)\np <- ggplot(mtcars, aes(wt, mpg)) + geom_point(colour_typo = 1)"
)
assert_true(isTRUE(ignored$success) && any(grepl("Ignoring unknown parameters", ignored$warnings, fixed = TRUE)),
            "eval_multi_plots() should return the ignored-parameter warning")

cat("Checking rendering environment in chat prompt...\n")
env_prompt <- build_conv_system_prompt()
assert_true(grepl("## Rendering Environment", env_prompt, fixed = TRUE) &&
              grepl(plot_device_label(), env_prompt, fixed = TRUE),
            "The chat prompt should describe the rendering environment")
assert_true(grepl("You are ONLY a ggplot2 visualization assistant", env_prompt, fixed = TRUE),
            "The ggplot2-only scope guardrail is missing from the chat prompt")

cat("Checking web-search guidance is added only when search is enabled...\n")
assert_true(grepl("any requested ggplot change", WEB_SEARCH_PROMPT, fixed = TRUE) &&
              grepl("correct a reported error or an ignored setting", WEB_SEARCH_PROMPT, fixed = TRUE),
            "Search guidance should cover any ggplot change needing verification and user-requested fixes")
assert_true(!grepl(WEB_SEARCH_PROMPT, env_prompt, fixed = TRUE),
            "Web-search guidance should not be in the base prompt")
search_prompt <- with_search_guidance(with_search_guidance(env_prompt, TRUE), TRUE)
assert_true(lengths(regmatches(search_prompt, gregexpr(WEB_SEARCH_PROMPT, search_prompt, fixed = TRUE))) == 1L,
            "Web-search guidance should appear exactly once when search is enabled")
assert_true(identical(with_search_guidance(search_prompt, FALSE), env_prompt),
            "Disabling search should restore the base prompt")

cat("Checking custom line diff edge cases...\n")
diff_cases <- list(
  list(character(), character(), "(no differences)"),
  list(character(), c("a", "b"), "+ a\n+ b"),
  list(c("a", "b"), character(), "- a\n- b"),
  list(c("a", "b"), c("a", "b"), "(no differences)"),
  list(c("a", "b", "c"), c("a", "x", "c"), "- b\n+ x"),
  list(c("a", "a", "b"), c("a", "b"), "- a"),
  list(c("a", "b"), c("a", "a", "b"), "+ a"),
  list(c("a", "b"), c("b", "a"), "- a\n+ a"),
  list(c("a", "", "b"), c("a", "b"), "- "),
  list("  geom_point()", "geom_point()", "-   geom_point()\n+ geom_point()")
)
for (case in diff_cases) {
  assert_true(identical(lcs_diff(case[[1]], case[[2]]), case[[3]]),
              paste("Unexpected line diff:", lcs_diff(case[[1]], case[[2]])))
}

cat("Checking vectorized diff against an independent LCS reference...\n")
reference_lcs_length <- function(old_lines, new_lines) {
  lengths <- matrix(0L, length(old_lines) + 1L, length(new_lines) + 1L)
  for (old_index in seq_along(old_lines)) {
    for (new_index in seq_along(new_lines)) {
      lengths[old_index + 1L, new_index + 1L] <- if (old_lines[old_index] == new_lines[new_index]) {
        lengths[old_index, new_index] + 1L
      } else {
        max(lengths[old_index, new_index + 1L], lengths[old_index + 1L, new_index])
      }
    }
  }
  lengths[length(old_lines) + 1L, length(new_lines) + 1L]
}
set.seed(20261013)
for (trial in seq_len(1000L)) {
  old_lines <- sample(c("a", "b", "c", ""), sample(0:15, 1L), replace = TRUE)
  new_lines <- sample(c("a", "b", "c", ""), sample(0:15, 1L), replace = TRUE)
  diff <- lcs_diff(old_lines, new_lines)
  expected_edits <- length(old_lines) + length(new_lines) -
    2L * reference_lcs_length(old_lines, new_lines)
  actual_edits <- if (identical(diff, "(no differences)")) 0L else length(strsplit(diff, "\n")[[1]])
  assert_true(actual_edits == expected_edits,
              paste("Non-minimal diff in randomized trial", trial))
  edits <- if (actual_edits == 0L) character() else strsplit(diff, "\n")[[1]]
  removed <- substring(edits[startsWith(edits, "- ")], 3L)
  added <- substring(edits[startsWith(edits, "+ ")], 3L)
  assert_true(identical(sort(c(old_lines, added)), sort(c(new_lines, removed))),
              paste("Diff lost or invented lines in randomized trial", trial))
}

cat("Checking actual plot-update diff integration without provider calls...\n")
source("server.R")
update_definition <- Filter(function(statement) {
  is.call(statement) && identical(statement[[1]], as.name("<-")) &&
    identical(statement[[2]], as.name("update_plot_fn"))
}, as.list(body(server)))[[1]]
update_env <- new.env(parent = globalenv())
baseline <- "p <- ggplot(mtcars, aes(wt, mpg)) + geom_point()"
visual_edit <- "p <- ggplot(mtcars, aes(wt, mpg)) + geom_point(colour = 'red')"
statistical_edit <- "p <- ggplot(mtcars, aes(wt, mpg)) + geom_smooth(method = 'lm')"
update_env$rv <- shiny::reactiveValues(
  current_code = baseline, active_df = NULL, active_plot_name = "p",
  user_data_path = NULL, preamble_code = NULL, plot_codes = NULL,
  extra_datasets = list(), code_history = list()
)
update_env$rv_single_plots <- shiny::reactiveValues()
update_env$warning_note_after <- shiny::reactiveVal(NULL)
update_env$plot_render_count <- shiny::reactiveVal(0L)
update_env$pending_stat_changes <- character()
update_env$pending_stat_figure <- NULL
eval(update_definition, envir = update_env)
extract_tool_diff <- function(result) {
  strsplit(strsplit(result, "CODE DIFF (- removed, + added):\n", fixed = TRUE)[[1]][2],
           "\n\nUse this diff only to make your change list complete.", fixed = TRUE)[[1]][1]
}
assert_true(identical(extract_tool_diff(update_env$update_plot_fn(visual_edit)),
                      paste0("- ", baseline, "\n+ ", visual_edit)),
            "Single-plot diff should compare previous code with the visual edit")
assert_true(length(update_env$pending_stat_changes) == 0L,
            "A visual-only update should not record a statistical change")
assert_true(identical(extract_tool_diff(update_env$update_plot_fn(statistical_edit)),
                      paste0("- ", visual_edit, "\n+ ", statistical_edit)),
            "Sequential edits should compare against the latest successful code")
assert_true(any(grepl("^Layers: point → smooth$", update_env$pending_stat_changes)),
            "A geom change during an update should be recorded for the user")
assert_true(is.null(update_env$pending_stat_figure),
            "Single-plot updates should not name a figure")
update_env$pending_stat_changes <- character()
assert_true(identical(extract_tool_diff(update_env$update_plot_fn(statistical_edit)), "(no differences)"),
            "An unchanged successful update should report no differences")
failed_update <- update_env$update_plot_fn("stop('intentional diff test failure')")
assert_true(startsWith(failed_update, "Code error:") &&
              !grepl("CODE DIFF", failed_update, fixed = TRUE) &&
              identical(shiny::isolate(update_env$rv$current_code), statistical_edit),
            "Failed updates must not emit a success diff or change its baseline")

preamble <- "shared_data <- mtcars"
first_plot <- "p1 <- ggplot(shared_data, aes(wt, mpg)) + geom_point()"
second_plot <- "p2 <- ggplot(shared_data, aes(hp, mpg)) + geom_point()"
second_edit <- "p2 <- ggplot(shared_data, aes(hp, mpg)) + geom_point(colour = 'blue')"
update_env$rv$preamble_code <- preamble
update_env$rv$plot_codes <- list(p1 = first_plot, p2 = second_plot)
update_env$rv$active_plot_name <- "p2"
update_env$rv$current_code <- reconstitute_script(preamble, list(p1 = first_plot, p2 = second_plot))
update_env$pending_stat_changes <- character()
isolated_result <- update_env$update_plot_fn(second_edit)
assert_true(length(update_env$pending_stat_changes) == 0L,
            "A visual edit to one plot in a multi-plot script should not record a statistical change")
assert_true(identical(extract_tool_diff(isolated_result), paste0("- ", second_plot, "\n+ ", second_edit)),
            "Isolated multi-plot diff must exclude the preamble and inactive plot")
assert_true(identical(shiny::isolate(update_env$rv$plot_codes$p1), first_plot) &&
              identical(shiny::isolate(update_env$rv$plot_codes$p2), second_edit),
            "An isolated edit must preserve the inactive plot code")
update_env$rv$active_plot_name <- "p1"
first_edit <- "p1 <- ggplot(shared_data, aes(wt, mpg)) + geom_line()"
assert_true(identical(extract_tool_diff(update_env$update_plot_fn(first_edit)),
                      paste0("- ", first_plot, "\n+ ", first_edit)),
            "Switching plots must switch the diff baseline to that plot's previous block")
assert_true(identical(update_env$pending_stat_changes, "Layers: point → line"),
            paste("A statistical edit to the active plot should be recorded alone; got:",
                  paste(update_env$pending_stat_changes, collapse = " | ")))
assert_true(identical(update_env$pending_stat_figure, "p1"),
            "Multi-plot updates should record which figure changed")

cat("Checking deterministic statistical-change detection...\n")
base_code <- "p <- ggplot(mtcars, aes(wt, mpg, colour = factor(cyl))) +\n  geom_point(size = 2) +\n  geom_smooth(method = 'lm', se = FALSE) +\n  scale_y_continuous(name = 'MPG') +\n  theme_minimal()"
expect_changes <- function(new_code, expected, label) {
  actual <- statistical_changes(base_code, new_code)
  assert_true(identical(actual, expected),
              paste0(label, " — got: ", paste(actual, collapse = " | ")))
}
expect_changes(sub("size = 2", "size = 4, colour = 'red'", base_code), character(), "Visual layer settings")
expect_changes(sub("theme_minimal()", "theme_classic() + labs(title = 'Cars')", base_code, fixed = TRUE),
               character(), "Theme and labels")
expect_changes(sub("name = 'MPG'", "name = 'Miles per gallon'", base_code), character(), "Scale title")
expect_changes(gsub("\n  ", " ", base_code), character(), "Formatting only")
expect_changes(sub("colour =", "color =", base_code), character(), "Aesthetic spelling synonym")
expect_changes(sub("'lm'", "'loess'", base_code),
               "smooth layer: method: \"lm\" → \"loess\"", "Smoothing method")
expect_changes(sub("se = FALSE", "se = TRUE", base_code),
               "smooth layer: se: FALSE → TRUE", "Confidence band")
expect_changes(sub("aes(wt,", "aes(hp,", base_code, fixed = TRUE),
               "plot: x mapping: wt → hp", "Positional x mapping")
expect_changes(sub("geom_point(size = 2)", "geom_boxplot()", base_code, fixed = TRUE),
               "Layers: point, smooth → boxplot, smooth", "Geom replacement")
expect_changes(sub("theme_minimal()", "geom_smooth(method = 'loess', span = 0.5) + theme_minimal()", base_code, fixed = TRUE),
               c("Layers: point, smooth → point, smooth, smooth #2",
                 "smooth #2 layer: method = \"loess\"",
                 "smooth #2 layer: span = 0.5"),
               "Settings of a newly added layer")
expect_changes(sub("ggplot(mtcars,", "ggplot(subset(mtcars, cyl > 4),", base_code, fixed = TRUE),
               "plot: data: mtcars → subset(mtcars, cyl > 4)", "Data subset")
expect_changes(paste0("mtcars <- dplyr::filter(mtcars, hp < 200)\n", base_code),
               "Added — Data step: dplyr::filter(mtcars, hp < 200)", "Namespaced filter step")
expect_changes(sub("name = 'MPG'", "name = 'MPG', limits = c(10, 30)", base_code),
               "Added — Scale: scale_y_continuous(limits = c(10, 30))", "Scale limits remove data")
expect_changes(sub("theme_minimal()", "theme_minimal() + scale_x_log10()", base_code, fixed = TRUE),
               "Added — Scale: scale_x_log10()", "Log scale")
expect_changes(sub("theme_minimal()", "theme_minimal() + coord_cartesian(ylim = c(10, 30))", base_code, fixed = TRUE),
               character(), "Zooming with coord_cartesian keeps data")
assert_true(identical(statistical_changes(base_code, "p <- ggplot("), character()),
            "Unparseable code should not produce a statistical-change note")
assert_true(
  identical(statistical_changes(
    "p1 <- ggplot(mtcars, aes(wt, mpg)) + geom_point()\np2 <- ggplot(mtcars, aes(hp, mpg)) + geom_point()",
    "p1 <- ggplot(mtcars, aes(wt, mpg)) + geom_point()\np2 <- ggplot(mtcars, aes(disp, mpg)) + geom_point()"),
    "p2 plot: x mapping: hp → disp"),
  "Full scripts with several plots should attribute mapping changes to the right plot"
)
note <- format_statistical_note("plot: data: subset(df, x > 1 & `y` < 2)")
assert_true(grepl("- `plot: data: subset(df, x > 1 & 'y' < 2)`", note, fixed = TRUE),
            "Statistical notes should show code literally without breaking out of code spans")
assert_true(is.null(format_statistical_note(character())),
            "No note should be produced when nothing statistical changed")
assert_true(grepl("Undo last change", note, fixed = TRUE) && !grepl("in figure", note, fixed = TRUE),
            "Notes should point to Undo and omit the figure when none is given")
assert_true(grepl("Statistical change detected in figure `p2`",
                  format_statistical_note("Layers: point → line", "p2"), fixed = TRUE),
            "Multi-plot notes should name the figure")

cat("Checking that data values are never shared with the model...\n")
csv_path <- tempfile(fileext = ".csv")
utils::write.csv(data.frame(site = c("Leeds", "York"), dose = c(5, 10)), csv_path, row.names = FALSE)
blind_data <- data.frame(patient_id = c("P-001", "P-002", "P-003"), age = c(34, 51, 67),
                         arm = factor(c("Placebo", "Drug", "Drug")))
blind_code <- paste(
  "library(ggplot2)",
  "dm <- subset(user_data, age > 30)",
  "dm2 <- dm[dm$age > 40, ]",
  "ids <- unique(user_data$patient_id)",
  sprintf("sites <- read.csv('%s')", gsub("\\\\", "/", csv_path)),
  "my_cols <- c('red', 'blue')",
  "ready_cols <- c('navy', 'gold')",
  "n_drug <- sum(user_data$arm == 'Drug')",
  "strip_cols <- rep(c('#9ECAE1', '#FDAE6B'), c(n_drug, 1))",
  "arm_cols <- c('green', 'grey')",
  "arm_cols[1] <- as.character(user_data$arm[1])",
  "cars <- subset(mtcars, cyl > 4)",
  "p1 <- ggplot(dm2, aes(age, fill = arm)) + geom_histogram() + scale_fill_manual(values = arm_cols) + labs(caption = paste(ids, collapse = ',')) + geom_point(data = sites, aes(dose, dose), colour = my_cols[1]) + geom_point(data = cars, aes(wt, mpg), colour = ready_cols[1]) + theme(strip.background = element_rect(fill = strip_cols[1])) + labs(subtitle = n_drug)",
  "p2 <- ggplot(dm, aes(arm)) + geom_bar()",
  sep = "\n"
)
blind_split <- split_script(blind_code, extra_vars = list(user_data = blind_data))
blind_text <- extract_preamble_deps(blind_split$plot_codes[["p1"]], blind_split$plot_dep_contexts[["p1"]])
for (leaked in c("P-001", "34", "67", "Placebo", "Leeds", "10.4", "green")) {
  assert_true(!grepl(leaked, blind_text, fixed = TRUE),
              paste0("Data value '", leaked, "' must not be shared with the model"))
}
for (expected in c("# dm2: data.frame [2 rows x 3 cols] (values not shared)",
                   "age <numeric>", "arm <factor, 2 levels>", "patient_id <character, 2 distinct values>",
                   "site <character, 2 distinct values>", "mpg <numeric>",
                   "# ids: character derived from the data (values not shared)",
                   "# arm_cols: character derived from the data (values not shared)",
                   "my_cols <- c(\"red\", \"blue\")", "ready_cols <- c(\"navy\", \"gold\")",
                   "n_drug <- 2\n", "strip_cols <- c(\"#9ECAE1\", \"#9ECAE1\", \"#FDAE6B\")")) {
  assert_true(grepl(expected, blind_text, fixed = TRUE),
              paste0("Expected model context to include: ", expected))
}
unlink(csv_path)

cat("\nAll offline smoke checks passed.\n")