// WAV reading and writing for the sound tools (no dependencies).
import fs from "node:fs";
import path from "node:path";

// ---- WAV in/out ---------------------------------------------------------------------------------
export function readWav(file) {
  const b = fs.readFileSync(file);
  if (b.toString("ascii", 0, 4) !== "RIFF" || b.toString("ascii", 8, 12) !== "WAVE") throw new Error(file + ": not a WAV");
  let pos = 12, fmt = null, data = null;
  while (pos + 8 <= b.length) {
    const id = b.toString("ascii", pos, pos + 4);
    let size = b.readUInt32LE(pos + 4);
    if (pos + 8 + size > b.length) size = b.length - pos - 8;  // truncated header sizes happen
    if (id === "fmt ") {
      let format = b.readUInt16LE(pos + 8);
      const bits = b.readUInt16LE(pos + 22);
      if (format === 0xfffe) format = b.readUInt16LE(pos + 32);  // WAVE_FORMAT_EXTENSIBLE: sub-format
      fmt = { format, channels: b.readUInt16LE(pos + 10), rate: b.readUInt32LE(pos + 12), bits };
    } else if (id === "data") data = b.subarray(pos + 8, pos + 8 + size);
    pos += 8 + size + (size & 1);
  }
  if (!fmt || !data) throw new Error(file + ": no fmt/data");
  const bytes = fmt.bits / 8, frames = Math.floor(data.length / (bytes * fmt.channels));
  const ch = Array.from({ length: fmt.channels }, () => new Float32Array(frames));
  for (let i = 0; i < frames; i++) {
    for (let c = 0; c < fmt.channels; c++) {
      const o = (i * fmt.channels + c) * bytes;
      let v;
      if (fmt.format === 3) v = bytes === 8 ? data.readDoubleLE(o) : data.readFloatLE(o);
      else if (bytes === 2) v = data.readInt16LE(o) / 32768;
      else if (bytes === 3) v = data.readIntLE(o, 3) / 8388608;
      else if (bytes === 4) v = data.readInt32LE(o) / 2147483648;
      else if (bytes === 1) v = (data[o] - 128) / 128;
      ch[c][i] = v;
    }
  }
  return { rate: fmt.rate, ch };
}

export function writeWav(file, rate, ch) {
  const frames = ch[0].length, n = ch.length;
  const b = Buffer.alloc(44 + frames * n * 2);
  b.write("RIFF", 0); b.writeUInt32LE(36 + frames * n * 2, 4); b.write("WAVE", 8);
  b.write("fmt ", 12); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(n, 22);
  b.writeUInt32LE(rate, 24); b.writeUInt32LE(rate * n * 2, 28); b.writeUInt16LE(n * 2, 32); b.writeUInt16LE(16, 34);
  b.write("data", 36); b.writeUInt32LE(frames * n * 2, 40);
  let o = 44;
  for (let i = 0; i < frames; i++)
    for (let c = 0; c < n; c++) {
      // TPDF dither to 16 bits
      const d = (Math.random() - Math.random()) / 32768;
      b.writeInt16LE(Math.max(-32768, Math.min(32767, Math.round((ch[c][i] + d) * 32767))), o);
      o += 2;
    }
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, b);
}

