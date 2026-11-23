# Reference video study: Avatar: Frontiers of Pandora free roam

Video: https://www.youtube.com/watch?v=HGByTyMcAuw (13:48). I studied 29 stills, taken about every 30 seconds plus extra frames at key places.
Goal: island maps that feel like this world, in Lowlight's Canopy Realism look and first-person view. Companion to `WORLD-DIAGNOSIS.md`.

## What the route passes through

| Time | Place | What makes it work |
|---|---|---|
| 0:15 | Mossy jungle floor beside a limestone boulder | A tan, wind-carved rock as big as a house rises straight out of ferns. Every surface at ground level is covered by plants. |
| 0:40 | Slow stream | Clear, mirror-like water bends past grassy banks. It has lily pads and a few dark stones. Pink-and-green ferns crowd the near bank. |
| 0:58 | Forest trail | A worn path of leaf litter runs between a vine-wrapped trunk and fan palms. Leaning mossy logs lie behind. |
| 1:15 | Bamboo and arching roots | A huge moss-covered root arches overhead like a gate. Purple bamboo stands in a tight wall beside it. |
| 1:50, 5:55, 8:50, 9:25 | Giant fallen trunks | Mossy trunks 3–6 m thick serve as raised walkways through the forest, with plants growing along their tops. |
| 2:25, 3:00 | Limestone basin with a waterfall | A pale cliff wall in horizontal beds rings a pool. White spray hangs in front of the fall. Broad-leaf plants grow up to the water. |
| 2:38, 4:10 | Bamboo and teal conifer stands | Each stand is a single species with a clear edge. Orange-red flowers grow in patches between stands. |
| 3:16, 3:35 | Cobble beach at the pool | A dry bar of rounded stones and gravel, with fern tufts. Dark boulders sit half in the water. The cliff is reflected in calm water. |
| 4:45–7:40 | Mixed rainforest | Purple-stemmed bamboo, broad leaves, ferns and fan palms. Pagoda-shaped alien trunks appear as accents. There's a crashed human pipe, and herds of animals. |
| 6:30 | River lowland view | A wide, calm river with stone bars. Beyond it is layered forest: dark near, teal in the middle distance, blue-white far away. Emergent trees stand above the canopy. |
| 11:40–12:40 | Giant-tree woodland | Enormous umbrella-crowned trees stand 40–60 m apart with buttressed trunks. Below them is open, low ground cover and mist, with rock ledges, a cave hollow and fallen logs. |
| 12:15 | Rock ledge with an overhang | Dark, wet, layered rock with a hollow you can crouch into. Broad-leaf plants grow from the cracks. |
| 13:10–13:35 | Wetland | Shallow water flows between mossy root mounds that form islands. Red spiky plants, mushroom stalks and lilies grow there, and birds cross the sky. |

## How the world is built

1. **Distinct places with clear edges.**
   - The route moves through recognisable "rooms": jungle floor, bamboo wall, waterfall basin, cobble beach, giant-tree woodland, wetland.
   - Each one is made from a small set of dominant species.
   - Places meet at visible edges, such as where a bamboo wall ends or forest opens onto a beach.
   - Variety comes from changing places, not from mixing every plant everywhere.
2. **Giant plants act as landforms.**
   - Fallen trunks, arching roots, buttresses and root islands are walkable, climbable and hideable.
   - They make ridges, bridges, tunnels and islands inside the forest.
   - This gives much of the forest its 3D structure.
3. **Rock appears in three sizes.**
   - Cliffs ring basins and gorges.
   - Single house-sized outcrops stand in the forest.
   - Cobbles and boulders collect where water runs.
   - The rock is warm tan with horizontal bedding, dark wet bases and moss on top.
4. **Water sits in what's low.**
   - Pools lie at the foot of falls, rivers run through lowlands, and wetland water threads between root mounds.
   - Banks are always one of three things: a cobble bar, a planted bank, or rock.
   - The water is shallow, clear and reflective.
5. **The ground is never bare except on paths.**
   - Moss, ferns and broad leaves cover everything.
   - Trails and gravel bars are the only open ground, and that contrast is what makes them read as paths.
6. **Colour accents grow in groups.**
   - Orange-red flower beds, pink ferns at the water, teal conifer groves and purple bamboo each come as a whole patch.
   - About 75% of what you see is green and tan.
