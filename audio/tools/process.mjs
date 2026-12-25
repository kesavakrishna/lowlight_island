// Turns the Freesound originals in audio/raw/ into the game's sounds, following audio/tools/recipe.json.
// Plain Node, no dependencies: reads WAV (16/24/32-bit integer or 32-bit float, any channel count),
// writes 16-bit WAV. Operations per entry:
//   "slice": cut single footsteps / hits out of a sequence (onset detection), up to "count" takes
//   "loop":  a seamless loop of "length" seconds from "start" (the tail is cross-faded into the head)
//   "cut":   one piece, [start, start+length], with short fades
// Everything is high-passed at 40 Hz (rumble) and levelled: one-shots to "rms" dBFS over their loud part,
// loops to "rms" dBFS overall, peaks kept under -1 dBFS.
// Usage: node audio/tools/process.mjs [name-prefix ...]     (no prefix: everything)
// Then it writes audio/CREDITS.md from audio/raw/sources.json for every source the recipe uses.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { readWav, writeWav } from "./wav.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");
const raw = path.join(root, "audio", "raw");
const recipe = JSON.parse(fs.readFileSync(path.join(root, "audio", "tools", "recipe.json"), "utf8"));
const sourcesFile = path.join(raw, "sources.json");
const sources = fs.existsSync(sourcesFile) ? JSON.parse(fs.readFileSync(sourcesFile, "utf8")) : {};

