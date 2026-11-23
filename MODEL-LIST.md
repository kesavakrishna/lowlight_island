**v4 update.** Read README.md for the current playable version. The 64 new environment models are integrated. The v3 handoff below records earlier work.

# Lowlight Island v3: models still to make (for Astra)

Updated 20 November 2026 after playtesting. None of these exist yet; the game currently draws each one with a stand-in. Every description is written so it can be pasted into a 3D generator as a prompt.

## Style for every model

> Realistic, slightly stylised alien-rainforest look, like the jungles of Avatar: Frontiers of Pandora. Natural shapes, clean silhouettes, matte materials (not glossy), soft colour variation, no text or logos. Mostly natural greens and browns. Alien colour comes only where a description asks for it.

## What I need back for each model

- **File:** one `.glb` per model, named exactly as below (for example `Purple Bamboo Stand A.glb`).
- **Scale and placement:**
  - Real size in metres, with Y up.
  - The base sits at ground level at the origin (0, 0, 0).
  - Roots and rock bases can go a little below ground; nothing floats.
- **Triangle budget:**

  | Model type | Budget |
  |---|---|
  | Large tree, tower or cliff piece | under 20k |
  | Small tree | under 8k |
  | Shrub | under 3k |
  | Ground plant | under 1.2k (these are used thousands of times) |
- **Textures:** up to 2048 px. A base colour map is enough; normal and roughness maps are welcome.
- **Separate materials** where possible, named:
  - `Wood` or `Rock` for the solid part
  - `Foliage` for leaves
  - `Petals` for flowers
  - `Moss` for moss
  - `Glow` for anything meant to glow at night
- **No needle-thin geometry.** Leaves, needles and tendrils should be at least a few centimetres wide, or merged into solid clumps. In playtesting, a shrub made of hundreds of hair-thin needles flickered into specks of light at night.
- **Trees and big shrubs:** if Astra can make it, also send a simpler copy named `<Name> distant.glb` at 10–15% of the triangles. If not, I'll make it.

Collision, climbing routes and the in-game version are done on my side after the models arrive.

## Priority A: the main look (make these first)

### Rocks

| Name | Size | Description |
|---|---|---|
| **Karst Tower A** | 30–40 m tall, 14–18 m wide | A tall free-standing limestone tower rising out of jungle. Warm tan-to-cream rock in horizontal layers 0.5–1.5 m thick, broken by vertical cracks into big square blocks. Some layers stick out as ledges, others undercut as overhangs, with a few shallow cave pockets. Dark grey-brown water stains run down from the ledges, and the base is darker and damp. The top is rounded and covered in thick moss, with room for a few small trees. Straight, slightly tapering column. |
| **Karst Tower B** | 25–35 m tall | Same rock as Tower A, but leaning slightly, with a deep vertical split down one side and a broken stepped top. |
| **Bedded Cliff Straight** | 20 m wide, 18 m tall, 6 m deep | One straight section of limestone cliff wall, built to repeat side by side. Horizontal tan rock layers with vertical cracks, 3–5 ledges with moss and small ferns, a couple of overhangs, and fallen rubble at the foot. The left and right edges must line up when placed next to another copy. The back can be rough because it's buried. |
| **Bedded Cliff Outer Corner** | 12 m wide each way, 18 m tall | A 90° outward corner of the same cliff, with layers matching the straight section so they join. |
| **Waterfall Lip** | 10 m wide, 4 m tall | The block at the top of a waterfall: tan limestone with a worn notch 3 m wide in the middle where water pours over. The notch rock is smooth, dark and wet; the shoulders on each side are mossy. |
| **Plunge Pool Rim** | 15–20 m across | A broken ring of large blocky mossy limestone rocks around the pool at the foot of a waterfall, open on one side where the stream leaves. Rocks 1–3 m tall, dark and wet where they meet the water. |
| **Mossy Boulder A** | 1.5–2.5 m | A rounded, half-buried limestone boulder with thick soft moss on top and grey-tan rock showing on the sides. |
| **Mossy Boulder B** | 1–2 m | A flatter boulder with a mossy top you could stand on. |
| **Mossy Boulder C** | 2–3 m | A boulder split into two halves with a crack between them; moss on both tops. |
| **Stream Slab** | 2–4 m long, 0.5 m tall | A flat, dark, wet stone lying in a shallow stream, its top just above the water. A little green algae at the edges. |
| **Cobble Bed** | 5 × 5 m, flat | A patch of rounded river cobbles 5–30 cm across, mixed tan and grey, with a few larger stones, lying flat to make stream beds and pebble beaches. |

