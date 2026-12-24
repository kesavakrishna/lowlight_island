// Downloads the CC0 MakeHuman files the passenger is built from (player/build_passenger.gd) into a folder
// beside this project (default ../makehuman), outside git like audio/raw:
//   node player/tools/fetch-makehuman.mjs [folder]
// Sources (all CC0, see player/CREDITS.md):
//   * github.com/makehumancommunity/makehuman (data/: base mesh, skeleton, weights, macro targets;
//     LICENSE.ASSETS.md is CC0 1.0)
//   * static.makehumancommunity.org asset packs: "MakeHuman system assets" (clothes, shoes, hair,
//     eyebrows, eyelashes, eyes, skins), shared under CC0.
// Needs `tar` (Windows 10+ ships bsdtar, which unpacks zip files).
import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";

const here = path.dirname(new URL(import.meta.url).pathname.replace(/^\/(\w:)/, "$1"));
const dest = path.resolve(process.argv[2] || path.join(here, "../../../makehuman"));
const RAW = "https://raw.githubusercontent.com/makehumancommunity/makehuman/master/makehuman/data/";
const BASE = ["3dobjs/base.obj", "rigs/default.mhskel", "rigs/default_weights.mhw"];
for (const t of ["caucasian-male-young", "african-male-young", "asian-male-young",
	"universal-male-young-maxmuscle-averageweight", "universal-male-young-averagemuscle-minweight",
	"universal-male-young-averagemuscle-maxweight", "universal-male-young-minmuscle-averageweight",
	"caucasian-male-old", "african-male-old", "asian-male-old", "universal-male-old-maxmuscle-averageweight"])
	BASE.push(`targets/macrodetails/${t}.target`);
const PACK = "https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip";

async function get(url, file) {
	if (fs.existsSync(file)) return;
	const res = await fetch(url);
	if (!res.ok) throw new Error(`${url}: HTTP ${res.status}`);
	fs.mkdirSync(path.dirname(file), { recursive: true });
	fs.writeFileSync(file, Buffer.from(await res.arrayBuffer()));
	console.log("got", path.relative(dest, file));
}

fs.mkdirSync(path.join(dest, "base"), { recursive: true });
for (const f of BASE) await get(RAW + f, path.join(dest, "base", path.basename(f)));
const zip = path.join(dest, "dl", "system_assets.zip");
await get(PACK, zip);
if (!fs.existsSync(path.join(dest, "sys", "clothes"))) {
	fs.mkdirSync(path.join(dest, "sys"), { recursive: true });
	execFileSync("tar", ["-xf", zip, "-C", path.join(dest, "sys")], { stdio: "inherit" });
}
console.log("MakeHuman files ready in", dest);
