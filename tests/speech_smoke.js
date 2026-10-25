const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");

function checkBrowserSpeech(recognitionAvailable, synthesisAvailable = true) {
  const handlers = {};
  const events = {};
  const inputs = [];
  const utterances = [];
  const timers = new Map();
  let voiceChange;
  let cancelled = 0;
  let voices = [{ name: "Remote", lang: "en-US", localService: false, default: true },
    { name: "Local", lang: "en-US", localService: true }];
  const enabled = { checked: true };
  const document = {
    activeElement: { tagName: "DIV", closest: () => null },
    getElementById: id => (id === "tts_enabled" ? enabled : null)
  };
  class Recognition {
    start() { this.onstart(); }
    stop() { this.onend(); }
  }
  const window = recognitionAvailable ? { SpeechRecognition: Recognition } : {};
  if (synthesisAvailable) {
    window.SpeechSynthesisUtterance = class { constructor(text) { this.text = text; } };
    window.speechSynthesis = {
      cancel: () => { cancelled += 1; },
      getVoices: () => voices,
      addEventListener: (name, callback) => { voiceChange = callback; },
      speak: utterance => { utterances.push(utterance); utterance.onstart(); }
    };
  }
  const context = {
    document, window, navigator: {},
    console: { log() {}, warn() {}, error() {} },
    setTimeout: callback => { const key = {}; timers.set(key, callback); return key; },
    clearTimeout: key => timers.delete(key),
    $: () => ({ on: (name, selector, callback) => {
      events[name + (typeof selector === "string" ? selector : "")] = callback || selector;
    } }),
    Shiny: {
      addCustomMessageHandler: (name, callback) => {
        assert.equal(callback.length, 1, `${name} must satisfy Shiny's handler arity`);
        handlers[name] = callback;
      },
      setInputValue: (name, value) => inputs.push({ name, value })
    }
  };
  vm.runInNewContext(fs.readFileSync("www/speech.js", "utf8"), context);
  events["shiny:connected"]();
  handlers.narration_speak({ text: "Points are blue." });
  if (!synthesisAvailable) {
    assert.equal(inputs.at(-1).value.status, "unsupported");
    return;
  }
  assert.equal(utterances.length, 1);
  assert.equal(utterances[0].voice.name, "Local");
  assert.equal(utterances[0].volume, 0.8);
  assert.equal(utterances[0].rate, 1);
  assert.equal(inputs.at(-1).value.status, "playing");
  enabled.checked = false;
  const previousCancels = cancelled;
  events["change#tts_enabled"].call(enabled);
  assert(cancelled > previousCancels);
  utterances[0].onend();
  handlers.narration_speak({ text: "Disabled." });
  assert.equal(utterances.length, 1);
  enabled.checked = true;
  handlers.narration_speak({ text: "word ".repeat(100) });
  const chunks = [];
  while (utterances.length > 1) {
    const utterance = utterances.pop();
    chunks.push(utterance.text);
    assert(utterance.text.length <= 180);
    utterance.onend();
  }
  assert.equal(chunks.join(" "), "word ".repeat(100).trim());
  assert.equal(inputs.at(-1).value.status, "ended");
  voices = [];
  handlers.narration_speak({ text: "Wait for installed voices." });
  assert.equal(timers.size, 1);
  voices = [{ name: "Delayed local", lang: "en-GB", localService: true }];
  voiceChange();
  assert.equal(utterances.at(-1).voice.name, "Delayed local");
  assert.equal(timers.size, 0);
  utterances.at(-1).onerror({ error: "not-allowed" });
  assert.equal(inputs.at(-1).value.status, "blocked");
  voices = [{ name: "Cloud only", lang: "en-US", localService: false }];
  handlers.narration_speak({ text: "No remote fallback." });
  Array.from(timers.values())[0]();
  assert.equal(inputs.at(-1).value.status, "no-local-voice");
  timers.clear();
  voices = [];
  handlers.narration_speak({ text: "Cancelled while waiting." });
  handlers.narration_cancel({});
  assert.equal(timers.size, 0);
  const previousCount = utterances.length;
  voices = [{ name: "Local", lang: "en-US", localService: true }];
  voiceChange();
  assert.equal(utterances.length, previousCount);
  if (recognitionAvailable) {
    events.keydown({ key: " ", preventDefault() {} });
    assert(inputs.some(input => input.name === "tts_microphone"));
    handlers.narration_speak({ text: "Must not play over microphone." });
    assert.equal(utterances.length, previousCount);
  }
}

checkBrowserSpeech(true);
checkBrowserSpeech(false);
checkBrowserSpeech(false, false);
console.log("Local browser voices, delayed availability, chunking, cancellation, and microphone checks passed.");