# Player body: sources and licences

**The survivor** (`player/survivor/`: your hands and your teammates' bodies, 24 December 2026) was sculpted, painted and animated for this game. It uses no outside assets.

The rest of this page is about the earlier passenger, which the game doesn't use.

`player/passenger/Passenger.scn` is built by `player/build_passenger.gd` from MakeHuman assets. Every asset used is **CC0 1.0**: no attribution is required, and it is credited here anyway. MakeHuman's program code is AGPL. None of that code is used: the build script reads the data files only.

| Part | MakeHuman asset | Source |
|---|---|---|
| Body mesh | `3dobjs/base.obj` (hm08) | github.com/makehumancommunity/makehuman, `makehuman/data/` (`LICENSE.ASSETS.md`: CC0 1.0) |
| Body shape | `targets/macrodetails/` caucasian, african and asian male young; universal male young, max muscle, average weight | same |
| Skeleton and weights | `rigs/default.mhskel`, `rigs/default_weights.mhw` | same |
| Shirt and jeans | `clothes/male_casualsuit03` | "MakeHuman system assets" pack, files.makehumancommunity.org/asset_packs/makehuman_system_assets/ (each file's header: "explicitly released as CC0 in september 2020") |
| Shoes | `clothes/shoes01` | same |
| Hair | `hair/short02` | same |
| Eyebrows, eyelashes | `eyebrows/eyebrow001`, `eyelashes/eyelashes01` | same |
| Eyes | `eyes/high-poly`, `eyes/materials/brown_eye.png` | same |
| Skin texture | `skins/young_caucasian_male` | same |

Copyright holders at the time of the CC0 release: Data Collection AB, Joel Palmius, Jonas Hauquier.

Fetch the files with `node player/tools/fetch-makehuman.mjs`. They go to `../makehuman`, outside git. Community assets on the MakeHuman site are often CC-BY: use only the system pack and the files listed above.