7. **Depth through atmosphere.**
   - Each layer further away is lighter and bluer.
   - Low mist hangs under the giants, the sun backlights translucent leaves, and spray rises from the falls.
8. **Signs of life.**
   - Grazing herds, birds and insects crossing the sky, and plants that sway and part when you push through them.
   - Animals react to the player and to each other.

## How I'd translate it to Lowlight (first person, Canopy Realism, Godot Compatibility)

1. **Generate places, not noise.**
   - For each seed, build a graph of places joined by animal trails and rivers:
     - jungle valley
     - bamboo grove
     - giant-tree woodland
     - limestone basin with a fall and plunge pool
     - river lowland with cobble bars
     - wetland of root islands
     - open grassland
   - Each place type has its own recipe: dominant species, rock, water, density, haze colour and night glow.
   - Places blend over 10–20 m edges.
   - Keep the six-minute rescue route inside this graph.
2. **Water first, then terrain** (as in `WORLD-DIAGNOSIS.md`):
   - Springs and basins come first, and rivers run downhill.
   - Falls drop over limestone beds.
   - Lakes fill to their spill point, and cobble bars form on the inside of bends.
3. **Mega-flora models built in code:**
   - fallen giant trunks
   - arching root gates
   - buttressed umbrella giants
   - root-mound islands for the wetland
   - All of them get walkable collision, so they become routes, cover and creature obstacles. For example, a Thornback can't charge through a root arch.
4. **Rock kit built in code:**
   - bedded cliff segments
   - house-sized outcrops
   - overhang ledges with crouch hollows
   - boulders and cobble scatter
   - All share one warm limestone material with wetness at the base and a moss cap on top.
5. **Planting by stands.**
   - Each place lays down a few single-species stands with hard edges.
   - Under them goes full ground cover: a moss terrain layer plus batched ferns and broad leaves.
   - Trails are cleared to leaf litter.
   - Accent beds of red flowers, pink ferns and teal or purple trees are placed in groups, keeping daytime colour 70–80% green.
6. **Atmosphere:**
   - distance haze that shifts from green to teal to blue-white
   - low ground mist quads under the giants
   - sun shafts
   - backlit translucent leaves in `leaves.gdshader`
   - waterfall spray
   - bloom, which the Compatibility renderer supports
7. **Signs of life, tied into stealth.** The animals make no sound, matching the howl-only rule.
   - **Ambient fauna:**
     - harmless grazing herds in woodland and grassland
     - waders at the wetland
     - bird flocks in the sky
     - insects over water by day
     - glowing moths at night
   - They flee from creatures and from a sprinting player. A herd bolting or birds bursting from a tree warns you that a Hollow or Thornback is near, and a careless sprint warns the creatures in the same way.
   - **Plant response:** leaves part and sway as you push through them, and wind gusts roll across grassland.
8. **First-person adjustments:**
   - The camera is about 1.65 m high, against a 3 m Na'vi in third person, so nearby ground fills more of the screen. Detail is concentrated within 30 m.
   - Giant trunks, rocks and stand edges block long views, which hides distance LOD.
   - Views open up only at chosen spots: cliff tops, river bends and the edges of grassland.
9. **Performance (GTX 1650, 50–60 fps):**
   - MultiMesh batching for each place.
   - Impostor crowns for distant giants.
   - Places beyond haze distance aren't drawn.
   - Fauna movement is ticked by distance tier, the same way as the creature population.

## Main reference: "Insane Open World" free roam

Video: https://www.youtube.com/watch?v=TU73vPdt5iE (9:00). I studied 27 stills, about one every 20 seconds. **The owner chose this video as the closer target, so it overrides the one above where they differ.**

