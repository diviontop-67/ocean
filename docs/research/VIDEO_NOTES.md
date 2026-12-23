# VIDEO_NOTES.md — Reference videos (YorusDevs)

Scope: analysis of two YouTube videos requested as visual references for the stylized Roblox ocean
project. Everything below comes from what is **visible on screen** in timestamped frame sheets
(extracted with `claude-eyes/scripts/eyes.ps1`), plus the metadata/chapters/description in the saved
`*.info.json` files. See "Access log" for what could not be retrieved.

## Sources

| # | URL | Title | Channel | Duration | Uploaded | Views at fetch (2026-12-20) | Access status |
|---|-----|-------|---------|----------|----------|------------------------------|---------------|
| 1 | https://www.youtube.com/watch?v=PCqbjtha_6o | UNREAL VFX TO ROBLOX STUDIO EXPORT (done by astra 6.3) | YorusDevs | 692 s (11:32) | 2026-12-18 | 18,753 | **Downloaded** 854x480 MP4 (H.264+AAC) + info.json + 20 frame sheets |
| 2 | https://www.youtube.com/watch?v=8SPHFJUQk1s (&t=304s) | ASTRA 6.3 JUST SOLVED AAA SPECIAL EFFECTS | YorusDevs | 711 s (11:51) | 2026-12-14 | 156,911 | **Downloaded** 854x480 MP4 (AV1+AAC) + info.json + 24 frame sheets |

### Access log (honest status)
- **Video downloads:** succeeded with `python -m yt_dlp` (2026.12.12). YouTube's JS challenge warned
  about the missing solver until `--js-runtimes node --remote-components ejs:github` was used. Video 1
  was first pulled as AV1 (format 397) but software AV1 decoding was too slow for full-length frame
  sheets, so it was re-downloaded as H.264 480p (format 135+140, 72 MB) and the AV1 copy deleted.
  Video 2 stayed AV1 (format 397+140); zoomed windows decode fine. Total `videos/` folder: **210 MB**
  (two MP4s ~125 MB, 22 MB info.json, 69 MB of PNG frame sheets).
- **Subtitles / transcript: NOT available.** Auto/manual English subtitles exist in YouTube metadata
  (`subtitles: en`, `automatic_captions: en`), but every download attempt returned
  `HTTP Error 429: Too Many Requests` from YouTube's `api/timedtext` endpoint (3 attempts, incl.
  direct URL fetch). Alternative transcript sites (`youtubetotranscript.com`,
  `youtube-transcript.io`) returned `HTTP 403 Forbidden`. No spoken narration was transcribed.
  All findings rely on on-screen text/diagrams, visuals, and the official description + chapters in
  the info.json files.
- A single low-res tile initially suggested a "27.5% / 0% / 27.8%" band-coverage graphic in video 2;
  it was re-checked with exact frames around 5:25–5:32 and **no such numbers exist on screen** — that
  detail is deliberately omitted below.

---

## Video 1 — "UNREAL VFX TO ROBLOX STUDIO EXPORT (done by astra 6.3)"

**What it actually is:** a workflow demo for converting Unreal Engine 5 Niagara VFX (originally made
with GPT Astra 6.3 in Niagara) into **Roblox Studio** using Claude Fable 5.2 plus a skill
(`yorusd1/yoruskills`, `skills/niagara-to-roblox`). Effects shown: *Summon* (spike crown + pillar +
rocks + glow), *Flame Stream*, *Whirl Ball*. The author states these are **local desktop Studio tests;
gameplay and mobile performance are still untested**, and the video contains flashing lights.
It is **not** a water/ocean video; its value for us is the Roblox-side rendering/colour/timing craft.

Frame sheets: `videos/PCqbjtha_6o_eyes/`

