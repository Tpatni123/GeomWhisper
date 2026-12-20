# GeomWhisper

GeomWhisper is a locally runnable Shiny application for conversational and
voice-driven `ggplot2` refinement. It supports OpenAI, Anthropic, Google
Gemini, and local Ollama models.

## First Look

In **GeomWhisper v1.0.3**, type or speak a request in **Chat with Plot**. For
the `mtcars` plot below, try "Add a trend line for each cylinder group."
**Web search** and **Voice output** are off by default.

![Chat with Plot, Web search and Voice output beside a scatterplot of fuel economy versus vehicle weight, colored by cylinder count.](images/geomwhisper-chat-and-plot.png)

### Load a dataset and an R script

1. In **Dataset**, choose **Upload File...** and select one or more CSV, XLSX,
   XLS, or RDS files. The first file is available as `user_data`. Each file
   also gets an R variable name based on its filename, shown in **Dataset**.
2. Open **Initial Plot Code**, upload an `.R` script or paste ggplot2 code,
   then click **Load Code**.

To try the example below, upload [lung.csv](examples/lung.csv) and
[lung_example.R](examples/lung_example.R). The script includes prompts for
refining the plot.

![Dataset and Initial Plot Code with lung.csv and lung_example.R uploaded, and the Load Code and Download Script-Prep Prompt buttons visible.](images/geomwhisper-upload-workflow.png)

## Architecture

```
Browser (Shiny UI)
  ├─ SpeechSynthesis (JS)      ← optional voice output; local English voices
  └─ Web Speech API (JS)       ← optional voice input; Chrome/Edge support
       │ voice transcript
       ▼
  Shiny Server (R)
       │ ellmer (R package)
       ▼
  LLM provider                   ← OpenAI / Anthropic / Google Gemini / Ollama
       │ tool call → R code
       ▼
  eval() → renderPlot() → back to browser
```

## Prerequisites

| Tool | Version | Install |
|------|---------|---------|
| **R** | 4.5.x (tested with 4.5.3) | https://cran.r-project.org |
| **Chrome or Edge** | Latest | Required only for voice input; typed chat works without voice support |
| **API key** | Cloud providers only | Required for OpenAI, Anthropic, or Google Gemini |
| **Ollama** | Latest | Required only when using a local Ollama model |

## Quick Start

### 1. Install and launch (Windows)

