source("tts.R")
assert <- function(condition) stopifnot(isTRUE(condition))
assert(identical(narration_text("**Points:** blue.\n\n```r\nsecret_code()\n```"), "Points: blue."))
assert(identical(narration_text("Changed the title.", "Statistical change: p < 0.05; -2.5 to 3.0."),
                 "Changed the title. Statistical change: p < 0.05; -2.5 to 3.0."))
assert(!grepl("https://", narration_text("See [source](https://example.org)."), fixed = TRUE))
assert(nchar(narration_text(strrep("word ", 1000), "Statistical method changed.")) <= 4000)
assert(endsWith(narration_text(strrep("word ", 1000), "Statistical method changed."),
                "Statistical method changed."))
assert(identical(last_assistant_text(list()), ""))
turn <- ellmer::Turn(role = "assistant", contents = list(ellmer::ContentText("Points are blue.")))
assert(identical(last_assistant_text(list(turn)), "Points are blue."))
cat("TTS text and turn extraction checks passed.\n")

local({
    source("global.R", local = TRUE)
    source("server.R", local = TRUE)
    definitions <- as.list(body(server))
    dispatch <- Filter(function(statement) {
        is.call(statement) && identical(statement[[1L]], as.name("<-")) &&
            identical(statement[[2L]], as.name("dispatch_chat_request"))
    }, definitions)[[1L]]
    narration <- character()
    mode <- "success"
    tools <- NULL
    rv <- shiny::reactiveValues(provider = "openai", current_code = "old", active_plot_name = "p")
    input <- list(tts_enabled = TRUE)
    chat_generation <- shiny::reactiveVal(1L)
    search_intent <- shiny::reactiveVal(FALSE)
    request_in_flight <- shiny::reactiveVal(FALSE)
    all_plot_warnings <- function() data.frame()
    set_request_controls_busy <- function(busy) request_in_flight(busy)
    display_chat_error <- function(error) invisible(NULL)
    chat_append <- function(id, response) response
    chat_append_message <- function(...) invisible(NULL)
    create_update_plot_tool <- function(callback) callback
    build_request_tools <- function(provider, tool, search) list(tool)
    update_plot_fn <- function(code) {
        if (mode == "tool-failure") return("Code error: test failure")
        rv$current_code <- code
        pending_stat_changes <<- "Statistical method changed."
        "Plot updated successfully."
    }
    pending_stat_changes <- character()
    pending_stat_figure <- NULL
    narrator <- list(cancel = function() invisible(NULL), speak = function(text) {
        narration <<- c(narration, text)
    })
    tts_status <- function(message) stop(message)
    fake_chat <- list(
        set_tools = function(value) { tools <<- value },
        set_system_prompt = function(value) invisible(NULL),
        get_system_prompt = function() "",
        get_turns = function() list(turn),
        stream_async = function(...) {
            if (mode == "failure") return(promises::promise_reject(simpleError("test failure")))
            if (mode != "no-update") tools[[1L]](paste0("new-", mode))
            if (mode == "stale") chat_generation(2L)
            promises::promise_resolve(NULL)
        }
    )
    chat_obj <- shiny::reactiveVal(fake_chat)
    eval(dispatch)
    run_request <- function() {
        shiny::isolate(dispatch_chat_request("Change the points."))
        deadline <- Sys.time() + 5
        while (shiny::isolate(request_in_flight()) && Sys.time() < deadline) later::run_now(0.1)
        assert(!shiny::isolate(request_in_flight()))
    }
    run_request()
    assert(length(narration) == 1L)
    assert(grepl("Points are blue.", narration[[1L]], fixed = TRUE))
    assert(grepl("Statistical method changed.", narration[[1L]], fixed = TRUE))
    for (scenario in c("tool-failure", "failure", "no-update", "stale")) {
        mode <- scenario
        run_request()
        assert(length(narration) == 1L)
    }
    input$tts_enabled <- FALSE
    mode <- "success"
    run_request()
    assert(length(narration) == 1L)
    cat("Completed-request narration eligibility checks passed without provider calls.\n")
})

local({
    messages <- list()
    cleanup <- NULL
    session <- list(
        sendCustomMessage = function(type, message) {
            messages[[length(messages) + 1L]] <<- list(type = type, message = message)
        },
        onSessionEnded = function(callback) { cleanup <<- callback }
    )
    controller <- new_browser_narrator(session)
    assert(controller$speak("Changed the points to blue."))
    assert(identical(messages[[1L]], list(type = "narration_speak",
                                        message = list(text = "Changed the points to blue."))))
    controller$cancel()
    assert(identical(messages[[2L]]$type, "narration_cancel"))
    cleanup()
    assert(!controller$speak("Closed session."))
    controller$cancel()
    assert(length(messages) == 2L)
    cat("Browser narrator message and session lifecycle checks passed.\n")
})