| Time | What is on screen | Sheet(s) |
|------|-------------------|----------|
| 0:00–0:40 | A/B of the same effect in Unreal vs Roblox Studio | `sheet_01.png` |
| 0:43–1:12 | Unreal source: "START IN UNREAL — Source Niagara system + materials"; "One camera misses the back of the effect" (mesh layers sit at different depths); "60 SAMPLES PER SECOND"; "BAKING — Save the shapes and the paint, then replay them"; "ONE SHARED CLOCK — Dust and spikes at the same instant" | `zoom_40s_01.png` |
| 1:12–1:40 | "Why the old flipbook looked flat": first attempt is a flat flipbook texture card. "FROM THE FRONT" looks fine ("THE USUAL WAY" = one atlas texture on a quad); "NOW WALK AROUND IT" → card seen edge-on is a blank rectangle, effect gone. "WHAT HAPPENS AT THE BACK? OLD FLIPBOOK vs NEW 3D VERSION" | `zoom_40s_01.png`, `zoom_40s_02.png` |
| 1:40–2:03 | "Inside Summon": layers isolated one at a time — spikes/crown, vertical beam/column, rocks, streaks, dust, and a soft teal ground ellipse labelled "LIGHT AND SHADOW". "TWO MAPS FOR ONE LAYER — POSITION MAP + PAINT AND HOLES … The same spot in both maps" → "ADD THE PAINT … Leave the holes empty". "SPACE BETWEEN THE LAYERS" (separate cards at depth) vs "ONE PICTURE, THE SPACE IS GONE" | `zoom_100s_01.png` |
| 2:03–2:37 | "STEP 1 FIND THE LAYERS" prompt: *"List every layer in my Niagara effect. Show me each one alone from the same camera, and tell me which ones turn to face it."* "STEP 2 SAVE THE SHAPE — POINT POSITIONS — HOW DOES A GRID BEND?"; position-map grid sheets (per-frame grids) and cyan wireframe mesh | `zoom_100s_01.png`, `zoom_100s_02.png` |
| 2:37–3:25 | "WHERE IT IS, AS A PICTURE": a bent grid plane → RGB-coded position map (FRONT AND BACK = red, LEFT AND RIGHT = green, UP AND DOWN = blue), "ONE COLOR PER POINT"; yellow dot on mesh ↔ one cell in the colour grid. "POSITION MAP FRAME 15 / FRAME 20" texel colours change per frame, black cells = empty. "GRID, TWO MORE ANSWERS — COLOR / VISIBILITY — Both maps use the same coordinates": colour map (painted look) + binary visibility map | `zoom_155s_01.png`, `zoom_155s_02.png` |
| 3:25–3:50 | "HOW A MASK WORKS": mask = white stays, black disappears; "…TIPS BREAK APART — Fewer visible pixels leave thin, ragged edges" (masking the spike crown produces thin ragged spikes; frame 30 all black = layer gone). Prompt: *"Save the position of each point on every frame. Rebuild one frame, and lay it over the original so I can check the shape."* / *"Save the color and the mask on the same grid as the positions. Leave out the lighting from the scene."* | `zoom_155s_02.png`, `zoom_215s_01.png` |
| 3:56–4:32 | "STEP 4 REBUILD IN 3D — POINTS TO TRIANGLES — KEEP THE CURVED SURFACE": cyan wireframe crown → "COLOR + MASK" painted → "32 MESHES FOR THE CROWN", "297 FOR SUMMON" (one mesh per frame). Prompt: *"Rebuild each moving layer frame by frame. Remove the hidden triangles. Show me the wireframe first, then the painted version."* | `zoom_215s_01.png`, `zoom_215s_02.png` |
| 4:32–6:07 | "STEP 5 PLAY IT IN STUDIO — LOCAL TEST PLACE". Studio panel: **MESH FILES / IMAGE SHEETS / PLAYBACK LIST** — "Frame 20 333 ms, Frame 21 350 ms, Frame 22 367 ms" (per-frame elapsed times, not frame counts); MeshPart properties shown: **Anchored = true, CanCollide = false**; **SurfaceAppearance: Color map + transparency + emission**. "EVERY PAGE IS A 3D MODEL — SHOWING" (frame meshes arrayed as sculpted 3D shapes). "SAME TIME, DIFFERENT LIFETIMES — PILLAR / DUST". "WHICH FRAME COMES NEXT? 60 frames a second": "COUNT UPDATES" (5 frames late, Frame 24) vs "READ THE CLOCK" (on time, Frame 29) → **"SKIP THE MISSED FRAMES TO STAY ON TIME"**. Prompt: *"Play each layer by elapsed time. Turn the little cards toward the camera, and keep the light and shadows on the floor separate."* "LOCAL TEST ONLY — Publish assets and connect gameplay separately" | `zoom_215s_02.png`, `zoom_270s_01.png`, `zoom_270s_02.png` |
| 6:07–6:50 | "STEP 6 MATCH THE COLOR — GRAY TEST": in Studio a row of grays shifts brighter — Input 64 → on screen 98; Input 128 → on screen 199; Input 192 → on screen 237. "Want 199 on screen? Send in 128." "Lower the input until the output matches." First pass (washed-out pale cyan, glow dominates) vs corrected vs Unreal at same frame: blue tones restored. Prompt: *"Measure what Studio does to a row of grays. Use that to correct the textures, then compare them again on the same frame."* | `zoom_365s_01.png`, `zoom_365s_02.png` |
| 6:50–7:16 | "STEP 7 CHECK EVERY ANGLE" / orbit shots, Unreal vs Studio; prompt: *"Match the two cameras. Show me a full turn, then compare every frame and fix the biggest difference first."* "NOT SHOWN IN STUDIO — the angle is blocked / from above / from below" | `zoom_420s_01.png` |
| 7:16–8:16 | Showcase + stats: Summon, Flame Stream, Whirl Ball side by side; **3,076 matched frame pairs** (Summon 1,118; Flame Stream 908; Whirl Ball 1,050); Summon **2.56 out of 255 average pixel difference** across 1,118 frame pairs; "First export: **18 minutes**, tools and checks included"; Whirl Ball: effect 2.87 s, **1,903 saved meshes**, **81 s editor load** | `sheet_02.png`, `zoom_420s_01.png`, `zoom_420s_02.png` |
| 8:16–8:54 | "Build time and performance": "Next test — a lighter version: FIRST fewer frames, THEN simpler meshes, LAST compare again; keep the full version as a reference" | `zoom_528s_01.png` |
| 8:54–9:44 | Testing the export skill: first test captured **13 layers, 56 frames each** (= 728) but "EMPTY MESH IMAGES … the plug-in missed the mesh data"; "AFTER THE MESH FIX": **727 of 728 checks**, **5,479,936 valid mesh points** across the capture. "TWO LAYERS NEEDED A SEPARATE PASS: FLOOR LIGHT / VIEW-DEPENDENT GLOW" (isolated radial teal disc and camera-facing glow streak — not captured as meshes). Skill install: Codex prompt *"Install skills/niagara-to-roblox from yorusd1/yoruskills"*; workflow described as "Ask Codex → Copy the folder → Install skill" | `sheet_02.png`, `zoom_528s_01.png`, `zoom_528s_02.png` |
| 9:44–10:14 | Install the skill + first prompt: *"Use $niagara-to-roblox on this effect. Check my setup first. Make a local Studio preview. Show me both versions from the same camera, and stop before uploading anything."* | `zoom_600s_01.png` |
| 10:14–11:32 | Local Studio preview & limits: `python n2r.py push summon` (scripts folder; "LOCAL FILES ONLY"), 1 Copy files → 2 Get load command → 3 Run in Edit (paste generated line in Studio Command Bar). "Portable skill — 11 layers" vs 13 captured. Debugging: "Follow the tip of the pillar"; "The glow spreads farther in Studio"; cause found: **Studio Lighting → Bloom intensity 0 / OFF — only during this test**; "Bloom off in both cameras"; "Meshes vs Meshes + Floor — isolate the missing layer"; "A WALL CHANGES THE END POINT — SAVED END (the recording repeats the same path) vs HIT POINT (the game checks where the beam hits)" | `zoom_600s_01.png`, `zoom_600s_02.png` |