**Windows:** Run [GeomWhisper-Setup-1.0.3.exe](https://github.com/Tpatni123/GeomWhisper/releases/download/v1.0.3/GeomWhisper-Setup-1.0.3.exe).

- Detects whether R 4.5 is installed and, when necessary, offers to
     download and install R 4.5.3 from CRAN.
- Launches GeomWhisper after installation. On its first launch, the application
     installs the exact R package versions it is tested with into its own library
     (`%LOCALAPPDATA%\GeomWhisper\R\<R version>\library`), separate from your
     personal R library; this can take a few minutes and requires internet access.

### 2. Choose your LLM provider

When you launch the app, select one:
- **OpenAI** — Requires: [API key](https://platform.openai.com/api-keys)
- **Anthropic** — Requires: [API key](https://console.anthropic.com/settings/keys)
- **Google Gemini** — Requires: [API key](https://aistudio.google.com/app/apikey)
- **Ollama** — Requires [Ollama](https://ollama.ai) running locally and the
     selected model installed, for example `ollama pull llama3.1` followed by
     `ollama serve`.

## Prepare an Existing R Script

Use the **Download Script-Prep Prompt** button in **Initial Plot Code** when
you have an existing R script that needs to be adapted for GeomWhisper. Paste
the downloaded prompt and your script into an AI assistant you trust, then
review the returned script before uploading or pasting it into the app.

The prompt asks the assistant to make the script compatible with GeomWhisper:

- replace file-loading code and hardcoded paths with the uploaded-data variables;
- use `user_data` for the first uploaded dataset and the variable names shown
     in the Dataset panel for additional datasets;
- assign a single plot to `p`, or use descriptive names for multiple plot
     objects;
- remove interactive display and export calls such as `print()`, `ggsave()`,
     `pdf()`, `png()`, and `dev.off()`.

This helper prepares code; it does not validate that an AI-generated analysis
is statistically correct. Inspect the result, test it on appropriate data, and
do not paste patient-level data, secrets, or other sensitive content into an
external AI service unless that use is approved for your environment.

## Data and Plot Code

- Uploads are limited to 50 MB. You can upload multiple CSV, XLSX, XLS, or RDS
     files in one selection.
- Excel files load their first sheet by default. For additional sheets in the
     first uploaded Excel file, use
     `readxl::read_excel(user_data_path, sheet = "SheetName")` in plot code.
- A single plot script must assign a `ggplot` object to `p` or end with a bare
     `ggplot(...)` expression. Scripts may define multiple plot objects; `p` is
     listed first and the remaining figures are selectable by name.
- Export the active plot as PNG, PDF, or SVG from the **Export Plot** panel.
- Upload a Markdown file in **Journal Skills** to include figure-style
     requirements in each model request.

## Usage

1. To allow internet lookup, check **Web search** above the chat. It remains
   enabled until you manually uncheck it. OpenAI, Anthropic, and Google Gemini
   use their native search tools; Ollama remains local-only.

   Web search uses the full context already available to the selected model.
   Provider-generated queries may therefore include conversation text, plot
   code, column names and types, row counts and numbers of categories, helper
   values from setup code (including counts and colour lists computed from the
   data), and error messages. Individual data values are never sent: not rows,
   ranges of data columns, or category values. Search may incur
   provider-specific charges.

2. Press the **Space bar** to start or stop voice input. When recognition
     finishes, the transcript is sent to chat automatically. Voice controls work
     in Chrome or Edge when the cursor is not in a text field.

3. Or **type a command** in the chat box and click Send.

4. The plot updates in real time. Use **Undo** to revert and **Reset** to return
     to the default plot.

Web search is never enabled silently and the app does not silently retry a
failed searched request without search. The app does not add a separate
citations panel; provider-required attribution may still appear in responses.

## Local Settings and Code Execution

### Optional Spoken Changes (Browser Speech)

The **Voice output** checkbox in **Chat with Plot** can read successful plot-edit
responses and statistical change notes aloud using the browser SpeechSynthesis
API. Speech is off by default. No Python, Piper runtime, account, or separate
voice-model download is required by the app.

Enable **Voice output**. Speech uses normal speed and 80% playback volume.
Uncheck it to stop speech. New requests, plot/code/chat changes, microphone
startup, and disconnection also stop narration. Failed requests and answers
that do not edit the plot are not narrated.

Only English voices reported as local by the browser are used, preferring its
default English voice, then US English. No remote voice is selected as a fallback.
Voice availability, naturalness, and scientific pronunciation vary by OS and
browser; the sound is not guaranteed to match Piper / Lessac-medium. If no local
English voice is available, install one in your OS speech settings or try another
browser. Unsupported or blocked playback shows a brief notification and does
not prevent plotting or chat. Voice output works independently of voice input.

Narration text is sent to the browser but no audio files or models are generated
or stored by the app. Local voice output does not make cloud LLM requests or
browser speech recognition offline. Avoid narrating sensitive identifiers in
shared spaces. Narration is bounded to 4,000 characters and is not a statistically
validated description or a screen-reader replacement; inspect the plot, code,
and warnings, including pronunciation of scientific terms.

Verification: `Rscript tests/tts_smoke.R`, `Rscript tests/offline_smoke.R`,
`node --check www/speech.js`, and `node tests/speech_smoke.js`. These checks do
not require Python or an LLM call and do not assess audible voice quality.

Provider settings, including API keys and model selections, are saved as JSON in
the R user configuration directory so they can be restored on the next launch.
The file is not encrypted; use an operating-system account you trust and revoke
or rotate keys that may have been exposed.

The app evaluates uploaded and model-generated R code in its local R process to
render plots. Only upload scripts and use model providers that you trust.

## Rate Limits

Provider pricing and quotas change over time. Consult the current provider
documentation for [OpenAI](https://openai.com/pricing),
[Anthropic](https://www.anthropic.com/pricing), and
[Google Gemini](https://ai.google.dev/gemini-api/docs/pricing). Ollama has no
hosted-provider quota, but local capacity depends on the selected model and
your hardware.

## Reviewer-Friendly Verification

Run the offline checks from the repository root:

```bash
Rscript tests/offline_smoke.R
Rscript tests/tts_smoke.R
node tests/speech_smoke.js
```

`offline_smoke.R` verifies local helper functions, safe evaluation of valid and
invalid `ggplot2` code, the code diff, statistical-change notes, and that
individual data values are not shared with the model. `tts_smoke.R` and
`speech_smoke.js` check narration text and the browser speech integration with
simulated voices. None of these checks require live API keys, start the Shiny
interface, record or play speech, or call an LLM provider.

The R checks need the app's packages in your R library. To use the exact pinned
versions instead, as GitHub Actions does with R 4.5.3, install them into the
GeomWhisper library first:

```bash
Rscript --vanilla install_deps.R
Rscript --vanilla -e "source('install_deps.R'); invisible(use_geomwhisper_library()); source('tests/offline_smoke.R')"
```

## Support and Contribution

- Contribution guidance is in [CONTRIBUTING.md](CONTRIBUTING.md).
- The software citation metadata is in [CITATION.cff](CITATION.cff).
- The manuscript source is [paper/paper.md](paper/paper.md), with
     references in [paper/paper.bib](paper/paper.bib) and a rendered preview in
     [paper/paper.html](paper/paper.html).
- The repository is licensed under GPL-3.0; see [LICENSE](LICENSE).
- Report bugs, feature requests, and support questions through the public issue
     tracker.

## Project Structure

```
repo/
├── .github/
│   └── workflows/
│       ├── draft-pdf.yml        # Manuscript PDF build
│       └── r-review-checks.yml  # CI: pinned packages, offline and speech checks
├── examples/
│   ├── lung.csv          # Example dataset
│   └── lung_example.R    # Example plot script and refinement prompts
├── images/               # README screenshots
├── paper/
│   ├── images/
│   │   └── geomwhisper_*.png         # Manuscript figures
│   ├── paper.md                       # Manuscript source
│   ├── paper.html                     # Rendered manuscript preview
│   ├── paper_files/                   # HTML preview assets
│   ├── paper.bib                      # Manuscript bibliography
│   └── plot_workflow.R                # Workflow figure script
├── installer/
│   ├── GeomWhisper-Setup-1.0.*.exe    # Earlier Windows installers (current: GitHub Releases)
│   ├── GeomWhisper-macOS-1.0.1.dmg    # macOS installer
│   └── macos/                         # macOS app and DMG build scripts
├── www/
│   ├── speech.js         # Browser voice input and voice output
│   └── styles.css        # UI styles
├── tests/
│   ├── offline_smoke.R   # Offline helper, diff, and data-privacy checks
│   ├── tts_smoke.R       # Narration text and session checks
│   └── speech_smoke.js   # Browser speech checks (Node.js)
├── skills/
│   ├── apa.md            # APA journal style skill
│   └── nature.md         # Nature journal style skill
├── CITATION.cff          # Software citation metadata
├── CONTRIBUTING.md       # Contribution and support guidance
├── global.R              # Shared config, chat creation, tool definitions
├── install_deps.R        # Pinned R package snapshot and private library
├── tts.R                 # Voice output narration text
├── LICENSE               # GPL-3.0 license
├── ui.R                  # Shiny UI
├── server.R              # Shiny server
├── ggplot Voice Copilot Conv.iss  # Windows installer (Inno Setup) script
├── launch.ps1            # Windows PowerShell launcher (R detection, package install)
├── start.bat             # Windows launcher entry point
└── README.md
```