### Trees and big plants

| Name | Size | Description |
|---|---|---|
| **Purple Bamboo Stand A** | 12–18 m | A dense clump of 20–40 bamboo stems, 8–15 cm thick. The stems are purple-brown with pale rings and lean slightly outward. Narrow green leaf sprays fill the top third. |
| **Teal Candle Conifer A** | 8–14 m | A narrow tree shaped like a candle flame. Its dense, short, blue-teal needle foliage is grouped into solid tufts, not single needles. Dark trunk. An alien accent tree. |
| **Giant Fan Palm A** | 8–12 m | A thin, slightly curved trunk topped by 12–20 huge pleated fan-shaped fronds, each 3–4 m long, with a red-orange heart at the centre of the crown. |
| **Karst Fig A** | 8–12 m, with its boulder | A tree growing on top of a large mossy limestone boulder, its roots flowing down over the rock like melted wax to the ground. Broad, low, spreading crown of glossy dark green leaves. |
| **Vine Column Tree** | 18–26 m | A straight, tall rainforest trunk wrapped in climbing vines, moss and small bromeliads, with a moderate crown of mid-green leaves. The main tree of a jungle wall. |
| **Tree Fern A** | 3–6 m | A shaggy brown fibrous trunk topped by a crown of 2 m arching fern fronds, broad and layered rather than hair-thin. |
| **Fallen Giant Log A** | 20–28 m long, 2.5–4 m thick | A huge moss-covered fallen trunk lying on the ground, with ferns and small plants growing along its top, broken stubs of branches, and roots at one end. Its top is wide enough to walk along. |

### Colour accents and undergrowth

| Name | Size | Description |
|---|---|---|
| **Orange Fan Plant A** | 1.5–2.5 m | A cluster of 5–8 bright orange-red pleated fan-shaped leaves held flat on thin stalks at different heights, like stacked shelves. The signature alien accent plant. |
| **Heliconia Clump** | 2–3 m | Banana-like paddle leaves with hanging orange-red claw-shaped flower spikes. |
| **Purple Fern Fan** | 1–1.6 m | A rosette of broad arching fern fronds that fade from green at the base to magenta-purple at the tips. |
| **Red-Heart Fan Palm** | 2–3 m | A stemless palm: 6–10 big fan fronds rising straight from the ground, with a red centre. |
| **Split-Leaf Monstera** | 1.5–2.5 m | Big glossy dark green split leaves on long stalks. |
| **Lime Fern Carpet** | 1.5 × 1.5 m patch | Dense knee-high fern fronds in bright sunlit yellow-green, filling a square patch so many patches can overlap seamlessly as forest floor. Broad fronds, not hair-thin. |
| **Broad-Leaf Carpet** | 1.5 × 1.5 m patch | Knee-high overlapping heart-shaped leaves 20–40 cm across, deep green, filling a square patch. |
| **Moss Mound** | 0.4–1.2 m | A soft rounded clump of thick moss, for the bases of rocks and logs. |
| **Jungle Tall Grass** | 0.8–1.4 m | A loose clump of broad grass blades, lighter green at the tips. |
| **Lily Pad Cluster** | 3 × 3 m, flat | 10–20 round floating lily pads with a notch in each, plus one or two pale flowers, lying flat on water. |

### Vines

| Name | Size | Description |
|---|---|---|
| **Cliff Vine Curtain** | 10–14 m drop, 4–6 m wide | A sheet of hanging vines and leaves draping down a cliff face from a ledge. Straight top edge, ragged bottom. |
| **Trunk Vine Wrap** | 6 m tall | Climbing vines with leaves spiralling up and around a tree trunk about 1 m thick. Made as a hollow wrap with the trunk left empty, so it can be placed around existing trees. |

## Priority B: more variety