| Time | What you see |
|---|---|
| 0:08 | A rocky slope covered in ferns, with a group of bright orange fan plants. Purple bamboo stands behind. In the distance are limestone spires and a rounded rock dome under deep-blue sky. |
| 0:28–0:48 | A dense floor of lime-green ferns and tall grass, against a wall of purple bamboo. Huge fan palms with red-hearted crowns. A narrow trail of leaf litter and dirt. |
| 1:08 | A sunlit fern clearing. Teal conifers stand like candles in front of a bedded limestone cliff, and fan palms arch overhead. |
| 1:28, 1:48 | Rounded boulder hills thick with moss. Teal conifers and broad-leaf trees line the edges. A tan cliff with cave hollows has plants growing from its ledges. |
| 2:08 | Orange fan plants in a row along a terrace. Below, a pool of dark water sits at the foot of the cliff. |
| 2:28 | Animals drink at a slow stream with rocky banks, surrounded by fern drifts. |
| 2:48, 3:08 | A clear lake with lily pads. Its far shore is a dark tree wall with an orange flower bed. Pale limestone peaks rise behind. The view at water level shows very clear water with lily pads on the surface. |
| 3:28–4:32 | A shallow, very clear stream. The banks are cobble and pebble beaches, and a pale bedded rock wall rises from one bank. There are mossy slabs and broad-leaf plants, with sun dappling the water. |
| 5:16 | Shoulder-high mixed undergrowth, with bamboo, red flowers and pink bracts in clumps. |
| 5:40 | A dense green carpet of broad leaves, with orange heliconia-like flowers and purple fans in front. Mossy root stumps sit in the mid-ground. |
| 6:02, 6:24 | A tall waterfall of white spray pours down a cliff of square-jointed limestone blocks. Teal conifers grow on the ledges, and the near rocks are mossy. |
| 6:46 | A stream canyon with mossy rock walls, and teal glow-plants at the bank. |
| 7:41 | A waterfall basin seen from inside. Massive bedded cliffs rise on both sides, spray fills the gap, and a single fern plant grows on a rock. |
| 8:00–8:55 | Layered jungle: a canopy-height tree wall, then purple bamboo, then fern palms and orange flower clusters. A limestone tower shows through a gap, and a shaded rock face is half hidden by vines. |

### How this one differs from the first video

1. **It's a karst jungle.**
   - Limestone is the main feature everywhere: towers, spires, domes, square-jointed cliffs, cave hollows and walls rising out of streams.
   - Some rock is almost always in view, framing the jungle.
2. **It's dense and close.**
   - There's almost no open woodland or grassland.
   - The view is a wall of plants 5–30 m away, with gaps that show rock or a waterfall.
   - Ground cover is shin- to shoulder-high and continuous.
3. **The colours are brighter and more saturated.**
   - The base is sunlit yellow-green ferns and deep green tree walls.
   - Accents come in groups: orange fan plants, orange-red heliconia, pink and purple fans, purple bamboo and teal conifers.
   - Accents make up roughly 20–30% of a view, which fits the owner's 70–80% green rule.
4. **The light is hard and sunny.**
   - Strong dappled sun, deep shadow under trees, and blue sky with white clouds.
   - Haze is used only for distance and around falls, not the grey fog Lowlight has now.
5. **Water is clear and shallow.**
   - You can see the cobbles on the bed. The surface is lightly rippled with sun glints, and there are lily pads on still pools.
   - Banks are pebble beaches or rock walls, never dirt.
6. **Waterfalls are tall and big.**
   - Single drops, sometimes 30 m or more, down jointed cliffs into basins with walls on several sides.
   - The spray is a large, soft white cloud.

### What this changes in the plan

- **Make karst jungle the main place type.**
  - It's the default for most land: limestone towers and cliffs, dense layered jungle between them, clear streams in the bottoms, and waterfall basins where streams leave the uplands.
  - Giant-tree woodland and wetland drop to occasional places.
  - Grassland stays as the open breaks the owner wants.
- **The terrain generator has to make karst.**
  - It needs steep-sided towers and domes, flat-floored valleys between them, and stepped cliffs with jointing.
  - Towers are built as rock meshes from the rock kit, with walkable tops where it makes sense, not stretched terrain.
- **Plant kit priorities:**
  1. purple bamboo stands
  2. teal "candle" conifers
  3. big fan palms
  4. orange fan plants and heliconia clusters
  5. lime fern carpet
  6. broad-leaf carpet
  7. moss mounds and boulder hills
  8. lily pads
- **Light:**
  - stronger sun with dappled shadows under the canopy
  - a clear blue sky
  - haze only in the distance and at falls
  - water clear enough to show the stream bed
- **First person:** this jungle is close-range by nature, which suits a 1.65 m camera. The walls of plants and rock hide distance, so detail can be concentrated near the player.

## What I'd leave out

- The flying views and the bright HUD.
- Pandora's human facilities. A crashed pipe matches our crash site, so wrecks could be a later story element.
- Fauna that fights the player.
