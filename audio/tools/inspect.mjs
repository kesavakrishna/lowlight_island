// Loudness over time for picking loop regions and cut points.
// Usage: node audio/tools/inspect.mjs <id or file> [seconds per column = 2] [from] [to]
// Prints the format, then one row per column: time, RMS dBFS bar, peak dBFS, and crest (peak - RMS)
// with "!" where a sudden loud event stands out (a voice, a bang, a bird right at the mic).
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { readWav } from "./wav.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");
const [arg, stepArg, fromArg, toArg] = process.argv.slice(2);
const file = fs.existsSync(arg) ? arg : path.join(root, "audio", "raw", arg + ".wav");
const s = readWav(file);
const step = Number(stepArg || 2), from = Number(fromArg || 0);
const n = s.ch[0].length, dur = n / s.rate, to = Math.min(Number(toArg || dur), dur);
console.log(`${path.basename(file)}: ${s.rate} Hz, ${s.ch.length} ch, ${dur.toFixed(1)} s`);
const dB = (v) => (v > 0 ? 20 * Math.log10(v) : -120);
let prev = null;
for (let t = from; t < to; t += step) {
  const a = Math.floor(t * s.rate), b = Math.min(n, Math.floor((t + step) * s.rate));
  let e = 0, p = 0;
  for (const x of s.ch) for (let i = a; i < b; i++) { e += x[i] * x[i]; p = Math.max(p, Math.abs(x[i])); }
  const r = dB(Math.sqrt(e / ((b - a) * s.ch.length))), pk = dB(p);
  const bar = "#".repeat(Math.max(0, Math.round((r + 60) / 1.5)));
  const jump = prev !== null && r - prev > 6 ? " ^" : "";
  console.log(`${t.toFixed(1).padStart(6)}s ${r.toFixed(1).padStart(6)} ${bar.padEnd(40)} pk ${pk.toFixed(1).padStart(6)} crest ${(pk - r).toFixed(0).padStart(3)}${pk - r > 24 ? " !" : ""}${jump}`);
  prev = r;
}