// ---- DSP ----------------------------------------------------------------------------------------
function biquad(x, rate, type, f, q = 0.707) {
  const w = (2 * Math.PI * f) / rate, cos = Math.cos(w), alpha = Math.sin(w) / (2 * q);
  let b0, b1, b2;
  if (type === "high") { b0 = (1 + cos) / 2; b1 = -(1 + cos); b2 = (1 + cos) / 2; }
  else { b0 = (1 - cos) / 2; b1 = 1 - cos; b2 = (1 - cos) / 2; }
  const a0 = 1 + alpha, a1 = -2 * cos, a2 = 1 - alpha;
  const y = new Float32Array(x.length);
  let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  for (let i = 0; i < x.length; i++) {
    const v = (b0 * x[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0;
    x2 = x1; x1 = x[i]; y2 = y1; y1 = v; y[i] = v;
  }
  return y;
}

// 96/192 kHz originals come down to 48 kHz (low-pass twice, then keep every k-th sample).
function downsample(s) {
  let k = 1;
  while (s.rate / (k * 2) >= 48000 && (s.rate / (k * 2)) % 1 === 0) k *= 2;
  if (k === 1) return s;
  const rate = s.rate / k;
  const ch = s.ch.map((x) => {
    let y = biquad(biquad(x, s.rate, "low", rate * 0.45), s.rate, "low", rate * 0.45);
    const out = new Float32Array(Math.floor(y.length / k));
    for (let i = 0; i < out.length; i++) out[i] = y[i * k];
    return out;
  });
  return { rate, ch };
}

const db = (v) => Math.pow(10, v / 20);
const mono = (ch) => {
  if (ch.length === 1) return [ch[0]];
  const m = new Float32Array(ch[0].length);
  for (const x of ch) for (let i = 0; i < m.length; i++) m[i] += x[i] / ch.length;
  return [m];
};
const slice = (ch, a, b) => ch.map((x) => x.slice(Math.max(0, a), Math.min(x.length, b)));
const peak = (ch) => Math.max(...ch.map((x) => x.reduce((m, v) => Math.max(m, Math.abs(v)), 0)));
function rms(ch, top = 1.0) {
  // RMS over the loudest `top` fraction of 10 ms blocks (one-shots: their body, not their silence).
  const block = 480, energies = [];
  for (let i = 0; i + block <= ch[0].length; i += block) {
    let e = 0;
    for (const x of ch) for (let j = i; j < i + block; j++) e += x[j] * x[j];
    energies.push(e / (block * ch.length));
  }
  if (!energies.length) return 0;
  energies.sort((a, b) => b - a);
  const n = Math.max(1, Math.round(energies.length * top));
  return Math.sqrt(energies.slice(0, n).reduce((a, b) => a + b, 0) / n);
}
function level(ch, target, top) {
  const r = rms(ch, top) || 1e-9;
  let g = db(target) / r;
  const p = peak(ch) * g;
  if (p > db(-1)) g *= db(-1) / p;
  return { ch: ch.map((x) => x.map((v) => v * g)), gain: 20 * Math.log10(g) };
}
function fade(ch, inS, outS, rate) {
  const fi = Math.round(inS * rate), fo = Math.round(outS * rate);
  for (const x of ch) {
    for (let i = 0; i < fi && i < x.length; i++) x[i] *= i / fi;
    for (let i = 0; i < fo && i < x.length; i++) x[x.length - 1 - i] *= Math.sin((0.5 * Math.PI * i) / fo);
  }
  return ch;
}

// Onsets: a 5 ms envelope rising past `threshold` (relative to the file's loud steps) after `gap` s.
function onsets(x, rate, threshold, gap) {
  const hop = Math.round(rate * 0.005), env = [];
  for (let i = 0; i + hop <= x.length; i += hop) {
    let e = 0;
    for (let j = i; j < i + hop; j++) e = Math.max(e, Math.abs(x[j]));
    env.push(e);
  }
  const sorted = [...env].sort((a, b) => b - a);
  const loud = sorted[Math.floor(sorted.length * 0.01)] || 1;
  const quiet = sorted[Math.floor(sorted.length * 0.5)] || 0;
  const on = [];
  let last = -1e9;
  for (let k = 2; k < env.length; k++) {
    const t = k * hop;
    if (env[k] > loud * threshold && env[k] > quiet * 4 && env[k - 2] < env[k] * 0.6 && t - last > gap * rate) {
      // start a little before the rise, at the envelope's last quiet point
      let s = k;
      while (s > 0 && env[s - 1] < env[k] * 0.25 && k - s < 6) s--;
      on.push(Math.max(0, (s - 2) * hop));
      last = t;
    }
  }
  return on;
}

function sliceSteps(s, o, rate) {
  const x = mono(s.ch)[0];
  const starts = onsets(x, rate, o.threshold ?? 0.25, o.gap ?? 0.28);
  const takes = [];
  for (let i = 0; i < starts.length; i++) {
    const a = starts[i];
    const end = Math.min(i + 1 < starts.length ? starts[i + 1] - Math.round(0.02 * rate) : x.length, a + Math.round((o.max ?? 0.7) * rate));
    if (end - a < 0.12 * rate) continue;
    const piece = fade(slice(s.ch, a, end), 0.003, Math.min(0.12, (end - a) / rate * 0.4), rate);
    if (peak(piece) > 0.995) continue;  // clipped
    takes.push({ piece, loud: rms(piece, 0.3), t: a / rate });
  }
  // Skip the outliers (very quiet scuffs, very loud stomps): keep the middle of the loudness range.
  takes.sort((p, q) => p.loud - q.loud);
  const lo = Math.floor(takes.length * 0.15), hi = Math.ceil(takes.length * 0.9);
  let keep = takes.slice(lo, hi);
  if (keep.length < 3) keep = takes;
  keep.sort((p, q) => p.t - q.t);
  // Spread the picks across the recording.
  const count = Math.min(o.count ?? 8, keep.length), picks = [];
  for (let i = 0; i < count; i++) picks.push(keep[Math.floor((i * keep.length) / count)]);
  return picks.map((p) => p.piece);
}

function makeLoop(s, o, rate) {
  const len = Math.round(o.length * rate), xf = Math.round((o.crossfade ?? 3) * rate);
  const a = Math.round((o.start ?? 0) * rate);
  const total = s.ch[0].length;
  if (a + len + xf > total) throw new Error(`loop needs ${(a + len + xf) / rate}s, source has ${total / rate}s`);
  return s.ch.map((x) => {
    const out = x.slice(a, a + len);
    // equal-power: the piece after the loop end fades out over the head, which fades in
    for (let i = 0; i < xf; i++) {
      const t = i / xf;
      out[i] = x[a + i] * Math.sin(t * Math.PI / 2) + x[a + len + i] * Math.cos(t * Math.PI / 2);
    }
    return out;
  });
}

// ---- run ----------------------------------------------------------------------------------------
const wanted = process.argv.slice(2);
const used = new Set();
for (const [name, r] of Object.entries(recipe)) {
  if (name.startsWith("_")) continue;
  for (const src of [].concat(r.src)) used.add(String(src));
  if (wanted.length && !wanted.some((w) => name.startsWith(w))) continue;
  const outBase = path.join(root, "audio", name);
  let pieces = [];
  for (const src of [].concat(r.src)) {
    let s = downsample(readWav(path.join(raw, `${src}.wav`)));
    if (r.mono) s = { rate: s.rate, ch: mono(s.ch) };
    if (r.channel !== undefined) s = { rate: s.rate, ch: [s.ch[Math.min(r.channel, s.ch.length - 1)]] };
    s.ch = s.ch.map((x) => biquad(x, s.rate, "high", r.highpass ?? 40));
    if (r.lowpass) s.ch = s.ch.map((x) => biquad(x, s.rate, "low", r.lowpass));
    if (r.from !== undefined || r.to !== undefined) s.ch = slice(s.ch, Math.round((r.from ?? 0) * s.rate), Math.round((r.to ?? 1e9) * s.rate));
    if (r.slice) pieces.push(...sliceSteps(s, r.slice, s.rate).map((p) => ({ rate: s.rate, ch: p })));
    else if (r.loop) pieces.push({ rate: s.rate, ch: makeLoop(s, r.loop, s.rate), loop: true });
    else if (r.cut) for (const c of [].concat(r.cut)) {
      const a = Math.round(c[0] * s.rate), b = Math.round((c[0] + c[1]) * s.rate);
      pieces.push({ rate: s.rate, ch: fade(slice(s.ch, a, b), 0.005, Math.min(0.3, c[1] * 0.2), s.rate) });
    }
  }
  if (r.slice) pieces = pieces.slice(0, r.slice.total ?? 99);
  // clear old takes of this entry
  if (pieces.length > 1 || r.slice) {
    if (fs.existsSync(outBase)) for (const f of fs.readdirSync(outBase)) if (/\.(wav|ogg|import)$/.test(f)) fs.rmSync(path.join(outBase, f));
  }
  const report = [];
  pieces.forEach((p, i) => {
    const lv = level(p.ch, r.rms ?? (p.loop ? -26 : -18), p.loop ? 1.0 : 0.3);
    const file = pieces.length > 1 || r.slice ? path.join(outBase, String(i + 1).padStart(2, "0") + ".wav") : outBase + ".wav";
    fs.rmSync(file.replace(/wav$/, "ogg"), { force: true });   // the game would play the old one
    writeWav(file, p.rate, lv.ch);
    report.push(`${(p.ch[0].length / p.rate).toFixed(2)}s`);
  });
  console.log(`${name}: ${pieces.length} file(s) [${report.join(" ")}]`);
}

function licence(url) {
  if (/publicdomain\/zero/.test(url)) return "CC0 1.0";
  const m = url.match(/licenses\/by\/([0-9.]+)/);
  return m ? "**CC BY " + m[1] + "**" : url;
}

// ---- credits ------------------------------------------------------------------------------------
const lines = ["# Sound credits", "", "The sounds in this folder are made from Freesound recordings. Almost all are **CC0 1.0** (public domain), which needs no credit;", "this list records where each one came from and when it was downloaded.", "", "**Credit required:** recordings under **CC BY** must stay credited, here and in the game (the credit line on the main menu).", "", "| Freesound id | Recording | Author | Licence | Downloaded |", "|---|---|---|---|---|"];
for (const id of [...used].sort((a, b) => a - b)) {
  const s = sources[id];
  if (!s) { console.log("WARNING: no source record for " + id); continue; }
  lines.push(`| [${id}](${s.url}) | ${s.name.replace(/\|/g, "/")} | ${s.author} | [${licence(s.license)}](${s.license}) | ${s.downloaded} |`);
}
fs.writeFileSync(path.join(root, "audio", "CREDITS.md"), lines.join("\n") + "\n");