**Roblox-side stack actually shown in Video 1:** MeshPart geometry (one mesh per animation frame,
Anchored/CanCollide set), a SurfaceAppearance using a colour texture (+ transparency + emission), a
mask/cutout atlas, a playback list of per-frame durations driven by an elapsed-time clock, plus
standard Studio Lighting (Bloom). No custom shaders, no Roblox particles/beams/EditableMesh/vertex
colours are demonstrated.

---

## Video 2 — "ASTRA 6.3 JUST SOLVED AAA SPECIAL EFFECTS"

**What it actually is:** a stylized VFX authoring workflow (concept art → 3D blockout → masked
flipbooks → ground reaction → overlay check → explosion) for 33 effects built in **Unreal Engine 5
Niagara** with GPT Astra 6.3, compared against earlier Claude Fable 5.2 results. Characters are
Roblox-style blocky avatars, but the effects shown run in **Unreal**, not Roblox Studio. The only
water-related content is the "Water, ice, wind and auras" showcase at 8:04 on (Water Surge, Water
Bomb dome). The requested **t=304 s (5:04)** point falls inside Step 5, the concept-art overlay / colour
check for the "Big Sky Orb" (details below).

Frame sheets: `videos/8SPHFJUQk1s_eyes/`

| Time | What is on screen | Sheet(s) |
|------|-------------------|----------|
| 0:00–0:35 | Yellow burst energy wave around a blocky avatar; "THIS TIME / STYLIZED" | `sheet_01.png` |
| 0:35–2:24 | "Step 1 · Create the concept art": Nano Banana 3; "Charge / Full Size / Impact" concept-art sheets (flat, hand-drawn anime shapes); "THE ANIME LOOK" exact prompt: *"No gradients inside a shape, no soft airbrushed glow, no fog, no painted brush texture, no noise, no fine detail, no photographic realism. The shapes are few, bold and simple, hand-drawn like single frames of 2D anime effect animation, and they stand in 3D space at different depths. Uneven and asymmetric: no two pieces the same size, nothing mirrored, nothing evenly spaced, and no end cut off flat."* Example: blue wave hitting a wall | `sheet_01.png` |
| 2:24–3:08 | "Step 2 · Build the wave in 3D": animatic stage strip `CHARGE / LAUNCH / HIT / RELEASE / CLEAR`; "0.12 S TO HIT" and 14 m range check; "DEPTH — DOES IT WORK FROM BEHIND?" (camera behind the player). Wave anatomy: "BRIGHT MIDDLE" (bright core cylinder), "LEAVE GAPS" (outer folds are open spiral rings with gaps), "OPEN FORWARD" (outward chevrons at the hand), "FOLD BACK" (chevrons converging at the wall), "FOLLOW THE WAVE" (chevrons slide along it). Prompt: *"Keep the wave between the hands and wall. Show the center, then add the outer folds. Play it from the side and behind the player so I can check the depth."* | `zoom_144s_01.png`, `zoom_144s_02.png` |
| 3:08–4:18 | "Step 3 · Masks, flipbooks and erosion": "OUR TEXTURES — MASKS AND FLIPBOOKS — WHAT DOES EACH ONE DO?" One mask = white shape on black ("SHOW"); one flipbook = sequence of white shapes on black. Atlases: "96 BEAM FRAMES" (T_Rush 01/96 — cell = SHAPES + CUTS), "80 IMPACT FRAMES" (T_Burst 67/80 — cell = FOLDS + LIGHT), "48 RELEASE FRAMES" (T_Fray 33/48 — cell = BODY + PIECES); "MASK BREAKDOWN" splits T_Fray + HEAT + PIECES. "TWO MASKS": shape mask + patchy noise mask combined → holes eaten out of the shape = broken-up silhouette. "STREAKS AND FLASHES" (thin radial white lines over cracks). Prompt: *"What moves in this concept art? Which texture would you use for each part? Check the textures I already own. Which parts need custom textures?"* | `zoom_188s_01.png`, `zoom_188s_02.png` |
| 4:18–4:52 | "Step 4 · Make the ground react — MOTION — WHY DOES IT FEEL HEAVY?": dust kicks back behind the caster, spreads out as light fans along the ground; lifetime bars: STREAK up to 0.12 s, WIND up to 0.14 s, DUST up to 0.52 s ("what lasts longer?"); "GIVE THE LIGHT SOME WEIGHT". Prompt: *"Start the dust where the wave passes. Let the light streaks disappear first. Then show the full move at normal speed."* | `zoom_256s_01.png`, `zoom_256s_02.png` |
| **4:52–6:19** | **"Step 5 · Overlay the concept art on Big Sky Orb" — contains t=304 s (5:04)** (see dedicated section below) | `zoom_290s_01.png`, `zoom_290s_02.png`, `zoom_291s_01.png`, `zoom_321_5s_01.png`, `zoom_324_97s_01.png`, `zoom_325_2s_01.png`, `zoom_326_5s_01.png`, `zoom_326s_01.png`, `zoom_329_8s_01.png`, `zoom_330_8s_01.png` |
| 6:19–7:31 | "Step 6 · Make the explosion smoke break apart": fire, smoke and dust — "WATCH THE TOP" (top moves first), "NOW THE GROUND" (glowing cracks fade to dark cracked ground), "GROUND AND DEBRIS". Concept art: "fat curling flame bodies, no two alike, folding over, torn with holes". Smoke flipbook: Frame 48 one solid clump → Frame 56 stretched with gaps → Frame 62 broken pieces; "LOOSE WISPS" peel off at different times. Prompt: *"Keep the cloud rising. Change its shape as it moves. Let small wisps peel off at different times. Show it from above and from the side."* | `zoom_380s_01.png`, `zoom_380s_02.png` |
| 7:31–8:04 | Claude Fable 5.2 vs Astra 6.3 side by side ("Matched camera / Lighting and art direction changed"; "WHAT STAYS AFTER THE FLASH?" — marks left on the ground after the flash) | `sheet_02.png`, `zoom_480s_01.png` |
| **8:04–8:24** | **"Water, ice, wind and auras": Water Surge (8:04–8:11), Water Bomb (8:11–8:13), ice strike (8:13–8:17), wind slash (8:22)** (see dedicated section below) | `zoom_480s_01.png`, `zoom_482s_01.png`, `zoom_482s_02.png` |
| 8:26–9:20 | "What stays after": ground cracks; yellow aura/charge around avatar; shockwave ring; Violet Void (purple orb, then black sphere with purple rim and ground cracks); "SPACE ROCK RAIN"; slow-motion fire; "THREE LANDING POINTS"; white pillar beam ending in ring on ground; purple shatter cracks over collapsed ground | `zoom_480s_02.png` |
| 9:20–11:51 | Grand Blast, "why the screen flashes", scaling up to the nuke, how to use the skill (`yorusd1/yoruskills`, `skills/stylized-niagara-vfx`), "which orb would you pick" | `sheet_02.png` |