| Name | Size | Description |
|---|---|---|
| **Bedded Cliff Inner Corner** | 12 m wide each way, 18 m tall | An inward 90° corner of the same cliff as the straight section. |
| **Overhang Shelter** | 8 m wide, 3.5 m tall | A limestone ledge at the foot of a cliff with a hollow underneath, 1.4 m high and 2.5 m deep, that a person could crouch in. Ferns hang from the lip. |
| **Cave Mouth** | 7 m wide, 5 m tall | A limestone arch framing a cave entrance about 4 m wide and 3 m high, with a curtain of hanging vines across the top. |
| **Pebble Beach Fan** | 8 × 5 m, flat | A tapering bar of gravel and cobbles like the inside bend of a stream. |
| **Scree Spill** | 6 m | A slope of angular broken limestone pieces spilling from the foot of a cliff. |
| **Stepping Stones** | 4 m | 4–6 flat-topped stones in a line across a shallow stream. |
| **Purple Bamboo Stand B** | 10–16 m | A wider, looser bamboo clump than Stand A, with some stems fallen or leaning across. |
| **Teal Candle Conifer B** | 6–10 m | Wider at the base than Conifer A, with a bent top. |
| **Giant Fan Palm B** | 7–10 m | Leaning, with older fronds hanging dead and brown. |
| **Karst Fig B** | 10–15 m | Grows on a cliff edge, with its roots hanging 6 m down the rock face. |
| **Emergent Giant** | 35–45 m | A huge rainforest tree with buttress roots, a tall clean trunk and a broad umbrella crown held high above the rest of the forest. |
| **Tiered Pagoda Tree** | 6–10 m | An alien accent tree: a dark trunk with stacked round flat leaf discs, like a pagoda. |
| **Tree Fern B** | 3–5 m | A twin-headed tree fern. |
| **Fallen Giant Log B** | 20–25 m | A fallen giant trunk broken in two, with one half raised on its broken end. |
| **Root Arch** | 8 m span, 5 m tall | A huge moss-covered root that arches out of the ground and back in, tall enough to walk under. |
| **Mossy Root Stump** | 2–3 m | A rotten broken tree stump with spreading roots, covered in moss and ferns. |
| **Orange Fan Plant B** | 1.5–2.5 m | A single tall orange fan plant with three tiers of fans. |
| **Broad Paddle Plant** | 1–2 m | Upright paddle-shaped leaves, dark green on top and teal-blue underneath. |
| **Pink Bract Plant** | 1–1.5 m | Strap-shaped leaves with pink-to-violet flower bracts. Used sparingly. |
| **Ledge Bromeliad** | 0.5–1 m | A tough spiky rosette with a red centre, growing out of rock cracks. |
| **Leaf Litter Patch** | 2 × 2 m, flat | Fallen leaves and twigs for trails. |
| **Waterside Reeds** | 1.5 m | A clump of reeds for pool edges, using blades rather than hair-thin strands. |
| **Hanging Moss Strands** | 1–3 m | Drooping moss that hangs from branches, in solid clumps. |
| **Liana Loop** | 10–16 m | A thick rope-like vine sagging in a curve between two points. |

## Priority C: later

The night glow is switched off until these exist. Glowing parts must use a `Glow` material, and by day they should look like ordinary pale plants.

| Name | Size | Description |
|---|---|---|
| **Glow Tendril Plant** | 1–2 m | A fountain of tendrils with bead tips that glow soft teal at night. Tendrils at least 2 cm thick. |
| **Glow Fan Bromeliad** | 0.6–1.2 m | A spiky rosette whose leaf edges glow violet-blue at night. |
| **Giant Glow Mushroom A** | 3–6 m | A tall pale stalk with a wide violet-blue cap whose gills glow softly underneath. |
| **Giant Glow Mushroom B** | 3–5 m | A cluster of three such mushrooms. |
| **Hanging Glow Roots** | 4–10 m drop | A curtain of thin aerial roots hanging from a branch, with glowing teal-white tips. |
| **Magenta Glow Fern** | 1–1.5 m | A fern whose frond spines glow pink at night. |
| **Root Mound Island** | 6–10 m | A moss-covered mound of tangled roots rising from shallow water, with ferns on top. |
| **Red Spike Marsh Plant** | 1–1.8 m | A clump of upright red-magenta spikes standing in water. |

## Dropped since the first list

- **Karst Dome** and **Limestone Outcrop A/B**: after playtesting, the island keeps only 2–4 landmark towers and no domes or outcrops.
- **Stream Weed** and **Glow Moss Patch**: not needed for the current world.

## Already in the game (don't remake)

- The 48 ChatGPT habitat models.
- The river and coastal collections, and the older forest models.

Needle Cushion is in the game files but kept out of the forest because of the night flicker. A remake with chunkier needle clumps would let it come back.

