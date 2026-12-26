# Tempest Tide v1.2 — purposeful sound effects refit

**Selection status:** The first 78-cue pack was rejected as too basic/repetitive. The final selected source refit removes all normal propulsion audio and uses meaningful brief material-based effects. The user requested autonomous final choice after directional feedback, approved the exact lowered exploration theme, liked the authentic real whale warning with a stronger more assertive shout, and asked for additional tasteful UI/reward pop. This selected local source pack has 78 cues including 11 quiet natural environment loops, the two final attributed NOAA public-domain animal-derived whale calls and exactly seven selected refined pop cues. No prior rejected boss drafts or unused engine WAVs/generators are shipped. No Studio import, sound IDs or native playback are implied.

## Why the refit was necessary

A diagnostic fingerprint (coarse log-frequency power + normalized temporal shape, not a measure of subjective quality) confirmed several close old sounds: Tortoise/Kraken engine similarity 0.973, Cargo unload/recover 0.966, DockLatch/unload 0.947, UI open/close 0.920. Rather than increasing loudness or making new generic chirps, the refit uses purpose-specific materials and actual accepted action timing: rolling capsule contacts vs metal coupler; three distinct closing fingers vs suction/weighted secure clamp; bright one-strike brass/glass perfect grab vs soft empty pressure failure. Each source has a separate semantic purpose, layered acoustic content/tail, safe headroom and an explicit actual runtime trigger. Shared material families can naturally have similar spectra; subjective audition is the approval bar, not spectral scores.

## Peaceful baseline and actual triggers

- **No motor loop, ordinary thruster, or continuous hull rumble.** Old keys are explicitly denied even when an obsolete verified template still exists. Normal movement has visual propulsion effects only, independent of audio. A single gentle hull stress cue requires the actual living own carrier, a real current event in its matching world/region/water, signed depth, in-radius strong current and real timestamps, once per event/expedition. Camera weather alone cannot trigger it.
- Four actual signature abilities, validated against accepted vehicle state/revision, frame, own active expedition, exact ability expiry and 25-second cooldown plus fresh onset: SteadyGrip (restrained stabilizer brace), FlashSnap (instant crisp precision engagement), WideSweep (broad soft net opening), AnchorLock (weighted damped structural lock). No sound on rejected key press, stale initial snapshot, or repeated state.
- The actual world descriptor and authored spatial room/region identity choose one quiet Region loop and one actual Event loop. Region dwell hysteresis avoids doorway chatter, surface rain and submerged storm crossfade within one Event slot. Roots and underwater regions are real; no invented weather/room sound. No duplicate ambient motor under the separately owned music channel.
- Actual accepted capture state, three mechanical contacts, confirmed durable catch, true miss/deadline, shield/hull/crash and actual dock/unload or explicit recovery/decline drive separate effects. First acknowledged durable replay is real confirmation, repeated receipt ID is silent. No sound implying an unconfirmed purchase or catch.
- Real visible organic creature warning/movement, with actual successful hold/release separate from lunge. Long warnings interrupted by authoritative RECOVERY/STUNNED before activation fade in 150 ms; normal active motion retains its natural tail. Nearby calm fish cue at most once per creature per voyage, with 18-second listener spacing; incidental visitor reactions have 8-second spacing. No random ambient chatter. Warnings and true crash/catch preempt optional UI under the existing bounded 5-mobile/9-desktop one-shot cap.
- Exact source registry verified templates only; ambiguous names, noncloneable templates, malformed IDs and duplicate verified asset IDs across cues fail closed; missing/unverified content is silent with diagnostics; no cross-cue generic substitute (including boss/sonar, tether/servo or reward aliases). All local source `RobloxSoundId` values are null. Independently controlled SfxVolume, AmbienceVolume, and separate approved MusicVolume; explicit mute and cleanup.

## Local candidate and verification