### Video 2 — the section around t=304 s (5:04), Step 5 "Our overlay method"

| Time | What is on screen |
|------|-------------------|
| 4:52–5:02 | "STEP 5 — OUR OVERLAY METHOD — CONCEPT ART AND RENDER — WHERE DID THE BLUE GO?" Big Sky Orb in action: glowing cyan orb, ground slam expanding a flat cyan ring |
| 5:02.7–5:06.6 | **"WE LOST THE DARK BLUE" — CONCEPT ART vs FIRST TEST — "The glow hid the color."** Subtitle: "JUST BEFORE LAUNCH — 4.55 seconds into the charge". **t=304 s (5:04) lands exactly here.** Split screen: left = concept art (orb with a deep-blue shadow band at its lower half, bright cyan/white swirl above), right = first Unreal render (mostly pale cyan/white; the deep-blue band has been washed out by the glow) |
| 5:07–5:13 | "WE MATCHED THE SIZE — 4.55 seconds into the charge" (render scaled to match art) |
| 5:14–5:21 | "CONCEPT ART OVER THE ATTACK": still concept art overlaid on the playing render at 100% then 50% opacity — "The concept art stayed still. The attack kept moving." |
| 5:22–5:28 | **"THE BLUE WASHED OUT — Same band, different color"** — highlight circles mark the band: concept art = "Deep blue", first test = "Mostly light" |
| 5:29–5:36 | **"WE MOVED THE GLOW OUTWARD"** (concept art → refined, 50% overlay slider) → **"THE BLUE CAME BACK"** — "CONCEPT ART OVERLAY OFF — Only the moving render remained" (the refined render now keeps the dark-blue band) |
| 5:37–5:54 | "CHECK THE WHOLE CHARGE" — full charge replay with overlay off, then overlay on |
| 5:54–6:11 | "OVERLAY CHECK — 05": **"TELL YOUR AI: MY CONCEPT ART + MY RECORDING. OVERLAY MY CONCEPT ART AT 50% OPACITY. WHERE DO THE SHAPES OR COLORS DIFFER? FIX IT IN UNREAL. REPLAY WITH THE OVERLAY OFF."** Final orb frames; then "CHECK FOR MOVEMENT INSIDE" (Violet Void) |

