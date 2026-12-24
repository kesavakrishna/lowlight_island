// Freesound helper for the sound pass (CC0 only). Credentials live outside the repo, one folder up:
//   ../freesound-key.txt   client_id=..., api_key=...
//   ../freesound-token.json  OAuth token (renewed here with its refresh_token)
// Usage (from the project folder):
//   node audio/tools/freesound.mjs search "footsteps gravel" [count] [extra filter]
//   node audio/tools/freesound.mjs pack <pack id>
//   node audio/tools/freesound.mjs get <id> [<id> ...]      originals into audio/raw/<id>.<type>, logged in audio/raw/sources.json
//   node audio/tools/freesound.mjs get --allow-by <id>      also accept CC BY (needs a credit in the game; owner-approved only)
// audio/raw/ is not committed; the processed files and audio/CREDITS.md are.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");
const secrets = process.env.FREESOUND_DIR || path.resolve(root, "..");
const raw = path.join(root, "audio", "raw");
const CC0 = 'license:"Creative Commons 0"';

function credentials() {
  const text = fs.readFileSync(path.join(secrets, "freesound-key.txt"), "utf8");
  const get = (k) => (text.match(new RegExp(k + "=(.*)")) || [])[1]?.replace(/[^A-Za-z0-9]/g, "") || "";
  return { id: get("client_id"), key: get("api_key") };
}

async function token() {
  const file = path.join(secrets, "freesound-token.json");
  let t = JSON.parse(fs.readFileSync(file, "utf8"));
  const age = (Date.now() - fs.statSync(file).mtimeMs) / 1000;
  if (age < (t.expires_in || 86400) - 600) return t.access_token;
  const c = credentials();
  const body = new URLSearchParams({ client_id: c.id, client_secret: c.key, grant_type: "refresh_token", refresh_token: t.refresh_token });
  const r = await fetch("https://freesound.org/apiv2/oauth2/access_token/", { method: "POST", body });
  if (!r.ok) throw new Error("token refresh failed: HTTP " + r.status);
  t = await r.json();
  fs.writeFileSync(file, JSON.stringify(t));
  return t.access_token;
}

async function api(url) {
  const sep = url.includes("?") ? "&" : "?";
  const r = await fetch("https://freesound.org/apiv2/" + url + sep + "token=" + credentials().key);
  if (!r.ok) throw new Error("HTTP " + r.status + " for " + url.split("?")[0]);
  return r.json();
}

const FIELDS = "id,name,username,license,duration,type,samplerate,channels,bitdepth,avg_rating,num_ratings,num_downloads,tags,pack,description";

function row(s) {
  const tags = (s.tags || []).slice(0, 6).join(",");
  return `${s.id}\t${s.duration.toFixed(1)}s\t${s.type} ${s.samplerate / 1000}k/${s.bitdepth || "-"}b ${s.channels}ch\t★${(s.avg_rating || 0).toFixed(1)}(${s.num_ratings}) ↓${s.num_downloads}\t${s.username}\t${s.name}\t[${tags}]`;
}

async function search(query, count = 15, extra = "") {
  const filter = encodeURIComponent(CC0 + (extra ? " " + extra : ""));
  const j = await api(`search/text/?query=${encodeURIComponent(query)}&filter=${filter}&sort=score&page_size=${count}&fields=${FIELDS}`);
  console.log(`${j.count} CC0 results for "${query}"`);
  for (const s of j.results) console.log(row(s));
}

async function pack(id) {
  const j = await api(`packs/${id}/sounds/?page_size=150&fields=${FIELDS}`);
  console.log(`${j.count} sounds in pack ${id}`);
  for (const s of j.results) console.log(row(s));
}

async function get(ids) {
  const allowBy = ids.includes("--allow-by");
  ids = ids.filter((i) => i !== "--allow-by");
  fs.mkdirSync(raw, { recursive: true });
  const logFile = path.join(raw, "sources.json");
  const log = fs.existsSync(logFile) ? JSON.parse(fs.readFileSync(logFile, "utf8")) : {};
  const bearer = await token();
  for (const id of ids) {
    const s = await api(`sounds/${id}/?fields=${FIELDS},url`);
    if (!/publicdomain\/zero/.test(s.license) && !(allowBy && /licenses\/by\/[0-9.]+\/?$/.test(s.license))) {
      console.log(`SKIP ${id}: not CC0 (${s.license})`);
      continue;
    }
    const out = path.join(raw, `${id}.${s.type}`);
    if (!fs.existsSync(out)) {
      // Freesound throttles bursts (HTTP 429): wait and retry, and pause between downloads.
      for (let attempt = 0; ; attempt++) {
        const r = await fetch(`https://freesound.org/apiv2/sounds/${id}/download/`, { headers: { Authorization: "Bearer " + bearer } });
        if (r.ok) {
          fs.writeFileSync(out, Buffer.from(await r.arrayBuffer()));
          break;
        }
        if (r.status !== 429 || attempt >= 5) throw new Error(`download ${id}: HTTP ${r.status}`);
        await new Promise((done) => setTimeout(done, 20000 * (attempt + 1)));
      }
      await new Promise((done) => setTimeout(done, 1500));
    }
    log[id] = { name: s.name, author: s.username, license: s.license, url: s.url, type: s.type, downloaded: new Date().toISOString().slice(0, 10) };
    fs.writeFileSync(logFile, JSON.stringify(log, null, 1));
    console.log(`got ${id} ${s.type} ${s.duration.toFixed(1)}s  ${s.username}: ${s.name}`);
  }
  fs.writeFileSync(logFile, JSON.stringify(log, null, 1));
}

const [cmd, ...args] = process.argv.slice(2);
if (cmd === "search") await search(args[0], Number(args[1] || 15), args[2] || "");
else if (cmd === "pack") await pack(args[0]);
else if (cmd === "get") await get(args);
else console.log("commands: search <query> [count] [filter] | pack <id> | get <id>...");
