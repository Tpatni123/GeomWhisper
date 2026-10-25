narration_text <- function(markdown, note = NULL) {
  plain_text <- function(text) {
    if (is.null(text) || !nzchar(text)) return("")
    document <- xml2::read_xml(commonmark::markdown_xml(text))
    xml2::xml_remove(xml2::xml_find_all(document,
      "//*[local-name()='code_block' or local-name()='html_block' or local-name()='image']"))
    nodes <- xml2::xml_find_all(document, "//*[local-name()='text' or local-name()='code']")
    parts <- xml2::xml_text(nodes)
    parts <- parts[!grepl("^https?://", parts)]
    trimws(gsub("[[:space:]]+", " ", paste(parts, collapse = " ")))
  }
  main <- plain_text(markdown)
  statistical_note <- plain_text(note)
  text <- trimws(paste(main, statistical_note))
  if (nchar(text) > 4000L) {
    text <- paste0(substr(main, 1L, max(0L, 3900L - nchar(statistical_note))),
                   " Continued in the chat. ", statistical_note)
  }
  substr(text, 1L, 4000L)
}

last_assistant_text <- function(turns) {
  if (!length(turns)) return("")
  turn <- turns[[length(turns)]]
  if (!identical(S7::prop(turn, "role"), "assistant")) return("")
  contents <- S7::prop(turn, "contents")
  paste(vapply(Filter(function(content) inherits(content, c("ContentText", "ellmer::ContentText")), contents),
               function(content) S7::prop(content, "text"), ""), collapse = "\n")
}

new_browser_narrator <- function(session) {
  closed <- FALSE
  cancel <- function() {
    if (!closed) session$sendCustomMessage("narration_cancel", list())
  }
  speak <- function(text) {
    if (closed || !nzchar(text)) return(invisible(FALSE))
    session$sendCustomMessage("narration_speak", list(text = text))
    invisible(TRUE)
  }
  session$onSessionEnded(function() { closed <<- TRUE })
  list(speak = speak, cancel = cancel)
}