**Takeaway stated/visible:** a strong glow washed out the darkest colour band of the orb; the fix was
to move the glow outward and re-check with the concept art at 50% opacity until the dark-blue band
survived. This is the same failure mode a 4-band blue ocean ramp faces when bloom/emission is too hot.

### Video 2 — Water Surge / Water Bomb visuals (8:04–8:24)

Frames checked at ~0.9 s spacing (`zoom_482s_01.png`, `zoom_482s_02.png`) plus `zoom_480s_01.png`:

| Time | What is visible |
|------|-----------------|
| 8:04.4–8:07.3 | Preceding effect clearing (ground cracks, dust slab) before the water starts |
| 8:08.222 | **Water stream/wave**: a thick banded water ribbon shoots from the avatar's hand and arcs into a curling breaker crest against a wall. Colour structure: bright cyan→white core/highlight on top, mid-blue and deeper blue along the underside, **thick jagged white foam rim along the crest**, thin white streamers off the edge; white splash burst + droplets at the wall hit. Faint ripple rings on the ground under the stream |
| 8:09.111 | Stream gone; wall base has a lingering splash pool with cyan/white sparkles and droplets in the air |
| 8:10.000 | Larger curling breaker frame: tall wave with a hollow curl, **jagged white foam cap** along the top lip, thin white drip strands hanging from the underside near impact, **white foam rings/puddles left on the ground** under the wave. Bands visible: pale cyan highlight on top, mid blue body, deep blue under-below, white foam on top |
| 8:10.889 | Wave vanished; white foam patches/rings persist on the ground in three places, splash burst still finishing at the wall |
| 8:11.778–8:12.667 | **Water Bomb**: huge translucent turquoise dome over a white-hot core with lens-flare rays; white **caustic-like vein network** squiggling across the dome shell, bright rim highlight, small yellow/cyan shard confetti + droplets, contact ring at ground |
| 8:13.556–8:17.778 | Ice strike: low angular blue/white crystal cluster bursting from the ground, white speed-line spikes radiating along the floor, darker blue shading on crystal faces, shards flying at 8:17 |
| 8:22.222 | Wind slash: teal/white crescent rushing across dry grass (grass and dust entrained) |