- Source modules under `assets/models/overhaul_world/source/`: `build_mechanics_sfx_refit.py` (29 distinct nonmusic material cues), `build_reward_sfx_refit.py` (12 reward/UI effects), `build_environment_sfx_refit.py` (17 actual natural region/event sources), `build_creature_vocals.py` (18 selected creature/giant movement/action sources, no rejected early voices), `build_miremaw_approved.py` + pressure layers + two exact attributed NOAA recordings (selected real bellow and distant response), and `build_reward_sfx_pop.py` + selected material helpers (seven chosen pop refinements). `build_sfx_refit.py --out <isolated-directory>` integrates independent exact masterers, does not touch shipping resources by default. Selected final source generation uses explicit `--include-boss --install-approved --runtime-only` and unique authorized selection, with no rejected waveform fallback; preview auditions can be authored separately.
- Actual selected pack: 78 source WAVs, 11 natural region/event loops, 42,602,376 source bytes, PCM16 mono 48 kHz, all exact SHA and no clipping; one-shots zero endpoints, loops equal integer seam. The real selected assertive giant warning is −4.0 dBFS peak, −12.77 RMS and 88.95% useful phone-band energy (main energy ends before the actual tell deadline); distant whale response distinct and quieter. 1,024 actual final source checks pass. Sixty-nine unchanged prior refit effects retain their exact bytes; only seven selected pop refinements and two final whale slots differ. Historical rejected material is excluded.
- `tests/test_v12_mechanics_sfx_refit.py` 197 deterministic material/cue checks and actual waveform/contact/phone-band sanity tests; `tests/test_v12_reward_sfx_refit.py` 122 baseline material/level checks; `tests/test_v12_reward_sfx_pop.py` 50 selected final exact sample/hash and layered mix checks; `tests/test_v12_miremaw_selected_audio.py` exact selected NOAA credits/raw hashes and derived sample/role/timing proof.
- `tests/test_v12_sfx_enhanced_runtime.luau`: 267 actual loaded WorldAudio behavior checks, including no ordinary movement sounds across 60 revisions, obsolete cue denial, exact four ability activation, rare current stress + wrong world/depth/radius/phase rejection, accepted source selection, volumes, voice priority, interrupted tell fade, actual latch, owner/cargo receipts. `tests/test_v12_world_presentation_runtime.luau`: 410 native-shaped actual presentation checks. `tests/test_v12_audio_regions.luau`: 366 actual room/region/hysteresis checks. Native fixtures use test-only accepted Sound template shape; real Roblox playback and mobile speaker listening still need actual platform verification.
- `python tests/test_v12_sfx_manifest.py` verifies complete final selected source PCM, hashes, loop seams, 78 semantic cue definitions, 7 retired engine/drive keys and zero pending slots. Runtime source directory contains only exact WAVs and manifest (auditions preserved separately). `tests/test_v12_audio_selection.py` validates the exact selected cleanup-derived path/native template manifest.
- Separate concise actual decoded WAV preview paths (candidate directory): `Four_Ability_Activations.wav` 4.81 seconds; `Capture_Material_Signatures.wav` 6.78 seconds; `Impact_Dock_And_Cargo_Signatures.wav` 10.65 seconds; `Peaceful_Environment_Signatures.wav` 26.70 seconds; `Accepted_Reward_UI_Signatures.wav` baseline audition; selected final pop contextual preview kept separately. Each has timeline/meaning JSON. No claim of subjective listening by text-only tools; the player's audition is the quality gate.

## Cue meaning / acoustic signature register

Every entry below derives from the exact final selected generator manifest. Each role is tied to actual accepted state, actual region, actual player interaction or confirmed durable outcome. No arbitrary sound assignment. The authentic NOAA animal vocalizations are selected nonmusical public-domain field-recording derivatives with exact source credit, not copyrighted musical works.