---

## Applicable vs not applicable to our Roblox ocean constraints

Our constraints: **no custom shaders**; only Meshes/EditableMesh/skinned meshes, vertex colours,
textures (SurfaceAppearance/Decal), Particles, Beams, Lighting; stylized target = 4-band blue ramp,
thick jagged white foam rims + thin white crack lines, soft cyan glow, turquoise caustic/ripple
shallows, deep-water light shafts and bubbles, real Gerstner wave physics.

### Applicable (with source timestamps)

1. **Layered effect, independent lifetimes, separate ground/light layer** — Video 1 1:43–1:50, 5:25,
   6:04; Video 2 4:18–4:52. Foam rims, thin streak/crack lines, splash droplets, foam puddles and
   soft cyan glow each have different durations (Video 2 timing bars: STREAK ≤0.12 s, WIND ≤0.14 s,
   DUST ≤0.52 s). In Roblox: separate MeshParts / ParticleAttachments / Beam layers with their own
   lifetimes instead of one blended texture.
2. **Bold flat shapes, no gradients, asymmetric, at different depths** — Video 2 1:20–2:04 exact
   "anime look" prompt. Directly matches our 4-band ramp + flat illustrative foam: build the blue
   ramp as discrete flat colour bands (no smooth gradient), foam as uneven bold white shapes, no
   mirrored/evenly repeated caps, pieces placed at differing depths rather than one flat sheet.