| Cue | Actual design and intended contextual response |
| --- | --- |
| `Sonar.Ping` | An actual transmitted sensor pulse plus separated water reflections: player knows sonar fired |
| `Sonar.HeavySignal` | A heavier, longer low pressure return: larger approximate signal, not a boss reveal |
| `Sonar.SpecialEcho` | An unusual glassy wet reflection from the actual anonymous research/event echo |
| `Capture.TargetConfirm` | Short tactile magnetic switch closes when the server accepts a new target; no reward implied |
| `Capture.Servo` | Starting actuator, textured travelling teeth, then end-stop: the claw visibly extends |
| `Capture.Grab` | Three different finger contacts left/middle/final with a heavier last compression; readable real closing animation |
| `Capture.Secure` | Suction into capsule and large damped locking clasp only on durable catch; satisfying physical weight |
| `Capture.Perfect` | A one-strike polished-metal/glass resonance layered on a latch for a real perfect grab, not repeated musical notes |
| `Capture.Miss` | A soft empty compression and escaping air when the grab misses; gentle failure, not a buzzer |
| `Capture.WindowExpired` | Distinct short pressure vent and retract end-stop: time ran out versus ordinary failed contact |
| `Ability.SteadyGrip` | GUPPY grip stabilises: restrained brace snaps into place and a low settling cushion, precision not power |
| `Ability.FlashSnap` | MANTA precision speed: fast airy intake and crisp double mechanical engagement, brief unmistakable readiness |
| `Ability.WideSweep` | TORTOISE scoop unfolds wide: broad canvas/net brush, water displaced over a longer arc and frame catch |
| `Ability.AnchorLock` | KRAKEN steady anchor lock: massive low bracket clamp with structural damping, distinct from collision or failure |
| `Vehicle.ShieldHit` | Brief crackling protective layer ripple and glassy resonance: shield absorbed damage, not hull metal |
| `Vehicle.ShieldRecharge` | A smooth filling electrical/water swell culminates in a single glass seal only when shield fully replenishes |
| `Vehicle.HullHit` | Actual steel body contact, weighty dull impact and short structural flex: clearly more serious than shield ripple |
| `Vehicle.CurrentStress` | A gentle hull flex only upon first verified strong current exposure this voyage; not ambient rumble |
| `Vehicle.Crash` | Actual zero-hull crash: progressive metal collapse, pressure displacement, secondary compartment clunks and long bubble escape |
| `Miremaw.TetherStrain` | Actual warning/danger stage of capture restraint: irregular rubbing tension and low structural flex |
| `Miremaw.TetherSnap` | Actual failed/released restraint: abrupt material snap and wet recoil, not an attack hit |
| `Control.Bubble` | Stylized accepted bubble control contact: soft air envelope and underwater pop |
| `Control.Sonic` | Fictional accepted acoustic control charge: short rounded pressure pulse, no implied hit |
| `Control.PaddedTether` | Accepted padded capture contact: broad soft material brush/stop, not metallic damage |
| `Control.Arc` | Accepted fictional electrical control charge: contained fizz and glassy electrical accent, not collision |
| `Vehicle.DockLatch` | Actual Docked transition: coupler rolls home, substantial metal catch, cushioning final seat |
| `Cargo.DockUnload` | Actual nonempty durable unload: several rolling capsule contacts, hydraulic release and gentle tray settling; unlike ship coupler |
| `Cargo.Recovered` | Actual paid retrieval of escrow: rising water, closing capsule and warm single medallion-like resonance; success rather than dock unload |
| `Cargo.Left` | Explicit accepted cargo release: muted unlocked lid and dissipating pressure; not a success or punishment jingle |
| `UI.PanelOpen` | InstrumentPop: quiet short guided slide and crisp definite end stop. |
| `UI.PanelClose` | InstrumentPop: dark soft closing stop; differentiates from the open slide. |
| `UI.Select` | InstrumentPop: very short dry ceramic detent with satisfying edge, not a pitched chirp. |
| `UI.Error` | Two uneven muted blocked-latch impacts and a brief dry drag, terminal validated rejection only. |
| `UI.Confirm` | InstrumentPop: restrained snap and warm confirmation seal for actual durable non-coin success. |
| `Aquarium.CoinCollect` | TreasureCascadePop: immediate thick clink, compact metallic scatter, clear last coin ring. |
| `Aquarium.RoomUnlock` | Rising construction mechanism, asymmetric wood assembly, heavy structural latch, brief completion resonance. |
| `Aquarium.Treat` | Small pellet-water contacts and three unsynchronized air bubbles; actual local feeding interaction. |
| `Aquarium.VisitorReact` | Tiny quiet fabric/footstep/gentle turn accent from visible visitor, non-vocal and never a reward. |
| `Reward.Discovery` | PearlUnwrapPop: short tactile water-pressure reveal, glowing shell resonance and fine shimmer; factual first discovery. |
| `Aquarium.RareExhibit` | Submerged placement splash opens a bright glass tank resonance, shorter and lighter than first discovery. |
| `Aquarium.Accreditation` | MedallionPressPop: official embossed stamp, clear latch, lush warm medallion tail; real prestige upgrade only. |
| `Ambience.Dock` | Quiet nearby lapping water around the actual open dock/promenade. |
| `Ambience.Freshwater` | Soft shallow freshwater flow for the SunlitShelf. |
| `Ambience.Saltwater` | Shallow reef acoustic texture: soft break-wash and tiny stochastic wildlife-like pressure snaps; not capture targets. |
| `Ambience.DeepGrotto` | Deep protected water, subdued broad movement; no fake monster warning. |
| `Ambience.Aquarium` | Quiet living exhibit water return/trickle; no motor hum or crowds. |
| `Ambience.Rootmaze` | Sheltered root gallery flow, subtly enclosed, only if runtime supports this actual region. |
| `Ambience.OpenWater` | Open-water air and wave wash, away from island/tank, only when actual surface position qualifies. |
| `Event.StormfrontLoop` | Accepted actual underwater Stormfront: intermittent distant breaking-wave pressure. |
| `Event.StormfrontRainLoop` | Actual above-water Stormfront rainfall; distinctly airy raindrop/splash layer. |
| `Event.WhirlpoolLoop` | Actual active vortex current; turbulent water and irregular bubble swirls. |
| `Event.SiltBloomLoop` | Accepted occluded current and subtle sediment scuffs, not a fake loud event. |
| `Event.StormfrontWarning` | One accepted storm warning: a brief distant rising wet-air wash. |
| `Event.StormfrontStart` | One actual storm activation: stronger wet wave/spray swell, not thunder. |
| `Event.WhirlpoolWarning` | One accepted vortex warning: short approaching turbulent draw. |
| `Event.WhirlpoolStart` | One active vortex transition: fluid turn with entrained cavity-bubble wash. |
| `Event.SiltBloomWarning` | One accepted silt warning: restrained granular scuff of moving sediment. |
| `Event.SiltBloomStart` | One actual plume activation: soft occluded sediment-water swish. |
| `Fish.BubbleChirp` | Pebblefin gentle wet bubble chatter; quiet nearby calm school |
| `Fish.DartTell` | Dartfin fast escalating tail beats, recognizable wind-up before lunge |
| `Fish.DartWhoosh` | Dartfin sudden directional tail thrust, high sharp water turbulence |
| `Fish.BristleTell` | Bristleback rough hiss-inflate and accelerating spine rattle |
| `Fish.BristlePuff` | Bristleback abrupt organic water puff and short bristle chatter |
| `Fish.NeedleTell` | Needlefin taut thin-gill hiss and serrated warning rasp |
| `Fish.NeedleFlick` | Needlefin rapid thin water-slice release and trailing bubbles |
| `Fish.AnchorTell` | Anchorjaw low double-throat territorial gurgle, actual pre-hold warning |
| `Fish.AnchorLunge` | Anchorjaw heavy wet lunge, no false latch sound |
| `Fish.AnchorLatch` | Anchorjaw actual body clamp with wet pressure and resonant grunt |
| `Fish.HoldRelease` | Actual hold releases: wet suction relaxation and collapsing bubbles |
| `Fish.GlowTell` | Glowgill airy, uneasy liquid resonance before luminous retreat |
| `Fish.GlowSignal` | Glowgill soft hollow living-fish resonance and tiny water bubbles, calm or escape |
| `Miremaw.TailSweep` | Huge body and tail force a rolling wall of rushing water |
| `Miremaw.MudBurst` | Dense giant mud eruption: broad pressure, silt grains and trapped gas |
| `Miremaw.CoilSweep` | Massive living body coils with sustained fluid growl, before any confirmed hold |
| `Miremaw.CoilClamp` | Actual Miremaw successful hold: enormous wet clamp, body croak and compressed bubbles |
| `Miremaw.Containment` | Durable giant capsule seal: tactile locks and subdued living exhale |
| `Miremaw.TellWarning` | User-liked real NOAA whale A bellow, refined assertive earlier attack body, deeper natural lower layer, slightly louder |
| `Miremaw.DeepSignal` | Same user-auditioned natural low whale distant presence |