3. **Mask erosion creates ragged foam edges and thin gaps** — Video 1 3:25–3:50 ("Fewer visible
   pixels leave thin, ragged edges"); Video 2 3:08–4:00 (shape mask × patchy noise mask = holes;
   separate "streaks and flashes" layer). Roblox: bake thick white foam-rim shapes mask with
   patchy-noise holes to alpha textures applied through SurfaceAppearance/Decal; thin white crack
   lines as a separate masked streak layer (or thin elongated geometry). EditableMesh can also carve
   the rim mesh itself.
4. **Soft glow / floor light as its own additive layer, and Bloom awareness** — Video 1 1:50
   ("LIGHT AND SHADOW" ground ellipse), 4:32–6:07 (SurfaceAppearance Color map + transparency +
   emission), 9:31 ("Floor Light / View-dependent glow needed a separate pass"), 10:35–10:45
   ("The glow spreads farther in Studio… Studio Lighting — Bloom intensity 0 / OFF — only during
   this test"). Roblox: flat emissive translucent ellipse/disc for soft cyan glow and turquoise
   shallow patches, tuned with Lighting.Bloom being the cause of over-glow.
5. **Do not let glow eat the darkest band — 50% concept-art overlay check** — Video 2 5:02–6:11
   (t=304 s). The first render lost the deep-blue band because the glow was too broad; pushing the
   glow outward restored it. For the ocean: keep the darkest blue band clearly separated from the
   cyan highlight; screenshot the Roblox render and overlay reference at 50% opacity to verify where
   shapes/colours diverge.
6. **Gray-test colour calibration for Roblox Studio output** — Video 1 6:24–6:50: Studio shifted
   input grays 64→98, 128→199, 192→237; they pre-compensated textures so target values appear on
   screen. For our 4-band ramp, measure how Studio/Lighting shifts the four blues and pre-correct
   the texture palette, then compare on the same frame/camera.
7. **Clock-driven playback that skips missed frames** — Video 1 4:41, 5:31–5:36 ("COUNT UPDATES 5
   frames late FRAME 24 / READ THE CLOCK on time FRAME 29 / SKIP THE MISSED FRAMES TO STAY ON TIME"),
   "60 samples per second" (0:50). Roblox: drive animated foam meshes/flipbook UVs/foam frame
   selection from elapsed simulation time, not a per-frame counter, so dropped frames stay in sync
   with the Gerstner height function.
8. **Foam residue / "what stays after"** — Video 2 8:10.889, 8:26.7, 7:31–8:00: white foam rings and
   puddles remain on the ground after the wave passes; cracks/cracks fading remain after blasts.
   Roblox: persistent foam ring decals/parts trailing a Gerstner crest, fading separately from spray.
9. **Check from behind/side/top; a single flat card disappears edge-on** — Video 1 1:11–1:40,
   6:50–7:16; Video 2 2:24–3:08 ("DEPTH — DOES IT WORK FROM BEHIND?", check from side and behind).
   For ocean foam rims, prefer 3D geometry (or crossed/multi-card clusters) over one billboard card.
10. **Water visual vocabulary from Water Surge / Water Bomb** (Video 2 8:08–8:13): dark-blue
    underside → mid-blue body → pale-cyan highlight → white crest; thick jagged white foam rim with
    thin white streamers/drips; white splash burst + droplets at impact; faint ripple rings on the
    water/ground; white foam rings left behind; translucent turquoise dome with white caustic-like
    veins and bright core (useful look reference for caustic shallows, bubbles/droplets, glow).
11. **Performance numbers as a warning** — Video 1: Whirl Ball (2.87 s) = 1,903 saved meshes, 81 s
    editor load; 13 layers × 56 frames = 728 meshes; 5.48 M mesh points; first export 18 min;
    mitigation "fewer frames, then simpler meshes", and "11 layers" portable build. Implication:
    per-frame baked mesh sequences are only realistic in Roblox for small intermittent bursts
    (splash, foam cap pop), not for the continuous ocean surface.

### Not applicable / not shown in either video

- **No Roblox ocean/beach system, no Gerstner/FFT wave simulation, no water surface shading, no
  underwater light shafts, no bubble emitters, no boats/swimmers, no terrain-water interaction.**
  The only water is a scripted Niagara attack VFX (Water Surge) and a dome (Water Bomb) rendered in
  Unreal; the wave physics in our project cannot come from these videos.
- **The sea-wave "wave" in Video 2 is a 3D VFX blockout** (core cylinder + open spiral folds +
  chevrons, `zoom_144s_01/02.png`), not a displacement/water simulation.
- **No custom shaders in Roblox.** Video 1's Roblox output is just MeshParts + SurfaceAppearance
  (Color map, transparency, emission) + image sheets + a per-frame playback list + Studio Lighting
  Bloom. Video 2 never shows Roblox Studio at all (Unreal Engine 5 only, with blocky Roblox-style
  avatars). No Roblox Particles, Beams, EditableMesh, skinned meshes, or vertex-colour workflows are
  demonstrated in either video.
- **Baked recordings are fixed-path** ("A wall changes the end point — Saved end vs Hit point",
  Video 1 11:05): runtime interaction needs raycast/gameplay logic — analogous to the ocean needing
  runtime Gerstner height sampling rather than a canned mesh animation.
- **Untested claims:** Video 1 author explicitly states tests are local desktop only and that
  gameplay and mobile performance still need testing; no mobile FPS/memory data is shown in either
  video.

---

## Files on disk (all under `videos/`)

- `PCqbjtha_6o.mp4` (72 MB, 854x480 H.264+AAC), `PCqbjtha_6o.info.json` (metadata, chapters, description)
- `8SPHFJUQk1s.mp4` (54 MB, 854x480 AV1+AAC), `8SPHFJUQk1s.info.json`
- `PCqbjtha_6o_eyes/` — 20 sheets (640 px tiles, timestamps burned in, 9 per sheet, 3x3):
  - overview: `sheet_01.png` (0:00–5:07), `sheet_02.png` (5:46–10:53)
  - zooms: `zoom_40s_01/02.png` (0:40–1:45), `zoom_100s_01/02.png` (1:40–2:45),
    `zoom_155s_01/02.png` (2:35–3:40), `zoom_215s_01/02.png` (3:35–4:40),
    `zoom_270s_01/02.png` (4:30–6:10), `zoom_365s_01/02.png` (6:05–6:52),
    `zoom_420s_01/02.png` (7:00–8:20), `zoom_528s_01/02.png` (8:48–9:48),
    `zoom_600s_01/02.png` (10:00–11:30)
- `8SPHFJUQk1s_eyes/` — 24 sheets:
  - overview: `sheet_01.png` (0:00–5:16), `sheet_02.png` (5:56–11:06)
  - zooms: `zoom_144s_01/02.png` (2:24–3:10), `zoom_188s_01/02.png` (3:08–4:22),
    `zoom_256s_01/02.png` (4:16–4:54), `zoom_290s_01/02.png` (4:50–6:15),
    `zoom_380s_01/02.png` (6:20–7:32), `zoom_480s_01/02.png` (8:00–9:20),
    `zoom_482s_01/02.png` (8:02–8:18)
  - high-resolution checks (900–1100 px tiles) around t=304 s: `zoom_291s_01.png` (4:51–5:22),
    `zoom_321_5s_01.png` (5:21.5–5:24.5), `zoom_324_97s_01.png` (5:25.0),
    `zoom_325_2s_01.png` (5:25.2–5:25.9), `zoom_326_5s_01.png` (5:26.5–5:30.0),
    `zoom_326s_01.png` (5:26–6:11), `zoom_329_8s_01.png` (5:29.8–5:30.2),
    `zoom_330_8s_01.png` (5:30.8–5:32.0)
- No other project files were modified.
