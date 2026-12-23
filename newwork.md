# TEMPEST TIDE — MASTER SHIP, OCEAN PHYSICS, SEA-CAVE TUNNEL, WATERFALL & STORM WEATHER GUIDE
## Complete Production Specification for Roblox Studio
### One Tripo ship model · automatically generated collision proxy · realistic buoyancy · sea-state wave profiles · wave-crest ship response · sailing controls · wind and rudder · capsizing/stability · four-player physics · Blender tunnel · waterfall VFX · camera droplets · moderate far-distance fog · sky-integrated storm clouds · cinematic 5–7 second launch · optimization · Luau architecture and test plan

**Document purpose:** This is the consolidated master specification for implementing the opening ship voyage in Tempest Tide. It combines the previous tunnel/waterfall plan with the complete ship physics and sailing systems that were previously only partially specified. It also corrects the asset workflow: **the user should create one complete ship model in Tripo. The AI should create the hidden collision proxy and buoyancy Attachments from that one imported model. A second Tripo ship/hull model is not required.**

**Research snapshot:** 23 December 2026
**Latest second-pass update:** Hidden-world cave spawn and local world reveal, dedicated still-water cave pool, organic arched portal, rebuilt six-face cinematic storm sky, smoother synchronized wave motion, and deep wave-mechanics specification with a mandatory Roblox unit/gravity audit. See Parts XXXVIII–XLI; newer sections override earlier conflicting wording where specified.

**Additional scope in this revision:** The Tripo ship-generation prompt has been removed. This revision adds a restrained Atmosphere-based far-fog system, a non-model storm-cloud architecture using a custom six-face Sky skybox plus Roblox dynamic Clouds, a configurable small-to-very-large sea-state controller, wave-component profiles, stable wave-state transitions, and a more natural ship response to long storm swells.  
**Target engine:** Roblox Studio / Luau  
**Target crew size:** 1–4 players  
**Ship type:** Medium four-person sailing vessel, not a giant galleon  
**Opening sequence:** Ship begins in a large natural sea-cave tunnel, approaches for approximately 5–7 seconds, passes through a huge waterfall falling from above the tunnel portal, then emerges into the existing storm ocean.

---

## Latest implementation priority — read before coding

The newest screenshots and requirements are addressed in **Parts XXXVIII–XXXIX**. The expanded ocean physics and implementation instructions are in **Parts XL–XLI**. Those Parts take priority over any earlier sentence that conflicts with them. In particular, the exterior world must be concealed at spawn, cave water must be still, the portal must be naturally arched, the waterfall must be rebuilt as layered falling water, the sky must be a seamless six-face cinematic storm cubemap plus a subtle native Clouds layer (no 3D cloud models), and the already-good ocean geometry must be retained while its motion is made smoother and more alive.


---

# 0. Non-negotiable requirements

1. **One Tripo ship asset only.** The user creates one complete ship model, including hull, deck, mast, sails, rigging, helm and details. Do not ask the user to generate a second ship or separate hull model.
2. **The AI creates the physics representation.** It derives or builds the simplified collision geometry in Blender/Studio using the imported ship as its reference. This is an internal implementation asset, not another Tripo generation task.
3. **Buoyancy probes are Attachments, not extra models.** They are invisible sampling/force locations distributed around the hull.
4. **The ship remains a real unanchored rigid-body assembly.** Do not move it by setting its CFrame to the water surface each frame.
5. **The visible ocean and ship physics use the same wave function and phase.** The physics sampler must match the existing visual wave system.
6. **Preserve the existing storm waves and water appearance.** Integrate the ship with them. Do not replace the user's current water system with a different generic ocean.
7. **The ship must naturally heave, pitch and roll.** Different hull probes encounter different wave heights and velocities; their forces create the boat's motion.
8. **Use water-relative drag.** The boat must react to moving water/current, not just absolute world velocity.
9. **Sailing controls need proper acceleration, steering, rudder response, wind/sail drive and leeway.** Do not use a constant invisible forward force in normal gameplay.
10. **The tunnel must be built around the imported ship.** Measure hull, mast, yardarms, sail and rigging dimensions before finalizing cave dimensions.
11. **The waterfall visual curtain must not be a solid wall.** Use non-collidable VFX with separate crossing detection and limited physical interaction.
12. **The bow crossing and stern clearing are different events.** The bow triggers the initial splash and screen droplets; the stern crossing means the entire hull has cleared.
13. **The droplets appear on every crew member's screen, individually.** They are local transparent ScreenGui effects, not particles on the ground or deck.
14. **Multiplayer has one ship assembly and one consistent physics authority.** All four players see the same boat. Do not run four different boat simulations.
15. **Roblox is not a full fluid simulator.** Use analytical ocean waves plus rigid-body buoyancy/drag and layered waterfall VFX. Describe this honestly to the user and do not call it a full Navier–Stokes simulation.

---

# 1. The full player experience

The crew should not spawn in the middle of the ocean.

The opening should feel like a real journey from a sheltered location into a dangerous storm:

1. The player presses **Begin Voyage** in the existing Tempest Tide title menu.
2. Solo goes directly to a private Game server; Multiplayer uses the existing crew-lobby flow.
3. The Game server creates or assigns the medium four-person ship.
4. Crew members enter the ship and take their positions.
5. The ship is already afloat inside a large, dark sea cave.
6. The ship rests on a separate, still cave pool. The pool has no Gerstner displacement; it uses constant-height buoyancy sampling.
7. The waterfall is visible ahead, pouring from a high rock shelf above the portal.
8. The ship starts moving forward through the tunnel.
9. The ship remains a real floating body: it rises/falls subtly with the cave water while the forward drive moves it toward the exit.
10. The waterfall roar grows louder and mist becomes visible.
11. Approximately 5–7 seconds after movement begins, the bow reaches the waterfall curtain.
12. The bow parts the falling water visually. A dense splash and droplets burst outward.
13. Each crew member sees a temporary water-on-lens effect on their own screen.
14. The rest of the hull passes through the curtain; spray runs over the sides and deck.
15. The stern crosses the waterfall plane. The full ship is now outside.
16. Each player sees the full outside world only after the stern has cleared, that player is outside the gate and the reveal region is ready.
17. The camera and audio open up from the enclosed cave into the vast storm.
18. Water under the ship transitions continuously from the still cave pool into the established storm-wave field through a shared visual/physics blend band.
18. The ship continues to respond to waves through the same buoyancy system.
19. The cinematic drive force is removed, the helm takes control and normal sailing begins.

The player must feel as if they sailed out of the rock itself and into the storm—not as if the game teleported them from a menu to an ocean.

---

# PART I — EXACTLY WHAT THE USER NEEDS TO CREATE

# 2. Tripo asset list

The user should not waste Tripo credits creating separate physics objects. The primary requirement is one complete ship.

## 2.1 Required: one complete ship model

Create one complete visual ship model containing:
- Main wooden hull.
- Closed continuous underside/hull silhouette.
- Deck.
- Railings/gunwales.
- Bow and stern.
- Keel/rudder visible geometry.
- Mast(s).
- Sails.
- Rigging and ropes.
- Steering wheel/helm.
- Deck details.
- Four usable crew areas.

The vessel should be a medium sailing ship, not a giant galleon. It needs believable space for four player characters.

The Tripo asset should be visually complete. The AI can create the physics root, collision proxies and buoyancy Attachments after import.

### Asset handoff requirements (no generation prompt)

The user creates the complete ship model in Tripo using their own design choices. This guide intentionally contains no Tripo generation prompt. The AI must import that one completed ship, inspect it, organize it and derive the hidden collision proxy from the same source model. The user must not be asked to generate a second ship or separate hull asset.

**Important:** A Tripo export may arrive as one MeshPart or several MeshParts inside one model depending on export/import settings. Either can be used. The AI must inspect the result and organize it. The user does not need to manually combine everything.

## 2.2 Optional: separate sail geometry only if needed

The ship can work with static sails at first. If sail animation is planned later, the AI can separate sail surfaces from the imported model in Blender. A second Tripo generation is not required.

If the user does choose to generate separate sails, they must preserve the same dimensions, orientation and attachment positions as the original ship. Do not create a second inconsistent ship.

## 2.3 Not needed from Tripo

Do not ask the user to generate:
- A second ship.
- A separate collision hull ship.
- A physics root model.
- Buoyancy probes.
- Water surface.
- Waterfall curtain.
- Splash models.
- Droplet models.
- Cave collision pieces.
- Water particles.
- A 3D camera droplet.
- Sea monsters for this specific intro.

The tunnel/cave is an environment asset the coding/build AI is responsible for designing. Sea monsters are separate gameplay assets and are not required for the launch sequence.

---

# 3. The difference between visual ship, collision proxy and buoyancy probes

These are three different things. The user only creates the visual ship in Tripo.

## 3.1 Visual ship — created by the user in Tripo

This is the object players see:
- Timber hull.
- Deck.
- Mast.
- Sails.
- Ropes.
- Decorations.
- Helm.

The visible ship can be detailed and may contain many triangles and small parts.

## 3.2 Collision proxy — created by the AI from the same ship

This is a hidden, simplified physical shape representing the hull.

It is used for:
- Hitting rocks.
- Hitting tunnel collision boundaries.
- Preventing the hull from passing through solid geometry.
- Reliable gameplay collision.

It does not need to look beautiful.

The AI can create it by:
- Duplicating the imported ship into a Blender working file and simplifying only the hull.
- Creating a low-poly collision shell from the original hull mesh.
- Building a few invisible wedge/box/convex pieces in Studio that approximate the hull.
- Using a suitable MeshPart collision shape if it accurately represents the hull without excessive cost.

**The AI owns this task. The user does not need to generate a second model.**

Roblox recommends custom invisible collision geometry for large complex objects where possible. `PreciseConvexDecomposition` is the most expensive collision option; simple Box/Hull proxies or several invisible shapes are often better for a large ship.  
References:
- https://create.roblox.com/docs/performance-optimization/improve
- https://create.roblox.com/docs/parts/meshes
- https://create.roblox.com/docs/reference/engine/enums/CollisionFidelity

## 3.3 Buoyancy probes — created by the AI as Attachments

Probes are not collision geometry and do not have visible meshes.

They are just Attachment positions placed around the bottom of the hull. Each probe asks the water sampler:
- How high is the water here?
- How fast is water moving here?
- Is this point submerged?
- What is the local surface normal?

The controller then applies forces at these locations.

A separate collider is not required for buoyancy. The collider is for solid-world contact; the probes are for water-force sampling.

---

# PART II — IMPORT AND ASSEMBLE THE ONE SHIP MODEL

# 4. Import workflow

1. Import the complete Tripo ship into Blender or Roblox Studio.
2. Check its scale, origin and forward axis.
3. Inspect whether the hull is continuous and closed.
4. Check for loose decorative geometry.
5. Organize the visual parts into a `Ship/Visual` hierarchy.
6. Create a hidden physics root near the ship's lower central hull/keel area.
7. Create or derive simplified hull collision pieces.
8. Weld all rigid visual parts and collision pieces to the root.
9. Create the buoyancy Attachments and reference Attachments.
10. Set the root/assembly configuration and measure `AssemblyMass`.

## 4.1 Coordinate convention

Choose one forward direction and keep it consistent. For example:
- Ship forward = local `-Z`.
- Ship right/starboard = local `+X`.
- Ship up = local `+Y`.

This must be consistent across:
- Propulsion.
- Steering.
- Bow/stern crossing detection.
- Camera placement.
- Buoyancy probe layout.
- Rudder and sail force directions.

Do not assume the Tripo export already uses Roblox's preferred facing direction. Inspect it and set a deliberate model pivot/orientation.

## 4.2 RootPart

Create one invisible `RootPart`:
- Positioned near the lower hull/keel, close to the centreline.
- Unanchored.
- `Transparency = 1`.
- `CanCollide = false`.
- `CanTouch = false`.
- `CanQuery = false` unless required for a specific query.
- The Model's `PrimaryPart` or deliberate assembly root.
- All ship sections welded to it where they should be rigid.

Avoid placing the root at the top of the mast. A lower centre of mass makes stability easier.

## 4.3 Mass distribution

- The collision hull/root should provide the primary physical mass.
- Decorative visual meshes should usually be `Massless = true`.
- Ropes, tiny rail details, lanterns, flags and trim should not contribute large accidental mass.
- Sails should not have unrealistic mass high above the hull.
- Keep the physical mass low and reasonably central.
- After all welds, inspect `AssemblyMass` and `AssemblyCenterOfMass`.

A lower centre of mass gives the ship a better restoring tendency when the waves or wind try to roll it. Roblox's assembly documentation exposes the assembly centre of mass and mass; a force applied through the centre of mass produces no angular acceleration, whereas an off-centre force produces torque.  
References:
- https://create.roblox.com/docs/physics/assemblies
- https://create.roblox.com/docs/reference/engine/classes/BasePart

## 4.4 Weld the model into one rigid assembly

A rigid assembly is a set of BaseParts connected by rigid welds/constraints. If one part is accidentally anchored, the assembly can become anchored/infinite-mass.

- Weld hull, deck, mast, rails and static decorations.
- Avoid hundreds of unnecessary joints.
- Do not anchor a decorative part that is welded to the boat.
- Use `WeldConstraint` for fixed visual pieces.
- Use Motor6D/HingeConstraint only for parts that genuinely move.
- Keep sail animation separate from hull rigidity if it needs to deform.

Roblox references:
- https://create.roblox.com/docs/physics/assemblies
- https://create.roblox.com/docs/physics/constraints/weld

---

# 5. AI-generated collision proxy and buoyancy layout

## 5.1 Collision proxy

The AI should create a simplified hull collision system from the imported ship itself.

Preferred options:
1. **Best visual/physics balance:** a simplified low-poly hull collision mesh derived from the actual hull in Blender, imported as an invisible MeshPart with a suitable collision fidelity.
2. **Studio-only alternative:** several invisible, welded, overlapping wedge/box parts approximating bow, midship and stern.
3. **Fallback:** use the visual hull mesh's Default collision if it is not too expensive and tests show it works well. Avoid `PreciseConvexDecomposition` unless necessary.

A single `Hull` collision proxy should not be an enormous rectangular box that makes the ship hit rocks before its visible hull does.

For a medium ship, a useful proxy may consist of:
- Forward hull wedge.
- Midship hull body.
- Aft hull wedge.
- Optional keel/underbody shape.

The actual number and shape depend on the ship mesh.

## 5.2 Collision groups

Recommended groups:
- `ShipVisual`
- `ShipCollision`
- `Crew`
- `TunnelCollision`
- `WaterfallVFX`
- `Decorative`

Rules:
- `ShipVisual` should not cause expensive self-collision.
- `ShipCollision` collides with tunnel rocks, islands and other ships where gameplay requires.
- `WaterfallVFX` never blocks the ship.
- `Decorative` never blocks the ship unless a deliberate physical interaction is needed.
- Crew collision with ship trim/rigging must not cause characters to snag.

Register groups once during setup and configure collision pairs centrally.

Reference: https://create.roblox.com/docs/workspace/collisions

## 5.3 Buoyancy probe positions

Use 8–12 probes. Start with 8 distributed points, then add more only if the hull shape demands them.

```text
                     BOW

               [BowPort] [BowStarboard]

          [ForwardPort]   [ForwardStarboard]


          [AftPort]       [AftStarboard]

               [SternPort] [SternStarboard]

                    STERN
```

Place the probes:
- Around the lower hull, close to the intended waterline/draft.
- Across the port/starboard width, not only down the centreline.
- Along the length, not only in the middle.
- Near the bow and stern to create natural pitch response.
- Far enough from the centreline that their force application creates a useful roll moment.

Optional:
- One centreline probe for heave stability.
- One or two extra midship probes for a broad hull.
- A small number of additional samples at a wide stern.

Do not create hundreds of probes. They are force samples, not a fluid grid.

## 5.4 Probe Attachments and attributes

Each Attachment can store attributes:
- `AreaWeight`: share of total displaced patch area.
- `DragArea`: effective local drag area.
- `MaxSubmergence`: maximum effective depth for the patch.
- `IsBow`: true/false.
- `IsPort`: true/false.

The area weights should total 1.0.

The AI should calculate the initial weights from the hull shape:
- Broad midship sections generally receive more area.
- Narrow bow/stern tips receive less.
- Port/starboard weights should be balanced unless the hull is asymmetric.

## 5.5 Transit reference Attachments

Create:
- `BowTransitReference` at the front of the physical collision envelope.
- `SternTransitReference` at the rear of the physical collision envelope.
- `PortClearance` and `StarboardClearance` optional.
- `TopClearance` at the tallest rigid mast/yard/rigging point.

These references are used for tunnel clearance and waterfall crossing.

---

# PART III — THE TUNNEL ENVIRONMENT

# 6. Measure the ship before modelling the cave

The AI must not guess dimensions.

Use:
```lua
local shipCFrame, shipSize = shipModel:GetBoundingBox()

print("Ship bounding box:", shipSize)
print("Ship bounds CFrame:", shipCFrame)
```

Then separately inspect:
- Hull beam/width.
- Hull length.
- Deck height.
- Mast height.
- Sails.
- Yardarms.
- Rigging.
- Flags and protrusions that must pass through.
- Actual physical collision envelope.

A bounding box is a starting point; thin ropes/sails can extend beyond the main hull and require explicit inspection.

## 6.1 Initial planning scale

Roblox documents 1 stud as 0.28 metres. A medium ship with a hull length around 14–18 metres would be approximately 50–64 studs, but the final model's actual dimensions take priority.

Do not rescale the Tripo ship simply to fit a tunnel. Design the tunnel around it.

Reference: https://create.roblox.com/docs/physics/units

## 6.2 Clearance rules

Use these as starting safety margins:
- Side clearance on each side: at least `max(4 studs, 20% of ship beam)`.
- Overhead clearance: at least `max(8 studs, 20–25% of total ship height)`.
- Extra clearance for natural roll and pitch.
- Extra clearance for the bow/stern swept path through curves.
- Keel clearance beneath the deepest expected hull position.

Formulas:
```text
ClearWidth  = ShipBeam + 2 * SideMargin
ClearHeight = ShipTotalHeight + OverheadMargin
```

The tunnel should feel much larger than the ship, not like a narrow pipe.

## 6.3 Tunnel silhouette

Create a huge natural coastal sea cave:
- Broad arched/horseshoe cross-section.
- Irregular left/right walls.
- High central ceiling.
- Uneven overhangs and ledges.
- Broken rock ribs.
- Large recessed sections.
- A visible source ledge above the waterfall portal.
- A dark staging chamber at the start.
- A long view toward the brighter curtain.

Avoid:
- Smooth cylinder.
- Perfect circular pipe.
- Rectangular corridor.
- Repeating identical modular rock bumps.
- Hundreds of tiny stalactites.
- A perfectly symmetrical cave.

## 6.4 Tunnel materials

Use:
- Dark basalt.
- Charcoal slate.
- Weathered coastal rock.
- Mineral streaking.
- Damp dark lower rock near waterline.
- Rougher matte upper rock.
- Subtle wet highlights near the waterfall.
- A few moss/algae patches only where appropriate.

Do not make all rock glossy.

## 6.5 Blender workflow for the cave

The AI should model the hero cave shell in Blender, not create a pile of random Roblox Parts.

1. Import the actual ship as a reference.
2. Establish exact scale and forward axis.
3. Create a centreline curve for the tunnel path.
4. Block a wide arched cross-section around the ship clearance envelope.
5. Build the main organic shell.
6. Sculpt large forms first: overhangs, recesses, bulges and rock strata.
7. Add medium erosion and broken edges.
8. Add limited close-up detail.
9. UV unwrap.
10. Use tileable rock materials and trim sheets.
11. Create simple collision proxies separately.
12. Export shell, portal rim and collision pieces as separate assets.

### Required cave objects

```text
Tunnel
├── VisualShell
├── EntranceRim
├── PortalRim
├── RockRibs
├── SourceLedge
├── WaterChannel
├── CollisionProxies
└── CameraMarkers
```

The visible shell should usually be non-collidable. Use simple invisible collision parts where the ship can hit the cave.

Roblox mesh/collision references:
- https://create.roblox.com/docs/parts/meshes
- https://create.roblox.com/docs/reference/engine/enums/CollisionFidelity
- https://create.roblox.com/docs/art/blender
- https://create.roblox.com/docs/studio/importer

---

# PART IV — THE WATER SYSTEM: VISUALS AND PHYSICS MUST MATCH

# 7. Critical architecture

The boat will only feel convincing if the visual water and physical water sampler agree.

Use three layers:

| System | Responsibility |
|---|---|
| Visual ocean renderer | Displays the existing wave mesh, texture, normals, foam and storm look |
| Analytical water sampler | Returns water height, normal, surface velocity and optional breaking intensity at any world point |
| Ship physics controller | Samples the water at buoyancy points and applies forces/drag |

**One shared wave parameter set must drive all three.**

Do not create:
- A visible water system and a separate random physics wave system.
- A ship that follows a different wave phase from the surface.
- A second simple flat water plane for boat physics.
- A CFrame-based ship bobbing script.

## 7.1 Does Roblox's native Terrain water solve this?

Not for this custom storm-ocean design.

Roblox provides `BuoyancySensor`, but its documented purpose is to report whether a BasePart is interacting with **Terrain water**. It does not provide the height/normal/velocity query needed to reproduce a custom Gerstner/EditableMesh ocean or to produce full boat dynamics.

Reference: https://create.roblox.com/docs/reference/engine/classes/BuoyancySensor

If your visual ocean is a custom mesh/material and not native Terrain water, the boat needs its own wave sampler and buoyancy controller.

## 7.2 Required sampler API

Create one shared ModuleScript:

```lua
WaterSurfaceSampler.Sample(worldPosition, time)
```

Return:
```lua
{
    Height = number,
    Normal = Vector3,
    Velocity = Vector3,
    Breaking = number, -- optional 0..1
    Valid = boolean,
}
```

All values must be evaluated from the existing visual wave configuration.

The sampler should also expose:
- `GetMeanWaterLevel()`
- `GetWavePhase()`
- `GetCurrentVelocity()`
- `GetRegionBlend(position)` if cave/ocean wave intensity varies spatially.

## 7.3 If the existing ocean uses Gerstner waves

A directional Gerstner wave can be written as:

\[
\theta_i = k_i(D_i\cdot x_0)-\omega_i t+\phi_i
\]

\[
P_i(x_0,t)=
\begin{pmatrix}
x_0-Q_iA_iD_{ix}\sin\theta_i\\
A_i\cos\theta_i\\
z_0-Q_iA_iD_{iz}\sin\theta_i
\end{pmatrix}
\]

Where:
- \(A_i\) = amplitude.
- \(k_i=2\pi/\lambda_i\) = wave number.
- \(\lambda_i\) = wavelength.
- \(D_i\) = direction.
- \(\omega_i\) = angular frequency.
- \(\phi_i\) = phase.
- \(Q_i\) = choppiness/horizontal-displacement strength.

Sum all components to create the visible surface.

**Do not copy this formula blindly.** The code must use the exact wave convention, signs, amplitudes, directions, wavelengths, frequencies and phase currently used by the game's visual water.

## 7.4 World-space phase and synchronized time

Use world coordinates for the wave phase:
```lua
phase =
    waveNumber * (worldX * direction.X + worldZ * direction.Y)
    - angularFrequency * time
    + phaseOffset
```

Do not base the phase on tile-local coordinates. Neighbouring water tiles must sample the same global field or the surface will show seams.

Use a consistent time source for the visual and physical systems. For multiplayer, use a shared server-time origin or deterministic simulation clock, and ensure each client reconstructs the same wave phase. A client-only local random wave clock will not agree with server buoyancy.

## 7.5 Horizontal Gerstner displacement

Gerstner waves displace surface points horizontally as well as vertically. A world-space `(x,z)` query may not directly equal the undeformed parameter point.

If the current renderer uses horizontal displacement:
1. Start with target world X/Z.
2. Estimate the undeformed parameter position.
3. Evaluate horizontal displacement.
4. Correct the parameter position.
5. Repeat a small fixed number of iterations (for example 3–5).
6. Evaluate final height, derivatives and velocity.

If the current visual water only displaces vertically, a direct height sample is sufficient.

## 7.6 Surface velocity

The ship must know that water moves.

For each Gerstner component in the parameterization above, with \(\partial\theta/\partial t=-\omega\):

\[
\frac{\partial P}{\partial t} =
\begin{pmatrix}
QA\omega D_x\cos\theta\\
A\omega\sin\theta\\
QA\omega D_z\cos\theta
\end{pmatrix}
\]

Sum the velocities of the wave components. Adapt signs to the existing renderer's convention.

Use this velocity for:
- Water-relative drag.
- Wave-driven surface flow.
- Hull spray strength.
- Wake direction.
- Optional rudder response.

## 7.7 Surface normal

Compute the derivatives of the surface with respect to its parameter coordinates, then:

\[
N=normalize(P_z\times P_x)
\]

Verify the cross-product order so the normal points upward.

The normal is useful for:
- Splash placement.
- Foam orientation.
- Surface effects.
- Debugging.

For primary ship buoyancy, apply the force in world-up direction first for a stable hydrostatic approximation. Do not force the entire ship to match one local water normal.


## 7.8 Surface micro-detail: replace the gravel-like highlights

**Keep the current wave geometry.** The large-scale shape is already working and should not be rebuilt to solve a surface-texture problem. The target is a calmer, more natural water surface with long, irregular highlights rather than many tiny sharp bright dots that resemble gravel.

Divide the visual ocean into three jobs:

| Layer | What it should contribute | What it must not do |
|---|---|---|
| Existing wave geometry | Broad swell, cross-swell, wind waves, visible crests and troughs | It must not be replaced by a noisy normal texture |
| Surface normal detail | Fine stretched ripples that catch light and break up reflections | It must not look like stones, sand, scales or tiny craters |
| Foam/whitewater pass | Occasional pale streaks and patches at genuinely steep crests | It must not cover the whole ocean in white |

### Normal-map artwork brief

Make or commission a **tileable tangent-space OpenGL normal map** for ocean micro-ripples with these characteristics:

- Stretched, narrow, irregular ripple ridges. Use a mixture of long streaks and shorter broken streaks rather than round dots.
- Let the majority of the detail flow in a broadly coherent direction, with secondary ripples crossing it at a shallow angle.
- Vary the length, spacing, width and curvature. Avoid a visible repeated grid or identical parallel lines.
- Use soft transitions between ridges. Avoid pin-sharp pits, hard black/white edges and dense high-frequency speckling.
- Keep the amplitude low. The geometry already provides the large shape; the map should only make reflected light shimmer subtly.
- Make the image tile seamlessly on all four edges. Inspect it at the actual world tiling scale, not only zoomed in inside an image editor.

**Do not just blur the current map until it loses all detail.** Replace its gravel-like pattern with stretched ripple forms first, then reduce their strength. In the normal map, RGB `(127, 127, 255)` represents a flat tangent-space normal. Reduce intensity by blending the original normal vectors towards `(0, 0, 1)` and renormalizing, or use a normal-map-strength control in the authoring software. Do not brighten/darken the RGB image as though it were a colour texture.

Suggested first tuning pass:
- Start with normal strength around `0.25–0.40` of the authored ripple map's full strength.
- If the highlights still break into tiny bright clusters, lower the strength again before changing the wave geometry.
- If the surface becomes visually dead, increase strength in small steps; do not jump back to the full-strength gravel-like map.
- Inspect at close, medium and horizon distances, with the actual storm lighting and camera angle.

These are art-direction starting values, not Roblox engine properties. Roblox's `SurfaceAppearance.NormalMap` changes lighting normals without adding geometry, expects OpenGL tangent-space data, and requires mesh tangent information. A flat map is `(127, 127, 255)`. See the Roblox PBR and SurfaceAppearance references at the end of this guide.

### PBR map setup

For the custom ocean `MeshPart`, use one `SurfaceAppearance` with aligned map dimensions and UVs:

- `ColorMap`: subdued deep blue/grey ocean colour. Do not bake bright white highlights into the colour map; let lighting and reflections create them.
- `NormalMap`: the new low-intensity elongated ripple map.
- `RoughnessMap`: use a restrained spatial variation so the reflection is broad and soft, not a field of razor-sharp glitter. Test a broad middle range first; tune by looking at the actual storm sky and key light.
- `MetalnessMap`: keep the ocean in the non-metal range. Water is not metal; do not use a high metalness value as a shortcut for stronger reflections.

Roblox documents roughness as the control for how widely reflected light is spread: very low roughness gives sharper, brighter reflections; high roughness spreads the reflection into a softer, more matte response. Therefore, when highlights look too sharp and clustered, inspect both the normal-map strength and the roughness map. Do not solve every highlight problem by making the normal map flatter while leaving the roughness unrealistically glossy.

## 7.9 Two scrolling normal maps: requested look and Roblox-compatible implementation

The visual idea of two normal layers moving in different directions is sound: one broader ripple pattern drifts with the dominant surface flow, while a finer, weaker pattern crosses it. This prevents the surface from looking like one static repeated texture.

**Important Roblox constraint:** one `SurfaceAppearance` exposes one `NormalMap` slot. Roblox does not expose a creator-authored custom pixel shader that samples two normal textures and mathematically blends their tangent-space normals. A normal `Texture` object can scroll its visible colour image with `OffsetStudsU/V`, but that is not a second PBR normal-map layer. Do not tell the coding AI to create a two-normal-map material blend using unsupported shader code.

Use this implementation order:

1. **Default, stable implementation:** combine two different ripple sources offline into one seamless normal map. One source is long, stretched ripples; the second is finer and softer, rotated to a different direction. Use a normal-aware blending method such as Reoriented Normal Mapping (RNM), or an appropriate normal-map blend node, then renormalize the result. Do not simply average the RGB channels as ordinary colour images. Blend the combined result strongly towards the flat normal so neither layer produces sharp gravel-like highlights. Import the combined result as the single `SurfaceAppearance.NormalMap`.
2. **Create movement with the actual wave field:** the overlapping Gerstner components in Part XXXIII move the surface and its geometric normals at different speeds and directions. This is the primary supported source of changing highlight patterns; it is not a fake painted highlight scrolling over a static ocean.
3. **Optional experiment only:** if the water is already built from a runtime `EditableMesh`, prototype slow scrolling of its single normal-map UV set using `EditableMesh:SetUV()`. The API supports reading UV IDs/coordinates and setting UV coordinates, but this must be tested on the actual linked water `MeshPart` and target devices. Keep UVs inside the 0–1 tile using modulo and a seamless map. This moves the one normal map; it does not create two independently blended maps. Do not make this a dependency for ship physics or the core ocean renderer.

A conservative UV-scroll prototype is shown below. Run it only on a small test patch first. If the UV changes do not update the rendered `SurfaceAppearance` on the target client, discard the experiment and retain the baked combined normal map.

```lua
-- Optional prototype only: slowly scroll ONE SurfaceAppearance normal map.
-- Requires the EditableMesh that backs the visible test water mesh.
-- The source normal map must tile seamlessly because UVs wrap from 1 back to 0.

local RunService = game:GetService("RunService")
local WaterMeshController = require(script.Parent:WaitForChild("WaterMeshController"))

-- WaterMeshController is the project's existing custom-ocean module.
-- Expose the already-created EditableMesh through this getter; do not create
-- a second ocean mesh just for this optional experiment.
local editableMesh = WaterMeshController.GetEditableMesh()
assert(editableMesh, "The current ocean renderer has no runtime EditableMesh handle")

local uvIds = editableMesh:GetUVs()
local baseUVs = {}
for _, uvId in ipairs(uvIds) do
    baseUVs[uvId] = editableMesh:GetUV(uvId)
end

local UPDATE_INTERVAL = 0.12 -- about 8 updates per second; profile before keeping
local SCROLL_U_PER_SECOND = 0.003
local SCROLL_V_PER_SECOND = -0.0012

local elapsed = 0
local accumulator = 0

RunService.Heartbeat:Connect(function(dt)
    elapsed += dt
    accumulator += dt
    if accumulator < UPDATE_INTERVAL then
        return
    end
    accumulator %= UPDATE_INTERVAL

    local offset = Vector2.new(
        elapsed * SCROLL_U_PER_SECOND,
        elapsed * SCROLL_V_PER_SECOND
    )

    for _, uvId in ipairs(uvIds) do
        local base = baseUVs[uvId]
        editableMesh:SetUV(uvId, Vector2.new(
            (base.X + offset.X) % 1,
            (base.Y + offset.Y) % 1
        ))
    end
end)
```

This is not a free operation: it updates every UV ID on the mesh at a fixed interval. Keep the ocean mesh's UV count modest, test mobile/low-end clients, and remove the experiment if it costs more than the visual improvement is worth. Roblox's `SurfaceAppearance` maps are preprocessed and generally not intended to be swapped/edited as ordinary runtime script properties; changing a mesh's UVs is a separate experiment and must be validated in Studio and in a published test.

---

---

# PART V — REAL SHIP BUOYANCY

# 8. Why use 8–12 buoyancy probes?

A single sample under the ship centre only makes it rise/fall. It cannot describe the different support under the bow, stern, port and starboard sides.

Distributed probes allow the rigid-body solver to create:
- **Heave:** whole ship rises/falls.
- **Pitch:** bow and stern are supported by different wave heights.
- **Roll:** port and starboard sides are supported by different wave heights.
- **Small angular changes:** the hull responds to moving crests and troughs.

This is the same general patch/pontoon approximation used in real-time water systems. The Deep-Water Animation and Rendering paper describes representing a floating object by surface patches with centre, area and normal, estimating displaced volume and applying buoyancy/drag at each patch. Unreal's Water Buoyancy Component also uses pontoons as a practical real-time approximation. These are reference architectures, not Roblox packages.

References:
- https://web.mat.upc.edu/toni.susin/files/deep_water_animation_and_rendering.pdf
- https://dev.epicgames.com/documentation/en-us/unreal-engine/water-buoyancy-component-in-unreal-engine
- https://crest.readthedocs.io/en/latest/user/collision-shape-and-buoyancy-physics.html

## 8.1 Basic hydrostatic force

Archimedes' principle:

\[
F_b=\rho g V_{displaced}
\]

For a small probe patch:

\[
V_i \approx A_i d_i
\]

\[
F_{b,i}\approx \rho g A_i\max(d_i,0)
\]

Where:
- \(\rho\) = water density.
- \(g\) = `Workspace.Gravity`.
- \(A_i\) = area assigned to the probe.
- \(d_i\) = local submergence depth.

Apply this force at the probe Attachment location. Roblox's `VectorForce` applies force at `Attachment0` by default; if the attachment is away from the centre of mass, the force creates torque, which is exactly what the distributed buoyancy system needs.

References:
- https://create.roblox.com/docs/reference/engine/classes/VectorForce
- https://web.mat.upc.edu/toni.susin/files/deep_water_animation_and_rendering.pdf

## 8.2 Standard Roblox physical units

Roblox documents:
- 1 stud = 0.28 metres.
- 1 RMU = 21.952 kg.
- Under standard Roblox units, water density is approximately 1 RMU per cubic stud.

Use `Workspace.Gravity` in the equations instead of hard-coding metric gravity. Keep units consistent.

Reference: https://create.roblox.com/docs/physics/units

## 8.3 Calibrate total displaced area from assembly mass

Measure:
```lua
local mass = root.AssemblyMass
local com = root.AssemblyCenterOfMass
```

If desired average probe submergence/draft is `targetDraft`, an initial total patch area is:

\[
A_{total}\approx\frac{m}{\rho d_{target}}
\]

Split `A_total` across the probe weights so:

\[
\sum_i A_i=A_{total}
\]

At the intended equilibrium draft, the sum of the buoyancy forces should roughly balance the assembly's weight:

\[
\sum_i F_{b,i}\approx m g
\]

This is a calibration starting point, not a perfect hull-volume integration. Real hull geometry is not rectangular. Tune using calm-water tests and a visual waterline reference.

## 8.4 Submergence

At each probe:
```lua
submergence = math.max(0, waterHeight - probeWorldPosition.Y)
```

Clamp to an authored maximum depth for that probe if necessary. Do not allow one deeply submerged probe to produce an unlimited upward force.

If no water sample is valid, do not invent a water height. Skip or use a safe fallback only inside a known valid water region.

## 8.5 Vertical damping

Without damping the ship may bounce continuously.

Use the ship's point velocity:
```lua
local pointVelocity = root:GetVelocityAtPosition(probeWorldPosition)
local relativeVelocity = pointVelocity - waterVelocity
```

A simple damping term:

\[
F_{damp}=-c\,v_{relative,y}
\]

Then:

\[
F_{y,i}=clamp(F_{b,i}-c_i v_{relative,y},0,F_{max,i})
\]

The lower clamp is important. If the probe is no longer submerged, do not let a damping term pull it downward like suction.

Tune the damping:
- Too high: ship feels glued/overdamped.
- Too low: ship bounces too much.
- Correct: the hull reacts to waves, then settles rather than oscillating forever.

## 8.6 Water-relative drag

The ship must respond to moving water.

\[
v_{relative}=v_{shipPoint}-v_{waterPoint}
\]

A useful quadratic drag approximation:

\[
F_{drag}=-\frac12\rho C_d A |v_{relative}|v_{relative}
\]

Where:
- \(C_d\) = tuned drag coefficient.
- \(A\) = effective local wetted area.
- \(v_{relative}\) = local ship velocity relative to the water.

A simple linear damping term can be added:

\[
F_{totalDrag}=-C_{linear}v_{relative}
-\frac12\rho C_d A|v_{relative}|v_{relative}
\]

Use conservative values and caps. If drag is too high the ship will feel glued to the waves; if too low it will slide like a plastic toy.

The deep-water paper also models drag using the velocity of each floating patch relative to the water.  
Reference: https://web.mat.upc.edu/toni.susin/files/deep_water_animation_and_rendering.pdf

## 8.7 Water normal and buoyancy direction

The water surface normal describes local slope, but the hydrostatic buoyant force for a floating body is fundamentally opposite gravity in the simple free-surface approximation.

Recommended first version:
- Buoyancy acts world-up.
- Drag acts against relative water velocity.
- Water normal is used for surface effects and optional small normal-following effects.
- Do not apply the full buoyancy force along every local normal; this can make the ship slide sideways on steep wave faces.

Add more sophisticated pressure/flow behaviour only after the basic system is stable.

---

# 9. Complete Luau buoyancy controller starter

This code assumes a `WaterSurfaceSampler` module exists and returns `Height`, `Velocity` and `Valid` for a world-space sample. The real values must be calibrated against the final ship.

Place one Script under the ship's server-controlled physics controller. Do not place one Script per probe.

```lua
-- ShipBuoyancyController.server.lua
-- One central force manager for one ship assembly.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WaterSurfaceSampler = require(
    ReplicatedStorage:WaitForChild("SharedSystems")
        :WaitForChild("WaterSurfaceSampler")
)

local ship = script.Parent
local root = ship:WaitForChild("RootPart")
local probeFolder = root:WaitForChild("BuoyancyPoints")

local CONFIG = {
    WaterDensity = 1.0, -- standard Roblox RMU/stud^3 approximation
    TargetDraft = 3.5,  -- placeholder: calibrate against actual hull waterline
    VerticalDamping = 150, -- placeholder: tune from calm-water test
    LinearDrag = 2.0,      -- placeholder: tune from measured motion
    QuadraticDrag = 0.8,   -- placeholder: tune from measured motion
    MaxForceMultiplier = 2.2,
    MaxSubmergenceMultiplier = 1.7,
}

local probes = {}
local lastMass = 0
local totalPatchArea = 0

for _, attachment in ipairs(probeFolder:GetChildren()) do
    if attachment:IsA("Attachment") then
        local force = Instance.new("VectorForce")
        force.Name = "BuoyancyForce_" .. attachment.Name
        force.Attachment0 = attachment
        force.ApplyAtCenterOfMass = false
        force.RelativeTo = Enum.ActuatorRelativeTo.World
        force.Force = Vector3.zero
        force.Parent = root

        table.insert(probes, {
            Attachment = attachment,
            Force = force,
            AreaWeight = attachment:GetAttribute("AreaWeight") or 1,
            DragArea = attachment:GetAttribute("DragArea") or 2,
            MaxSubmergence = attachment:GetAttribute("MaxSubmergence")
                or CONFIG.TargetDraft * CONFIG.MaxSubmergenceMultiplier,
        })
    end
end

assert(#probes >= 6, "Ship requires at least six distributed buoyancy probes.")

local weightSum = 0
for _, probe in ipairs(probes) do
    weightSum += probe.AreaWeight
end

assert(weightSum > 0, "Buoyancy AreaWeight values must sum above zero.")

for _, probe in ipairs(probes) do
    probe.AreaWeight /= weightSum
end

local function updateMassCalibration()
    local mass = root.AssemblyMass

    if math.abs(mass - lastMass) > 0.01 then
        lastMass = mass
        totalPatchArea =
            mass / (CONFIG.WaterDensity * CONFIG.TargetDraft)
    end
end

updateMassCalibration()

RunService.PreSimulation:Connect(function(deltaTimeSim)
    if not root:IsDescendantOf(Workspace) then
        return
    end

    updateMassCalibration()

    local mass = root.AssemblyMass
    local gravity = Workspace.Gravity
    local totalWeight = mass * gravity
    local maxTotalLift = totalWeight * CONFIG.MaxForceMultiplier

    local totalProbeLift = 0

    for _, probe in ipairs(probes) do
        local position = probe.Attachment.WorldPosition
        local water = WaterSurfaceSampler.Sample(
            position,
            Workspace:GetServerTimeNow()
        )

        if not water or water.Valid == false then
            probe.Force.Force = Vector3.zero
            continue
        end

        local depth = math.clamp(
            water.Height - position.Y,
            0,
            probe.MaxSubmergence
        )

        local patchArea = totalPatchArea * probe.AreaWeight
        local displacedVolume = patchArea * depth
        local rawBuoyancy =
            CONFIG.WaterDensity * gravity * displacedVolume

        local pointVelocity = root:GetVelocityAtPosition(position)
        local waterVelocity = water.Velocity or Vector3.zero
        local relativeVelocity = pointVelocity - waterVelocity

        local verticalLift = 0
        local wetFraction = math.clamp(
            depth / math.max(probe.MaxSubmergence, 1e-4),
            0,
            1
        )

        -- Apply buoyancy/damping only while submerged. An airborne probe
        -- must not receive artificial upward lift while falling.
        if depth > 0 then
            local verticalDamping =
                CONFIG.VerticalDamping * relativeVelocity.Y

            verticalLift = math.max(0, rawBuoyancy - verticalDamping)
        end

        -- Per-probe limit prevents one point from producing an extreme impulse.
        local probeMax = maxTotalLift * probe.AreaWeight
        verticalLift = math.min(verticalLift, probeMax)

        -- Water-relative drag fades with the amount of the patch submerged.
        local speed = relativeVelocity.Magnitude
        local drag = Vector3.zero

        if speed > 0.05 and wetFraction > 0 then
            drag = (
                -CONFIG.LinearDrag * relativeVelocity
                -0.5
                    * CONFIG.WaterDensity
                    * CONFIG.QuadraticDrag
                    * probe.DragArea
                    * speed
                    * relativeVelocity
            ) * wetFraction
        end

        local maxDrag = totalWeight * 0.65
        if drag.Magnitude > maxDrag then
            drag = drag.Unit * maxDrag
        end

        local forceVector = Vector3.yAxis * verticalLift + drag
        probe.Force.Force = forceVector

        totalProbeLift += verticalLift
    end
end)
```

### Production caveats

- `TargetDraft`, damping, drag, patch weights and force caps are placeholders, not universal values.
- The code assumes the sampler returns a world-space water height at the requested sample X/Z.
- If the current visual waves use Gerstner horizontal displacement, the sampler must invert/query that displacement correctly.
- If the existing boat already receives native Terrain-water buoyancy or another custom force, disable the duplicate system. Never unknowingly apply two separate buoyancy systems.
- The code updates forces in `PreSimulation`, before physics. Roblox documents this as the event for modifying forces/velocities before the simulation step.
- Use one controller and a modest number of probes.

References:
- https://create.roblox.com/docs/reference/engine/classes/RunService
- https://create.roblox.com/docs/reference/engine/classes/VectorForce
- https://create.roblox.com/docs/reference/engine/classes/BasePart

---

# PART VI — SHIP MOVEMENT: HEAVE, PITCH, ROLL, YAW

# 10. What each motion should look and feel like

## 10.1 Heave — whole ship rising/falling

Driven by the combined buoyancy forces at all probes.

- Long swells produce slow, broad heave.
- Short chop produces smaller, faster movement.
- The ship should not mirror every tiny ripple.
- Do not manually set root Y to water height.

## 10.2 Pitch — bow/stern movement

Driven by different water heights beneath the bow and stern:
- Bow reaches a crest first and rises.
- The stern follows later.
- Bow begins descending while stern is still supported.
- The ship naturally rotates around its centre of mass.

To make pitch visible:
- Use bow and stern probe pairs.
- Apply forces at those points.
- Avoid putting all force attachments at midship.

## 10.3 Roll — port/starboard movement

Driven by different water heights on the left/right sides:
- Cross waves lift one side.
- A steep wave strikes the quarter.
- Wind pushes on sails above the centre of mass.

To make roll visible:
- Place probes across the full beam.
- Use meaningful port/starboard spacing.
- Keep the physical centre of mass low.
- Do not lock the ship to an upright orientation.

## 10.4 Yaw — heading changes

Driven by:
- Rudder.
- Player helm input.
- Water flow over the hull and rudder.
- Wind force on sails.
- Wave impact on bow/quarter.

The ship should not turn instantly like a car. It has inertia.

---

# PART VII — SAILING CONTROLS, PROPULSION AND WIND

# 11. Ship control architecture

Buoyancy makes the boat float. It does not propel the boat or steer it.

Build separate systems:
- `BuoyancyController`: water forces.
- `HydrodynamicDragController`: water-relative drag.
- `PropulsionController`: sail/engine/intro thrust.
- `RudderController`: steering force/torque.
- `WindController`: weather-provided wind vector/intensity.
- `HelmInputController`: validated player input.
- `StabilityController`: optional capsizing/heel limiter.

Do not combine all behaviour into one giant script.

## 11.1 Helm station

Recommended:
- One helm Seat or custom interaction point at stern.
- Use a normal `Seat` for occupancy and avatar welding.
- Use custom client input (`ContextActionService` or equivalent) to send throttle/steer/sail-trim state.
- Server validates that the player is the current helm operator.
- Server clamps inputs and rate-limits updates.
- Do not rely on a standard `VehicleSeat` to deliver complete sailing mechanics. A `VehicleSeat` provides `ThrottleFloat`/`SteerFloat`, but its built-in system is primarily designed around connected motors and has limitations for a custom sailing/rigid-body boat.

References:
- https://create.roblox.com/docs/reference/engine/classes/Seat
- https://create.roblox.com/docs/reference/engine/classes/VehicleSeat

## 11.2 Four crew positions

Suggested:
1. Helm/driver at stern.
2. Port-side working station.
3. Starboard-side working station.
4. Forward lookout station.

The ship must function with 1, 2, 3 or 4 players. Empty positions do not change the physics.

The server assigns seat occupants and handles host/helm identity. Do not trust a client to declare itself captain or driver.

## 11.3 Input model

Represent helm input as normalized values:
```lua
{
    Throttle = -1..1,
    Rudder = -1..1,
    SailTrim = -1..1,
    Brake = 0..1,
}
```

The client sends input only while seated at the helm. The server:
- Validates the current helm player.
- Clamps every value.
- Applies a rate limit.
- Ignores malformed/nil/NaN values.
- Resets controls if the driver leaves/disconnects.
- Does not allow clients to set boat CFrame or arbitrary velocity.

## 11.4 Propulsion force

Use a forward force at or near the centre of mass for a simple motor-like force, or at an authored thrust attachment if you want a little torque.

```lua
local forward = root.CFrame.LookVector
local driveForce = forward * commandedDrive
driveConstraint.Force = driveForce
```

Do not set `AssemblyLinearVelocity` continuously to a target speed. `VectorForce` is appropriate for force-based acceleration; `LinearVelocity` can be used if a target velocity is intentionally required, such as a short guided intro. Roblox docs warn that constant VectorForce can build excessive speed if not balanced by drag/limits.

Reference: https://create.roblox.com/docs/reference/engine/classes/VectorForce

## 11.5 Sail force and apparent wind

A sailing ship should not move as if a hidden engine is always on.

The ship's sail force should depend on apparent wind:

\[
V_{apparent}=V_{wind}-V_{ship}
\]

Use the weather system's wind vector, not a separate random wind script.

A simplified game-ready sail model:
1. Compute apparent wind at the sail reference point.
2. Read sail trim angle.
3. Determine the angle between apparent wind and sail orientation.
4. Compute a drive coefficient from that angle.
5. Compute a lateral/leeway coefficient.
6. Apply a combined force at `SailForceReference`.
7. Cap the force to prevent unrealistic acceleration.
8. Let the force act above the centre of mass so it can create a believable heel/roll moment.

Dynamic pressure is proportional to:
\[
q=\frac12\rho_{air}|V_{apparent}|^2
\]

Then a simplified sail force:
\[
F_{sail}=q A C(\alpha)
\]

Where:
- \(A\) = effective sail area.
- \(C(\alpha)\) = a tuned lift/drag response to apparent wind angle.
- \(\alpha\) = apparent wind angle relative to sail orientation.

This is an artistic approximation, not a full computational fluid dynamics sail model. A convincing game simulation should differentiate:
- Headwind/no-go angle: weak drive.
- Close reach: moderate drive and higher lateral force.
- Beam reach: strong drive.
- Broad reach: strong forward drive.
- Direct following wind: strong but controlled drive.

The AI must tune this against the ship's actual sail geometry.

## 11.6 Leeway and keel resistance

Sails create lateral force as well as forward drive.

Without keel resistance the ship will slide sideways too much.

Use:
- A `KeelForceReference` below the centreline.
- Water-relative lateral velocity.
- A tuned lateral resistance force.
- Apply the force near the keel to reduce side-slip.
- Allow some realistic leeway rather than perfectly locking the boat sideways.

A simple lateral damping model:
\[
F_{keel}=-C_{lateral}v_{relative,lateral}
\]

This force should be stronger at higher water speed but remain capped.

## 11.7 Rudder steering

The rudder works by producing lateral force at the stern as water flows past it.

Recommended:
- `RudderForceReference` near the aft hull.
- Read rudder/helm input from -1 to +1.
- Compute local water-relative velocity.
- Scale force approximately with speed squared.
- Apply lateral force at the stern.
- This produces yaw torque naturally because the force is applied away from the centre of mass.

A simplified relationship:
\[
F_{rudder}\propto |V_{water-relative}|^2 \cdot \delta
\]

Where \(\delta\) is rudder deflection/steering input.

The boat should have poor steering authority when almost stationary and stronger steering when water flows past the rudder.

Do not set the ship's yaw CFrame directly.

## 11.8 Engine/backup propulsion (optional)

If the game design includes a small auxiliary motor:
- Use a separate propulsion mode.
- Limit speed.
- Make its sound distinct.
- Do not mix engine and sail force accidentally.
- Do not require a motor if the desired game fantasy is fully sailing-based.

---

# PART VIII — STABILITY, CAPSIZING AND EXTREME WAVES

# 12. Natural stability first

The first line of stability is not an upright constraint. It is:
- Low centre of mass.
- Correct displacement calibration.
- Probe placement across the beam.
- Proper hull width.
- Damping.
- Water-relative forces.

If the ship has a wide enough hull and probes on both sides, buoyancy naturally creates righting torque when one side submerges more.

Do not set a high-strength `AlignOrientation` that keeps the ship horizontal. It will destroy the pitch/roll response that makes storm sailing feel realistic.

## 12.1 Optional righting moment

A game may need an assist so a ship does not remain upside down forever.

Use a subtle angular spring/damper around the ship's local roll/pitch axes:

\[
\tau_{assist}=-k_\theta\theta-c_\omega\omega
\]

- \(\theta\) = roll/pitch error relative to a reference orientation.
- \(\omega\) = corresponding angular velocity.
- \(k_\theta\) = restoring coefficient.
- \(c_\omega\) = angular damping.

Keep the torque low and capped. It should assist recovery, not force the ship flat.

If the design allows real capsizing, disable this assist beyond an authored threshold and let the ship capsize. If capsize is not allowed, use a gradual recovery assist rather than an abrupt snap.

## 12.2 Heel angle gameplay

Add a threshold-based feedback layer:
- Moderate heel: crew/camera feel ship leaning.
- Strong heel: deck props slide or crew struggle.
- Extreme heel: warning UI/audio and potential capsize logic.
- Recovery: wave/wind conditions ease or crew actions help right the ship.

These thresholds should be tuned to the game. Do not hard-code universal degrees without playtesting.

## 12.3 Wave impact and hull slam

When a steep crest reaches the bow:
- Detect strong local surface steepness/breaking intensity.
- Compare water-relative point velocity.
- Trigger a local bow splash.
- Play a wooden hull impact/roar.
- Add a small bounded impulse/force if needed.
- Do not randomly knock the entire ship sideways every wave.

The impact should be proportional to the water event, not a random animation.

---

# PART IX — STORM OCEAN TRANSITION

# 13. One continuous wave field from cave to sea

The cave water and storm ocean must connect without a visible seam.

Do not abruptly switch to a completely different wave phase after the waterfall.

Use one shared wave evaluator with a spatially varying intensity blend:
- Inside the cave: lower amplitude and lower short-wave energy.
- Approaching portal: gradually increase amplitude/chop/current.
- Waterfall/plunge pool: add local turbulence VFX.
- Outside: full storm wave parameters.
- Keep the wave phase/time origin continuous.

Conceptually:
\[
W(x,z,t)=lerp(W_{cave}(x,z,t),W_{storm}(x,z,t),s(x,z))
\]
where \(s\) transitions smoothly from 0 to 1 near the portal.

If the system supports the same base wavelengths/directions in both states, preserve their phase and only blend amplitude/energy. If not, use a short crossfade between two coherent samplers and make sure both agree at the portal.

## 13.1 Waterfall crossing is not a solid collision

Separate:
- `WaterfallVisuals`: Beams, mesh curtain, texture and particles.
- `WaterfallCrossingPlane`: invisible plane for bow/stern detection.
- `WaterfallCrossingZone`: broad overlap region.
- `WaterfallFlowZone`: optional force/drag region.

The visual waterfall must have no blocking collision. The ship collides with rock proxies, not the Beam curtain.

---

# PART X — TUNNEL APPROACH AND WATERFALL CROSSING

# 14. 5–7 second approach

The user's requested 5–7 seconds is best interpreted as the time from movement start until the **bow reaches the waterfall**.

The full hull will take longer to clear because the ship has length. Do not teleport the stern through.

If:
- Hull length \(L\).
- Forward speed \(v\).

Then approximate additional time from bow contact to stern clearance:
\[
T_{clear}\approx\frac{L}{v}
\]

Tune the starting location and speed to get the desired cinematic duration.

## 14.1 Transit state machine

```text
CaveIdle
   |
   v
TransitStarted
   |
   | 5–7 seconds forward travel
   v
BowEntersWaterfall
   |
   | bow splash + lens droplets
   v
HullInsideCurtain
   |
   | side spray + mild drag + mist
   v
SternClearsWaterfall
   |
   | blend storm water/weather/audio
   v
NormalPlayerSailing
```

## 14.2 Use forward force with free vertical movement

During the intro:
- Buoyancy stays active.
- Propulsion/intro drive moves the ship forward.
- Horizontal path guidance is allowed if the tunnel curves.
- Vertical movement is not locked.
- Pitch and roll are not locked.
- No CFrame teleporting.
- The path controller should not cancel the wave physics.

Use forward `VectorForce` or a controlled `LinearVelocity` limited to the horizontal plane. If using a target velocity, leave vertical velocity free.

## 14.3 Gentle tunnel path

For a mostly straight tunnel:
- Use forward propulsion only.
- If curved, evaluate a centreline.
- Apply a small lateral correction toward the centreline.
- Do not hard-align the whole ship to a CFrame path.
- Keep the curve radius generous compared with hull length.
- Keep mast/rigging clear.

## 14.4 Bezier path

A cubic Bezier can create a smooth centreline:
\[
B(t)=(1-t)^3P_0+3(1-t)^2tP_1+3(1-t)t^2P_2+t^3P_3
\]

Do not use raw `t` as time because Bezier parameter increments do not correspond to uniform distance.

Recommended:
1. Sample the curve at 100–200 points.
2. Build a cumulative arc-length table.
3. Advance by desired travel distance.
4. Binary-search the arc table.
5. Interpolate position and tangent.
6. Use tangent only for horizontal steering.
7. Keep vertical/rotational water motion free.

---

# PART XI — WATERFALL VISUAL AND INTERACTION

# 15. The waterfall must be a layered effect

Roblox's official Waterfall VFX tutorial breaks a convincing waterfall into:
1. Cascades.
2. Splashes.
3. Whitewater.
4. Foam.
5. Mist.

It demonstrates layered Beams with different speeds/lengths and ParticleEmitters for airborne spray, foam and mist.

Reference: https://create.roblox.com/docs/tutorials/use-case-tutorials/vfx/create-waterfalls

## 15.1 Source ledge

At the tunnel exit:
- A high rock shelf/source channel.
- Water visibly pours from above the opening.
- The curtain spans most of the portal's arch.
- The edges break into smaller streams.
- The main drop has varied thickness and darker gaps.
- The water falls into a broad plunge pool.

The player should see where the water comes from; a flat sheet that starts mid-air looks fake.

## 15.2 Cascade layers

Use:
- Broad main curtain mesh or shaped sheet.
- A few Beam ribbons for moving flow detail.
- Different texture speeds and lengths.
- Slightly varied directions.
- Broken side rivulets.
- No giant white Beam.
- No identical speeds for all layers.

`Beam` properties include `Texture`, `TextureSpeed`, `TextureLength`, `TextureMode`, widths, curves, transparency and colour.

Reference: https://create.roblox.com/docs/effects/beams

## 15.3 Plunge pool

Create:
- Dark water beneath the curtain.
- Broad irregular impact zone.
- Whitewater around the main impact.
- Foam spreading away.
- Droplets thrown upward.
- Mist drifting up/out.
- Rocks around the sides.
- Smooth transition into the storm ocean.

Do not make a perfect circular white particle ring.

## 15.4 Splashes

Use two particle classes:
- Dense splash sheet.
- Fine droplets.

Use a short burst at impact. Do not have the crossing emitters continuously emitting at maximum rate when the ship is not present.

## 15.5 Whitewater

- Grey-white and pale slate.
- Strongest at turbulent impact areas.
- Webby irregular texture.
- Not pure neon white.
- Different from the main cascade texture.

## 15.6 Foam

- Irregular foam patches.
- Broken lacy edges.
- Dark water visible through gaps.
- Drifts outward from impact.
- Do not form a permanent bright ring around the pool.

## 15.7 Mist

Use:
- Impact mist that spreads outward.
- Rising mist from the plunge pool.
- Fine haze around the curtain.
- Subtle backlighting from the storm outside.

Mist must not become a solid opaque cloud that hides the waterfall.

---

# PART XII — SCREEN-SPACE WATER DROPLETS

# 16. The requested player-vision droplets

The user specifically wants droplets on the player's vision, not on the ground.

Use a local `ScreenGui` per player:
- It is parented to that player's `PlayerGui`.
- It uses transparent ImageLabels.
- It animates on the local client.
- It triggers from the ship's bow crossing event.
- Each player sees the effect on their own view.
- The effect clears naturally after the stern has passed.

Roblox references:
- https://create.roblox.com/docs/reference/engine/classes/ScreenGui
- https://create.roblox.com/docs/reference/engine/classes/ImageLabel
- https://create.roblox.com/docs/ui/animation

## 16.1 Required image assets (not 3D models)

The AI should generate or request transparent 2D droplet sprites:
```text
WaterfallLensFX/
├── DropletSmall_01.png
├── DropletSmall_02.png
├── DropletLarge_01.png
├── DropletLarge_02.png
├── DropletCluster_01.png
├── DropletStreak_01.png
└── WaterSmear_Subtle.png
```

Use:
- Transparent PNG.
- Irregular clear droplet shapes.
- Subtle white highlights.
- Subtle dark refractive edges.
- Neutral/clear colour, not bright blue.
- No black background.
- No opaque rectangular panel.

## 16.2 Three effect layers

**Layer A — immediate impact specks**
- A few tiny droplets.
- Trigger immediately at bow contact.
- Fade in quickly, then fade out.

**Layer B — larger lens beads**
- A few larger irregular beads.
- Place around edges and some near centre.
- Keep enough clear vision to see the ship/storm.
- Slight highlight and edge shading.

**Layer C — runoff streaks**
- A few droplets stretch into short transparent streaks.
- Slowly slide down.
- Fade away after the stern clears.
- Total effect duration around 1–2.5 seconds.

## 16.3 ScreenGui is a convincing fake, not a custom refraction shader

Roblox does not expose a general arbitrary per-pixel refraction shader through normal Luau ScreenGui code.

Therefore:
- Use transparent droplet sprites.
- Use subtle image shading.
- Use a very brief optional global BlurEffect if appropriate.
- Do not claim the droplets truly refract each individual region of the live 3D screen.
- Do not overuse blur: BlurEffect affects the entire rendered game world, not only the drop area.

References:
- https://create.roblox.com/docs/reference/engine/classes/BlurEffect
- https://create.roblox.com/docs/environment/post-processing-effects

## 16.4 Timing

- Bow crosses: immediate specks and a few beads appear.
- Hull crosses: droplets remain briefly and some streaks begin.
- Stern clears: streaks slide/fade.
- Around 1–2.5 seconds after full clearance: view is completely clear.

Keep HUD readable. Respect reduced-motion settings.

---

# PART XIII — WATERFALL CROSSING AND SHIP CONTACT

# 17. Bow and stern crossing detection

Do not use only `Touched` for the important crossing state. A plane-crossing test is deterministic.

Define the waterfall plane using:
- `PlanePoint`.
- `PlaneNormal` pointing toward outside.

Signed distance:
\[
d=(P-PlanePoint)\cdot PlaneNormal
\]

A crossing occurs when the sign changes from negative to positive.

Luau:
```lua
local function signedDistance(point, planePoint, planeNormal)
    return (point - planePoint):Dot(planeNormal.Unit)
end

local function crossedForward(previousPoint, currentPoint, planePoint, planeNormal)
    local before = signedDistance(previousPoint, planePoint, planeNormal)
    local after = signedDistance(currentPoint, planePoint, planeNormal)

    return before < 0 and after >= 0
end
```

Store last known bow/stern positions per ship. Trigger each event once.

## 17.1 Bow contact event

When bow crosses:
- Emit dense bow splash.
- Emit fine spray.
- Play a water impact.
- Trigger the per-player lens droplet effect.
- Add a tiny camera shake.
- Apply short, mild drag/resistance to the hull if needed.
- Do not stop the ship.

## 17.2 Hull contact

While hull is inside:
- Local side spray.
- A few water streaks over deck.
- Mist crosses the bow/deck.
- Waterfall curtain can appear to separate around prow using local VFX.
- Keep ship movement smooth.

## 17.3 Stern-clear event

When stern crosses:
- Final stern splash.
- Stop cinematic drive.
- Blend storm water intensity.
- Blend wind/rain/audio.
- Restore steering.
- Mark intro complete.

## 17.4 Approximate water resistance

A brief drag force can imitate the heavy curtain's resistance:

\[
F_d=\frac12\rho C_d A |v_{relative}|v_{relative}
\]

Apply opposite the ship's relative movement. Keep it modest and short (for example 0.3–0.6 seconds) so the vessel does not hit an invisible wall.

Roblox is not simulating the actual falling curtain as a full fluid volume. This is a gameplay approximation.

---

# PART XIV — MULTIPLAYER PHYSICS AND NETWORK OWNERSHIP

# 18. One ship, one simulation

All four players must be attached to the same physical ship assembly.

- Server owns crew membership and gameplay state.
- Ship has one physics assembly.
- Only one network owner simulates that assembly at a time.
- All clients receive the replicated boat movement.
- Screen droplets, local camera shake and lens overlays run locally.
- Do not let each client create and move a private copy of the ship.

## 18.1 Network ownership trade-off

Roblox uses distributed physics:
- Client ownership can improve responsiveness.
- It also gives that client authority over the assembly's physics simulation.
- Server ownership is more authoritative, but Roblox warns that `SetNetworkOwner(nil)` can cause jitter for clients if used indiscriminately.

Sources:
- https://create.roblox.com/docs/physics/network-ownership
- https://create.roblox.com/docs/scripting/security/network-ownership

Recommended policy:
- When a player takes the helm, consider assigning boat network ownership to that driver.
- When driver leaves, revert to automatic ownership or assign a new valid helm operator.
- During the short tunnel intro, test server ownership versus helm-driver ownership. Choose based on real latency testing, not theory.
- Do not repeatedly switch ownership every second.
- Validate ship movement on the server.
- Do not let the client send arbitrary CFrame/velocity.

Roblox's official network ownership article specifically demonstrates setting ownership to the VehicleSeat driver and reverting to automatic ownership when the driver leaves. It also notes that passenger-first seating can cause the passenger to acquire ownership of the whole assembly if left to automatic selection.

## 18.2 Server validation

Even if the helm driver owns physics, the server should validate:
- Speed.
- Acceleration.
- Position delta.
- Distance from valid water/route area.
- Angular speed.
- Ship teleporting.
- Out-of-bounds movement.
- Whether helm input is valid.

Do not instantly snap the ship to a corrected position for tiny deviations. Flag suspicious movement and use carefully tuned correction/recovery.

## 18.3 Seats and crew

Use four seat/attachment positions:
- Helm.
- Port crew.
- Starboard crew.
- Forward lookout.

A `Seat` can sit a Humanoid through `Seat:Sit()` and creates a weld relationship.  
Reference: https://create.roblox.com/docs/reference/engine/classes/Seat

Do not wait forever for exactly four players. Support 1–4.

---

# PART XV — NORMAL SAILING AFTER THE WATERFALL

# 19. Return control cleanly

At stern-clear:
1. Remove intro-only forward drive.
2. Restore player helm input.
3. Keep buoyancy and drag active.
4. Enable normal sail/wind force.
5. Keep water sampler running.
6. Blend camera from cinematic follow to normal ship camera.
7. Ensure the helm operator has the intended network ownership.
8. Confirm all crew are still seated/attached.

The intro should not disable or reset the ship physics after exit.

## 19.1 Steering response

- Rudder response scales with water-relative speed.
- At low speed, ship turns slowly.
- At high speed, steering improves.
- Strong crosswind/waves can create leeway.
- Do not rotate the entire ship with direct CFrame.
- Smooth input to avoid abrupt torque spikes.

## 19.2 Acceleration

- Apply forward force through a `VectorForce`.
- Balance it with drag.
- Clamp max speed using force/velocity control.
- Avoid constant acceleration forever.
- Do not set speed instantly.
- Use a different drive model for sail power versus optional auxiliary motor.

## 19.3 Braking/reverse

A sailing vessel does not brake like a car:
- Reduce sail drive.
- Increase controlled reverse thrust if the game has an engine.
- Use reverse sail manoeuvre only if desired.
- Water drag slows the hull.
- Turning into wind can reduce forward drive.

Do not instantly set velocity to zero.

## 19.4 Wind and sails

The weather system should provide a single authoritative wind vector and gust intensity. The sail model reads this.

Sail drive depends on apparent wind and sail trim:
- Wind vector.
- Ship velocity.
- Sail trim angle.
- Sail area.
- Sail efficiency curve.
- Max drive force.
- Lateral force/leeway.

Apply at a sail reference point above the centre of mass so the ship can heel. Use a small, capped heeling force and a restoring response. The mast/sail visual can flutter separately, but the physical force must not be generated from dozens of tiny rope parts.

## 19.5 Rudder

- Use a hidden rudder-force Attachment at the stern.
- Apply a lateral force based on steering and speed.
- Since force is applied behind the centre of mass, it naturally produces yaw torque.
- Limit maximum torque.
- Do not apply a yaw CFrame.
- Add low-speed steering limits.

---

# PART XVI — EXTRA QUALITY FEATURES

# 20. High-impact improvements worth adding

These are optional but can materially improve the result.

## 20.1 Hull wake

As the ship moves:
- Create a V-shaped disturbed wake.
- Add stern foam that stretches behind.
- Make wake width/foam intensity depend on speed and water-relative velocity.
- Let large waves disrupt the wake.
- Avoid a static white trail that follows at constant intensity.

## 20.2 Bow wave

At the bow:
- Add a small persistent wave/foam mound while moving.
- Increase it at higher speed.
- Add a short splash when the bow hits a large wave.
- Keep it localized and low-profile.
- Don't create a huge white triangular sheet.

## 20.3 Hull slamming and ship creaks

- Low wooden creak on large roll/pitch.
- Hull impact when a wave strikes the bow.
- Water slap along the hull.
- Rope/rigging tension sounds in stronger gusts.
- Mast/wood strain at extreme heel.

Trigger by actual angular velocity, wave slope and impact strength, not random intervals alone.

## 20.4 Crew movement

- Small body lean/animation can follow ship roll.
- Crew should remain attached to seats during the cinematic intro.
- Normal gameplay can allow players to walk on deck.
- Make walking/standing characters respond to deck movement without letting them fall through the ship.
- Avoid forcing every character to match the hull CFrame manually; they should be physically carried by the ship assembly/seat weld or a controlled deck attachment system.

## 20.5 Camera and field of view

- Camera follows from behind/above the ship.
- Slightly widen field of view as the ship approaches the waterfall.
- Tiny shake on bow contact.
- Avoid continuous violent shake.
- At stern clearance, gradually reveal the horizon and storm.
- Keep the ship visible in frame.

## 20.6 Cave acoustics

Inside:
- Deep enclosed cave ambience.
- Drips.
- Distant waterfall roar.
- Hull creaks.
- Water against rock.

Approaching:
- Waterfall gets louder.
- Mist/spray hiss increases.

Crossing:
- Heavy water roar.
- Bow splash.
- Droplets.

Outside:
- Cave reverb fades.
- Wide open wind/rain/ocean.
- Waterfall sound moves behind.
- Thunder and storm mix becomes dominant.

Roblox has a modern 3D Audio system and supports spatial sound attenuation. Use a few waterfall sound sources, not many identical loops at full volume.

References:
- https://create.roblox.com/docs/audio/objects
- https://create.roblox.com/docs/tutorials/use-case-tutorials/audio/add-3D-audio

## 20.7 Distant lightning behind the curtain

Before the bow reaches the waterfall:
- A distant internal cloud flash briefly illuminates the storm ocean behind the curtain.
- The player sees silhouettes of enormous waves.
- A low thunder roll follows after a distance-based delay.
- Do not put a giant bright lightning bolt behind every wave.

## 20.8 Rain / spray / wetness

- Light mist enters the cave near the portal.
- Water spray becomes stronger during crossing.
- A little moisture sheen on the deck can be represented with material/texture changes if supported.
- Avoid hundreds of dripping particles on the deck.
- Use local droplets only where they contribute to the image.

---

# PART XVII — PERFORMANCE OPTIMIZATION

# 21. High visual quality without unnecessary cost

## 21.1 Separate visual ship from collision

- Visual ship: detailed MeshParts, materials, sails, ropes and decorations.
- Collision: simplified invisible hull pieces.
- Probes: Attachments only.
- No collision on tiny rope/decorative meshes.
- Avoid complex self-collision in the ship.

Roblox recommends simple collision for smaller/interactable meshes and custom invisible collisions for large complex objects.  
Reference: https://create.roblox.com/docs/performance-optimization/improve

## 21.2 Visual water versus physical water

Visual ocean:
- Non-collidable.
- No touch events.
- `CanQuery = false` unless a query is genuinely needed.
- Rendered through existing water geometry/material.
- No precise collision mesh across the ocean.

Physical water:
- One analytical wave sampler.
- 8–12 points per active ship.
- Same visual wave data.
- Only used where required for buoyancy/physics.

Do not make the entire visual water mesh a detailed collider.

## 21.3 Centralized physics update

- One buoyancy controller per ship.
- 8–12 point samples.
- One `PreSimulation` connection for the ship.
- No one Script per Attachment.
- No duplicated loops for every probe.
- Use fixed data arrays and cached references.
- Avoid allocating new tables/vectors unnecessarily at high frequency.

## 21.4 Adaptive physics stepping

Roblox's default physics stepping is adaptive. Forcing fixed 240 Hz across all assemblies can significantly increase computation. Keep adaptive stepping unless profiling proves a reason to change it.

Reference: https://create.roblox.com/docs/performance-optimization/improve

## 21.5 Collision fidelity

- Avoid `PreciseConvexDecomposition` on every decorative mesh.
- Use Box/Hull for small/medium non-critical assets.
- Use a few custom invisible hull proxies for the ship.
- Keep cave collision separate from detailed cave render meshes.
- Use collision groups to prevent visual VFX and decorative parts from interacting.

References:
- https://create.roblox.com/docs/reference/engine/enums/CollisionFidelity
- https://create.roblox.com/docs/workspace/collisions

## 21.6 Waterfall VFX budget

- A few main Beam cascade layers.
- Reuse ParticleEmitters.
- Use short lifetimes on fine spray.
- Keep splash bursts localized.
- Avoid particles at every water mesh vertex.
- Avoid huge transparent planes stacked on each other.
- Reduce or disable local particles when the ship/camera is far away.
- Pool effects rather than constantly creating/destroying instances.

Roblox's official waterfall tutorial uses a small number of distinct VFX systems rather than simulating each water droplet as a physical part.  
Reference: https://create.roblox.com/docs/tutorials/use-case-tutorials/vfx/create-waterfalls

## 21.7 Model LOD and streaming

- Keep hero ship geometry detailed near the camera.
- Use automatic mesh LOD where appropriate.
- Static distant rock/cave set dressing can use lower-detail assets.
- Keep collision proxies separate from render LOD.
- Stream world sections intelligently.
- Ensure tunnel and waterfall are available before the intro starts.
- Do not preload the entire game world for the intro.

References:
- https://create.roblox.com/docs/reference/engine/enums/RenderFidelity
- https://create.roblox.com/docs/workspace/streaming
- https://create.roblox.com/docs/reference/engine/enums/ModelStreamingMode

## 21.8 Profiling

Measure before and after:
- Physics time.
- Script time.
- Render time.
- Assembly count.
- Constraint count.
- Mesh/collision memory.
- Active particles.
- Water sampler time.
- Buoyancy update time.
- Network ownership/jitter.

Use MicroProfiler and Developer Console. Do not optimize by intuition alone.

Reference: https://create.roblox.com/docs/performance-optimization/microprofiler

---

# PART XVIII — REQUIRED CODE ARCHITECTURE

# 22. Recommended Explorer hierarchy

```text
Workspace
└── World
    ├── Menu/IntroSpawn
    ├── ShipSpawn
    ├── Ships
    │   └── ActiveShip
    └── IntroSequence
        ├── Tunnel
        │   ├── VisualShell
        │   ├── PortalRim
        │   ├── RockRibs
        │   ├── SourceLedge
        │   ├── CollisionProxies
        │   ├── WaterChannel
        │   └── CameraMarkers
        │       ├── IntroStart
        │       ├── TunnelMid
        │       └── WaterfallApproach
        ├── Waterfall
        │   ├── MainCurtain
        │   ├── CascadeBeams
        │   ├── EdgeRivulets
        │   ├── Whitewater
        │   ├── Splashes
        │   ├── Foam
        │   ├── Mist
        │   ├── CrossingPlane
        │   ├── CrossingZone
        │   └── AudioSources
        ├── PlungePool
        │   ├── WaterSurface
        │   ├── ImpactFoam
        │   ├── SplashEmitters
        │   └── MistEmitters
        └── StormExit
            ├── ExitMarker
            ├── OceanBlendZone
            └── CameraRevealMarker

ReplicatedStorage
└── SharedSystems
    └── ShipWaterSystem
        ├── Config
        │   ├── ShipPhysicsConfig
        │   ├── ShipControlConfig
        │   ├── TunnelConfig
        │   └── WaterfallConfig
        ├── Modules
        │   ├── WaterSurfaceSampler
        │   ├── BuoyancyMath
        │   ├── ShipBuoyancyController
        │   ├── ShipDragController
        │   ├── ShipPropulsionController
        │   ├── SailWindController
        │   ├── RudderController
        │   ├── StabilityController
        │   ├── IntroPathController
        │   ├── WaterfallCrossingController
        │   └── ShipWakeController
        └── Remotes
            ├── HelmInput
            ├── IntroStateChanged
            └── WaterfallLensEvent

ServerScriptService
└── ShipSystem
    ├── ShipAssemblySetup.server.lua
    ├── ShipSpawnController.server.lua
    ├── ShipCrewManager.server.lua
    ├── ShipPhysicsController.server.lua
    ├── ShipOwnershipController.server.lua
    ├── ShipInputValidator.server.lua
    ├── IntroSequenceController.server.lua
    ├── WaterfallCrossing.server.lua
    └── StormHandoff.server.lua

StarterPlayer
└── StarterPlayerScripts
    ├── HelmInput.client.lua
    ├── ShipCameraController.client.lua
    ├── WaterfallLensController.client.lua
    ├── WaterfallLocalVFX.client.lua
    ├── ShipAudioController.client.lua
    └── ShipHUD.client.lua
```

Do not put the same physics logic in multiple scripts. The shared sampler must be the single source of truth for water data.

---

# 23. Example configuration

```lua
return {
    Ship = {
        MinimumProbeCount = 8,
        RecommendedProbeCount = 10,
        MaxCrew = 4,
        UseSimplifiedCollisionProxy = true,
        VisualPartsMassless = true,
    },

    Buoyancy = {
        WaterDensity = 1.0,
        TargetDraft = 3.5, -- tune after import
        VerticalDamping = 150, -- tune after import
        LinearDrag = 2.0, -- tune after import
        QuadraticDrag = 0.8, -- tune after import
        MaxBuoyancyMultiplier = 2.2,
        MaxSubmergenceMultiplier = 1.7,
    },

    Controls = {
        MaxForwardSpeed = 32, -- example only; tune to ship scale
        MaxReverseSpeed = 8,
        MaxDriveForce = 0, -- derive from assembly mass and desired acceleration
        MaxRudderForce = 0, -- tune after testing
        MaxSailForce = 0, -- derive from sail area/wind scale
        InputRateLimit = 15,
    },

    Intro = {
        BowContactTime = 6.0,
        MinimumBowContactTime = 5.0,
        MaximumBowContactTime = 7.0,
        AllowHeave = true,
        AllowPitch = true,
        AllowRoll = true,
        KeepBuoyancyEnabled = true,
    },

    Tunnel = {
        SideClearanceMinimum = 4,
        SideClearanceBeamRatio = 0.20,
        OverheadClearanceMinimum = 8,
        OverheadClearanceHeightRatio = 0.20,
        VisualShellCollidable = false,
    },

    Waterfall = {
        VisualCollisionEnabled = false,
        EnableBowSplash = true,
        EnableSideSpray = true,
        EnableSternSplash = true,
        EnableLensDroplets = true,
        EnableBriefDrag = true,
        LensDuration = 2.0,
    },

    StormHandoff = {
        BlendDuration = 1.5,
        PreserveWavePhase = true,
    },
}
```

All values are initial placeholders. The AI must calibrate them. It must not treat sample force values as production truth.

---

# PART XIX — BUILD ORDER AND TESTING

# 24. Required development phases

## Phase 1 — one ship asset and assembly

1. Import the complete Tripo ship.
2. Check scale, origin and orientation.
3. Inspect whether the hull is continuous.
4. Organize visual parts.
5. Create RootPart.
6. Make visual pieces massless where appropriate.
7. Weld the rigid assembly.
8. Create a hidden collision proxy from this same model.
9. Add 8–12 buoyancy probe Attachments.
10. Add Bow/Stern references and four crew positions.
11. Measure `AssemblyMass` and centre of mass.

**Pass condition:** One complete visual ship, one rigid physics assembly, a hidden collision proxy and correctly placed probes. No second Tripo model.

## Phase 2 — calm-water buoyancy laboratory

Do not build the storm first.

1. Create a large calm water test plane with the same analytic sampler.
2. Spawn the ship without crew.
3. Tune total patch area to the ship mass/draft.
4. Verify it floats at the correct waterline.
5. Add vertical damping.
6. Add linear/quadratic drag.
7. Test small waves.
8. Test different probe layouts.
9. Add one crew member, then four.
10. Check for mass/centre-of-mass changes.

**Pass condition:** The ship floats stably without bouncing, sinking, exploding or being glued to the water.

## Phase 3 — wave synchronization

1. Connect the sampler to the existing visual wave parameters.
2. Use the same time/phase basis.
3. Add surface velocity.
4. Add surface normal.
5. Test against the visible surface at all probe positions.
6. Debug markers show each probe sample point and local water height.
7. Verify the hull does not sink through visible crests or float above troughs.

**Pass condition:** Visual water and physical buoyancy agree.

## Phase 4 — controls and sailing

1. Add helm input.
2. Add forward propulsion.
3. Add acceleration/drag limits.
4. Add rudder side force.
5. Add keel lateral resistance.
6. Add wind/sail drive.
7. Add leeway.
8. Add stability/righting tuning.
9. Test reverse/stop/turn.
10. Test crew count 1–4.

**Pass condition:** The ship feels heavy, controllable and influenced by wind/waves.

## Phase 5 — tunnel blockout

1. Use the imported ship's actual bounding box.
2. Build a wide arched cave blockout in Blender.
3. Create the water channel.
4. Create collision proxies.
5. Move the boat through the path.
6. Test mast/rigging clearance.
7. Test pitch/roll clearance.
8. Add upper waterfall source ledge.
9. Validate the bow/stern swept envelope.

**Pass condition:** The ship can pass through the cave without collision or clipping under expected wave movement.

## Phase 6 — final tunnel art

1. Create the detailed natural cave shell.
2. Add rock strata/overhangs/erosion.
3. Add wet materials.
4. Add local reflections.
5. Import and validate.
6. Test from the ship's gameplay camera.
7. Confirm no tiny detail snags the ship.

**Pass condition:** It looks like a real natural cavern, not a cylinder or corridor.

## Phase 7 — waterfall VFX

1. Build the high source ledge/channel.
2. Create the main curtain.
3. Add Beam layers with varying speeds.
4. Add broken edge rivulets.
5. Add whitewater.
6. Add plunge-pool splashes.
7. Add foam.
8. Add mist.
9. Add 3D spatial audio.
10. Test from inside the cave and outside.

**Pass condition:** The waterfall is convincing before the ship crosses it.

## Phase 8 — intro movement and crossing

1. Start ship in the cave.
2. Keep buoyancy active.
3. Apply forward intro force.
4. Confirm bow arrives after 5–7 seconds.
5. Detect bow crossing.
6. Trigger bow splash and screen droplets.
7. Keep ship moving through curtain.
8. Detect stern clearance.
9. Blend storm waves, camera and audio.
10. Remove intro drive and restore helm control.

**Pass condition:** No teleporting, no hard wall collision and no physics discontinuity.

## Phase 9 — multiplayer and performance

1. Test one player.
2. Test two players.
3. Test four players.
4. Test network ownership choices.
5. Test driver disconnect.
6. Test high latency.
7. Test low-end mobile.
8. Profile physics/script/render cost.
9. Optimize without changing water appearance.

**Pass condition:** All crew see the same physical ship and the system performs reliably.

---

# PART XX — TEST MATRIX AND ACCEPTANCE CRITERIA

# 25. Physics test matrix

| Test | Required result |
|---|---|
| Calm water, empty ship | Floats at intended draft |
| Calm water, four crew | Draft changes only by expected crew mass |
| Long low swell | Slow heave/pitch, no jitter |
| Cross swell | Natural roll |
| Short chop | Small motion without wild rotation |
| Steep wave | Stronger response, no explosive force spike |
| Stationary | Boat drifts with water/current and damps |
| Forward sailing | Accelerates gradually |
| Rudder at low speed | Limited turn authority |
| Rudder at speed | Stronger turn response |
| Wind from behind | Good forward drive |
| Headwind | Reduced drive |
| Crosswind | Leeway and heel |
| High gust | Heel increases but remains bounded or capsizes intentionally |
| Waterfall crossing | Brief drag/splash, ship continues |
| Stern clear | Control restored smoothly |

## 25.1 Debug visuals

Create optional debug mode:
- Buoyancy probe markers.
- Probe water height lines.
- Probe submergence numbers.
- Force arrows.
- Centre-of-mass marker.
- Collision proxy visibility.
- Ship local axes.
- Water velocity arrows.
- Wave normal arrows.
- Bow/stern crossing markers.
- Tunnel clearance envelope.

These must be hidden in production.

## 25.2 Performance baseline

Before and after optimization, measure:
- Server physics frame time.
- Client render time.
- Script time.
- Assembly count.
- Constraint count.
- Number of buoyancy samples per second.
- Water sampler time.
- Collision memory.
- Active particles.
- Network ownership/jitter.
- Memory on lower-end devices.

Do not lower wave quality just because the ship physics is expensive. First remove duplicate work, excess collision geometry and unnecessary loops.

---

# PART XXI — EXACT INSTRUCTION TO THE CODING AI

You are implementing the complete ship, tunnel, waterfall and wave-driven physics system for Tempest Tide.

**The user will create ONE complete ship model in Tripo. Do not request a second hull ship model or another Tripo generation.** Import the one model, organize it and generate the hidden collision proxy from the actual ship in Blender or Roblox Studio. Create buoyancy probes as Attachments.

Your task is to build:
1. A physics-ready single rigid ship assembly.
2. An AI-generated simplified collision proxy from the user's ship.
3. 8–12 distributed buoyancy probes.
4. One shared analytical water sampler that matches the current visual ocean.
5. Realistic heave, pitch and roll from distributed force application.
6. Water-relative drag and vertical damping.
7. Sailing controls, forward propulsion, rudder, wind/sail drive and leeway.
8. Low-centre-of-mass/stability tuning and optional capsizing/recovery behaviour.
9. A four-person crew/seat system with one physical ship assembly.
10. A huge natural sea-cave tunnel built around the actual ship dimensions.
11. A waterfall whose source begins high above the portal, with layered cascades, splashes, whitewater, foam and mist.
12. A non-collidable visual curtain and separate crossing detector.
13. A 5–7 second forward approach before the bow reaches the waterfall.
14. Bow/s stern crossing events that trigger visual/audio effects and correctly detect full hull clearance.
15. A per-player ScreenGui water droplet effect triggered at bow contact and cleared after the stern exits.
16. A continuous storm-water/weather/audio/camera transition after stern clearance.
17. A profiling and optimization pass.

**Physics rules:**
- Do not CFrame/pivot the ship every frame to imitate bobbing.
- Do not set ship Y to the water height.
- Do not force the ship to match one water normal.
- Do not lock it flat with a permanent high-strength AlignOrientation.
- Do not build an entirely separate random physics wave system.
- Do not use thousands of collision triangles for the ocean.
- Use the same water height/velocity as the rendered waves.
- Apply forces at the probe Attachments so the rigid body naturally pitches/rolls.
- Keep vertical and angular degrees of freedom during the tunnel approach.
- Use force-based propulsion and rudder mechanics.
- Make the server validate controls and movement.
- Assign network ownership deliberately and test latency.

**Asset rules:**
- User creates one complete ship.
- AI derives the hidden collision proxy from that ship.
- AI creates probe Attachments and RootPart.
- AI creates the cave and collision proxies.
- No 3D droplet models.
- Waterfall is layered VFX, not one static model sheet.

**Do not claim realistic ship physics because the hull moves up and down.** It is only ready when the boat reacts to different waves at the bow/stern/port/starboard, has proper water-relative drag, can be steered, responds to wind, and works with four players.

Build in the phases above. Do not start with storm waves. First make the ship float correctly in calm water. Then synchronize the wave sampler. Then add controls, then the cave, waterfall and storm transition.

---

# PART XXII — TECHNICAL REFERENCES

## Roblox physics and assemblies
1. https://create.roblox.com/docs/physics
2. https://create.roblox.com/docs/physics/assemblies
3. https://create.roblox.com/docs/physics/units
4. https://create.roblox.com/docs/reference/engine/classes/BasePart
5. https://create.roblox.com/docs/reference/engine/classes/VectorForce
6. https://create.roblox.com/docs/physics/constraints/vector-force
7. https://create.roblox.com/docs/physics/constraints/linear-velocity
8. https://create.roblox.com/docs/physics/constraints/align-orientation
9. https://create.roblox.com/docs/reference/engine/classes/Torque
10. https://create.roblox.com/docs/reference/engine/classes/AngularVelocity
11. https://create.roblox.com/docs/reference/engine/classes/Attachment
12. https://create.roblox.com/docs/reference/engine/classes/RunService
13. https://create.roblox.com/docs/physics/network-ownership
14. https://create.roblox.com/docs/scripting/security/network-ownership
15. https://create.roblox.com/docs/reference/engine/classes/Seat
16. https://create.roblox.com/docs/reference/engine/classes/VehicleSeat

## Mesh/collision and performance
17. https://create.roblox.com/docs/parts/meshes
18. https://create.roblox.com/docs/reference/engine/enums/CollisionFidelity
19. https://create.roblox.com/docs/workspace/collisions
20. https://create.roblox.com/docs/performance-optimization/improve
21. https://create.roblox.com/docs/performance-optimization/microprofiler
22. https://create.roblox.com/docs/workspace/streaming
23. https://create.roblox.com/docs/reference/engine/enums/RenderFidelity
24. https://create.roblox.com/docs/reference/engine/classes/BuoyancySensor

## Waterfall and local camera effects
25. https://create.roblox.com/docs/tutorials/use-case-tutorials/vfx/create-waterfalls
26. https://create.roblox.com/docs/effects/beams
27. https://create.roblox.com/docs/reference/engine/classes/ParticleEmitter
28. https://create.roblox.com/docs/reference/engine/classes/ScreenGui
29. https://create.roblox.com/docs/reference/engine/classes/ImageLabel
30. https://create.roblox.com/docs/ui/animation
31. https://create.roblox.com/docs/reference/engine/classes/BlurEffect
32. https://create.roblox.com/docs/environment/post-processing-effects
33. https://create.roblox.com/docs/audio/objects
34. https://create.roblox.com/docs/tutorials/use-case-tutorials/audio/add-3D-audio

## Water and buoyancy research
35. https://web.mat.upc.edu/toni.susin/files/deep_water_animation_and_rendering.pdf
36. https://www.gamedeveloper.com/programming/deep-water-animation-and-rendering
37. https://dev.epicgames.com/documentation/en-us/unreal-engine/water-buoyancy-component-in-unreal-engine
38. https://crest.readthedocs.io/en/latest/user/collision-shape-and-buoyancy-physics.html
39. https://crest.readthedocs.io/en/latest/user/water-inputs.html
40. https://crest.readthedocs.io/en/latest/user/water-appearance.html
41. https://www.researchgate.net/publication/264839743_Simulating_Ocean_Water

**Transferability note:** Crest and Unreal are not Roblox packages. Their buoyancy-patch, point-sampling, local interaction and LOD ideas are useful architectural references only. Implement the equivalent with Roblox Attachments, VectorForce, collision proxies and the current wave sampler.

---

# FINAL ACCEPTANCE TARGET

The user creates one complete medium four-person ship in Tripo. The AI imports that one model, creates a hidden hull collision proxy from it, adds 8–12 buoyancy probes and builds a stable physics assembly.

In calm water, the ship floats at the correct draft. In waves, it responds naturally:
- Long swells lift and lower the entire vessel.
- Bow/stern wave differences produce pitch.
- Port/starboard wave differences produce roll.
- Water-relative drag makes the ship feel heavy.
- Wind and sail trim affect forward drive and heel.
- Rudder response depends on water speed.

The ship starts inside a huge natural cave, moving forward for around six seconds before the bow reaches the waterfall. The waterfall pours from a high source ledge, has layered cascades, whitewater, foam, splashes and mist, and does not block the ship. The bow parts the water, each player sees temporary droplets on their own screen, and the stern clears the curtain before the full storm reveal.

The cave water blends into the existing storm ocean without a phase jump. The ship continues to float and sail on the same wave system. All crew members see the same ship motion.

**One Tripo ship model. One generated collision proxy. Distributed buoyancy. One shared water sampler. Real force-based sailing. A huge cave. A layered waterfall. Per-player lens droplets. A seamless storm reveal.**


---

# PART XXVII — RESTRAINED FAR-DISTANCE STORM FOG

# 30. Purpose: use fog to create scale, not to hide the whole world

The storm should have a visible horizon and a believable sense of enormous distance. The user asked for faraway fog, but specifically does **not** want the world hidden by thick, opaque fog.

Use fog as a gradual atmospheric perspective layer:
- The ship, nearby wave faces, nearby rocks and nearby sea monsters remain crisp.
- Medium-distance objects lose contrast and saturation gradually.
- Distant islands, far wave silhouettes and the horizon blend into a muted storm-grey atmosphere.
- Very distant scenery can disappear into the sky/sea colour without a hard fog wall.
- Lightning can briefly reveal distant silhouettes, but the world should not suddenly become fully clear.

The desired result is a large, cold, stormy ocean that feels much bigger than the playable area. Do not use fog as a substitute for a skybox, and do not push fog so close that the player cannot read the waves immediately around the ship.

## 30.1 Use Roblox `Atmosphere`, not legacy fog settings

Use one `Atmosphere` object under `Lighting` as the main far-distance fog system.

Important Roblox behaviour:
- `Atmosphere.Density` controls how strongly objects and terrain are obscured.
- `Atmosphere.StartDistance` controls how far from the camera atmospheric fog begins to accumulate.
- `Atmosphere.Haze` creates visible haziness above the horizon and into the distance.
- `Atmosphere.Color` and `Atmosphere.Decay` influence the atmospheric colour.
- `Atmosphere.Offset` changes how distant objects blend/silhouette against the sky.
- `Atmosphere.Glare` is mainly relevant to glare around the sun and should remain restrained or zero for this dark storm setting.
- `StartDistance` does not affect the rendering of the dynamic `Clouds` layer.
- With an `Atmosphere` under `Lighting`, the legacy `Lighting.FogStart`, `FogEnd` and `FogColor` properties are hidden. Do not try to tune both systems at once.

Roblox's documentation explains that Atmosphere density primarily obscures in-game objects and terrain; it does not directly apply the same fog treatment to the skybox image itself. It also warns that an overly low Offset can cause skybox ghosting through geometry, while an overly high Offset can make far LOD transitions more obvious.

Official references:
- https://create.roblox.com/docs/environment/atmosphere
- https://create.roblox.com/docs/reference/engine/classes/Atmosphere
- https://create.roblox.com/docs/reference/engine/classes/Lighting

## 30.2 Start with subtle values

These are **starting values for the current storm game**, not universal Roblox presets. Test them from the ship camera at the normal gameplay field of view.

| Weather state | Density | Haze | StartDistance | Purpose |
|---|---:|---:|---:|---|
| Clear storm lull | 0.08–0.11 | 0.5–0.9 | 320–420 studs | Keep the horizon visible; gentle distance fade |
| Normal storm | 0.11–0.16 | 0.8–1.3 | 240–340 studs | Recommended default storm atmosphere |
| Heavy squall | 0.16–0.21 | 1.1–1.7 | 170–260 studs | Briefly compress distance in severe rain |
| Extreme event | 0.20–0.24 | 1.4–2.0 | 120–200 studs | Rare short-lived event, not permanent gameplay |

**Recommended first test:** Density `0.13`, Haze `1.0`, StartDistance `280`, Glare `0`, Offset around `0.15–0.30`.

The fog should be just noticeable on distant silhouettes. If the nearest 100–200 studs of sea look milky or washed out, the fog is too strong or begins too close. If far islands remain equally sharp as nearby objects, increase density slightly or reduce StartDistance—not both aggressively at once.

## 30.3 Colour direction

Use a desaturated storm-grey / slate-blue atmosphere, not bright cyan or turquoise.

Suggested starting colours:
- `Atmosphere.Color`: muted blue-grey around RGB `(105, 116, 126)`.
- `Atmosphere.Decay`: deeper grey-slate around RGB `(48, 58, 69)`.
- Keep nearby water's existing dark colour unchanged.

These are starting swatches. Because Lighting, cloud colour, post-processing and the water material all interact, final values must be judged in the complete scene, not in the Properties panel alone.

Do not:
- Make the whole screen blue.
- Use a bright white fog.
- Add a clearly visible horizontal fog plane.
- Put a solid fog wall at one exact distance.
- Use very high Density at all times.
- Use strong Glare in a dark night storm.
- wash out the ship, nearby wave detail or monster silhouettes.

## 30.4 Atmosphere setup code

Use one central weather controller. Do not create multiple Atmosphere objects for different weather scripts.

```lua
-- WeatherAtmosphereSetup.server.lua or shared weather initialization
local Lighting = game:GetService("Lighting")

local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
if not atmosphere then
    atmosphere = Instance.new("Atmosphere")
    atmosphere.Name = "TempestAtmosphere"
    atmosphere.Parent = Lighting
end

-- Gentle far-distance haze. Tune from the actual ship camera.
atmosphere.Density = 0.13
atmosphere.Haze = 1.0
atmosphere.StartDistance = 280
atmosphere.Offset = 0.22
atmosphere.Glare = 0
atmosphere.Color = Color3.fromRGB(105, 116, 126)
atmosphere.Decay = Color3.fromRGB(48, 58, 69)
```

This setup should modify the existing `Atmosphere` if one already exists. Do not destroy/replace the user's current atmosphere without recording its original values.

## 30.5 Smooth weather-state changes

Do not change fog values abruptly when the storm becomes stronger. Blend over time.

Recommended transitions:
- Lull → normal storm: 8–15 seconds.
- Normal storm → heavy squall: 4–8 seconds.
- Heavy squall → normal storm: 10–20 seconds.
- Lightning: do not alter the fog profile; lightning has its own short flash controller.

Example tween helper:

```lua
local TweenService = game:GetService("TweenService")

local function tweenAtmosphere(atmosphere, profile, duration)
    local tween = TweenService:Create(
        atmosphere,
        TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
        {
            Density = profile.Density,
            Haze = profile.Haze,
            StartDistance = profile.StartDistance,
            Offset = profile.Offset,
            Glare = profile.Glare,
            Color = profile.Color,
            Decay = profile.Decay,
        }
    )
    tween:Play()
    return tween
end

local FogProfiles = {
    Lull = {
        Density = 0.09,
        Haze = 0.65,
        StartDistance = 360,
        Offset = 0.22,
        Glare = 0,
        Color = Color3.fromRGB(112, 122, 130),
        Decay = Color3.fromRGB(54, 63, 72),
    },

    Storm = {
        Density = 0.13,
        Haze = 1.0,
        StartDistance = 280,
        Offset = 0.22,
        Glare = 0,
        Color = Color3.fromRGB(105, 116, 126),
        Decay = Color3.fromRGB(48, 58, 69),
    },

    Squall = {
        Density = 0.18,
        Haze = 1.45,
        StartDistance = 210,
        Offset = 0.25,
        Glare = 0,
        Color = Color3.fromRGB(96, 106, 116),
        Decay = Color3.fromRGB(42, 51, 61),
    },
}
```

Production requirements:
- Prevent overlapping tweens from fighting each other. Cancel the previous weather transition before starting a new one.
- Store the active weather state on the server and replicate the chosen profile/state to clients.
- The client can apply the visual transition locally, but all players should receive the same weather state and transition timestamp.
- Do not send a RemoteEvent every frame. Send the new state and target time once.
- Use the game's central weather director; do not let the wave script, rain script and fog script independently decide that the storm has intensified.

---

# PART XXVIII — USE FOG TO HIDE DISTANCE, THEN OPTIMIZE WHAT IS NOT VISIBLE

# 31. Critical truth: fog does not automatically stop objects from rendering

Atmosphere makes distant objects harder to see. **It does not automatically unload their meshes, stop their physics, remove their network replication or guarantee that their draw calls disappear.** It is a visual effect, not an automatic distance-culling system.

Use fog and performance systems together:
1. Atmosphere hides distant detail visually.
2. Built-in frustum/occlusion culling skips objects outside the camera view or hidden behind other geometry.
3. Instance streaming loads/unloads relevant world instances to reduce memory and replication work.
4. SLIM/LOD renders distant models with cheaper composite representations.
5. Custom client-side distance management reduces optional particles and decorative effects.

Roblox's performance documentation explicitly describes engine frustum and occlusion culling, and recommends Instance Streaming plus SLIM/LOD for far models. It also warns that draw calls, excessive transparency, mesh complexity and shadow casting can be significant costs.

Official references:
- https://create.roblox.com/docs/performance-optimization/improve
- https://create.roblox.com/docs/workspace/streaming
- https://create.roblox.com/docs/workspace/streaming/techniques
- https://create.roblox.com/docs/workspace/streaming/slim
- https://create.roblox.com/docs/reference/engine/classes/Model

## 31.1 Recommended far-ocean visibility bands

Tune these distances against the actual camera FOV and fog profile. They are starting ranges, not engine limits.

| Distance from camera | Visual representation | Required behaviour |
|---|---|---|
| 0–250 studs | Full detail | Full ship, near waves, nearby rocks, local foam, close rain and spray |
| 250–600 studs | Medium detail | Keep large silhouettes, reduce tiny decorations and far spray |
| 600–1,200 studs | Low detail / SLIM | Major rock/island shapes only, no small collision/particle detail in view |
| Beyond 1,200 studs | Horizon silhouettes / fog blend | Only essential distant silhouettes or sky/sea blend; do not keep large unique prop detail |

Actual values must be tested. The ship's warning/threat distance and monster gameplay range may require important objects to remain available farther away than ordinary decorative scenery.

## 31.2 Use Roblox's built-in culling first

Roblox already performs frustum culling and occlusion culling. Do not write a per-frame script that loops over every BasePart to reproduce the renderer's own culling.


### Example client manager for optional distant VFX only

Tag only purely cosmetic emitters with `DistanceCullDecorativeVFX`. Do not tag gameplay-critical particles, the ocean renderer, ship physics or sea-monster logic.

```lua
-- StarterPlayerScripts/DecorativeVFXDistanceManager.client.lua
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local UPDATE_INTERVAL = 0.25
local ENABLE_DISTANCE = 500
local DISABLE_DISTANCE = 620 -- hysteresis avoids rapid flickering

local accumulator = 0
local registered = {}

local function register(instance)
    if instance:IsA("ParticleEmitter") or instance:IsA("Beam") or instance:IsA("Trail") then
        registered[instance] = instance.Enabled
    end
end

for _, instance in ipairs(CollectionService:GetTagged("DistanceCullDecorativeVFX")) do
    register(instance)
end

CollectionService:GetInstanceAddedSignal("DistanceCullDecorativeVFX"):Connect(register)
CollectionService:GetInstanceRemovedSignal("DistanceCullDecorativeVFX"):Connect(function(instance)
    registered[instance] = nil
end)

RunService.Heartbeat:Connect(function(dt)
    accumulator += dt
    if accumulator < UPDATE_INTERVAL then
        return
    end
    accumulator = 0

    local camera = Workspace.CurrentCamera
    if not camera then
        return
    end

    local cameraPosition = camera.CFrame.Position

    for effect, originalEnabled in pairs(registered) do
        if not effect:IsDescendantOf(Workspace) then
            registered[effect] = nil
            continue
        end

        local parent = effect.Parent
        local worldPosition

        if parent and parent:IsA("Attachment") then
            worldPosition = parent.WorldPosition
        elseif parent and parent:IsA("BasePart") then
            worldPosition = parent.Position
        else
            continue
        end

        local distance = (worldPosition - cameraPosition).Magnitude

        if distance > DISABLE_DISTANCE then
            effect.Enabled = false
        elseif distance < ENABLE_DISTANCE then
            effect.Enabled = originalEnabled
        end
    end
end)
```

This manager only disables tagged decorative emitters for the local player. It does not change collision, server state or the actual world model. Use it for optional distant spray/mist only. Profile before expanding the tag list.

Use:
- Properly grouped static scenery.
- Terrain/cliff/rock forms that naturally block views when appropriate.
- Reused mesh assets with identical MeshContent/texture IDs to improve instancing.
- `Model.LevelOfDetail = Enum.ModelLevelOfDetail.SLIM` for suitable distant static models when Instance Streaming is enabled.
- `MeshPart.RenderFidelity = Automatic` or `Performance` where close-up hero detail is not necessary.
- Collision proxies separate from render LOD.

Important: SLIM/composite LOD representations do **not** support physics, collision detection or raycasting. Keep gameplay collision and server queries separate from the simplified distant render representation.

## 31.3 Instance Streaming

For a large ocean world:
- Enable `Workspace.StreamingEnabled` in Studio if the game architecture supports it.
- Use `ModelStreamingBehavior = Improved` where appropriate.
- Group large islands/rock formations into logical Models.
- Use `Atomic` streaming for grouped assets that must appear together.
- Use `Persistent` only for genuinely essential objects; do not make the whole ocean map persistent.
- Request streaming around important destinations before moving the crew there.
- Do not assume fog means the instance does not replicate. Streaming is a separate system.

Streaming affects Workspace descendants; it does not stream things stored in ReplicatedStorage. Keep large distant world content in Workspace and only keep required modules/assets in shared storage.

## 31.4 What can safely be reduced with distance

Usually safe candidates:
- Distant decorative spray particles.
- Tiny distant sea spray emitters.
- Small foam speckles that cannot be resolved on screen.
- Decorative rocks with no gameplay collision.
- Small seabirds/ambient particles far outside gameplay range.
- Tiny background ship props.
- Far shadow casting from small non-essential props.

Do not distance-disable:
- The active player ship's physics.
- Collision proxies for hazards within gameplay reach.
- A sea monster that can attack or be spotted at that distance.
- Server-authoritative gameplay systems.
- The ocean's continuous coverage.
- The wave sampler required by the player ship.

## 31.5 Custom distance culling should be client-local and conservative

If the built-in LOD/streaming is not enough, add a small client-only manager for purely decorative VFX. It should:
- Update at a modest interval (e.g. 4–6 times per second), not every RenderStepped.
- Use camera position on that client.
- Turn off only optional emitters/particles or swap decorative visual tiers.
- Never disable server collision based on one player's camera.
- Never hide an enemy that is within its designed spotting/attack range.
- Use hysteresis so effects do not flicker when distance hovers around a threshold.

Example hysteresis:
- Enable near spray when distance < 500 studs.
- Disable near spray when distance > 620 studs.

Do not repeatedly toggle at exactly one threshold. The gap prevents rapid state changes.

## 31.6 Avoid LocalTransparencyModifier as the main LOD system

`BasePart.LocalTransparencyModifier` is local-only and can hide a part for one client, but it is a hidden API property. Prefer supported Model LOD and streaming systems first. Only use local transparency as a limited fallback for a small number of cosmetic objects after testing; do not build the world's main culling architecture around a hidden property.

## 31.7 Fog should hide LOD transitions naturally

Use the fog gradient to soften the transition between:
- Full detail → SLIM.
- SLIM → background silhouette.
- Background silhouette → sky/sea haze.

Do not put a hard wall of fog at the exact LOD swap distance. The viewer should see distant forms gradually lose contrast, not pop out.

**Performance principle:** Keep the expensive high-detail work near the ship and camera. Let fog, streaming, automatic culling, SLIM and silhouette assets handle the distance. Never remove important gameplay objects merely because the fog makes them hard to see.

---

# PART XXIX — STORM CLOUDS THAT FEEL LIKE PART OF THE SKY, NOT 3D MODELS

# 32. Required approach: skybox for the immense storm, native Clouds for slow movement

The user explicitly does not want separate 3D cloud models floating in the sky. The clouds should feel like the sky itself.

The recommended Roblox implementation is a **two-layer sky system**:

1. **Far storm structure:** a custom six-face `Sky` skybox. This is a seamless panoramic cube of images rendered as the sky background. It gives the storm its huge scale and distinctive cumulonimbus formations. It is not a 3D model.
2. **Dynamic cloud layer:** Roblox's native `Clouds` object parented under `Workspace.Terrain`. The engine renders the cloud layer and makes it drift slowly according to `Workspace.GlobalWind`. This is not a Tripo model or a hand-built cloud MeshPart.

This combination is much better than trying to build a sky out of hundreds of 3D cloud models.

Roblox references:
- https://create.roblox.com/docs/environment/skybox
- https://create.roblox.com/docs/environment/clouds
- https://create.roblox.com/docs/reference/engine/classes/Clouds
- https://create.roblox.com/docs/environment/global-wind

## 32.1 Important limitation of Roblox's native Clouds object

The native `Clouds` object exposes a small number of main appearance controls:
- `Cover` (0 to 1).
- `Density`.
- `Color`.
- `Enabled`.

It renders only when parented under `Terrain`. Its direction/speed are influenced by `Workspace.GlobalWind`.

It is excellent for adding a slowly drifting cloud-volume layer, but it does not expose a custom 3D storm-cell sculpting API with arbitrary anvil/tower placement. Do not ask the AI to make it create a precise custom supercell shape using only `Clouds.Cover` and `Density`.

That is why the static custom skybox supplies the distinctive large storm structure, while the native Clouds layer provides subtle movement and depth in front of it.

## 32.2 The storm should look like a real severe cumulonimbus environment

Use real thunderstorm cloud anatomy as the visual reference:
- **Main towering cumulonimbus mass:** one dominant, huge vertical cloud tower with irregular cauliflower-like lobes and a heavy scale.
- **Anvil top:** a broad upper cloud spreading downwind, with fibrous/striated upper edges.
- **Overshooting dome:** a smaller bulging tower protruding above the anvil, used sparingly to suggest a powerful storm.
- **Very dark cloud base:** a low, heavy underside, often flat or wall-like, with uneven rain curtains.
- **Shelf/arcus cloud:** a low horizontal wedge along the storm's leading edge, with layered/turbulent underside.
- **Mammatus:** occasional rounded pouches hanging from an anvil underside; use subtly and sparingly.
- **Ragged scud/fractus:** a few low, torn cloud fragments beneath the main base, partially obscured by rain and haze.
- **Rain shafts/virga:** subtle vertical streaks below the cloud base, fading into the distance.

A cumulonimbus has towering vertical development and can form a fibrous anvil top; Met Office describes the base as often flat and very dark. Mammatus appear as bulges/pouches under a cloud base, often beneath a cumulonimbus anvil. These features are much more convincing than generic repeated cotton-ball clouds.

Research references:
- https://weather.metoffice.gov.uk/learn-about/weather/types-of-weather/clouds/low-level-clouds
- https://weather.metoffice.gov.uk/learn-about/weather/types-of-weather/clouds/unusual-cloud-formations
- https://www.weather.gov/oun/spotterglossary
- https://scool.larc.nasa.gov/GLOBE/cumulonimbus.html

## 32.3 Six-face storm skybox artwork requirements

Create six square, seamless, correctly oriented skybox face images for the existing `Sky` object:
- `SkyboxBk`
- `SkyboxDn`
- `SkyboxFt`
- `SkyboxLf`
- `SkyboxRt`
- `SkyboxUp`

Use 1024×1024 as a sensible first production target per face; use 2048 only if the actual camera tests show the lower resolution is insufficient and the memory/upload budget permits it.

The six faces must be generated/painted as **one coherent cubemap**, not six unrelated storm pictures. All adjoining edges must match when folded into a cube. No visible seams, duplicated cloud shapes, contradictory horizon lines or different lighting directions.


### Skybox setup code

Keep the existing `Sky` object if it already contains the moon and celestial settings. Assign the six storm cubemap images to that same object; do not create multiple competing Sky objects.

```lua
local Lighting = game:GetService("Lighting")

local sky = Lighting:FindFirstChildOfClass("Sky")
if not sky then
    sky = Instance.new("Sky")
    sky.Name = "TempestSky"
    sky.Parent = Lighting
end

-- Replace each placeholder with the uploaded matching cubemap face asset ID.
sky.SkyboxBk = "rbxassetid://BACK_FACE_ID"
sky.SkyboxDn = "rbxassetid://DOWN_FACE_ID"
sky.SkyboxFt = "rbxassetid://FRONT_FACE_ID"
sky.SkyboxLf = "rbxassetid://LEFT_FACE_ID"
sky.SkyboxRt = "rbxassetid://RIGHT_FACE_ID"
sky.SkyboxUp = "rbxassetid://UP_FACE_ID"

-- Preserve the existing moon/celestial configuration unless there is a reason to change it.
sky.CelestialBodiesShown = true
```

The six placeholders are intentionally not real asset IDs. The AI must use the user's uploaded, permissioned assets.

### Composition direction
- The most visually dramatic storm tower should sit ahead of the ship's normal forward view, not directly above every direction.
- Surrounding faces should continue the anvil and lower storm base naturally.
- The upper face should contain dark high cloud structure, with no obvious circular image edge.
- The horizon region should be darkest and hazy, because it merges with the sea.
- The lower/down face should not contain a bright landscape or obvious floor; keep it dark and consistent for unusual camera angles.
- Include natural variation in cloud mass scale. Do not fill the entire sky with identical puffy clumps.
- The cloud palette should be charcoal, slate, deep blue-grey and muted cold grey; avoid saturated navy-blue highlights or bright white cloud tops everywhere.

The skybox is the distant backdrop. The `Clouds` instance adds the moving near/mid layer, so do not put every tiny moving cloud detail into the static cubemap.

## 32.4 Roblox dynamic Clouds starting values

Use one `Clouds` instance under `Workspace.Terrain`:

```lua
local Terrain = workspace.Terrain

local clouds = Terrain:FindFirstChildOfClass("Clouds")
if not clouds then
    clouds = Instance.new("Clouds")
    clouds.Name = "StormCloudLayer"
    clouds.Parent = Terrain
end

clouds.Enabled = true
clouds.Cover = 0.82
clouds.Density = 0.62
clouds.Color = Color3.fromRGB(82, 91, 101)
```

Tune these values in Studio. `Cover` controls how much of the overall skyscape layer clouds occupy; `Density` changes how heavy/opaque the cloud particles appear; `Color` is influenced by Lighting and Atmosphere too. Do not assume the property colour is the exact final rendered colour.

Recommended initial range:
- Cover: `0.72–0.90`.
- Density: `0.48–0.72`.
- Color: muted grey/slate, adjusted after lighting is final.

Avoid `Cover = 1` and maximum Density as a permanent setting; the sky can become a uniform flat lid. Leave enough structure, variation and gaps for depth.

## 32.5 Wind should move clouds, rain and sails coherently

`Workspace.GlobalWind` influences dynamic clouds and particles. The same weather controller should supply:
- GlobalWind vector.
- Rain particle direction.
- Spray/mist drift.
- Sail/wind force direction.
- Optional debris/flag movement.

Do not create one wind direction for cloud movement and a completely different direction for the ship's sails unless a deliberate altitude/shear model has been designed.

Example starting point (tune in the actual world):

```lua
workspace.GlobalWind = Vector3.new(22, 0, -10)
```

This is a game-world wind vector, not a real meteorological wind speed measurement. Blend direction and magnitude over several seconds. Avoid changing it instantly every frame or using random direction jitter.

## 32.6 Cloud layers and lightning

The static skybox is an image background, not a lit 3D cloud model. Do not expect a PointLight to physically illuminate the cubemap texture.

For convincing lightning illumination:
- Keep the native dynamic Clouds layer visible enough to receive the flash/colour change.
- Use the existing centralized Lighting flash controller for a very brief world exposure/ambient pulse.
- Optionally pulse `Clouds.Color` toward a pale neutral grey-white for the flash, then restore its storm baseline.
- Let the ship, waves, nearby rocks and rain receive the local world illumination where appropriate.
- Do not turn the entire sky bright blue or white.

If a particular hero lightning shot must reveal the silhouette of the far static cloud tower more strongly, use a deliberately authored matched bright-flash skybox variant only as a carefully tested special effect. The six alternate faces must be identical in geometry/composition to the normal set; only lighting intensity changes. Avoid swapping unrelated cubemaps during every normal strike because mismatch/pop is more noticeable than the benefit.

## 32.7 Avoid these cloud mistakes

- No separate huge 3D cloud MeshParts.
- No hundreds of floating cloud spheres.
- No one flat grey cloud ceiling with no structure.
- No repeated identical cauliflower puffs.
- No perfectly symmetric anvil.
- No bright white cotton-ball clouds in a dark storm.
- No saturated blue/cyan cloud tint.
- No rapid cloud movement that makes the sky feel like a scrolling wallpaper.
- No constantly changing skybox images just to fake movement.

The intended result is a towering, layered thunderstorm built into the sky backdrop, with a subtle dynamic cloud layer moving naturally through it.

---

# PART XXX — SEA-STATE SYSTEM: SMALL, MODERATE, ROUGH, HUGE AND VERY HUGE WAVES

# 33. Build sea states, not unrelated one-off wave meshes

The user wants different levels of sea intensity:
- Small/weak waves.
- Moderate waves.
- Strong/rough waves.
- Huge waves.
- Very huge waves.

The existing wave system is already visually good. Do not replace it. Turn its existing wave components into a **parameterized sea-state system**.

One central `SeaStateController` should select a profile and smoothly blend the existing wave component amplitudes, foam thresholds and wind/current response.

A real sea is not just one wave height. It contains:
- Long-period swell arriving from distant storms.
- Locally generated wind sea.
- Cross-swell from other directions.
- Short chop riding on top of larger waves.
- Small surface ripples and foam detail.

NOAA explains that wind-wave growth depends on wind strength, duration and fetch, and that mature wind seas develop longer wavelengths/periods and eventually whitecaps. Swell travels away from the generating storm and becomes more organized, with longer wavelengths and periods. WMO's Douglas scale separates sea-wave height and swell height/length.

References:
- https://www.noaa.gov/jetstream/ocean/waves
- https://community.wmo.int/site/knowledge-hub/programmes-and-initiatives/marine-services/frequently-asked-questions
- https://www.ndbc.noaa.gov/faq/windsea.shtml

## 33.1 Use these sea-state bands as a realism reference

WMO's Douglas sea scale provides useful sea-wave height categories. The values below are approximate category reference bands, not a claim that the game simulates a statistically perfect ocean spectrum.

Roblox's commonly used approximate length scale is 1 stud ≈ 0.28 m, so:

default conversion:
```text
1 metre ≈ 3.571 studs
```

| Game profile | Real-world sea category | Douglas sea-wave height band | Approximate Roblox studs |
|---|---|---:|---:|
| Small / Sheltered | Slight | 0.5–1.25 m | 1.8–4.5 studs |
| Moderate | Moderate | 1.25–2.5 m | 4.5–8.9 studs |
| Strong / Rough | Rough | 2.5–4 m | 8.9–14.3 studs |
| Very Rough | Very rough | 4–6 m | 14.3–21.4 studs |
| Huge | High | 6–9 m | 21.4–32.1 studs |
| Very Huge | Very high | 9–14 m | 32.1–50.0 studs |
| Phenomenal (rare cinematic) | Phenomenal | over 14 m | over 50 studs |

These are **significant wave-height** bands. Significant wave height is not the same as the maximum height of every wave or the amplitude of one sine component. It conventionally represents the average height of the highest one-third of waves. Individual waves can be much higher than the significant height; NOAA notes that the largest individual waves in a typical storm can approach about twice significant wave height in some conditions.

Do not set one sine component's amplitude equal to the `Hs` number. A single sinusoid's crest-to-trough height is twice its amplitude, while a multi-component irregular sea requires spectral calibration.

For normal gameplay, use `Very Rough` or `Huge` as the strongest frequent sea state. `Very Huge` should be a rare peak event, and `Phenomenal` should be a special scripted moment rather than a permanent baseline. Otherwise the player will lose visual contrast between ordinary dangerous waves and exceptional waves.

## 33.2 Use five frequency layers

The wave system should keep separate component groups. Each group has different wavelengths, directions, periods, amplitudes and visual duties.

| Wave layer | Relative wavelength to ship length | Relative amplitude role | Purpose |
|---|---:|---:|---|
| Dominant long swell | 2.5–4.0 × hull length | Highest | Carries the ship up/down broad swells; main heave/pitch |
| Secondary/cross swell | 1.2–2.2 × hull length | 20–45% of dominant swell | Creates crossing angles and natural roll |
| Local wind sea | 0.5–1.3 × hull length | 25–55% | Steeper, faster waves generated by current storm winds |
| Short chop | 0.15–0.45 × hull length | 5–18% | Surface agitation, small splashes, visual energy |
| Micro detail | Texture/normal only or very small geometry | Very low | Fine detail; should not make the whole ship twitch |

These are game-design starting ranges scaled to the actual ship, not universal ocean measurements. Keep component directions and phases distinct. Do not give every wave exactly the same direction, wavelength and phase.

**Important:** The boat's physical sampler should respond mainly to the long swell, cross swell and important wind sea. Micro ripples/normal-map detail should not make an entire medium ship shake at high frequency.

## 33.3 Preserve the current good wave look

Before adding sea states:
1. Save a backup of the current wave parameters.
2. Identify the existing dominant, secondary and short-wave components.
3. Label each component by layer.
4. Preserve the existing texture/material and current normal detail.
5. Add state multipliers around the existing tuned baseline.
6. Do not replace the wave renderer with detached wave strips or a different generic ocean.

The sea-state system changes **component strength and supporting effects**, not the established visual identity.

## 33.4 Do not scale every wave component equally

For a larger sea:
- Increase the dominant long-swell amplitude the most.
- Increase secondary cross swell moderately.
- Increase wind-sea amplitude and breaking probability.
- Keep short chop relatively smaller than the dominant swell.
- Increase foam/whitewater only where crests actually become steep/break.
- Do not simply multiply every layer, normal-map strength and particle count by the same value.

This preserves the sense of giant coherent ocean movement instead of turning the whole surface into chaotic small ripples.

## 33.5 Create irregular wave groups naturally

The wave system should never consist of separate moving wave strips that leave empty sea behind. It must remain one continuous surface.

To make wave sets feel natural:
- Use several components with different periods/directions/phases.
- Let their crests occasionally reinforce one another and form larger groups.
- Let the energy wax and wane over several wavelengths.
- Maintain a permanent base ocean surface.
- Do not make individual waves appear/disappear as separate physical meshes.
- Do not reset component phase when sea-state values change.

NOAA explains that swell components travelling at different speeds/directions can temporarily align and reinforce one another, producing unusually large waves. This is a natural reason for a few larger waves to appear within a generally rough sea. Do not make every wave a rogue wave.

Reference: https://www.noaa.gov/jetstream/ocean/waves

## 33.6 Phase continuity during sea-state transitions

The AI must not rebuild wave components or randomize their phase when the sea state changes.

Recommended:
- Build all wave components once at startup.
- Give each component a stable phase offset, direction, wavelength and period.
- Keep them running continuously.
- Blend only amplitude/group multipliers, foam thresholds and wind intensity.
- If a component needs to fade in, its amplitude smoothly moves from 0 to its target while its phase clock continues.
- If a direction must change, interpolate it slowly and normalize it; do not instantly snap it.

This prevents the sea surface from jumping, rippling or teleporting during a weather change.

## 33.7 Sea-state profile table

These are **starter multipliers** to apply to the existing good baseline, not absolute wave amplitudes. The AI must tune them against the current ocean and actual ship length.

| State | Reference Hs | Long swell multiplier | Cross-swell multiplier | Wind-sea multiplier | Chop multiplier | Foam multiplier |
|---|---:|---:|---:|---:|---:|---:|
| Small | 0.5–1.25 m | 0.35 | 0.12 | 0.18 | 0.12 | 0.25 |
| Moderate | 1.25–2.5 m | 0.60 | 0.24 | 0.34 | 0.18 | 0.45 |
| Rough | 2.5–4 m | 0.82 | 0.36 | 0.53 | 0.24 | 0.70 |
| VeryRough | 4–6 m | 1.00 | 0.48 | 0.70 | 0.28 | 1.00 |
| Huge | 6–9 m | 1.22 | 0.62 | 0.82 | 0.32 | 1.30 |
| VeryHuge | 9–14 m | 1.45 | 0.72 | 0.95 | 0.36 | 1.65 |
| Phenomenal | >14 m | 1.65 | 0.82 | 1.05 | 0.40 | 2.00 |

The `VeryRough` row is a sensible default target for a dangerous storm. Adjust it to match the current good baseline so there is no visual downgrade.

The short-chop multiplier deliberately increases less than the long-swell multiplier. This keeps huge seas broad and powerful rather than foamy and noisy everywhere.

## 33.8 Simple profile configuration

```lua
-- ReplicatedStorage/SharedSystems/SeaStateProfiles.lua

return {
    Small = {
        HsMinMeters = 0.5,
        HsMaxMeters = 1.25,
        LongSwell = 0.35,
        CrossSwell = 0.12,
        WindSea = 0.18,
        Chop = 0.12,
        Foam = 0.25,
        BreakThreshold = 0.92,
        WindMultiplier = 0.35,
    },

    Moderate = {
        HsMinMeters = 1.25,
        HsMaxMeters = 2.5,
        LongSwell = 0.60,
        CrossSwell = 0.24,
        WindSea = 0.34,
        Chop = 0.18,
        Foam = 0.45,
        BreakThreshold = 0.86,
        WindMultiplier = 0.55,
    },

    Rough = {
        HsMinMeters = 2.5,
        HsMaxMeters = 4.0,
        LongSwell = 0.82,
        CrossSwell = 0.36,
        WindSea = 0.53,
        Chop = 0.24,
        Foam = 0.70,
        BreakThreshold = 0.80,
        WindMultiplier = 0.72,
    },

    VeryRough = {
        HsMinMeters = 4.0,
        HsMaxMeters = 6.0,
        LongSwell = 1.00,
        CrossSwell = 0.48,
        WindSea = 0.70,
        Chop = 0.28,
        Foam = 1.00,
        BreakThreshold = 0.74,
        WindMultiplier = 0.90,
    },

    Huge = {
        HsMinMeters = 6.0,
        HsMaxMeters = 9.0,
        LongSwell = 1.22,
        CrossSwell = 0.62,
        WindSea = 0.82,
        Chop = 0.32,
        Foam = 1.30,
        BreakThreshold = 0.69,
        WindMultiplier = 1.05,
    },

    VeryHuge = {
        HsMinMeters = 9.0,
        HsMaxMeters = 14.0,
        LongSwell = 1.45,
        CrossSwell = 0.72,
        WindSea = 0.95,
        Chop = 0.36,
        Foam = 1.65,
        BreakThreshold = 0.64,
        WindMultiplier = 1.18,
    },

    Phenomenal = {
        HsMinMeters = 14.0,
        HsMaxMeters = 18.0,
        LongSwell = 1.65,
        CrossSwell = 0.82,
        WindSea = 1.05,
        Chop = 0.40,
        Foam = 2.00,
        BreakThreshold = 0.60,
        WindMultiplier = 1.30,
    },
}
```

The numerical multiplier values are starting artistic controls. `BreakThreshold` is a project-specific control for the existing breaking/foam algorithm; it is not a universal physical constant.

## 33.9 Smooth sea-state transitions in Luau

Create one state controller which changes shared multipliers consumed by both the visual renderer and physics sampler.

```lua
-- SeaStateController.lua
local RunService = game:GetService("RunService")

local Profiles = require(script.Parent.SeaStateProfiles)

local SeaStateController = {}

local layerKeys = {
    "LongSwell",
    "CrossSwell",
    "WindSea",
    "Chop",
    "Foam",
    "BreakThreshold",
    "WindMultiplier",
}

local current = table.clone(Profiles.VeryRough)
local startValues = table.clone(current)
local targetValues = table.clone(current)

local transitionElapsed = 0
local transitionDuration = 1
local transitioning = false

local function smoothstep(x)
    x = math.clamp(x, 0, 1)
    return x * x * (3 - 2 * x)
end

function SeaStateController.SetState(stateName, duration)
    local target = Profiles[stateName]
    assert(target, "Unknown sea state: " .. tostring(stateName))

    for _, key in ipairs(layerKeys) do
        startValues[key] = current[key]
        targetValues[key] = target[key]
    end

    transitionElapsed = 0
    transitionDuration = math.max(duration or 20, 0.1)
    transitioning = true
end

function SeaStateController.GetCurrent()
    return current
end

RunService.Heartbeat:Connect(function(dt)
    if not transitioning then
        return
    end

    transitionElapsed += dt
    local alpha = smoothstep(transitionElapsed / transitionDuration)

    for _, key in ipairs(layerKeys) do
        current[key] = startValues[key]
            + (targetValues[key] - startValues[key]) * alpha
    end

    if transitionElapsed >= transitionDuration then
        for _, key in ipairs(layerKeys) do
            current[key] = targetValues[key]
        end
        transitioning = false
    end
end)

return SeaStateController
```

The visual wave renderer and `WaterSurfaceSampler` must both read the same `SeaStateController.GetCurrent()` values. Do not duplicate the state table in two modules.


### Connect the profile multipliers to the existing wave components

The profile controller is not useful until the current wave renderer and physical sampler consume its values. Use one shared `WaveFieldConfig` ModuleScript. Each component has a `Layer`, `BaseAmplitude`, fixed `Wavelength`, `Direction`, `AngularFrequency` and `PhaseOffset`.

```lua
-- WaveFieldConfig.lua (shared by visual renderer and physical sampler)
local WaveFieldConfig = {}

WaveFieldConfig.Components = {
    {Name = "MainSwellA", Layer = "LongSwell", BaseAmplitude = 8.0, Wavelength = 190, Direction = Vector2.new(1, 0).Unit, AngularFrequency = 1.0, PhaseOffset = 0.1},
    {Name = "MainSwellB", Layer = "LongSwell", BaseAmplitude = 5.0, Wavelength = 230, Direction = Vector2.new(0.94, 0.34).Unit, AngularFrequency = 0.9, PhaseOffset = 2.1},
    {Name = "CrossSwellA", Layer = "CrossSwell", BaseAmplitude = 3.0, Wavelength = 120, Direction = Vector2.new(0.55, 0.84).Unit, AngularFrequency = 1.4, PhaseOffset = 1.3},
    {Name = "WindSeaA", Layer = "WindSea", BaseAmplitude = 2.4, Wavelength = 72, Direction = Vector2.new(0.82, -0.57).Unit, AngularFrequency = 2.0, PhaseOffset = 2.7},
    {Name = "ChopA", Layer = "Chop", BaseAmplitude = 0.7, Wavelength = 28, Direction = Vector2.new(0.96, -0.28).Unit, AngularFrequency = 3.3, PhaseOffset = 0.8},
}

function WaveFieldConfig.ApplySeaState(state)
    local multiplierByLayer = {
        LongSwell = state.LongSwell,
        CrossSwell = state.CrossSwell,
        WindSea = state.WindSea,
        Chop = state.Chop,
    }

    for _, component in ipairs(WaveFieldConfig.Components) do
        local multiplier = multiplierByLayer[component.Layer] or 1
        component.Amplitude = component.BaseAmplitude * multiplier
        -- Keep Wavelength, Direction, AngularFrequency and PhaseOffset stable.
        -- The state controller changes strength without resetting the wave phase.
    end

    WaveFieldConfig.FoamMultiplier = state.Foam
    WaveFieldConfig.BreakThreshold = state.BreakThreshold
end

return WaveFieldConfig
```

The numerical component values above are example placeholders. The AI must map the existing good wave components into these groups; it must not replace the current wave design with the sample numbers. Add only the extra component roles described in Section 35.3 when the current renderer actually needs more directional variety. Do not add components just to increase code complexity.

Call `WaveFieldConfig.ApplySeaState(SeaStateController.GetCurrent())` from one central update when the state changes. The renderer and sampler both read `WaveFieldConfig.Components`. Do not create a second copy for the boat.

Suggested transition durations:
- Small → Moderate: 15–25 seconds.
- Moderate → Rough: 18–30 seconds.
- Rough → VeryRough: 20–35 seconds.
- VeryRough → Huge: 20–40 seconds.
- Huge → VeryHuge: 25–50 seconds.
- Sudden squall: 6–12 seconds, but still smoothly interpolated.

Do not rebuild the wave mesh or reset its time/phase when the controller changes state.

## 33.10 Use wind strength, duration and fetch as weather inputs

The sea should not jump to Huge simply because a gust happens. In reality, wind strength, wind duration and fetch contribute to wind-wave growth; swell may persist after the generating storm has moved away.

For a game, use a simple storm-energy accumulator:
- Short gust: changes rain/particles/sail force and adds small wind-sea energy.
- Sustained stronger wind: raises wind-sea amplitude over time.
- Long storm exposure: builds a higher sea state.
- Remote swell: keeps the long-wave component active even when local wind briefly drops.

A simple game variable:
```lua
StormEnergy = math.clamp(StormEnergy + (WindTarget - StormEnergy) * dt / ResponseTime, 0, 1)
```

Use different `ResponseTime` values for wind-sea and long swell:
- Wind sea responds faster to local gusts.
- Long swell changes more slowly and persists.

Do not tie wave amplitude directly to every instantaneous wind gust.

---

# PART XXXI — MAKE THE SHIP RIDE A BROAD CREST BEFORE DESCENDING

# 34. The desired crest behaviour should come from wave geometry and ship inertia

The user wants a medium/large ship to climb a very large wave, remain near the upper part of the crest briefly, and then slide down the far face. The motion should not pause for several seconds or look like the ship is magnetically stuck to the peak.

The correct approach is to combine:
1. A dominant long-period swell with a wavelength several times the ship length.
2. A broad, continuous crest shape.
3. Distributed buoyancy points along the hull.
4. Realistic ship mass/inertia.
5. Moderate vertical damping.
6. Water-relative drag and current velocity.
7. Small wind-sea/cross-swell components layered on top.

Do **not** add a script that detects the top of a wave and holds the ship's Y position for a fixed delay. That looks artificial and breaks physical continuity.

## 34.1 Use wavelength relative to hull length

For the medium ship, start with the dominant storm swell wavelength around 2.5–4 times hull length.

Example for a 60-stud hull:
- Dominant swell wavelength: roughly 150–240 studs.
- Secondary swell: roughly 72–132 studs.
- Wind sea: roughly 30–78 studs.
- Short chop: roughly 9–27 studs.

The exact wavelengths should match the current ocean scale and camera view. This ratio helps the ship's bow and stern remain supported by the same broad swell region for a noticeable interval.

## 34.2 Wave period and long-swell motion

Linear wave dispersion relates wave period and wavelength to water depth. In deep water, the relation simplifies to:

\[
L \approx \frac{gT^2}{2\pi}
\]

or:

\[
T \approx \sqrt{\frac{2\pi L}{g}}
\]

For actual physical-world reference, use SI values (`g = 9.81 m/s²`) and convert the resulting wavelength to Roblox studs using the project's scale. Do not blindly insert Roblox's default `Workspace.Gravity` into this real-world conversion; Roblox's default character gravity is not the same thing as a fully SI-scaled ocean simulation unless the entire project has been calibrated that way.

For a 50–70 metre dominant swell (about 180–250 studs at 0.28 m/stud), the deep-water period is roughly 5.7–6.7 seconds. This is an appropriate starting period for a heavy cinematic swell.

Reference: https://coastal.citg.tudelft.nl/book/2a_pre_knowledge_waves.html


### Convert a desired physical swell period to a Roblox wavelength

Use SI values for the real-world dispersion estimate, then convert metres into studs. For deep water:

```lua
local STUD_METERS = 0.28
local GRAVITY_METERS = 9.81

local function wavelengthStudsFromPeriod(periodSeconds: number): number
    local wavelengthMeters =
        GRAVITY_METERS * periodSeconds * periodSeconds / (2 * math.pi)

    return wavelengthMeters / STUD_METERS
end

print(wavelengthStudsFromPeriod(6.0)) -- about 200 studs
```

This avoids accidentally using Roblox's default `Workspace.Gravity` in an SI-scale ocean calculation. It is a starting wavelength estimate for deep water; the existing water field is a stylized game surface and should be visually tuned afterward.

## 34.3 How long should the ship remain near the top?

For a simple sinusoidal crest, the surface remains above roughly 80% of crest height for about 20% of a wave period. With a 5.7–6.7 second dominant period, that upper-crest interval is around 1.1–1.4 seconds.

This gives the player the feeling that the hull rides the crest briefly before descending—without an artificial pause.

The actual ship response also depends on:
- Wave heading relative to ship movement.
- Bow/stern probe support.
- Ship mass and pitch inertia.
- Wave steepness.
- Relative velocity between ship and water.
- Multiple overlapping wave components.

Aim for a perceptible crest ride around one second in a dramatic swell. Do not hold the vessel on top for 3–5 seconds unless a very long wave period and broad wave face justify it.

## 34.4 Do not over-damp the ship

If vertical damping is too high:
- The ship appears glued to the water.
- The boat follows every crest too slowly.
- The hull can feel like a floating platform instead of a heavy vessel.

If damping is too low:
- The ship bounces like a toy.
- The bow can oscillate excessively.
- The hull can pitch/roll violently after every small wave.

Tune damping in calm water first, then with one long swell, then cross swell, then full storm. Keep the existing buoyancy probe distribution and adjust coefficients gradually.

## 34.5 Don't force the ship to lie on the water surface

Keep these rules:
- No `PivotTo()` every frame to make the ship sit on the crest.
- No root-Y assignment to `waterHeight + draft`.
- No permanent `AlignPosition` locking the boat vertically.
- No hard `AlignOrientation` keeping it flat.
- No artificial fixed timer at the top of a wave.

The boat should rise, pitch and roll because the separate probe forces change. The physical hull should lag slightly behind the water profile because it has mass and inertia.

## 34.6 Encounter direction matters

A ship moving in the same direction as the swell can experience a different encounter period than a ship heading into the waves. The AI should not make the sea feel identical from every heading.

Use the wave direction and ship velocity relative to the water to calculate encounter frequency for visual/AI feedback if useful. At minimum:
- Following seas: wave encounter can feel slower and the ship may surf with the wave.
- Head seas: waves meet the bow more frequently and create stronger bow impacts.
- Beam seas: port/starboard support varies more, producing roll.

Do not implement all this as arbitrary per-frame random force. The buoyancy/drag system should produce the core response; event effects only accentuate unusually strong impacts.

---

# PART XXXII — WAVE SHAPE, STEEPNESS AND BREAKING CONTROL

# 35. Keep giant waves powerful without folding the mesh

Do not make a huge wave by simply increasing Gerstner choppiness until the surface folds into itself.

For a Gerstner component, define:
- `A`: amplitude.
- `k = 2π / wavelength`.
- `Q`: horizontal choppiness factor.

A useful non-folding guard is to keep the horizontal steepness product `Q * k * A` comfortably below 1. As it approaches or exceeds 1, the horizontal mapping can fold/overlap and create spikes, inverted triangles or ugly water geometry.

Recommended game starting limits:
- Normal sea: `Q*k*A` around 0.25–0.55.
- Strong sea: around 0.40–0.68.
- Huge sea: around 0.50–0.78.
- Very huge sea: cap around 0.80–0.85 unless the existing renderer has a robust anti-folding method.

These are engineering safety targets for the chosen Gerstner representation, not universal ocean constants. Use longer wavelength and higher amplitude to create large rolling mass while keeping steepness controlled. Don't increase choppiness indiscriminately.

## 35.1 Breaking should be localized

Not every wave crest should have a white cap. If the whole sea is continuously white, the player cannot distinguish a normal swell from a breaking wall of water.

Use the existing system's crest steepness/compression metric to estimate breaking strength. Then:
- Weak/Small: almost no whitecaps.
- Moderate: occasional tiny caps in wind sea.
- Rough: intermittent foam along selected steep crests.
- VeryRough: more frequent breaking patches, but large dark water areas remain visible.
- Huge: powerful localized breaking sections and spray near the steepest faces.
- VeryHuge: major breaks on selected faces, not a permanent white carpet.

The foam/spray source should depend on actual crest conditions and water-relative motion, not a global random particle rate alone.

## 35.2 Don't increase small chop as the main way to create a very big sea

For a towering ocean:
- Increase long-swell energy.
- Maintain the secondary cross-swell.
- Increase wind sea enough to create surface violence.
- Keep micro detail relatively restrained.

The overall image should communicate massive water moving as one coherent body, with finer texture riding on top—not hundreds of tiny sharp waves.

---


## 35.3 Make the wave field less repetitive with overlapping components

The current sea should not look like one row of waves with every crest arriving together. Keep the existing mesh and sampler, but make sure the underlying wave field has a few distinct components that overlap continuously.

Use about **6–10 deliberate components** in the main gameplay area, not dozens of randomly generated waves:

| Component family | Typical job | Relative size/speed | Direction |
|---|---|---|---|
| Main swell A | Sets the dominant sea shape | Largest amplitude and longest wavelength; slowest | Main distant swell direction |
| Main swell B | Breaks the regularity of the first swell | Similar but not identical wavelength; slightly different phase and speed | A few degrees off the main swell |
| Main swell C (optional) | Adds broad unevenness in very large states | Lower amplitude than A/B | Another modest direction offset |
| Cross-swell | Adds side-to-side motion and irregular crest intersections | Medium-long wavelength and medium amplitude | Clearly different from the main swell |
| Wind sea A/B | Adds locally generated roughness | Shorter wavelength, faster travel, lower amplitude than main swell | Generally follows the current wind, with slight variation |
| Chop A/B | Adds small quick surface motion | Shortest wavelength and lowest geometric amplitude | Around the wind-sea direction, not perfectly aligned |

Do not make every component share the same direction, amplitude, phase or angular frequency. However, do not randomize them every frame. Choose a fixed deterministic set of parameters per ocean region/seed and let the phase evolve continuously. This gives variety without shimmer, popping or network disagreement.

### Use sensible speed differences

For deep-water waves, longer wavelengths generally travel faster in phase than shorter waves. A useful starting relationship is:

\[
\omega = \sqrt{gk}, \qquad k = \frac{2\pi}{\lambda}
\]

where `omega` is angular frequency in radians/second, `g` is gravitational acceleration in metres/second squared, and `lambda` is wavelength in metres. The period is `T = 2*pi/omega`. The project uses approximately `1 stud = 0.28 m`, so convert the chosen wavelength before deriving the frequency.

If the existing renderer already has carefully tuned frequencies, do not replace them blindly. Use this relationship as a physically coherent starting point, then art-direct the values slightly while preserving the relationship that broad swells are slower in apparent motion than short chop. Every wave component must have its own `AngularFrequency`; never copy one speed to the whole array.

Example helper if the wave clock uses real seconds:

```lua
-- WaveMath.lua
local WaveMath = {}

local STUD_TO_METERS = 0.28
local GRAVITY = 9.81

function WaveMath.GetDeepWaterAngularFrequency(wavelengthStuds)
    local wavelengthMeters = math.max(wavelengthStuds * STUD_TO_METERS, 0.1)
    local waveNumber = (2 * math.pi) / wavelengthMeters
    return math.sqrt(GRAVITY * waveNumber)
end

function WaveMath.GetDeepWaterPeriod(wavelengthStuds)
    local omega = WaveMath.GetDeepWaterAngularFrequency(wavelengthStuds)
    return (2 * math.pi) / math.max(omega, 0.0001)
end

return WaveMath
```

If the existing project deliberately runs its wave clock faster/slower than real time, apply one shared `WaveTimeScale` to every component and use that same scaled clock in the visual renderer and `WaterSurfaceSampler`. Never apply a time multiplier to visuals but not to boat physics.

### Direction, phase and wavelength guidelines

- Main swell components should be broadly aligned but not exactly parallel.
- Cross-swell should come from a clearly different direction. It should be noticeable in Rough and VeryRough states and stronger in Huge states, but should not overpower the dominant swell.
- Wind-sea components should respond to the storm's wind direction and build gradually with sustained wind.
- Chop can be offset a little from the wind direction, but it should remain a small-scale detail rather than the main source of ship movement.
- Give every component a different stable `PhaseOffset` so the crests do not line up into a repeating grid.
- Avoid choosing many wavelengths that are exact multiples of one another; that produces obvious repeating beats. Use related but non-identical values.
- Keep `Wavelength`, `Direction`, `AngularFrequency` and `PhaseOffset` stable during ordinary sea-state changes. Change amplitudes through the shared `SeaStateController` so the ocean never resets or jumps.

Suggested extension to the existing `WaveFieldConfig` (illustrative values only; map the existing good waves into these roles rather than replacing them with these exact numbers):

```lua
-- Additions to WaveFieldConfig.Components.
-- Keep your existing components and preserve their tuned values where they look good.
{ Name = "MainSwellC", Layer = "LongSwell", BaseAmplitude = 2.2,
  Wavelength = 165, Direction = Vector2.new(0.98, 0.20).Unit,
  AngularFrequency = 1.10, PhaseOffset = 4.2 },
{ Name = "CrossSwellB", Layer = "CrossSwell", BaseAmplitude = 1.7,
  Wavelength = 138, Direction = Vector2.new(0.38, 0.92).Unit,
  AngularFrequency = 1.28, PhaseOffset = 5.1 },
{ Name = "WindSeaB", Layer = "WindSea", BaseAmplitude = 1.2,
  Wavelength = 58, Direction = Vector2.new(0.74, -0.67).Unit,
  AngularFrequency = 2.10, PhaseOffset = 3.6 },
{ Name = "ChopB", Layer = "Chop", BaseAmplitude = 0.35,
  Wavelength = 19, Direction = Vector2.new(0.88, -0.47).Unit,
  AngularFrequency = 3.80, PhaseOffset = 1.9 },
```

The amplitudes above are example additions only. The AI must compare the resulting surface against the current ocean and tune the component amplitudes down if the overall sea becomes too busy. More components do not automatically mean more realism.

### Slightly sharper peaks, smoother troughs

Gerstner waves naturally concentrate horizontal displacement toward the crest, producing sharper crests than a simple sine wave. Use that property gently:

- Let the broad swell have a moderately sharpened crest through controlled horizontal displacement (`Q`).
- Keep the troughs broad and smooth by not adding excessive short-wavelength geometry.
- Put the finest ripples in the normal map, not in hundreds of tiny geometric waves.
- Do not create needle-like peaks, vertical walls or triangular spikes.
- Preserve the existing `Q*k*A` foldover guard from Section 35. A visually sharper crest is not worth a folded surface.

The visual target is a broad, heavy swell with a slightly defined ridge and a smooth transition through its trough—not a sawtooth ocean.

## 35.4 Localized, subtle white foam at the larger crests

Add foam as a separate visual layer that samples the same wave field. Do not change buoyancy or the wave height to make foam.

Foam should be strongest where the wave is actually steep/compressed and close to breaking. It should be sparse in Small and Moderate states and increasingly visible on selected crests in Rough, VeryRough, Huge and VeryHuge states. Even in VeryHuge, keep large dark areas of exposed water between whitewater events.

The wave sampler may expose these optional visual values in addition to its current `Height`, `Normal`, `Velocity` and `Breaking` fields:

```lua
{
    Height = number,
    Normal = Vector3,
    Velocity = Vector3,
    Breaking = number, -- 0..1, local crest-compression/breaking estimate
    FoamMask = number, -- 0..1, visual foam eligibility/intensity
    Valid = boolean,
}
```

Use the existing Gerstner derivatives to estimate local horizontal compression/steepness. A useful indicator is the horizontal mapping Jacobian: calculate its 2D area ratio (the determinant of the horizontal X/Z derivative matrix), then define `compression = clamp(1 - areaRatio, 0, 1)`. As the area ratio gets smaller near a compressed crest, the wave is approaching a steep/breaking shape. Calibrate the threshold using screenshots and playtests; do not treat one arbitrary threshold as a universal ocean constant. Combine that with sea-state foam multiplier and local wind-sea energy. Do not emit foam solely because a point happens to be high above mean sea level.

Simple conceptual logic:

```lua
local function GetFoamMask(compression, windEnergy, seaFoamMultiplier)
    -- CompressionThreshold values must be tuned against this game's wave scale.
    local breaking = math.clamp((compression - 0.10) / 0.22, 0, 1)
    local foam = breaking * math.clamp(windEnergy, 0, 1)
    foam *= seaFoamMultiplier
    return math.clamp(foam, 0, 1)
end
```

This is a starter heuristic, not a physically exact breaking-wave solver. If the current code already has a good breaking metric, reuse it rather than adding a second competing formula.

### How the foam should look and move

- Use thin, irregular, broken white streaks that follow the crest line, plus a few small patches on the steep face.
- Keep foam slightly translucent and cool white/grey; avoid pure opaque white everywhere.
- Make foam patches stretch along the crest and shear with the local surface velocity.
- Place patches using the same `WaterSurfaceSampler` height and normal. They must sit on the moving surface and must not hover or cut through it.
- Let foam drift with water-relative surface velocity and dissolve over a short lifetime. Spawned foam should not remain fixed at world coordinates while waves move underneath it.
- Use a small pooled set of client-side visual patches near the camera, or the existing foam mesh/particle system. Avoid creating and destroying hundreds of Parts every frame.
- Keep foam collision disabled. It is visual only.
- Tie extra spray to breaking strength and ship-relative velocity. A quiet crest should not create a large splash just because it is tall.

For a clean first pass, use a small number of elongated foam patches on the largest near-field crests and keep the far ocean foam subtle. Do not add a noisy white texture over the entire ocean.

## 35.5 Reflections should respond to the moving surface

Do not paint fixed white reflection streaks into the ocean's colour map. The reflections should shift because the surface normals change as the geometry and fine ripples move.

Use this order:

1. Let the animated wave geometry update the large-scale surface normal.
2. Let the low-strength ripple normal map add subtle high-frequency normal variation.
3. Let `SurfaceAppearance.RoughnessMap` spread the highlights so they look like broad moving reflections rather than tiny sharp pixels.
4. Let Roblox's environment/specular lighting respond to the current sky and light direction.

For testing, set `Lighting.EnvironmentSpecularScale` to a value that makes the storm sky and lighting visible in smooth surfaces; Roblox's documentation recommends a value near `1` for strong environment-derived specular response under its realistic lighting workflow. Start near the recommended value, then tune to prevent the ocean from becoming a bright mirror. Test with dark storm clouds, lightning flashes, overcast daylight and night conditions.

Reflections must remain believable under all weather states:
- Broad calm sections can show smoother, more coherent reflections.
- Wind-roughened sections should break and broaden the reflected sky.
- Large crests should distort and shift the reflection as their normals rotate.
- Foam should remain pale whitewater, not look like a mirror highlight.
- Lightning should briefly brighten the surface through the existing lighting/flash controller, not by toggling a permanent white ocean texture.

Do not add fake reflection Beams or decals across the entire surface to imitate the moving sky. Such overlays will not match the wave normals and will look detached when the ship moves.

## 35.6 Visual-water integration rules

- Visual mesh, analytical sampler, crest foam placement and ship buoyancy must all use the same component list, phase clock and sea-state amplitudes.
- Fine normal-map details do not affect ship buoyancy; only the shared geometric wave field does. Do not make the physics sample thousands of tiny ripples.
- The water material is not the physics model. A change to normal/roughness maps must not change `Height`, `Velocity`, `Normal` or ship displacement calculations.
- Sea-state transitions must not reset UVs, phases or mesh positions.
- If a client-side surface detail is disabled for performance, the geometric ocean and ship sampler must continue unchanged.
- Keep all surface layers at one consistent water level. Do not add a second transparent plane on top just to fake another normal map; it can cause sorting, z-fighting and duplicate specular highlights.

---

# PART XXXIII — ONE WEATHER DIRECTOR MUST CONTROL EVERYTHING

# 36. Avoid separate weather scripts fighting each other

Create one central `WeatherDirector` that owns a synchronized weather state. It drives:
- Atmosphere fog profile.
- Dynamic Clouds Cover/Density/Color.
- Workspace.GlobalWind.
- Sea-state profile.
- Rain intensity/direction.
- Lightning frequency/event category.
- Distant mist/visibility.
- Sail force wind input.
- Ambient storm sound intensity.

The boat physics must not invent its own wind or wave state. The weather director is the source of truth.

## 36.1 Suggested weather stages

| Stage | Fog | Clouds | Sea state | Wind | Visual intent |
|---|---|---|---|---|---|
| Lull | light haze | broken dark cover | Moderate/Rough | low/moderate | Sea is dangerous but readable |
| Storm building | moderate haze | cover/density increase slowly | Rough/VeryRough | increasing | Distant sky darkens; waves grow |
| Full storm | default target haze | dense layered cloud layer | VeryRough/Huge | strong | Powerful swells and heavy rain |
| Squall | brief stronger fog | dark low layer | Huge/VeryHuge for selected intervals | strong gusts | Reduce far visibility temporarily |
| Eye/relief window (optional) | fog eases | small cloud gap | VeryRough remains | wind reduces | Brief visual breathing room without stopping the ocean |

Do not immediately drop the waves when wind reduces: long swell should persist. Local wind sea and chop can calm faster; the long swell should decay much more slowly.

## 36.2 Suggested weather director API

```lua
WeatherDirector.SetStormStage("FullStorm", 25)
WeatherDirector.SetSeaState("Huge", 30)
WeatherDirector.SetSquall("HeavyRain", 8)
WeatherDirector.GetCurrentWind()
WeatherDirector.GetCurrentSeaState()
WeatherDirector.GetCurrentVisibilityProfile()
```

The actual module can differ, but the responsibilities should remain centralized.

---

# PART XXXIV — ADDED EXPLORATION AND IMMERSION IMPROVEMENTS

# 37. Extra improvements included in this revision

These improvements do not replace any existing core asset. They strengthen the current storm atmosphere and make the waves feel more varied.

## 37.1 Distant wave silhouettes through fog

At medium/far range, let the tops of the largest waves remain visible as dark silhouettes against a slightly lighter horizon haze. Avoid revealing all wave texture at that distance. This makes the ocean feel enormous while saving detail.

## 37.2 Lightning briefly reveals hidden storm scale

Occasional flashes can reveal:
- A distant huge wave ridge.
- The far side of a storm cloud tower.
- A ship/monster silhouette at long range.
- A short stretch of the horizon.

Do not keep these features fully visible all the time. Fog and cloud cover create anticipation.

## 37.3 Rare wave-set escalation

Every several minutes, let a set of two or three larger swells build above the current sea state. The rest of the waves stay at the baseline. This produces memorable moments without making every wave enormous.

Requirements:
- Use the existing continuous wave surface.
- Modulate a few long-swell component amplitudes gradually.
- Preserve phase continuity.
- Use a cooldown and rarity setting.
- Add a low rumble and stronger foam/spray only when the wave is close.
- Never create detached wave meshes or ocean holes.

## 37.4 Storm visibility pockets

Use occasional gaps in the skybox cloud composition and moderate changes in cloud cover to create narrow windows where distant lightning/wave silhouettes become visible. Do not reveal a bright clear blue sky. The gaps should reveal slightly lighter storm-grey atmosphere, not a sunny day.

## 37.5 Fog-aware monster reveal (future integration)

When the user adds sea monsters:
- Use far silhouettes first.
- Keep actual server entities active according to gameplay range, not only visual visibility.
- Use fog to conceal the transition from distant silhouette to full model.
- Do not hide a monster with fog and then pop the full model into view at close range.
- Keep a far LOD/silhouette and transition gradually to the full monster model.
- Any attack/detection range must be decided by server logic, not client fog.

---

# PART XXXV — UPDATED EXACT INSTRUCTION TO THE CODING AI

# 38. Master instruction: ship, water, tunnel, waterfall, fog, clouds and sea states

You are implementing the complete Tempest Tide ship/ocean/weather environment. Follow the existing master ship physics/tunnel/waterfall architecture and add the new weather and sea-state systems described in this revision.

## Asset workflow
- The user creates one complete ship model in Tripo.
- Do not include or generate another Tripo prompt from this document.
- Do not ask the user for a separate hull model.
- Derive the simplified collision proxy from the same imported ship in Blender or Studio.
- Create RootPart, welds, buoyancy Attachments and transit Attachments yourself.
- The tunnel is your environment-design responsibility.

## Far-distance fog
- Use one `Atmosphere` object under `Lighting`.
- Start with Density about 0.13, Haze about 1.0 and StartDistance about 280 studs.
- Use muted slate-grey colours.
- Keep near ship/wave detail crisp.
- Fade distant rocks, islands and wave silhouettes gradually.
- Blend fog profiles through the central WeatherDirector.
- Do not also try to tune legacy Lighting FogStart/FogEnd while Atmosphere is active.
- Do not claim fog automatically culls or unloads geometry.

## Sky-integrated storm clouds
- No individual 3D cloud models, MeshParts or cloud spheres.
- Use a custom six-face `Sky` cubemap for far storm cloud anatomy.
- Use Roblox `Clouds` under `Workspace.Terrain` for the slow dynamic cloud layer.
- Control it with Cover, Density, Color and the common Workspace.GlobalWind vector.
- Create a towering cumulonimbus tower, anvil, dark base, shelf/arcus layers and subtle mammatus in the cubemap art.
- The cloud cubemap must be seamless across all six faces.
- The built-in Clouds system has limited shape controls; do not pretend it can create a custom placed supercell all by itself.

## Wave intensity, surface appearance and sea states
- Preserve the current good wave geometry and overall ocean silhouette. Do not redesign the geometry just to fix the surface highlights.
- Replace the gravel-like normal detail with a seamless, low-strength, elongated irregular ripple normal map. Keep highlights broad and subdued; tune the roughness map as well as the normal strength.
- Roblox `SurfaceAppearance` has one normal-map slot and no exposed custom shader for two independently scrolling normal layers. Pre-combine the long-ripple and fine-ripple sources offline with RNM/normal-aware blending and renormalize; do not invent an unsupported shader implementation.
- Use the shared overlapping Gerstner geometry components to produce the changing large/medium-scale wave movement. Components need distinct stable directions, wavelengths, amplitudes, phase offsets and speeds.
- Add Small, Moderate, Rough, VeryRough, Huge, VeryHuge and optional rare Phenomenal profiles.
- Keep different component groups: long swell, cross swell, wind sea, short chop and micro detail.
- Long swell drives most of the ship's large-scale heave and pitch.
- Cross swell creates roll and complicated motion.
- Wind sea/chop adds shorter disturbances and spray.
- Use roughly 6–10 deliberate wave components across main swell, cross-swell, wind sea and chop; do not give every component the same direction/period/phase.
- Keep long swells broad and strong, while the wind sea/chop remains smaller and faster. Derive sensible starting frequencies from deep-water dispersion, then art-direct without breaking phase continuity.
- Make the main crests slightly sharper through controlled Gerstner choppiness while preserving broad smooth troughs and the existing foldover guard.
- Add subtle irregular white foam only to selected steep/compressed larger crests. Foam must sit on and drift with the sampled moving surface; never blanket the sea.
- Tune the PBR roughness and environment specular response so reflections broaden, distort and shift with changing wave normals. Do not paint fixed white reflection stripes.
- Do not add a second transparent water plane to fake normal layering, and do not create detached wave strips or allow gaps in the ocean surface.
- Blend component amplitude multipliers smoothly; never reset wave phase.
- Increase long-swell energy more than micro-chop when creating huge seas.
- Keep Gerstner horizontal steepness safely below foldover.

## Ship crest response
- The ship uses 8–12 distributed buoyancy probes.
- The same analytical wave sampler drives visual and physical wave state.
- Use long dominant swell with wavelength roughly 2.5–4 hull lengths and a long period appropriate to ship scale.
- The ship should remain near the upper crest for roughly a short natural interval, around one second in a 5–7 second swell, then descend.
- Do not hold the ship at the crest with a timer.
- Let hull mass, distributed forces, pitch/roll and moderate damping produce the motion.
- Do not CFrame the ship to the wave surface.

## Performance
- Fog is a visual layer; combine it with StreamingEnabled, SLIM/LOD, engine culling and optional client-local decorative VFX culling.
- Keep collision proxies separate from render LOD.
- Do not disable important gameplay objects because fog hides them.
- Do not run per-frame distance loops over every model.
- Do not change the visual fidelity of the near-field storm ocean.

## Required build order
1. Record a baseline of the current wave geometry and ship response.
2. Keep the geometry; replace only the gravel-like normal detail and tune roughness/reflections.
3. Add fog profile with before/after screenshots.
4. Add the skybox + native dynamic Cloud layer.
5. Build the SeaStateController and connect it to the existing wave parameters.
6. Add directional wave-component variety and subtle crest-localized foam.
7. Test each sea state with the actual ship and 1–4 crew.
8. Tune long-swell period and ship crest response.
9. Add fog-aware LOD/streaming optimizations.
10. Profile and verify the visual quality remains intact.

Do not start by changing every system at once. Complete one phase, take screenshots/video, test performance and only then proceed.

---

# PART XXXVI — UPDATED ACCEPTANCE CHECKLIST

## Fog
- [ ] One Atmosphere object exists and is centrally controlled.
- [ ] Fog starts far enough away to keep the ship and nearby waves clear.
- [ ] Distant objects gradually lose contrast rather than hitting a hard wall.
- [ ] Fog colour is muted slate-grey, not cyan/turquoise.
- [ ] Heavy squall fog is temporary and not the default all the time.
- [ ] No legacy FogStart/FogEnd settings fight with Atmosphere.

## Clouds
- [ ] Skybox contains one coherent six-face storm environment.
- [ ] No skybox seams are visible.
- [ ] A dominant cumulonimbus tower and anvil are recognizable.
- [ ] Cloud base is dark and layered.
- [ ] Shelf cloud/mammatus details are subtle and believable.
- [ ] Native Clouds instance is under Terrain.
- [ ] Dynamic Clouds respond to GlobalWind.
- [ ] No 3D cloud models or hundreds of cloud spheres are present.

## Sea states
- [ ] Small through VeryHuge profiles exist.
- [ ] Profiles modify existing wave layers rather than replacing the ocean.
- [ ] Long swell, cross swell, wind sea and chop have different periods/directions.
- [ ] State changes do not jump wave phase.
- [ ] VeryHuge is rare and visually distinct.
- [ ] Ocean surface remains continuous during all states.
- [ ] Foam/breaking is localized to steep crests.
- [ ] Normal map uses elongated irregular ripples, not gravel-like dots.
- [ ] Fine normal strength is restrained and the surface highlights are not pin-sharp.
- [ ] Wave components have varied, stable directions, wavelengths, phases and speeds.
- [ ] Large crests are slightly sharper while troughs remain broad and smooth.
- [ ] Foam streaks appear only on selected larger/steeper crests and drift with the water.
- [ ] Reflections visibly shift with changing surface normals without fixed fake highlight decals.
- [ ] No unsupported two-normal-map shader blend or duplicate transparent water plane was added.

## Ship response
- [ ] Ship floats at the correct draft in calm water.
- [ ] Long swell creates natural heave and pitch.
- [ ] Cross swell creates believable roll.
- [ ] The boat briefly rides the broad crest without a scripted hold.
- [ ] The boat then descends smoothly down the wave face.
- [ ] Small chop does not make the whole ship vibrate.
- [ ] Ship control still works after the storm state changes.
- [ ] No CFrame-based wave following exists.

## Optimization
- [ ] Streaming/LOD is enabled where appropriate.
- [ ] Static distant models use SLIM where compatible.
- [ ] Collision proxies remain separate from visual LOD.
- [ ] Distant optional VFX are reduced on each client.
- [ ] Fog is not incorrectly counted as render culling.
- [ ] Performance is profiled before/after.
- [ ] Near-field wave quality matches the baseline screenshot/video.

---

# PART XXXVII — ADDITIONAL RESEARCH REFERENCES

## Roblox fog, clouds, sky and performance
1. [Roblox — Atmospheric Effects](https://create.roblox.com/docs/environment/atmosphere) — density, haze, start distance, offset and object visibility.
2. [Roblox — Atmosphere API](https://create.roblox.com/docs/reference/engine/classes/Atmosphere) — Color, Decay, Density, Glare, Haze, Offset and StartDistance.
3. [Roblox — Dynamic Clouds](https://create.roblox.com/docs/environment/clouds) — native cloud layer, Cover, Density, Color and Terrain parenting requirement.
4. [Roblox — Clouds API](https://create.roblox.com/docs/reference/engine/classes/Clouds) — available cloud properties.
5. [Roblox — Global Wind](https://create.roblox.com/docs/environment/global-wind) — Workspace.GlobalWind affects dynamic clouds and particles.
6. [Roblox — Skyboxes](https://create.roblox.com/docs/environment/skybox) — six-face cubemap and celestial objects.
7. [Roblox — Improve Performance](https://create.roblox.com/docs/performance-optimization/improve) — draw calls, culling, SLIM, render fidelity, collision and shadows.
8. [Roblox — Instance Streaming](https://create.roblox.com/docs/workspace/streaming) — dynamic loading/unloading, memory and LOD.
9. [Roblox — Streaming Techniques](https://create.roblox.com/docs/workspace/streaming/techniques) — streaming configuration and recommended practices.
10. [Roblox — Model API](https://create.roblox.com/docs/reference/engine/classes/Model) — LevelOfDetail and ModelStreamingMode.
11. [Roblox — ModelLevelOfDetail](https://create.roblox.com/docs/reference/engine/enums/ModelLevelOfDetail) — SLIM, StreamingMesh and limitations.
12. [Roblox — BasePart](https://create.roblox.com/docs/reference/engine/classes/BasePart) — LocalTransparencyModifier; use only as a limited fallback, not the main LOD architecture.

## Real storm cloud structure
13. [Met Office — Cumulonimbus Clouds](https://weather.metoffice.gov.uk/learn-about/weather/types-of-weather/clouds/low-level-clouds) — towering cloud, anvil top, dark base and storm character.
14. [Met Office — Unusual Cloud Formations](https://weather.metoffice.gov.uk/learn-about/weather/types-of-weather/clouds/unusual-cloud-formations) — mammatus, shelf/arcus and other storm-associated structures.
15. [US National Weather Service — Storm Spotter Glossary](https://www.weather.gov/oun/spotterglossary) — shelf cloud, scud and storm morphology.
16. [NASA — Cumulonimbus Clouds](https://scool.larc.nasa.gov/GLOBE/cumulonimbus.html) — cumulonimbus anvil and vertical structure.
17. [NWS — Anvil Definition](https://forecast.weather.gov/glossary.php?word=anvil) — broad storm top spreading downwind.

## Wave growth and sea states
18. [NOAA — Ocean Waves](https://www.noaa.gov/jetstream/ocean/waves) — wind strength, duration, fetch, wind sea, swell and wave-group reinforcement.
19. [WMO — Marine Frequently Asked Questions / Douglas Sea Scale](https://community.wmo.int/site/knowledge-hub/programmes-and-initiatives/marine-services/frequently-asked-questions) — wave-height categories and distinction between sea state and Beaufort wind scale.
20. [NOAA NDBC — Wind Sea and Swell](https://www.ndbc.noaa.gov/faq/windsea.shtml) — separating wind-sea and swell wave spectra.
21. [NOAA — Significant Wave Height](https://ocean.weather.gov/product_description/keyterm.php) — definition of significant wave height as the average of the highest one-third of waves; individual waves can be substantially higher.
22. [TU Delft Coastal CodeBook — Wave Dispersion](https://coastal.citg.tudelft.nl/book/2a_pre_knowledge_waves.html) — dispersion relation, wavelength, period, phase speed and group speed.
23. [NOAA — Waves and Extreme Events](https://www.noaa.gov/jetstream/ocean/waves) — wave groups and occasional unusually high combined waves.
24. [Tessendorf — Simulating Ocean Water](https://www.researchgate.net/publication/264839743_Simulating_Ocean_Water) — spectral/analytic wave-rendering background.
25. [Deep Water Animation and Rendering](https://web.mat.upc.edu/toni.susin/files/deep_water_animation_and_rendering.pdf) — buoyant patch forces and drag for floating rigid objects.
26. [Roblox — PBR Textures / SurfaceAppearance](https://create.roblox.com/docs/art/modeling/surface-appearance) — supported colour, normal, roughness and metalness maps; tangent-space OpenGL normal-map requirements and roughness response.
27. [Roblox — SurfaceAppearance API](https://create.roblox.com/docs/reference/engine/classes/SurfaceAppearance) — NormalMap behaviour and tangent-space requirements.
28. [Roblox — EditableMesh API](https://create.roblox.com/docs/reference/engine/classes/EditableMesh) — `GetUVs()`, `GetUV()` and `SetUV()` for the optional runtime UV-scroll prototype.
29. [Roblox — Textures and Decals](https://create.roblox.com/docs/parts/textures-decals) — `Texture.OffsetStudsU/V` animation; this scrolls a visible image texture, not a second PBR normal-map channel.
30. [Roblox — Lighting API](https://create.roblox.com/docs/reference/engine/classes/Lighting) — `EnvironmentSpecularScale` and environment-derived specular lighting.
31. [NVIDIA GPU Gems — Effective Water Simulation from Physical Models](https://developer.nvidia.com/gpugems/gpugems/part-i-natural-effects/chapter-1-effective-water-simulation-physical-models) — combining geometric waves with finer normal-map detail; Gerstner crest sharpening and foldover limits.
32. [Ryan Welch — Real-Time Ocean Simulation](https://ryanwelch.co.uk/project/ocean-simulation/) — practical example of overlaying moving normal detail in opposing directions and combining it with geometric waves. This is a general rendering reference, not a Roblox shader implementation.
33. [Self Shadow — Blending in Detail / Reoriented Normal Mapping](https://blog.selfshadow.com/publications/blending-in-detail/) — explains why normal maps should not be blended like ordinary colour images and describes RNM for combining tangent-space detail maps offline or in a shader.

**Research transferability note:** Roblox Atmosphere/Clouds/Sky/Streaming documentation describes supported Roblox features. NOAA, WMO, Met Office, NASA and TU Delft provide the real-world meteorological/ocean references. The sea-state multipliers in this document are game-tuning starting values mapped to real-world wave categories; they are not a full forecast-quality sea-state solver.

---

# FINAL WEATHER AND SHIP TARGET

The ship remains one complete Tripo asset. The AI creates the collision proxy and buoyancy probes from that same imported model. The boat floats from distributed forces, responds to the shared wave field, accelerates and steers through wind/rudder forces, and naturally heaves, pitches and rolls.

The sea has distinct Small, Moderate, Rough, Very Rough, Huge and Very Huge states. The strongest waves are driven primarily by broad long-period swells, with cross-swell and wind sea layered on top. Multiple stable wave components have different amplitudes, wavelengths, speeds, phases and directions, while preserving a continuous shared water field. The water uses subtle elongated ripple normals, softened PBR highlights, sparse crest-localized foam and reflections that move with the surface. When a large crest approaches, the ship climbs it, remains near the top for a short natural interval, then descends down the far face. It is never held by a timer or glued to a water-height function.

The weather uses a modest far-distance Atmosphere fog. The near ship and nearby waves remain sharp; distant islands, wave silhouettes and scenery gradually blend into the storm horizon. Fog is paired with streaming/SLIM/LOD and VFX culling, not mistaken for automatic renderer culling.

The sky contains a huge, layered cumulonimbus storm through a seamless six-face skybox, reinforced by Roblox's native dynamic Clouds layer drifting with global wind. There are no separate 3D cloud models. The cloud silhouettes have a towering storm cell, anvil, dark base, shelf cloud and occasional mammatus structure rather than generic rounded puffs.

The waterfall still falls from above the cave portal, the ship passes through it, each player sees brief camera-lens droplets, and the stern clears before the full storm reveal.

**One ship asset. One shared ocean. Several deliberate sea states. A broad swell that carries the ship naturally. Restrained far fog. A sky-integrated storm cloudscape. A waterfall launch that feels like a real voyage.**

---

# PART XXXVIII — SECOND-PASS REBUILD: HIDDEN CAVE INTRO, STILL POOL, ORGANIC WATERFALL, CINEMATIC SKY AND LIVELIER WAVES

> **Highest-priority revision.** This Part is the newest direction and overrides any earlier wording that conflicts with it. In particular: the cave pool is still, the exterior world is not visible at spawn, the waterfall portal is naturally arched rather than rectangular, the sky is rebuilt as a true six-face skybox plus a restrained native dynamic cloud layer, and the wave clock is tuned for smoother, more alive motion. Do not remove the existing ship physics or replace the existing open-ocean geometry.

## 38.0 Screenshot diagnosis and exact target

The supplied screenshots show the current tunnel, waterfall and sky. The problems to correct are:

1. **Portal shape:** the current opening reads as a rectangular doorway cut into rock. It must read as a naturally eroded coastal cave mouth: a tall uneven arch with asymmetrical rock shoulders, a rough crown and irregular side walls.
2. **Waterfall appearance:** the present waterfall looks like one flat, bright-blue textured curtain. It needs depth, uneven flow, multiple falling streams, separated edges, whitewater, spray and a visible plunge-pool impact. It should not resemble a glowing blue doorway.
3. **Spawn/reveal:** the outside world must not be visible when a player first spawns. Start in the dark, enclosed cave. The world reveal happens only once the ship has passed through the waterfall and the player is physically outside the portal.
4. **Cave water:** the water beneath the ship inside the cave is a separate, still pool. It is not the open-ocean wave system.
5. **Exterior sea:** after the boat leaves the sheltered pool, it enters the existing storm ocean. The geometry and sampler transition must be smooth; do not snap the hull up/down or restart the wave phases.
6. **Sky:** the current sky looks like large, sharp, saturated blue-white cloud textures stretched across the view. Remove this look. The target is the broad, cinematic, atmospheric cloudscape in the supplied Ghost of Tsushima reference: a layered, mostly overcast sky, varied storm-cloud masses, soft breaks in the cloud ceiling, diffuse low-angle light and a hazy distant horizon. Use the reference for mood and composition only; create original sky art, not copied game assets.
7. **Wave animation:** the ocean geometry already looks good. Keep it. The movement feels too slow/sluggish, so make the motion more fluid and continuously changing using correct wave timing, more mid-frequency motion and smoothly evolving components. Do not simply increase every wave's height or make the water jitter.

## 38.1 Required sequence from player spawn to open ocean

Implement this as a clear state sequence:

```text
CaveSpawnHiddenWorld
    |
    | player is seated/positioned on ship; world remains hidden
    v
CaveStillWater
    |
    | intro propulsion begins; ship moves naturally across flat pool
    v
ApproachWaterfall
    |
    | bow arrives at waterfall after about 5–7 seconds
    v
BowEntersWaterfall
    |
    | bow splash + local screen droplets; waterfall audio peaks
    v
HullPassingThroughCurtain
    |
    | front of ship begins entering ocean transition band
    | rear probes can still be sampling the cave pool
    v
SternClearsWaterfall
    |
    | server confirms full hull has cleared the gate
    | each player's character must also be outside the gate
    | exterior assets must be streamed/ready
    v
WorldReveal
    |
    | show exterior world and storm sky for that client
    | blend cave ambience to open-ocean ambience
    | ocean-wave influence reaches full strength under every hull probe
    v
NormalSailing
```

**Do not reveal the outside world at `BowEntersWaterfall`.** That event is only for the bow splash, spray and lens droplets. Keep the reveal gate closed until the stern has cleared, the individual player is outside the portal, and the exterior reveal region is ready. This prevents the world from appearing while the ship is still halfway through the curtain.

The 5–7 second timing still means movement start to bow contact. The ship is long, so the complete stern-clear event necessarily occurs later. Never teleport the ship or skip the hull-clear interval.

## 38.2 Scene hierarchy and named gate objects

Use one authoritative exit plane to coordinate the ship, water and reveal. The plane's `CFrame.LookVector` must point **outward from the cave into the ocean**.

Recommended hierarchy:

```text
Workspace
├── IntroSequence
│   ├── ShipSpawn
│   ├── Tunnel
│   │   ├── VisualShell
│   │   ├── CollisionProxies
│   │   ├── CameraMarkers
│   │   └── CaveStillPool
│   │       └── StillSurface
│   ├── WaterfallSystem
│   │   ├── SourceLedge
│   │   ├── Outflow
│   │   ├── MainCascade
│   │   ├── SideRivulets
│   │   ├── PlungePoolFX
│   │   ├── Mist
│   │   └── WaterfallGatePlane
│   ├── RevealStreamTarget
│   └── WorldRevealReady
├── WorldRevealVisuals
│   ├── ExteriorIslands
│   ├── ExteriorRockSilhouettes
│   ├── ExteriorOceanVisual
│   ├── ExteriorShorelineFX
│   └── ExteriorAmbientFX
└── ExistingShip
    ├── ShipRoot
    ├── BowRef
    ├── SternRef
    └── BuoyancyProbes

ReplicatedStorage
└── TempestTide
    ├── Remotes
    │   └── IntroShipSternCleared
    └── WeatherAssets
        ├── CaveSky
        └── StormOceanSky
```

Object requirements:

- `WaterfallGatePlane` is an invisible anchored Part or equivalent reference CFrame. It is a trigger/reference plane only; it must not physically block the boat.
- Set the gate plane's outward-facing `LookVector` toward the ocean. Do not infer forward direction from a changing ship orientation.
- `BowRef` and `SternRef` are Attachments on the ship, placed at the true foremost and rearmost points of the physical hull envelope.
- `RevealStreamTarget` is a small invisible anchored Part placed just outside the waterfall, near the exterior reveal region. It is used by the client streaming request.
- `WorldRevealReady` is a named marker located with the exterior world. The client uses its arrival as a simple sign that the key reveal region has streamed in.
- `WorldRevealVisuals` contains only exterior visuals that should be locally hidden until reveal. Do not put the ship, cave, collision walls or anything needed for intro physics inside it.
- Keep server-authoritative collision and gameplay objects separate from purely visual reveal objects.

Do not create multiple independently positioned portal planes for different scripts. The same gate plane must be used by the stern-clear test, player-outside test and water-region blend.

## 38.3 Hide the exterior per player without breaking server physics

Use a **client-only visual gate** for exterior BaseParts/MeshParts. Do not set server `Transparency = 1`, disable collisions, move the map away, or destroy the outside world to hide it. Those approaches can break gameplay, replication, collision and multiplayer.

Roblox's `BasePart.LocalTransparencyModifier` is a local-client transparency multiplier and is not replicated to the server. This is appropriate for a per-player reveal. It is a visibility tool, **not** a replacement for streaming or a guarantee that hidden geometry has been removed from memory or replication. See the official BasePart API reference.

### 38.3.1 Important Terrain limitation

`LocalTransparencyModifier` is a BasePart property. It does not provide a per-client hide switch for the entire `Workspace.Terrain` object. Therefore:

- Put reveal-gated island silhouettes, exterior rock meshes, custom ocean meshes and other exterior visuals inside `WorldRevealVisuals` as BaseParts/MeshParts/Models.
- If the open world uses Terrain outside the cave, the cave shell, portal throat and waterfall curtain must physically occlude all sight lines to that Terrain before reveal.
- Do not claim that setting `LocalTransparencyModifier` on a Folder or Model hides Terrain; it does not.
- Do not put large exterior Terrain cliffs directly in the player's sightline through a gap in the waterfall before reveal. Close those gaps with real cave geometry and the waterfall/mist layers.

For this launch sequence, the robust solution is **both**: hide the grouped exterior BasePart visuals locally and build the portal/waterfall as a strong physical visual occluder. The cave must have no accidental side gaps that expose the sky or islands.

### 38.3.2 LocalScript: hide and reveal the exterior visual group

Create `StarterPlayerScripts/WorldRevealClient.client.lua`. Adjust object paths only to match the final project hierarchy. The code below is an implementation pattern; keep all existing weather ownership in the central WeatherDirector and do not add a competing weather loop.

```lua
-- StarterPlayerScripts/WorldRevealClient.client.lua
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local intro = workspace:WaitForChild("IntroSequence")
local gate = intro:WaitForChild("WaterfallSystem"):WaitForChild("WaterfallGatePlane")
local streamTarget = intro:WaitForChild("RevealStreamTarget")
local revealReadyMarkerName = "WorldRevealReady"
local exterior = workspace:WaitForChild("WorldRevealVisuals")

local remotes = ReplicatedStorage:WaitForChild("TempestTide"):WaitForChild("Remotes")
local sternClearedRemote = remotes:WaitForChild("IntroShipSternCleared")
local skyAssets = ReplicatedStorage:WaitForChild("TempestTide"):WaitForChild("WeatherAssets")

local shipSternCleared = false
local streamRequestFinished = false
local assetsReady = false
local revealed = false

local originalLocalTransparency = {}
local originalEnabled = {}

local function hideExteriorInstance(instance)
    if instance:IsA("BasePart") then
        if originalLocalTransparency[instance] == nil then
            originalLocalTransparency[instance] = instance.LocalTransparencyModifier
        end
        instance.LocalTransparencyModifier = 1
        return
    end

    if instance:IsA("ParticleEmitter")
        or instance:IsA("Trail")
        or instance:IsA("Beam")
        or instance:IsA("Smoke")
        or instance:IsA("Fire")
        or instance:IsA("Sparkles")
        or instance:IsA("PointLight")
        or instance:IsA("SpotLight")
        or instance:IsA("SurfaceLight")
        or instance:IsA("BillboardGui")
        or instance:IsA("SurfaceGui")
        or instance:IsA("Highlight") then

        if originalEnabled[instance] == nil then
            originalEnabled[instance] = instance.Enabled
        end
        instance.Enabled = false
    end
end

local function applyHiddenState()
    for _, descendant in ipairs(exterior:GetDescendants()) do
        hideExteriorInstance(descendant)
    end
end

-- Hide immediately, before the first reveal frame.
applyHiddenState()
local descendantConnection = exterior.DescendantAdded:Connect(function(descendant)
    if not revealed then
        hideExteriorInstance(descendant)
    end
end)

local function signedDistanceFromGate(worldPosition)
    return (worldPosition - gate.Position):Dot(gate.CFrame.LookVector)
end

local function characterIsOutside()
    local character = player.Character
    if not character then
        return false
    end

    local root = character:FindFirstChild("HumanoidRootPart")
    if not root then
        return false
    end

    -- A small positive margin avoids revealing while the player is still in the curtain.
    return signedDistanceFromGate(root.Position) > 2
end

local function replaceLocalSky(templateName)
    local template = skyAssets:FindFirstChild(templateName)
    if not template or not template:IsA("Sky") then
        warn("Missing Sky preset:", templateName)
        return false
    end

    -- Sky has six face properties; it does not use an Enabled toggle.
    -- This LocalScript owns the local visual sky swap for this player.
    -- This LocalScript is the single local owner of the Sky instance during the intro.
    -- Remove any server/default Sky locally so two cubemaps never render together.
    for _, child in ipairs(Lighting:GetChildren()) do
        if child:IsA("Sky") then
            child:Destroy()
        end
    end

    local newSky = template:Clone()
    newSky.Name = "ActiveTempestSky"
    newSky.Parent = Lighting
    return true
end

-- Establish the cave look immediately, before the player reaches the waterfall.
replaceLocalSky("CaveSky")
local initialClouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
if initialClouds then
    initialClouds.Enabled = false
end

local function restoreExterior()
    if revealed then
        return
    end

    revealed = true

    for part, oldValue in pairs(originalLocalTransparency) do
        if part and part.Parent then
            part.LocalTransparencyModifier = oldValue
        end
    end

    for instance, wasEnabled in pairs(originalEnabled) do
        if instance and instance.Parent then
            instance.Enabled = wasEnabled
        end
    end

    if descendantConnection then
        descendantConnection:Disconnect()
    end

    replaceLocalSky("StormOceanSky")

    local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
    if clouds then
        clouds.Enabled = true
    end

    -- Atmosphere is for the distant horizon, not the initial hide mechanism.
    local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
    if atmosphere then
        local target = {
            Density = 0.13,
            Haze = 0.9,
            StartDistance = 270,
            Offset = 0.22,
            Glare = 0.02,
        }
        TweenService:Create(
            atmosphere,
            TweenInfo.new(1.5, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
            target
        ):Play()
    end

    -- Notify the existing WeatherDirector/audio controller locally if it exposes this event.
    -- Do not create a second independent weather system here.
end

-- Request the exterior region before the ship reaches the waterfall.
-- This is client-side and intentionally non-blocking for the intro movement.
task.spawn(function()
    if workspace.StreamingEnabled then
        local ok, err = pcall(function()
            player:RequestStreamAroundAsync(streamTarget.Position, 10)
        end)
        if not ok then
            warn("Exterior stream request did not complete cleanly:", err)
        end
    end

    -- Preload only critical sky assets. Do not preload the entire Workspace.
    local caveSky = skyAssets:FindFirstChild("CaveSky")
    local stormSky = skyAssets:FindFirstChild("StormOceanSky")
    local preloadList = {}
    if caveSky then table.insert(preloadList, caveSky) end
    if stormSky then table.insert(preloadList, stormSky) end

    if #preloadList > 0 then
        pcall(function()
            ContentProvider:PreloadAsync(preloadList)
        end)
    end

    streamRequestFinished = true
    assetsReady = true
end)

sternClearedRemote.OnClientEvent:Connect(function()
    shipSternCleared = true
end)

-- The player-specific gate avoids revealing the world merely because the bow entered the curtain.
task.spawn(function()
    while not revealed do
        if shipSternCleared and streamRequestFinished and assetsReady and characterIsOutside() then
            -- If streaming is enabled, wait briefly for the exterior readiness marker.
            local markerFound = workspace:FindFirstChild(revealReadyMarkerName, true) ~= nil
            if markerFound or not workspace.StreamingEnabled then
                restoreExterior()
                break
            end
        end
        task.wait(0.1)
    end
end)
```

Implementation notes:

- The LocalScript hides only visuals for that client. It must not change `CanCollide`, `Anchored`, server Transparency, ship physics, or any other player's view.
- If the project uses a different folder name, update the path once; do not add broad `workspace:GetDescendants()` loops over the entire game.
- Any new descendants added to `WorldRevealVisuals` before reveal are hidden as they stream in.
- A player who respawns during the intro must re-enter the correct hidden/reveal state. Add a small `CharacterAdded` handler if the intro permits respawning.
- Keep `WorldRevealReady` outside the hidden folder so the client can detect it.
- A missing marker must not cause the AI to reveal an empty ocean. Keep the waterfall spray/curtain visually covering the exit until exterior assets are ready, or provide a deterministic fallback after a bounded timeout.
- `LocalTransparencyModifier` is visibility only. It is not the optimization system. Continue to use streaming, LOD, culling and sensible mesh budgets separately.

### 38.3.3 Server: detect that the entire ship has cleared

The server owns the physical ship and the true stern-clear event. Do not let a client tell the server that the ship has cleared. A local client event can only change that player's visuals.

```lua
-- ServerScriptService/IntroShipGate.server.lua
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local remote = ReplicatedStorage
    :WaitForChild("TempestTide")
    :WaitForChild("Remotes")
    :WaitForChild("IntroShipSternCleared")

local intro = workspace:WaitForChild("IntroSequence")
local gate = intro:WaitForChild("WaterfallSystem"):WaitForChild("WaterfallGatePlane")
local ship = workspace:WaitForChild("ExistingShip")
local sternRef = ship:WaitForChild("SternRef") -- Attachment on the physical rearmost hull point

local sent = false

local function signedDistanceFromGate(worldPosition)
    return (worldPosition - gate.Position):Dot(gate.CFrame.LookVector)
end

RunService.Heartbeat:Connect(function()
    if sent then
        return
    end

    -- Require the actual stern to be safely beyond the waterfall plane.
    if signedDistanceFromGate(sternRef.WorldPosition) > 3 then
        sent = true

        -- Use the server's existing crew membership table if it exists.
        -- This fallback fires to current players only when this ship is the shared intro ship.
        for _, player in ipairs(Players:GetPlayers()) do
            remote:FireClient(player)
        end
    end
end)
```

Replace the fallback `Players:GetPlayers()` loop with the existing ship's crew list if the server can host multiple ships or crews in one server. Fire only to the players assigned to this ship. Make the event one-shot and reset it only when a genuinely new intro begins.

The player-side script still waits for that player's character to be outside before revealing. This provides two checks: **the complete ship has cleared** and **this player has physically exited**.

## 38.4 Streaming and reveal readiness

The opening must not show an empty horizon for a fraction of a second while the outside island/ocean models load.

1. Set `Workspace.StreamingEnabled` in Studio as appropriate for the place; it is not a runtime LocalScript toggle.
2. During `CaveIdle` or the first part of `ApproachWaterfall`, call `LocalPlayer:RequestStreamAroundAsync(RevealStreamTarget.Position, 8–10)` from the client.
3. Request only the area just outside the portal and the important horizon region needed for the reveal.
4. Preload the two essential sky presets and only the few critical waterfall/opening sounds or textures. Do not call `PreloadAsync` on the entire Workspace.
5. Add `WorldRevealReady` in the streamed exterior region. The client waits for this marker before unmasking the exterior.
6. Keep the waterfall curtain, spray and mist visible until the reveal assets are ready.
7. Set `ModelStreamingMode`/`LevelOfDetail` in Studio or server-side setup, not in a LocalScript. Do not assume that `SLIM` composites support collision or raycasts; they are visual LOD only.

`RequestStreamAroundAsync` is a best-effort request for content around a future player location; it is not a promise that every asset has finished loading. Treat it as preparation, and keep an occluding curtain/marker check for the final reveal. `ContentProvider:PreloadAsync` is for selected critical assets, not a way to preload all of Workspace; current documentation also notes that SurfaceAppearance/MaterialVariant processing is not fully handled by PreloadAsync.

## 38.5 The cave needs a separate still-water pool

The cave pool is **not** a small version of the storm ocean. It is a separate water surface with its own sampler mode.

### Visual target

- One broad, calm, flat water plane following the cave channel.
- Dark slate/blue-grey water, not bright cyan.
- A quiet reflection of the waterfall light and cave roof.
- Very subtle ripple or sheen detail only; no visible travelling wave crests.
- Small local wake ripples from the boat can appear around the hull, but the entire pool must not undulate.
- No foam sheets, whitecaps or storm chop inside the cave.

### 38.5.1 Build it as its own custom surface

Use a separate static MeshPart/mesh surface named `StillSurface`. It can share the same general material family as the open ocean, but do not share its vertex-displacement controller or active wave profile.

Do **not** use Terrain water as the cave-only still pool if the exterior also uses Terrain water. Terrain exposes shared `WaterWaveSize`, `WaterWaveSpeed`, `WaterColor`, `WaterReflectance` and `WaterTransparency` properties on the Terrain object; these are not per-region water settings. Terrain's water wave controls only its built-in visual water, not the custom Gerstner field or the ship's physical water current. A dedicated custom still mesh gives the cave independent control.

For the pool:
- `CanCollide = false` on the visual surface.
- Do not let the ship use the surface mesh as a physical support collider.
- Keep the existing buoyancy probes as the only water-force sampler.
- Set its mean height equal to the mean ocean level at the portal seam.
- Let the cave's rock channel and collision proxies define the physical route.

### 38.5.2 Still-water sampler result

When a probe is in the cave's still-water region, `WaterSurfaceSampler.Sample()` must return:

```lua
{
    Height = CAVE_STILL_WATER_Y,
    Normal = Vector3.yAxis,
    Velocity = Vector3.zero,
    Breaking = 0,
    Valid = true,
}
```

No Gerstner height, normal, phase, current or wave velocity is added while a probe is fully inside the cave pool.

The ship still floats realistically in the cave because the existing 8–12 buoyancy probes apply buoyancy based on the flat water level and submerged depth. The hull can rise/fall slightly due to rigid-body settling and collision, but do not add a fake cave wave animation.

## 38.6 Smooth transition from still pool to the existing storm ocean

Do not switch every probe from `Still` to `Ocean` in one frame. Do not restart the ocean phase after the waterfall.

The correct model is a short **spatial transition band** immediately outside the waterfall. The bow probes enter the wave field first, while aft probes remain in still water until they pass through. This creates a natural transition along the hull. Once the stern clears, all probes are in the exterior field and the normal intro drive can hand control to sailing.

### 38.6.1 Shared transition function

The visual ocean renderer and physical sampler must use the same transition alpha. The following helper gives a smooth 0-to-1 blend:

```lua
local function smoothstep(edge0, edge1, value)
    local t = math.clamp((value - edge0) / math.max(edge1 - edge0, 1e-4), 0, 1)
    return t * t * (3 - 2 * t)
end
```

Use the signed distance from the gate plane. The gate's LookVector points outward.

```lua
local function getOceanBlend(worldPosition, gatePart)
    local distance = (worldPosition - gatePart.Position):Dot(gatePart.CFrame.LookVector)
    -- Start at the waterfall's ocean-facing edge; reach full ocean around 20 studs outside.
    return smoothstep(0, 20, distance)
end
```

Tune the 20-stud band against the actual ship. A broad 15–30 stud starting range is acceptable. The purpose is not to make the ocean look weak over the entire map; it only masks the first short region immediately outside the portal.

### 38.6.2 WaterSurfaceSampler blending code

Keep the current `OceanWaveSampler.Sample()` implementation. Add region selection around it rather than replacing it.

```lua
-- WaterSurfaceSampler.lua (integration pattern)
local WaterSurfaceSampler = {}

local CAVE_WATER_Y = 0 -- REPLACE with the actual pool height
local TRANSITION_LENGTH = 20

local function smoothstep01(value)
    local t = math.clamp(value, 0, 1)
    return t * t * (3 - 2 * t)
end

local function getOceanBlend(position, gatePart)
    local distance = (position - gatePart.Position):Dot(gatePart.CFrame.LookVector)
    return smoothstep01(distance / TRANSITION_LENGTH)
end

function WaterSurfaceSampler.Sample(position, time, gatePart, oceanSampler)
    local alpha = getOceanBlend(position, gatePart)

    local still = {
        Height = CAVE_WATER_Y,
        Normal = Vector3.yAxis,
        Velocity = Vector3.zero,
        Breaking = 0,
        Valid = true,
    }

    if alpha <= 0 then
        return still
    end

    local ocean = oceanSampler.Sample(position, time)
    if not ocean or not ocean.Valid then
        return still
    end

    if alpha >= 1 then
        return ocean
    end

    local normal = still.Normal:Lerp(ocean.Normal, alpha)
    if normal.Magnitude < 1e-4 then
        normal = Vector3.yAxis
    else
        normal = normal.Unit
    end

    return {
        Height = still.Height + (ocean.Height - still.Height) * alpha,
        Normal = normal,
        Velocity = still.Velocity:Lerp(ocean.Velocity, alpha),
        Breaking = (ocean.Breaking or 0) * alpha,
        Valid = true,
    }
end

return WaterSurfaceSampler
```

Adapt the function signature to the current project module. Do not create duplicate samplers. The current ship controller must call this one function for every buoyancy probe.

### 38.6.3 The visible surface uses the same alpha

For every open-ocean mesh vertex near the portal:

```lua
local alpha = getOceanBlend(baseWorldPosition, WaterfallGatePlane)
local waveDisplacement = OceanWaveRenderer.GetDisplacement(baseWorldPosition, sharedTime)
local finalWorldPosition = baseWorldPosition + waveDisplacement * alpha
```

Use the exact same `getOceanBlend()` used by the physics sampler. If the exterior ocean mesh is a separate tile/mesh that starts after the portal, place the tile edge under the water curtain/plunge-pool foam and avoid z-fighting. Never create a visible empty strip between the still pool and the sea.

The cave pool and the ocean mean height must match at the seam. The wave phase must continue using world coordinates and the shared clock; do not reset phase to zero at the portal. Do not force the ship's CFrame to align with the water plane.

### 38.6.4 Intro-to-sailing handoff

- Keep the buoyancy controller active from spawn through normal sailing.
- Keep the forward intro force active until the stern-clear event.
- After the stern clears, reduce intro propulsion smoothly and enable the normal helm/sail drive.
- Do not disable all buoyancy and re-enable it later.
- Do not snap the ship's velocity or rotation.
- By the time the stern clears, the probes should be fully sampling the ocean field or finishing the final small blend band.

## 38.7 Rebuild the tunnel opening as an organic coastal arch

The current opening is too square. Rebuild the portal geometry rather than trying to disguise a square opening with random rocks.

### Required silhouette

- A tall, broad, irregular horseshoe/arched opening.
- A slightly off-centre crown; avoid a perfect semicircle.
- One side shoulder may be thicker and more recessed than the other.
- The arch crown should be broken and uneven, with a few large rock protrusions.
- Side walls taper/curve inward toward the top, then widen toward the base.
- The lower corners should blend into the wet rock banks, not form right angles.
- A large upper ledge/outcrop above the arch acts as the waterfall's source.
- The opening must be wide and high enough for the ship's full collision envelope, mast, sails, yardarms and rigging, plus natural roll/pitch margin.

### Blender modelling workflow

1. Measure the imported ship's true bounding box and swept collision envelope first. Keep the existing clearance formulae in Part III.
2. Create a centreline through the cave portal.
3. Make 8–14 cross-section rings along the centreline. Each ring is a custom arch profile, not a rectangle.
4. Vary the ring width, crown height, side-wall curvature and roll slightly along the length so the tunnel does not resemble a pipe.
5. Loft the rings into a continuous shell. Add broad rock masses, ledges and eroded cavities before small surface detail.
6. Shape the portal rim manually so its silhouette is natural from the ship's approach camera.
7. Add asymmetrical erosion, fractures, strata and damp streaks. Keep the largest shapes readable from a distance.
8. Make the source ledge protrude above and slightly forward of the arch. Water should visibly originate from this ledge, not appear halfway down the portal.
9. Build simple collision proxies separately from the visible shell.
10. Test the ship, sails and rigging through the portal before adding detailed VFX.

**Forbidden shapes:** square door, rectangular frame, flat horizontal lintel, perfect circle, perfect tube, repeated identical rock pillars or a narrow doorway around the ship.

## 38.8 Rebuild the waterfall so it reads as falling water, not a blue sheet

Roblox's official waterfall VFX guide separates the effect into outflow/cascades, splashes, whitewater, foam and rising mist. It specifically recommends distinct layers with different behaviour and different cascade rates, rather than every stream moving at the same speed. Follow that approach.

### 38.8.1 Source and flow silhouette

- The waterfall starts at a visible upper spillway or rock lip above the natural arch.
- The main flow spills over the ledge with an uneven upper edge.
- The falling curtain is not one uniformly rectangular flat surface.
- Some areas are broad and heavy; other areas break into narrow ribbons and separate rivulets.
- The left and right edges break up around rock shoulders.
- The water narrows and separates in places as it falls, then expands into spray near the plunge pool.
- The visual colour is natural cold grey-blue and white, not electric cobalt/cyan.
- Bright white is reserved for aerated foam and spray; the main body of the water remains darker and more transparent.

### 38.8.2 Layer stack

Use a small number of intentional layers:

1. **Main curtain:** a broad custom waterfall mesh/ribbon silhouette, irregular at the edges. It provides the visual mass but does not collide with the ship.
2. **Fast cascade lanes:** several broad Beam ribbons that scroll faster, with curved paths and varied widths.
3. **Slow cascade lanes:** fewer secondary Beams at a different texture speed to create parallax.
4. **Separated side streams:** narrow rivulets that peel away from ledges and gaps; do not make every stream the same width.
5. **Impact whitewater:** irregular pale turbulent forms at the plunge pool, strongest where the falling water hits.
6. **Splash particles:** a dense short-lived sheet plus finer droplets, emitted primarily at the impact zone and during the ship crossing.
7. **Mist:** a soft rising and outward-drifting layer around the lower curtain and pool. Keep it thin enough that the waterfall remains readable.

Beam lanes should be curved and offset from each other. Roblox's Beam supports `TextureSpeed`, `TextureLength`, `TextureMode`, `CurveSize0`, `CurveSize1`, `Width0`, `Width1`, `Color` and `Transparency`. The official waterfall tutorial's example uses different speeds for different cascade layers; use that principle rather than copying one exact speed to every Beam.

Example starting values for a small set of layers:

| Layer | Texture speed | Role |
|---|---:|---|
| Main fast lanes | 1.0–1.35 | Strong falling flow |
| Secondary lanes | 0.55–0.9 | Slower parallax layer |
| Fine side streams | 0.8–1.1 | Thin separated rivulets |
| Slow broad streaks | 0.3–0.5 | Heavy water mass |

These are art-direction starting values, not physical flow measurements. Use a suitable non-repeating vertical water texture. Vary texture length, curve and width. Avoid one enormous Beam with a flat rectangular texture.

### 38.8.3 Plunge pool and spray

At the foot of the waterfall, make the water visibly impact a pool:
- Irregular central whitewater.
- Darker water around the impact rather than a perfectly white disk.
- Foam patches flowing away from the fall.
- A few splash bursts rising at different angles.
- Fine droplets that drift and fall.
- Low mist that moves outward with the wind.
- Wet rock edges and small rivulets draining into the open sea.

The ship crossing should trigger an additional local splash envelope near the bow and sides. The visual curtain remains non-collidable. Use invisible trigger geometry for crossing detection and the existing ship collision proxy for actual rock collision.

### 38.8.4 Do not use the waterfall as the only world-hiding mechanism

The waterfall should visually obscure the portal, but the exterior reveal logic remains separate. Transparent Beams and spray will always have visual gaps from some viewing angles. The per-player reveal gate and cave rock occlusion are what guarantee that the outside world is not visible at spawn.

## 38.9 Rebuild the sky: a cinematic storm sky, not oversized blue clouds

### 38.9.1 Non-negotiable visual rules

- **No 3D cloud models.** No cloud spheres, MeshParts, Part clusters, camera-following cloud planes, billboards that fake giant clouds, or giant sculpted cloud meshes.
- Use a six-face `Sky` cubemap for the huge distant storm structure.
- Use the Roblox `Clouds` instance under `Workspace.Terrain` only as a subtle moving atmospheric layer.
- The skybox must be a seamless cube, not one image stretched across a rectangle.
- The cloud formations should have realistic large-scale stratification, not separate bright cotton balls.
- Remove the saturated electric-blue cast from the current sky.
- Reduce hard, high-contrast white cloud edges. Highlights should be broad and diffused.
- Keep the upper sky complex and layered, but allow a lighter break near the horizon to create depth.
- The reference mood is cinematic and natural: dark grey storm ceiling, silver/soft warm light through gaps, muted distant haze and layered cloud banks.

### 38.9.2 Correct technical construction

A Roblox `Sky` is a cubemap made from six individually assigned square images: `SkyboxBk`, `SkyboxDn`, `SkyboxFt`, `SkyboxLf`, `SkyboxRt` and `SkyboxUp`. The edges must align when folded into a cube. Do not assign the same panorama image to all six faces. Do not use six unrelated cloud images.

Recommended art workflow:

1. Create one original 360-degree equirectangular storm-sky panorama with a 2:1 aspect ratio.
2. Keep the horizon and major cloud formations coherent across the entire panorama.
3. Convert the panorama to six cube faces using a cubemap conversion workflow.
4. Inspect all twelve cube-edge boundaries. The clouds and colour gradients must continue without visible seams.
5. Import the six square images into Roblox and assign one asset ID to each matching `Skybox` face property.
6. Test the sky by rotating the camera through a full 360 degrees in Studio. A seam or abrupt cloud discontinuity is a failed asset.
7. Align `SkyboxOrientation` to the world so the brightest break sits in the intended direction of travel; do not rotate the sky continuously as a substitute for cloud motion.

The image artist should not paint a visible horizon line across the middle of a face. The ocean horizon is created by the scene's water/atmosphere, while the skybox supplies the cloud background.

### 38.9.3 Sky art brief for the six-face source panorama

Use this art direction when creating the original 360-degree source image:

```text
Create an original photorealistic 360-degree equirectangular environment panorama of a vast storm sky over an open ocean, intended to be converted into a seamless six-face cubemap for a realistic maritime game. The mood is cinematic and atmospheric, inspired by the natural lighting and layered storm-cloud composition of a high-end open-world landscape, without copying any existing game screenshot or asset.

The sky is dominated by a broad layered ceiling of dark slate-grey stratocumulus and deep cumulonimbus formations. Include several enormous cloud masses at different distances, subtle vertical depth, a flattened darker storm base near the horizon, and one or two broad anvil-like cloud structures. Leave a restrained break in the cloud deck where diffused silver-grey light with a faint warm late-afternoon tint spreads through the cloud layers. The light is soft and volumetric in appearance, not a hard white sun disc or exaggerated god-ray effect.

Use natural low-saturation greys, charcoal, muted blue-grey shadows and a small amount of warm neutral light near the opening. Preserve realistic tonal gradation and soft cloud edges. The clouds should form continuous large weather systems, not isolated white cotton-ball puffs. The distant horizon should be hazy and layered. No land, buildings, trees, mountains, ocean surface, birds, ships, text, sun disc, lens flare or foreground objects. The image must wrap seamlessly at all 360-degree boundaries and be suitable for conversion to six cube faces.
```

The coding AI must not insert fake `rbxassetid://` values. If the six image assets are not yet available, create the `Sky` presets with clearly named TODO face IDs and report the six asset slots that require upload. The code and lighting settings can be completed without pretending a placeholder texture is a final realistic sky.

### 38.9.4 Proper cloud composition

Compose the storm sky in depth:

- **Upper sky:** broad, dark layered cloud ceiling with low contrast; no uniform black slab.
- **Mid sky:** overlapping large cumulonimbus shoulders, fibrous edges and irregular breaks.
- **Storm towers:** a few towering distant cloud masses, not a whole sky of identical vertical puffs.
- **Anvil:** one or two broad spreading tops that flatten and extend laterally.
- **Lower cloud bank:** dark, soft, horizontally layered storm base close to the hazy horizon.
- **Light break:** a broad silver/neutral warm opening where diffuse light filters through. It should not look like a pure white hole cut into the texture.
- **Horizon:** layers progressively lose contrast, blend into atmosphere and become less saturated.

The skybox is static and has no physical lighting or parallax. It supplies the very distant cloud architecture. The native Clouds layer supplies subtle movement in the nearer sky. Do not expect PointLights or lightning to physically light the pixels of a static skybox image; use the existing WeatherDirector to flash Lighting, cloud tint and optional matched sky variants during lightning.

### 38.9.5 Native dynamic Clouds layer — restrained, not the whole sky

Keep exactly one active `Clouds` object under `Workspace.Terrain`. It has a deliberately limited exposed shape control set: `Cover`, `Density`, `Color` and `Enabled`. It renders only when parented under Terrain and drifts using the global wind direction/speed.

Suggested first-pass storm values:

```lua
local terrain = workspace.Terrain
local clouds = terrain:FindFirstChildOfClass("Clouds")
if not clouds then
    clouds = Instance.new("Clouds")
    clouds.Parent = terrain
end

clouds.Cover = 0.72
clouds.Density = 0.38
clouds.Color = Color3.fromRGB(104, 105, 103)
clouds.Enabled = true

-- This also affects wind-driven particles. Feed the same direction to the
-- sailing/weather configuration separately; GlobalWind is not the ship's physics model.
workspace.GlobalWind = Vector3.new(9, 0, 4)
```

Tuning rules:
- Start around `Cover 0.65–0.78`, `Density 0.30–0.45`, neutral storm-grey color.
- If it becomes a mass of bright separate blobs, lower Density and make the cubemap do more of the composition work.
- If the sky becomes too empty, raise Cover gradually; do not create cloud meshes.
- If it is too blue, neutralize the `Color` and the skybox palette; do not tint it electric blue.
- The native cloud layer is subtle and slow. Use GlobalWind to steer the drift; avoid extreme wind values that make the layer race across the sky.
- Keep the WeatherDirector as the single owner of cloud/weather settings.

### 38.9.6 Client-local sky reveal code

Use two `Sky` templates under `ReplicatedStorage/TempestTide/WeatherAssets`:
- `CaveSky`: very dark, low-detail and unobtrusive. No visible bright cloud openings. It should only be seen through any unavoidable tiny gaps; the tunnel roof should cover most of the view.
- `StormOceanSky`: the finished six-face storm cubemap.

Do not use a nonexistent `Sky.Enabled` property. Replace the locally active Sky instance with a clone of the chosen template, as shown in `replaceLocalSky()` in section 38.3.2. The server should not run a competing script that constantly overwrites the six Sky face properties while the LocalScript performs the per-player intro reveal.

For players who have already completed the reveal, keep the storm sky active. Do not switch back to CaveSky just because they look backward at the tunnel.

## 38.10 Lighting and fog for the new sky

The reference is not a bright blue sky with white clouds. The lighting should support the cloudscape without turning the whole scene blue.

### Starting visual grade

Treat these as initial values to tune in the actual map, not guaranteed final values:

```lua
local Lighting = game:GetService("Lighting")

Lighting.ClockTime = 16.2
Lighting.Brightness = 2.0
Lighting.ExposureCompensation = -0.05
Lighting.EnvironmentDiffuseScale = 0.35
Lighting.EnvironmentSpecularScale = 0.55
Lighting.Ambient = Color3.fromRGB(66, 69, 72)
Lighting.OutdoorAmbient = Color3.fromRGB(82, 84, 84)

local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
if not atmosphere then
    atmosphere = Instance.new("Atmosphere")
    atmosphere.Parent = Lighting
end

atmosphere.Density = 0.13
atmosphere.Haze = 0.9
atmosphere.StartDistance = 270
atmosphere.Offset = 0.22
atmosphere.Glare = 0.02
atmosphere.Color = Color3.fromRGB(166, 169, 168)
atmosphere.Decay = Color3.fromRGB(91, 96, 100)
```

Important:
- Keep the nearest ship, deck and close waves clear. Adjust `StartDistance` before making Density stronger.
- Use `Atmosphere` for distant aerial perspective, not for the initial cave world hide.
- Roblox documents that Density affects objects and terrain directly; the skybox is seen through those objects/terrain, so fog can affect its apparent visibility indirectly. Do not assume that Atmosphere is a reliable per-player skybox on/off switch.
- Do not use legacy `Lighting.FogStart/FogEnd` as a second competing fog system while using Atmosphere.
- If the horizon looks like a flat opaque wall, lower Density or increase StartDistance slightly.
- If distant islands remain too crisp, adjust density/offset in small steps; do not bury the whole screen in blue haze.

### Post-processing — restrained

Use one `ColorCorrectionEffect` and optional very subtle `BloomEffect`/`SunRaysEffect` only if the current lighting requires them.

Starting `ColorCorrectionEffect` values:

```lua
local grade = Lighting:FindFirstChild("StormColorGrade")
if not grade then
    grade = Instance.new("ColorCorrectionEffect")
    grade.Name = "StormColorGrade"
    grade.Parent = Lighting
end

grade.Saturation = -0.12
grade.Contrast = 0.04
grade.Brightness = -0.01
grade.TintColor = Color3.fromRGB(235, 232, 224)
```

Do not crank Bloom, Contrast, Saturation or blue TintColor. Keep the light break soft and broad. The main cloud art should do most of the work; post-processing is a finishing grade, not a substitute for the correct skybox.

## 38.11 Make the existing waves feel more fluid and alive without redesigning them

The user is happy with the current large-scale geometry. Preserve the shape language and overall wave quality. The fix is in temporal motion and the mix of wave frequencies, not an ocean replacement.

### 38.11.1 First check what is making the sea sluggish

Inspect the actual current code before changing values. Look for:
- One shared low-frequency time value reused for all components.
- A single dominant very long wave with almost no faster supporting waves.
- A `task.wait()` update loop that advances the mesh at a low fixed rate.
- `TweenService` animating the wave mesh between widely separated poses.
- A wave clock that restarts when the weather state changes.
- Different time multipliers in the renderer and physics sampler.
- A very damped ship mistaken for sluggish water animation.

Do not change ship damping to make the **surface** move faster. Do not increase the height of all waves to solve a timing problem.

### 38.11.2 Keep multiple frequencies, not one slow moving sheet

Use the existing long swells, but support them with a few medium and short waves:

| Wave layer | Suggested period | Purpose |
|---|---:|---|
| Dominant long swell | 5.5–7.0 s | Large rolling ocean mass; drives the ship's main heave/pitch |
| Secondary swell | 4.0–5.5 s | Breaks the first swell's rhythm and forms uneven crest intersections |
| Cross-swell | 3.2–5.0 s | Adds diagonal/side motion and varied crest orientation |
| Wind sea | 2.0–3.5 s | Gives the water a more active, continuously moving surface |
| Fine geometric chop | 1.3–2.2 s | Very low-amplitude motion only if the mesh resolution can support it |
| Normal-map micro ripples | No geometry period requirement | Supplies fine moving highlights without adding more mesh vertices |

These ranges are starting art-direction targets for the chosen Roblox scale. Keep the dominant swell broad and slow enough to feel heavy. The medium waves and wind sea prevent the surface from looking like a giant sheet that moves once every several seconds. Keep the shortest geometry wave small; finer detail belongs in the normal map.

Use 6–10 fixed deterministic components across these layers. Each component has its own wavelength, amplitude, direction and phase. Do not randomize wave properties every frame.

### 38.11.3 Small time-scale correction, only after inspecting the current phase code

If the existing ocean is still visibly too slow after the wave-frequency mix is corrected, begin with one shared:

```lua
local WAVE_TIME_SCALE = 1.15 -- tune roughly 1.05–1.25 after capture/playtest
```

The value is an art-direction multiplier, not a replacement for dispersion. Multiply the wave time once, at the shared wave-clock layer, so every component, the visible mesh, foam drift and physical sampler use the same effective time.

Do not apply a time multiplier only to the visual renderer. If the visual waves move 15% faster but the physical sampler does not, the hull will slide through the water or respond at the wrong phase.

### 38.11.4 Use a continuous frame clock

For client-side surface rendering, update the existing mesh using `RunService.PreRender` or the project's existing render-phase update. Do not update the ocean with `task.wait(0.05)` or long `TweenService` pose changes.

Use a synchronized time source for multiplayer. `workspace:GetServerTimeNow()` gives clients a smoothed approximation of server Unix time and is useful for synchronized effects. Use it for the shared wave phase.

```lua
local RunService = game:GetService("RunService")

local WAVE_TIME_SCALE = 1.15

local function getSharedWaveTime()
    return workspace:GetServerTimeNow() * WAVE_TIME_SCALE
end

RunService.PreRender:Connect(function(_deltaTime)
    local waveTime = getSharedWaveTime()
    -- Update the existing visible water geometry using the same wave components
    -- and the same WaveRegionBlend() used by the physical sampler.
end)
```

Keep the current geometry update implementation if it is already smooth. This is the correct timing pattern, not an instruction to replace a performant existing EditableMesh/mesh renderer with thousands of individual Parts.

For force updates, use the existing pre-physics update path (`PreSimulation` or the project's equivalent) and sample the same shared wave time. Do not perform expensive visual mesh vertex work in the physics loop.

### 38.11.5 Derive each wave frequency from its wavelength

The previous guide already converts physical wavelengths from metres to studs before computing the deep-water frequency. Preserve that unit conversion. Do not accidentally pass metres into a formula expecting studs or vice versa.

With the chosen approximate scale of `1 stud = 0.28 metres`:

```lua
local STUD_TO_METERS = 0.28
local GRAVITY_METERS = 9.81

local function getDeepWaterAngularFrequency(wavelengthStuds)
    local wavelengthMeters = math.max(wavelengthStuds * STUD_TO_METERS, 0.1)
    local kMeters = (2 * math.pi) / wavelengthMeters
    return math.sqrt(GRAVITY_METERS * kMeters)
end

local function getDeepWaterPeriod(wavelengthStuds)
    local omega = getDeepWaterAngularFrequency(wavelengthStuds)
    return (2 * math.pi) / math.max(omega, 1e-4)
end
```

The wave phase then remains continuous:

```lua
local phase = waveNumberStuds
    * (direction:Dot(Vector2.new(worldPosition.X, worldPosition.Z)))
    - angularFrequency * waveTime
    + phaseOffset
```

Use one consistent convention/sign across the visual renderer and the sampler. Keep the existing horizontal Gerstner displacement/inverse-sampling logic if the current renderer uses it.

### 38.11.6 Make the wave components independent but coherent

Starting component roles:

| Component | Relative amplitude | Wavelength | Direction |
|---|---|---|---|
| Main swell A | 1.00 | Existing long swell | Dominant storm-swell direction |
| Main swell B | 0.45–0.70 | 0.72–0.90 × A | 5–18 degrees off A |
| Cross swell | 0.25–0.45 | 0.50–0.75 × A | 25–60 degrees off A |
| Wind sea A | 0.15–0.30 | Shorter | Current wind direction |
| Wind sea B | 0.08–0.18 | 0.65–0.9 × wind sea A | Slightly off wind direction |
| Fine chop | 0.03–0.10 | Shortest geometry scale | Small directional offset |

Scale all amplitudes with the existing SeaStateController. These ratios are starting roles, not absolute wave heights. Keep the existing sea-state profiles and crest/foldover safeguards.

### 38.11.7 Smooth weather transitions without resetting the waves

- Keep wave directions, base wavelengths and phase offsets stable during a weather transition.
- Blend wave amplitudes with `smoothstep` or a smooth interpolation over 8–20 seconds.
- Wind sea may build/decay faster than the main swell, but avoid switching the whole component array instantly.
- When weather turns rough, do not restart the long swell at phase zero. It must continue through the weather change.
- Keep the same wave clock for the mesh, the sampler, moving foam, wakes and any crest-spray effects.
- If a component is being removed, fade its amplitude to zero before removing it from the array.

### 38.11.8 The mesh must have enough vertices for its shortest geometric wave

Do not add very short Gerstner components to a coarse mesh. A practical visual target is approximately 6–8 vertex intervals per smallest geometric wavelength. If the mesh is coarser, keep the shortest movement in the normal map instead. Insufficient mesh resolution creates aliasing, flicker and triangular distortion rather than smooth water.

## 38.12 Foam, normals and reflections remain tied to the same water motion

The previous revision's surface improvements remain active:
- Elongated irregular ripple normal map, low intensity.
- Two fine ripple source patterns pre-combined offline with a normal-aware method if required; do not invent a custom Roblox shader blend.
- Foam only near selected larger, steeper crests and the waterfall impact zone.
- Slightly sharper crests and broad smooth troughs.
- Environment reflections/roughness that shift with the moving wave normals.

For this revision, make sure all visual detail uses the same `waveTime` and region alpha as the large geometry. Foam must not lag behind the crest, normal detail must not move at a completely unrelated speed, and reflection highlights must not remain fixed while the water moves.

Do not let the cave still pool inherit the ocean foam or crest effects. Its only moving detail should be the local boat wake and optional subtle ripple rings around the waterfall's plunge pool.

## 38.13 Build order for this correction

Implement in this order so the AI does not change every subsystem at once:

1. **Capture a baseline.** Save screenshots/video of the current cave, waterfall, sky and ocean. Do not delete the existing working wave geometry.
2. **Fix the portal mesh.** Make the opening a natural arch and test full ship/mast clearance before adding water VFX.
3. **Create the still pool.** Add the separate flat cave water surface and set the cave sampler to constant height/zero velocity.
4. **Add the gate plane.** Place the one authoritative WaterfallGatePlane and BowRef/SternRef references.
5. **Add the reveal gate.** Hide exterior BasePart visuals locally, keep exterior sky preset hidden, request streaming early and reveal only after stern-clear + player-outside + ready marker.
6. **Rebuild waterfall layers.** Add varied cascades, side streams, impact whitewater, foam, splashes and mist. Keep it non-collidable.
7. **Add the water transition band.** Use the same spatial alpha in the mesh renderer and WaterSurfaceSampler; keep wave phases unchanged.
8. **Replace the sky assets.** Create/import a coherent six-face cubemap, then configure the subtle Terrain.Clouds layer and neutral storm lighting.
9. **Tune the wave clock.** Inspect the current periods and update loop. Add medium-frequency waves, then test a shared `WaveTimeScale` between 1.05 and 1.25 only if necessary.
10. **Run multiplayer tests.** Each player's exterior reveal is local; the same ship and wave physics remain shared and authoritative.
11. **Profile on low and high graphics settings.** Verify waterfall particles, cubemap, cloud layer and mesh update do not cause a large frame-time spike.

Do not redesign the rest of the ship, change the sea-state ranges, replace normal maps, or rebuild the entire ocean just to complete this pass.

## 38.14 New acceptance checklist — this revision overrides earlier conflicting checks

### Spawn and hidden-world reveal
- [ ] Every player begins inside the cave, not in the open ocean.
- [ ] Exterior islands/ocean visuals are locally hidden at spawn.
- [ ] The cave and waterfall block unintended lines of sight to Terrain/exterior sky.
- [ ] CaveSky is active until reveal; StormOceanSky is not visible at spawn.
- [ ] Bow entering the waterfall triggers splash and lens droplets only.
- [ ] The server tests the actual `SternRef` against the gate plane.
- [ ] The world does not reveal until the stern is safely outside.
- [ ] Each player must also be outside the gate to reveal their local view.
- [ ] RevealStreamTarget is requested before waterfall arrival.
- [ ] WorldRevealReady is present before unmasking exterior assets.
- [ ] A player who looks backward after reveal still sees a consistent world; the cave is not re-hidden.
- [ ] LocalTransparencyModifier does not disable collisions or change server physics.
- [ ] Terrain is not mistakenly assumed to be hidden by LocalTransparencyModifier.

### Separate still-water pool and ocean handover
- [ ] CaveStillPool is a dedicated visual surface.
- [ ] It does not use the open-ocean Gerstner displacement.
- [ ] Cave WaterSurfaceSampler returns fixed height, up normal and zero water velocity.
- [ ] The ship remains buoyant in the cave using the same probes/force controller.
- [ ] The still-pool and ocean mean levels meet without a visible height step.
- [ ] The wave geometry and the buoyancy sampler use the same transition alpha.
- [ ] Front hull probes transition before aft probes as the ship physically exits.
- [ ] No hard wave phase reset or ship CFrame snap occurs.
- [ ] Normal sailing begins only after stern clear.

### Tunnel and waterfall
- [ ] Portal is an organic irregular arch, not a square/rectangular opening.
- [ ] Full hull, mast, sails, yardarms and rigging clear it under expected pitch/roll.
- [ ] Water starts at a visible high ledge above the opening.
- [ ] Main cascade has varied flow and non-uniform edges.
- [ ] Side rivulets have different width/speed/path from the main curtain.
- [ ] Waterfall colour is natural grey-blue/whitewater, not electric blue.
- [ ] Impact produces irregular splash, foam, whitewater and mist.
- [ ] Waterfall VFX does not collide with the ship.
- [ ] Portal remains sufficiently occluded until the world reveal trigger.

### Sky
- [ ] Six independent skybox faces are assigned and seam-tested.
- [ ] Skybox is coherent through a full 360-degree camera rotation.
- [ ] The current saturated blue-white cloud appearance is gone.
- [ ] Cloud formation is broad, layered and atmospheric with storm towers/anvil structure.
- [ ] Light break is soft, diffuse and restrained.
- [ ] Horizon haze blends distant silhouettes gradually.
- [ ] Native Clouds object is under Terrain and uses modest Cover/Density.
- [ ] Only skybox and native Clouds create clouds; no 3D cloud models or cloud spheres exist.
- [ ] No nonexistent `Sky.Enabled` property or invented custom shader feature is used.

### Wave movement
- [ ] Existing good large-scale geometry remains recognizable.
- [ ] Wave motion uses an uninterrupted synchronized clock.
- [ ] The surface updates in a render-suitable frame phase, not a slow task.wait loop.
- [ ] Long swell remains heavy while mid-frequency wind sea gives the surface more life.
- [ ] Component directions/phases/wavelengths are distinct but deterministic.
- [ ] Wave amplitude and frequency do not change abruptly during sea-state transitions.
- [ ] The visual renderer, sampler, foam and wakes use the same time scale.
- [ ] If WaveTimeScale is increased, it is shared by the physical sampler too.
- [ ] Small geometric waves are not below the mesh's sampling resolution.
- [ ] The ship does not jitter due to excessive high-frequency chop.

---

# PART XXXIX — ADDITIONAL RESEARCH REFERENCES FOR THE SECOND-PASS REVISION

## Roblox sky, clouds and atmosphere
1. [Roblox Creator Hub — Skyboxes](https://create.roblox.com/docs/environment/skybox) — six-face cube construction, seamless edges and celestial-body settings.
2. [Roblox Creator Hub — Sky API](https://create.roblox.com/docs/reference/engine/classes/Sky) — six Skybox face properties and SkyboxOrientation.
3. [Roblox Creator Hub — Dynamic Clouds](https://create.roblox.com/docs/environment/clouds) — Terrain parenting requirement, Cover, Density, Color and GlobalWind-driven movement.
4. [Roblox Creator Hub — Clouds API](https://create.roblox.com/docs/reference/engine/classes/Clouds) — supported properties including Enabled.
5. [Roblox Creator Hub — Atmospheric Effects](https://create.roblox.com/docs/environment/atmosphere) — Density, StartDistance, Offset, haze and relationship to distant object/skybox visibility.
6. [Roblox Creator Hub — Atmosphere API](https://create.roblox.com/docs/reference/engine/classes/Atmosphere) — exact supported Atmosphere settings.
7. [Roblox Creator Hub — Lighting API](https://create.roblox.com/docs/reference/engine/classes/Lighting) — lighting, environment diffuse/specular scales and post-grade context.

## Roblox local reveal, streaming and waterfall effects
8. [Roblox Creator Hub — BasePart API](https://create.roblox.com/docs/reference/engine/classes/BasePart) — LocalTransparencyModifier is local-only and not replicated.
9. [Roblox Creator Hub — Player API](https://create.roblox.com/docs/reference/engine/classes/Player) — RequestStreamAroundAsync for streaming around a future location.
10. [Roblox Creator Hub — Workspace API](https://create.roblox.com/docs/reference/engine/classes/Workspace) — StreamingEnabled and GetServerTimeNow.
11. [Roblox Creator Hub — ContentProvider API](https://create.roblox.com/docs/reference/engine/classes/ContentProvider) — PreloadAsync and preload limitations/best practices.
12. [Roblox Creator Hub — ModelStreamingMode](https://create.roblox.com/docs/reference/engine/enums/ModelStreamingMode) — Atomic, Persistent and other streaming behaviour.
13. [Roblox Creator Hub — Model API](https://create.roblox.com/docs/reference/engine/classes/Model) — LevelOfDetail and streaming controls; visual composite LOD limitations.
14. [Roblox Creator Hub — Create Waterfalls with VFX](https://create.roblox.com/docs/tutorials/use-case-tutorials/vfx/create-waterfalls) — layered cascade rates, splashes, whitewater, foam and mist; also explains waterfall transition/occlusion uses.
15. [Roblox Creator Hub — Beam API](https://create.roblox.com/docs/reference/engine/classes/Beam) — TextureSpeed, TextureLength, curve, width and transparency properties for waterfall flow layers.
16. [Roblox Creator Hub — Terrain API](https://create.roblox.com/docs/reference/engine/classes/Terrain) — Terrain water settings, including shared WaterWaveSize and WaterWaveSpeed properties.
17. [Roblox Creator Hub — RunService API](https://create.roblox.com/docs/reference/engine/classes/RunService) — PreRender and simulation/render scheduling.

## Wave motion
18. [TU Delft Coastal CodeBook — Wave Dispersion](https://coastal.citg.tudelft.nl/book/2a_pre_knowledge_waves.html) — deep-water relation between wavelength, period, gravity and angular frequency.
19. [NVIDIA GPU Gems — Effective Water Simulation from Physical Models](https://developer.nvidia.com/gpugems/gpugems/part-i-natural-effects/chapter-1-effective-water-simulation-physical-models) — combining geometric waves and fine normal detail, Gerstner wave behaviour and stability.
20. [Roblox Developer Forum — Making a Mesh Deformation Ocean](https://devforum.roblox.com/t/making-a-mesh-deformation-ocean/1122587) — community implementation discussion for shared Gerstner formulas, vertex sampling and multi-wave combinations; use as implementation context, not as an official engine guarantee.

**Research transferability:** Roblox Creator Hub references define the supported engine features. TU Delft/NVIDIA support the wave timing and geometry principles. The exact cloud palette, reveal sequencing, transition distance and wave multipliers are project-specific implementation recommendations that must be tuned in the actual Tempest Tide scene.

---

# FINAL SECOND-PASS TARGET

A player first appears inside a large, dark, naturally arched coastal sea cave. The boat rests on a separate calm pool. The outside world and storm sky remain concealed. The waterfall begins high above the irregular cave mouth and looks like moving, falling water with depth, broken streams, spray and impact foam—not a flat neon-blue wall. The ship approaches for the established 5–7 seconds, the bow parts the fall and the full hull passes through. Only after the stern clears, the player is outside and the reveal area is ready does that player's view open to the full exterior world.

As the ship leaves the still pool, the leading buoyancy probes enter the existing storm wave field through a short shared blend band. The visual surface and physical sampler use exactly the same blend and phase. The ship never snaps or loses buoyancy. The open ocean preserves its current good geometry but has a smoother, more fluid time evolution, supported by a deliberate range of wave frequencies rather than one sluggish sheet.

The sky is rebuilt as an original, seamless six-face storm cubemap with broad layered cloud structures, muted storm greys and soft light breaks. Roblox's native dynamic Clouds layer contributes restrained drift. There are no 3D cloud models. Moderate Atmosphere haze gives the exterior horizon depth, but it is not used as a fake world-hiding or rendering-optimization system.

**Spawn concealed. Calm cave pool. Organic arch. Real falling waterfall. Full world reveal only after exit. Cinematic layered storm sky. Existing ocean geometry with smoother, more natural motion.**

---

# PART XL — DEEP WAVE MECHANICS: THE OCEAN FIELD THE SHIP ACTUALLY SAILS ON

**This Part is a technical expansion, not a replacement of the existing ocean.** It adds the physical reasoning, equations, data structures, and implementation tests needed to make the existing Tempest Tide surface more convincing and to make the ship react to it consistently. The existing sea-state profiles, wave geometry, normal-map work, foam guidance, cave/ocean transition and buoyancy controller remain in force unless a subsection below explicitly marks a correction.

## 40.1 The production decision: use an analytical irregular-wave field, not a full fluid solver

The target is a large, continuous, cinematic ocean with a medium sailing ship that responds to it in real time on Roblox clients. The correct production compromise is a hybrid:

1. **Macro surface geometry:** a modest number of deterministic, overlapping directional Gerstner components. These create the actual swell, wind waves, cross-swell and the large crests/troughs visible in the current ocean.
2. **Fine surface appearance:** the existing elongated ripple normal-map approach and carefully controlled roughness/reflections. Fine detail is not fed into the ship physics.
3. **Breaking/foam:** a derived mask from wave steepness, horizontal compression, wind and local depth. Use pooled visual patches/particles rather than a new physical object for every crest.
4. **Ship response:** one rigid-body assembly with distributed buoyancy forces, water-relative drag and damping. Its sampler evaluates the same geometric field as the renderer.
5. **Weather evolution:** wind sea builds and decays over time; swell can remain after local wind weakens. Sea-state profiles change component energy smoothly without restarting the waves.

Do not attempt a full Navier–Stokes fluid simulation in ordinary Luau for this project. Do not build one moving Part or one MeshPart per wave. Do not swap to a new ocean asset. The existing ocean is already visually good at large scale; the main goal is to improve its physical coherence, frequency mix, natural variation and the ship's response.

### System ownership contract

There is one `WaveFieldConfig` and one `WaveField` evaluator. The visible water mesh, ship sampler, wave foam, crest spray, bow wake and debug tools all read the same component set and the same time origin.

| System | Reads the shared field? | May use separate fine detail? |
|---|---|---|
| Visible geometric ocean | Yes, exact component parameters | No different macro phase/frequency |
| `WaterSurfaceSampler` for ship | Yes, exact geometric components | Must ignore normal-only micro ripples |
| Buoyancy probes | Through the sampler | No |
| Crest/foam detector | Yes, height, derivatives and compression | Can add wind/depth rules |
| Wake and splash placement | Yes, surface height, normal and velocity | Can add local VFX noise |
| PBR normal map | Shares `waveTime` and region transition | Yes, higher-frequency detail |
| Still cave pool | A separate constant-height mode | Local boat wake only |

**Never create a visually moving ocean and a separately tuned physics ocean.** If a visual parameter changes, the sampler must read that changed parameter from the same config object.

---

## 41. CRITICAL: establish one consistent Roblox-to-real-world unit scale first

The previous guide uses the approximation `1 stud = 0.28 metres` when converting wave lengths. Roblox's documented standard units also define `1 RMU = 21.952 kg`, `1 stud = 0.28 m`, and water density as `1 RMU/stud³`. Under that standard scale, real-world gravity is approximately:

\[
g_{Roblox}=\frac{9.80665}{0.28}\approx35.02\text{ studs/s}^2
\]

Roblox's default Classic gravity is `196.2 studs/s²`, not the standard-scale real-world value. This is more than five times as strong. If the wave clock is calculated using metric gravity converted through `0.28 m/stud`, but the ship is simulated under `196.2 studs/s²`, the visible wave timing and the ship's physical response are not based on the same gravity.

### 41.1 The AI must inspect Workspace.Gravity before touching ship physics

At project inspection time, record:

```lua
local Workspace = game:GetService("Workspace")
print("Tempest Tide gravity:", Workspace.Gravity, "studs/s^2")
```

Then select exactly one of these paths and record the decision in `WaveFieldConfig`.

**Path A — recommended for physically scaled water:**
- Use the Roblox standard scale (`1 stud = 0.28 m`).
- Set `Workspace.Gravity` to approximately `35.0 studs/s²` using the experience's world settings.
- Use `WaterDensity = 1.0 RMU/stud³` for water.
- Re-test player jumping, falling, character controller movement, ship draft and all existing physics interactions after changing gravity. Do not silently change gravity in a live place without a full gameplay test.
- This makes metric wave dispersion converted into studs consistent with Roblox's rigid-body gravity.

**Path B — retain the current game gravity:**
- If the wider game depends on Classic gravity `196.2`, do not use `9.80665 m/s²` converted through `0.28 m/stud` for the live wave clock.
- Define the wave-field gravity directly as `WaveGravityStuds = Workspace.Gravity` and compute dispersion in studs and seconds from that same value.
- Treat the resulting wavelengths/heights as stylized game-scale values. Do not claim they reproduce real ocean periods at the `0.28 m/stud` scale.
- The hydrostatic buoyancy controller must also use the actual `Workspace.Gravity` when calculating weight and lift. Its density and displaced-volume units must still be consistent.

**Do not mix Path A and Path B.** In particular, do not leave the ocean frequencies based on `9.81 m/s²` while the ship uses `196.2 studs/s²`.

### 41.2 Central unit configuration

Create or extend:

```lua
-- ReplicatedStorage/SharedSystems/PhysicsUnits.lua
local Workspace = game:GetService("Workspace")

local PhysicsUnits = {
    MetersPerStud = 0.28,
    StudsPerMeter = 1 / 0.28,
    KilogramsPerRMU = 21.952,
    WaterDensityRMUPerStud3 = 1.0,
    RealGravityMetersPerSecond2 = 9.80665,
}

-- One policy flag. Set this after inspecting the complete experience.
PhysicsUnits.UseStandardRealisticScale = true

if PhysicsUnits.UseStandardRealisticScale then
    PhysicsUnits.GravityStudsPerSecond2 =
        PhysicsUnits.RealGravityMetersPerSecond2 / PhysicsUnits.MetersPerStud
else
    PhysicsUnits.GravityStudsPerSecond2 = Workspace.Gravity
end

function PhysicsUnits.MetersToStuds(value)
    return value * PhysicsUnits.StudsPerMeter
end

function PhysicsUnits.StudsToMeters(value)
    return value * PhysicsUnits.MetersPerStud
end

function PhysicsUnits.MetersPerSecondToStudsPerSecond(value)
    return value * PhysicsUnits.StudsPerMeter
end

return PhysicsUnits
```

If Path A is chosen, the AI must set the actual Workspace gravity in Studio to match `PhysicsUnits.GravityStudsPerSecond2`. The module does not itself change the Workspace property. If Path B is chosen, set `UseStandardRealisticScale = false`, and all wave calculations must use `Workspace.Gravity` in studs units.

### 41.3 Unit audit checklist

- [ ] `Workspace.Gravity` is recorded.
- [ ] The selected unit path is recorded in the project config.
- [ ] All wave wavelengths are in studs inside runtime Luau.
- [ ] All wave angular frequencies are in radians per second.
- [ ] All phases are dimensionless radians.
- [ ] All force values use RMU·stud/s².
- [ ] Water density is in RMU/stud³.
- [ ] Buoyancy volume is in stud³.
- [ ] No code multiplies by `0.28` twice.
- [ ] No code feeds wavelength in metres to a function expecting studs.
- [ ] Wave gravity and ship gravity come from the same selected policy.

---

## 42. Wave vocabulary the implementation must not confuse

A wave field is defined by several distinct quantities. The AI must keep them separate in names, config, UI and debug output.

| Quantity | Symbol | Meaning | Common mistake |
|---|---|---|---|
| Amplitude | `A` or `a` | Mean-waterline to crest height for one sinusoidal component | Calling it full crest-to-trough height |
| Wave height | `H` | Crest-to-trough vertical distance for one wave | Treating it as amplitude |
| Wavelength | `lambda` | Horizontal distance between successive crests | Confusing it with wave travel distance per second |
| Period | `T` | Time between crests passing a fixed point | Treating it as the animation loop duration of the whole ocean |
| Frequency | `f` | Cycles per second, `1/T` | Using cycles/s where radians/s are required |
| Angular frequency | `omega` | `2*pi/T` radians/s | Forgetting the `2*pi` |
| Wavenumber | `k` | `2*pi/lambda` radians/stud | Using `lambda` directly in the phase |
| Phase | `theta` | Current position within one wave cycle | Randomizing it each frame |
| Phase speed | `cp` | Speed of individual crests | Assuming this is the speed at which swell energy travels |
| Group velocity | `cg` | Speed of the wave packet/energy group | Setting wave crest speed equal to swell arrival speed |
| Significant wave height | `Hs` or `Hm0` | Statistical sea-state height, not one component's height | Setting one component amplitude equal to Hs |
| Directional spread | `D(theta)` | Distribution of wave energy around a mean direction | Giving all components exactly one direction |

For a regular sinusoidal component:

\[
H=2A,\qquad k=\frac{2\pi}{\lambda},\qquad \omega=\frac{2\pi}{T}
\]

For an irregular sea, many components overlap. A local crest can be much higher than any one component because their phases temporarily reinforce each other.

### 42.1 Significant wave height is a statistical descriptor

For a spectral surface-elevation variance `m0`:

\[
H_s\approx H_{m0}=4\sqrt{m_0}
\]

The equivalent time-domain description is the average height of the highest one-third of individual waves in a sufficiently long record. It is not the maximum wave, not the vertical displacement of the water mesh and not one sine amplitude.

For the discrete component generator in this guide, the target variance is:

\[
m_0=\frac{H_s^2}{16}
\]

Each component with amplitude `A_i` contributes variance `A_i²/2` when phases are treated as uniformly distributed. Therefore the component set should be normalized so:

\[
\sum_i\frac{A_i^2}{2}=\frac{H_s^2}{16}
\]

This gives a principled starting calibration for the total field. Gerstner horizontal choppiness changes the visual shape and crest distribution, so always verify the actual sampled crest/trough statistics after applying choppiness.

---

## 43. Dispersion: why long ocean swells move differently from short chop

Gravity waves are dispersive: their propagation speed depends on wavelength and water depth. This is one of the most important reasons a natural ocean does not look like one synchronized sheet.

The general linear gravity-wave dispersion relation is:

\[
\omega^2=gk\tanh(kh)
\]

where:
- `g` is gravitational acceleration in the chosen world-unit system;
- `k` is wavenumber;
- `h` is local water depth measured down from mean water level;
- `omega` is angular frequency.

The phase speed is:

\[
c_p=\frac{\omega}{k}
\]

The group speed is:

\[
c_g=\frac{d\omega}{dk}=\frac12c_p\left(1+\frac{2kh}{\sinh(2kh)}\right)
\]

### 43.1 Deep-water approximation

For deep water, approximately `h > lambda/2`, `tanh(kh)` approaches 1:

\[
\omega=\sqrt{gk},\qquad k=\frac{\omega^2}{g}
\]

\[
\lambda=\frac{gT^2}{2\pi},\qquad T=\sqrt{\frac{2\pi\lambda}{g}}
\]

In deep water the group velocity is approximately half the phase velocity:

\[
c_g\approx\frac12c_p
\]

This means the visible crest train travels faster than the energy envelope/group. Long-period swell components travel out ahead of short-period components after leaving their storm source. A swell that reaches Tempest Tide's ocean should therefore feel broad and organized, while the local wind sea can be shorter and more active.

### 43.2 Approximate standard-scale examples

Using `g = 35.02 studs/s²` (the standard Roblox scale at `0.28 m/stud`) and deep-water dispersion:

| Wavelength | Approximate period | Role |
|---:|---:|---|
| 60 studs | 3.28 s | short wave / strong wind sea |
| 100 studs | 4.23 s | medium wind sea |
| 150 studs | 5.19 s | intermediate swell |
| 200 studs | 5.99 s | long, ship-carrying swell |
| 240 studs | 6.57 s | large swell |
| 300 studs | 7.34 s | very broad swell |
| 400 studs | 8.47 s | slow ocean swell |

These are wave periods in the chosen standard physical scale, not promises about the exact visual result. They assume deep water and must be recalculated when a different gravity path is selected.

### 43.3 Intermediate and shallow water

- Deep water: approximately `h > lambda/2`.
- Intermediate water: approximately `lambda/20 < h < lambda/2`.
- Shallow water: approximately `h < lambda/20`.

As waves enter shallower water, the finite-depth dispersion relation changes wave speed and wavelength. Wave period remains approximately conserved while wavelength and direction change. Shoaling can increase height as group speed slows; refraction bends wave direction as the propagation speed varies with depth. Breaking and bottom friction then dissipate energy.

For Tempest Tide's vast open-ocean gameplay field, a deep-water approximation is appropriate for most of the main field. Near islands, reefs, shoals and the cave entrance, add an optional depth-aware transformation zone rather than forcing the entire ocean to solve a variable-depth equation on every vertex.

### 43.4 Precompute; do not solve finite-depth dispersion for every vertex every frame

For a fixed wave component and an area with fixed representative depth, solve `omega² = g*k*tanh(k*h)` once at configuration time and store `K`, `Omega`, `Lambda`, `PhaseSpeed` and `GroupSpeed` on the component. If the ocean is partitioned into a few depth zones, build one component set per zone. Interpolate between the neighbouring zone parameters smoothly. Never run Newton iterations per vertex in the render loop.

---

## 44. Represent the ocean as a spectrum, then discretize it into a manageable wave set

A real sea is not a collection of six perfect sine waves with equal spacing. Its energy is spread over many frequencies and directions. A wave spectrum describes how much surface-elevation variance belongs to each frequency band. The game does not need hundreds of runtime waves, but it benefits from choosing its components using spectral principles.

### 44.1 Pierson–Moskowitz versus JONSWAP

Use the following conceptual division:

- **Pierson–Moskowitz (PM):** a useful model for a fully developed sea where the wind has acted for a sufficiently long fetch and duration.
- **JONSWAP:** a useful model for a developing, fetch-limited wind sea. It has a more pronounced spectral peak and can represent a storm sea that is still building.
- **Swell:** treat separately from the local wind sea. It may come from a distant storm and can remain organized while local wind changes.
- **Cross-swell:** treat as another directional energy partition, not as random distortion of the primary swell.

For the project's storm atmosphere and local storm sea, JONSWAP is the best conceptual starting point for wind sea. A separate long-swell partition gives better control over the ship-carrying motion. These models are design tools, not an instruction to execute a complete forecasting model inside the Roblox client.

### 44.2 JONSWAP spectral shape

One common angular-frequency form is:

\[
S_J(\omega)=S_{PM}(\omega)\,\gamma^{\exp\left[-\frac12\left(\frac{\omega-\omega_p}{\sigma\omega_p}\right)^2\right]}
\]

with:

\[
S_{PM}(\omega)\propto \omega^{-5}\exp\left[-\frac54\left(\frac{\omega_p}{\omega}\right)^4\right]
\]

and:

\[
\sigma=\begin{cases}0.07,&\omega\leq\omega_p\\0.09,&\omega>\omega_p\end{cases}
\]

`omegaP = 2*pi/Tp` is the peak angular frequency. `gamma` controls how strongly the spectral peak is enhanced; a value near 3.3 is a common representative starting point for JONSWAP. A value of 1 removes the peak enhancement and approaches the PM form.

The exact coefficient convention differs among published spectrum formulations, especially between frequency `f` and angular frequency `omega`. Do not copy a formula written for `f` into a function that expects `omega` without applying the Jacobian conversion. The practical builder below uses the spectrum as a *shape*, then normalizes the discrete components to the requested `Hs`; this avoids a common coefficient/unit mistake.

### 44.3 Convert spectral energy into component amplitudes

For an angular-frequency bin centred at `omega_i`, with width `deltaOmega`:

\[
E_i=S_J(\omega_i)\Delta\omega
\]

A sinusoidal component contributes variance `A_i²/2`, so an initial component amplitude is:

\[
A_i=\sqrt{2E_i}
\]

After truncating the spectrum to a finite number of components, normalize the amplitudes so the total variance matches `Hs²/16`:

\[
scale=\sqrt{\frac{H_s^2/16}{\sum_i A_i^2/2}},\qquad A_i\leftarrow scale\,A_i
\]

This is the correct way to keep a 10-component approximation's total energy comparable when the component count or frequency limits change.

### 44.4 Recommended spectral component counts

For a Roblox game, start with:
- 6–8 components for the dominant long-swell partition;
- 4–6 components for the local wind-sea partition;
- 2–4 components for a cross-swell partition only when the weather director calls for it;
- normal-map detail for the shortest ripple bands.

That gives roughly 10–16 geometric components for the full field. Use the lowest count that preserves the existing appearance. If the current renderer is already stable with 6–10 components, do not double the count without profiling. Spectral reasoning improves how components are chosen; it does not require a high wave count.

### 44.5 Directional spreading

Waves do not all travel in exactly the same direction. Wind waves generally cluster around the wind direction with some spread. Swell can arrive from a different direction. Use:
- a dominant swell direction and narrow spread;
- a wind-sea direction aligned broadly with the current storm wind but with a wider spread;
- optionally one smaller cross-swell peak at a clearly different direction.

The direction convention in code must be explicit: `Direction` points in the direction the wave crest pattern propagates across the world XZ plane. Do not mix this with the meteorological convention that names where wind/waves come *from*. Convert a “from” heading to a propagation vector once in the weather director.

### 44.6 Random phases must be deterministic

Generate phases once from a fixed seed during configuration/build time. The same seed and config must produce the same ocean for every client. Do not call `math.random()` from the frame update. Do not randomize wave direction or phase every frame. A stable set of different frequencies and phases automatically produces natural interference and wave groups.

---

## 45. Luau: deterministic JONSWAP-shaped component builder

This builder is an **optional authoring helper**. Use it to generate a sensible fixed component set at startup or offline, then keep the resulting configuration immutable during play. If the existing wave array already looks good, use its existing wavelengths and phases and apply the calibration/diagnostic sections below instead of replacing it.

```lua
-- ReplicatedStorage/SharedSystems/WaveSpectrumBuilder.lua
-- Builds a small deterministic directional component set from a JONSWAP-shaped spectrum.
-- The result is a set of Gerstner components in STUDS and SECONDS.

local Builder = {}

local function safeNormalize(value, fallback)
    if value <= 1e-12 then
        return fallback
    end
    return value
end

local function jonswapShape(omega, omegaPeak, gamma)
    omega = math.max(omega, 1e-4)
    omegaPeak = math.max(omegaPeak, 1e-4)

    local sigma = if omega <= omegaPeak then 0.07 else 0.09
    local normalizedOffset =
        (omega - omegaPeak) / (sigma * omegaPeak)

    local peakEnhancement = math.exp(-0.5 * normalizedOffset * normalizedOffset)
    local ratio = omegaPeak / omega

    -- Shape only. Final amplitudes are normalized to requested Hs below.
    local base = (omega ^ -5) * math.exp(-1.25 * ratio ^ 4)
    return base * (gamma ^ peakEnhancement)
end

function Builder.BuildJONSWAP(options)
    assert(type(options) == "table", "options table is required")

    local gravity = assert(options.GravityStuds, "GravityStuds required")
    local peakPeriod = assert(options.PeakPeriodSeconds, "PeakPeriodSeconds required")
    local significantHeightStuds = assert(options.HsStuds, "HsStuds required")

    local count = math.clamp(options.ComponentCount or 8, 4, 16)
    local gamma = math.clamp(options.Gamma or 3.3, 1.0, 7.0)
    local spreadDegrees = math.clamp(options.DirectionSpreadDegrees or 18, 0, 60)
    local baseDirection = options.Direction or Vector2.new(1, 0)
    assert(baseDirection.Magnitude > 1e-4, "Direction must not be zero")
    baseDirection = baseDirection.Unit

    local omegaPeak = 2 * math.pi / peakPeriod
    local omegaMin = omegaPeak * (options.MinOmegaRatio or 0.55)
    local omegaMax = omegaPeak * (options.MaxOmegaRatio or 2.40)
    local deltaOmega = (omegaMax - omegaMin) / count
    local random = Random.new(options.Seed or 1701)

    local raw = {}
    local rawVariance = 0

    for index = 1, count do
        local omega = omegaMin + (index - 0.5) * deltaOmega
        local energyShape = jonswapShape(omega, omegaPeak, gamma) * deltaOmega
        local rawAmplitude = math.sqrt(math.max(2 * energyShape, 0))

        local angle = math.rad(
            random:NextNumber(-spreadDegrees, spreadDegrees)
        )
        local cosAngle = math.cos(angle)
        local sinAngle = math.sin(angle)
        local direction = Vector2.new(
            baseDirection.X * cosAngle - baseDirection.Y * sinAngle,
            baseDirection.X * sinAngle + baseDirection.Y * cosAngle
        ).Unit

        -- Deep-water relation. Use a finite-depth solve only when this partition
        -- is deliberately assigned to a shallow/intermediate depth zone.
        local waveNumber = (omega * omega) / gravity
        local wavelength = (2 * math.pi) / waveNumber

        table.insert(raw, {
            Amplitude = rawAmplitude,
            Omega = omega,
            K = waveNumber,
            Wavelength = wavelength,
            Direction = direction,
            Phase = random:NextNumber(0, 2 * math.pi),
        })

        rawVariance += 0.5 * rawAmplitude * rawAmplitude
    end

    local targetVariance = (significantHeightStuds * significantHeightStuds) / 16
    local scale = math.sqrt(targetVariance / safeNormalize(rawVariance, 1e-12))

    local steepnessSum = 0
    for _, component in ipairs(raw) do
        component.Amplitude *= scale
        steepnessSum += component.K * component.Amplitude
    end

    -- The same Q for each component is conservative. The sum of Q*k*A
    -- is kept below the project foldover limit.
    local requestedChoppiness = math.clamp(options.Choppiness or 0.55, 0, 1)
    local totalChopBudget = math.min(
        requestedChoppiness,
        0.80 / math.max(steepnessSum, 1e-5)
    )

    for _, component in ipairs(raw) do
        component.Q = totalChopBudget
        component.DirectionX = component.Direction.X
        component.DirectionZ = component.Direction.Y
        component.Direction = nil
    end

    return raw
end

return Builder
```

**Integration rules:**
- `HsStuds = HsMeters / MetersPerStud` when the standard physical scale is selected.
- `GravityStuds = Workspace.Gravity` only when Path B is selected, or the standard-scale gravity from `PhysicsUnits` under Path A.
- Use a different `Seed` per fixed partition, not a fresh random seed every time weather changes.
- A wave component's `Omega`, `K` and `Phase` remain stable. Sea-state transitions change its amplitude multiplier, not its phase clock.
- This builder produces a deep-water frequency-to-wavenumber mapping. Do not use it unchanged for a shallow reef zone; use the finite-depth solver and precompute the local component constants.

---

## 46. Gerstner mechanics: sharper crests without ugly foldovers

A standard sine wave gives rounded crests and troughs. Gerstner displacement adds horizontal movement toward/away from crests, concentrating vertices around crests and making them sharper while broadening the trough shape. This is useful for Tempest Tide's large rolling swells.

For one component, with undeformed parameter position `x0 = (x,z)` and direction `D`:

\[
\theta=k(D\cdot x_0)-\omega t+\phi
\]

\[
P(x_0,t)=\left(x_0-QA D\sin\theta,\;A\cos\theta\right)
\]

The horizontal displacement amount is `Q*A`. The wave is not simply being moved along the XZ plane; the parameterized surface itself is being compressed and stretched.

### 46.1 Use a total steepness budget, not independent maximums

A common failure is to tune each Gerstner component to a strong choppiness value independently. Even if each individual component looks acceptable, their combined horizontal displacements can make the surface fold over itself.

Use the conservative budget:

\[
\sum_i Q_i k_i A_i\leq0.80
\]

Treat `0.80` as a safe production starting ceiling for this project, not a universal mathematical limit for every possible direction layout. Reduce it if the mesh or derivative field begins to fold. Never increase `Q` simply because the crests need to look taller; increase amplitude or use a different wavelength within the selected sea-state profile instead.

The AI must check the horizontal Jacobian determinant during debug sampling. If the determinant reaches zero or becomes negative, the parameterized surface is locally folding. This must be fixed before ship buoyancy or foam is tuned.

### 46.2 Keep crests slightly sharper and troughs broad

- Use moderate Gerstner horizontal displacement for dominant swell and medium wind sea.
- Keep the total choppiness budget conservative.
- Use more than one wavelength so a primary crest is occasionally sharpened by a smaller component.
- Do not add a sharp triangular ridge mesh over every crest.
- Do not use a sawtooth waveform. It creates a mechanical/artificial sea.
- Keep fine ripple texture low amplitude; it does not need to affect ship forces.

### 46.3 A wave's phase, crest travel and water-particle movement are different

The crest travels horizontally at phase speed. A floating object does not simply move with the crest at that speed. Water particles move in orbital paths around the mean position, with smaller motion at depth. A ship responds to the pressure and buoyancy field across its hull, and its inertia causes a different motion from the wave particle orbit.

This distinction is crucial. **Never set the ship's forward velocity equal to the Gerstner phase velocity.** Use the wave field for buoyancy, local flow and relative drag. The ship's own surge speed comes from propulsion, wind, rudder, current and inertia.

---

## 47. A shared, derivative-aware wave evaluator

The current guide already requires a `WaterSurfaceSampler.Sample(worldPosition, time)` API. This expanded version defines exactly which values should be returned. Keep the existing module name if it is already integrated; extend it rather than creating a conflicting second sampler.

Required output:

```lua
{
    Height = number,          -- world Y height at query X/Z
    Normal = Vector3,          -- smooth upward world-space surface normal
    Velocity = Vector3,        -- surface kinematic velocity from same field
    BreakingPotential = number,-- 0..1 derived diagnostic/foam mask
    Compression = number,     -- 0..1 derived from horizontal Jacobian
    Valid = boolean,
}
```

The sampler must use the same mean water level, component amplitudes, wavelengths, directions, phases, Q factors, region blend and effective wave time as the visible geometry.

### 47.1 Exact derivatives for the current Gerstner convention

For the convention used in this guide:

\[
P_x=\left(1-QAkD_x^2\cos\theta,\;-AkD_x\sin\theta,\;-QAkD_xD_z\cos\theta\right)
\]

\[
P_z=\left(-QAkD_xD_z\cos\theta,\;-AkD_z\sin\theta,\;1-QAkD_z^2\cos\theta\right)
\]

Sum the contribution of every wave onto the base derivatives `(1,0,0)` and `(0,0,1)`. Then compute:

\[
N=normalize(P_z\times P_x)
\]

For a flat plane, this order points upward. Verify the normal on an actual single-wave test before enabling it in production. A reversed cross product makes the surface face downward and breaks foam orientation/lighting.

### 47.2 Exact surface kinematic velocity for this convention

For one component:

\[
V_i=\left(QA\omega D_x\cos\theta,\;A\omega\sin\theta,\;QA\omega D_z\cos\theta\right)
\]

Sum these vectors. This is the velocity of the parameterized Gerstner surface point at that phase, using the same sign convention as the displacement formula. It is not a universal substitute for all fluid particle velocities at every subsurface depth; use the depth-aware orbital approximation in Section 48 for submerged drag when desired.

### 47.3 Invert horizontal displacement for a world-space query

Gerstner waves shift points horizontally. The boat probe gives a world X/Z coordinate, but the evaluator is parameterized by undeformed X/Z. A direct phase calculation at world X/Z can be slightly wrong when choppiness is strong.

Use a small fixed-point correction:
1. `parameterXZ = worldXZ`.
2. Evaluate total horizontal displacement at `parameterXZ` and the shared time.
3. Set `parameterXZ = worldXZ - displacementXZ`.
4. Repeat 3–5 times.
5. Evaluate final height, derivatives, normal, velocity and compression at the corrected parameter.

The same inversion convention must be used by renderer and sampler. If the current mesh renderer uses vertical-only displacement, do not add horizontal inversion only to the ship sampler; preserve the renderer's actual implementation.

### 47.4 Luau implementation skeleton for analytic Gerstner sampling

This is a clear reference implementation for the evaluator. Integrate it with the current field config. It intentionally avoids Instances, raycasts and dynamic allocations per wave. It is suitable for a compact fixed component array.

```lua
-- ReplicatedStorage/SharedSystems/GerstnerWaveMath.lua
local WaveMath = {}

local function evaluateParameter(x, z, time, components, meanY)
    local displacementX = 0
    local displacementZ = 0
    local height = meanY

    local dPdx = Vector3.new(1, 0, 0)
    local dPdz = Vector3.new(0, 0, 1)
    local velocity = Vector3.zero
    local steepnessSum = 0

    for _, wave in ipairs(components) do
        local dx = wave.DirectionX
        local dz = wave.DirectionZ
        local amplitude = wave.Amplitude
        local waveNumber = wave.K
        local omega = wave.Omega
        local q = wave.Q or 0

        local theta = waveNumber * (dx * x + dz * z)
            - omega * time
            + wave.Phase

        local s = math.sin(theta)
        local c = math.cos(theta)
        local qA = q * amplitude
        local qAkC = qA * waveNumber * c
        local akS = amplitude * waveNumber * s

        displacementX -= qA * dx * s
        displacementZ -= qA * dz * s
        height += amplitude * c

        dPdx += Vector3.new(
            -qAkC * dx * dx,
            -akS * dx,
            -qAkC * dz * dx
        )

        dPdz += Vector3.new(
            -qAkC * dx * dz,
            -akS * dz,
            -qAkC * dz * dz
        )

        velocity += Vector3.new(
            qA * omega * dx * c,
            amplitude * omega * s,
            qA * omega * dz * c
        )

        steepnessSum += waveNumber * amplitude
    end

    local horizontalJacobian =
        dPdx.X * dPdz.Z - dPdz.X * dPdx.Z

    local compression = math.clamp(1 - horizontalJacobian, 0, 1)
    local normal = dPdz:Cross(dPdx)
    if normal.Magnitude > 1e-5 then
        normal = normal.Unit
    else
        normal = Vector3.yAxis
    end

    return {
        DisplacementXZ = Vector2.new(displacementX, displacementZ),
        Height = height,
        Normal = normal,
        Velocity = velocity,
        Compression = compression,
        HorizontalJacobian = horizontalJacobian,
        SteepnessSum = steepnessSum,
    }
end

function WaveMath.Sample(worldPosition, time, components, meanY)
    local parameterX = worldPosition.X
    local parameterZ = worldPosition.Z
    local result

    -- Bounded iteration count: predictable cost per sample.
    for _ = 1, 4 do
        result = evaluateParameter(
            parameterX,
            parameterZ,
            time,
            components,
            meanY
        )
        parameterX = worldPosition.X - result.DisplacementXZ.X
        parameterZ = worldPosition.Z - result.DisplacementXZ.Y
    end

    result = evaluateParameter(
        parameterX,
        parameterZ,
        time,
        components,
        meanY
    )

    -- This is an artistically useful compression signal, not a complete
    -- hydrodynamic breaking solver. Tune the thresholds after viewing foam.
    local breakingPotential = math.clamp(
        (result.Compression - 0.12) / 0.45,
        0,
        1
    )

    result.BreakingPotential = breakingPotential
    result.LocalSteepness = math.clamp(result.SteepnessSum, 0, 1)
    result.Valid = true
    return result
end

return WaveMath
```

**Integration warning:** The code above uses `Vector3.yAxis` and `Vector3.zero`, supported Luau Vector3 constants. The AI must not create a new `VectorForce` inside `Sample`. The sampler is a pure calculation. All force Instances are created once in the ship setup/controller.

### 47.5 Renderer/sampler parity test

Create a temporary debug marker at 6–10 fixed ocean sample positions. For each point, compare:
- the sampled height with the deformed mesh surface height;
- sampled normal with the visible surface orientation;
- sampled velocity with finite-difference movement of that same visible surface point over a tiny time step.

Suggested debug labels:
`HeightError`, `NormalAngleError`, `VelocityError`, `HorizontalJacobian`, `WaveTime`, `RegionBlend`.

The sampler must remain within a small visual tolerance. Do this before tuning the ship. If the boat is moving incorrectly because the sampler differs from the renderer, more buoyancy tuning will only hide the real bug.

---

## 48. Water-particle orbital motion, depth and currents

The surface itself moves, but water beneath it also moves. In linear deep-water theory, a water particle follows an approximately circular orbital path whose size decays with depth. In finite depth, the orbit becomes elliptical and is influenced by the seabed.

For one deep-water component, with vertical coordinate `z` measured upward from mean water level (`z <= 0` below the surface), the approximate first-order fluid velocities are:

\[
u=A\omega e^{kz}\cos\theta\]

\[
w=A\omega e^{kz}\sin\theta\]

where `u` is horizontal velocity along the wave propagation direction and `w` is vertical velocity.

### 48.1 Use depth-aware water velocity for drag

The current sampler returns a surface kinematic velocity. That is useful for wake alignment and surface effects. For buoyancy probes that are below the waterline, an optional depth-aware flow approximation is more appropriate:

\[
V_{orbital}(z)=A\omega e^{-k d}\left(\cos\theta\,D_x,\;\sin\theta,\;\cos\theta\,D_z\right)
\]

where `d = -z` is the probe's depth below mean water level. This exponential is the deep-water approximation. Do not use it for shallow zones, where the finite-depth `cosh/sinh` velocity profile is needed.

A simplified implementation:

```lua
local function approximateDeepWaterOrbitalVelocity(
    wave,
    phase,
    depthBelowMeanLevel
)
    local attenuation = math.exp(-wave.K * math.max(depthBelowMeanLevel, 0))
    local magnitude = wave.Amplitude * wave.Omega * attenuation

    local horizontal = magnitude * math.cos(phase)
    local vertical = magnitude * math.sin(phase)

    return Vector3.new(
        horizontal * wave.DirectionX,
        vertical,
        horizontal * wave.DirectionZ
    )
end
```

The AI must use one of two consistent paths:
- Keep the existing `water.Velocity` surface velocity for all probes initially; this is simpler and often sufficient for a game ship.
- Add `SampleFluidVelocityAtDepth()` and use that for submerged drag once the baseline is stable.

Do not add both paths together or double-count wave velocity.

### 48.2 Add a slow background current separately

A wind/current system is not the same as the wave crest pattern. Represent the background current as a low-speed vector:

`CurrentVelocity = Vector3.new(currentX, 0, currentZ)`

Then:

`WaterVelocity = CurrentVelocity + WaveOrbitalVelocity`

Use the same current in ship drag, foam drift, floating debris and wake direction. The ship should not be dragged at the wave phase speed.

### 48.3 Optional Stokes drift for persistent surface drift

Nonlinear waves can create a small net mass transport in the direction of propagation called Stokes drift. In deep-water, second-order approximation for one component at the surface is of order:

\[
U_s\approx\omega k A^2
\]

This is smaller than the oscillating orbital velocity and should be used as a slow current/wake bias, not a strong propulsion force. For the Tempest Tide ship, add it only after basic wave-relative drag is stable. Do not make the ship accelerate forward at `U_s` without drag or current calibration.

---

## 49. Wind sea, swell, fetch, duration and why the sea should remember the storm

Ocean waves are generated by wind transferring energy into the water. A developing wind sea depends on wind speed, the time the wind has acted (duration), and the fetch (distance over which the wind has blown). It does not instantly become a fully developed storm just because the weather controller switched to `VeryRough`.

### 49.1 Keep swell and wind sea as separate partitions

**Long swell:**
- Longer wavelengths and periods.
- Usually more organized and directionally narrow.
- Carries the large ship up and down.
- Should persist even after local wind weakens.
- Changes more slowly than local chop.

**Local wind sea:**
- Shorter waves with more variable direction and steeper surface shape.
- Responds to the current storm wind direction and strength.
- Builds and decays faster than swell.
- Adds the continuous lively motion missing when the ocean feels like one slow sheet.

**Cross-swell:**
- A secondary directional energy peak.
- Can come from a distant weather system.
- Creates occasional diagonal crests, roll and changing wave faces.
- Should not be a random 90-degree component at full amplitude all the time.

### 49.2 A game-friendly wind-sea growth filter

Use a smoothed state variable instead of instantly changing amplitudes:

```lua
local function exponentialApproach(current, target, dt, timeConstant)
    local tau = math.max(timeConstant, 0.01)
    local alpha = 1 - math.exp(-dt / tau)
    return current + (target - current) * alpha
end
```

Suggested starting response times (gameplay tuning, not universal ocean constants):
- Wind sea building: 20–45 seconds.
- Wind sea decaying: 45–120 seconds.
- Dominant swell amplitude/direction changes: 90–240 seconds.
- Short chop response: 5–15 seconds.

The `WeatherDirector` converts wind state, duration and fetch category into target amplitude multipliers and feeds these filters. The `SeaStateController` remains the gameplay-facing profile controller. Do not make both controllers independently overwrite wave amplitudes.

### 49.3 Preserve storm memory

When the wind falls from `VeryRough` to `Moderate`, the long swell should not disappear instantly. Keep the swell partition and phase running, while the local wind-sea and chop fade more quickly. This makes the ocean feel like a large environment with memory instead of a collection of cosmetic presets.

### 49.4 Wind direction conventions

Roblox `Workspace.GlobalWind` controls certain native effects and clouds. It is not by itself a physical ocean wind solver. The wave config must store its own `WindDirectionXZ` and `WindSpeed` values, preferably synchronized with the WeatherDirector. Ensure that a wind described as “from the west” creates waves travelling generally eastward, unless the project intentionally uses a different convention.

---

## 50. Wave groups and occasional large sets

The larger waves in a storm are not evenly spaced like a ruler. Multiple frequency components with different phases naturally interfere. At some points they reinforce and form a group; at others they partially cancel. This is called wave-group modulation in the simplified visual sense used here.

The AI should create this effect by:
1. Maintaining a fixed collection of different wavelengths and phase offsets.
2. Allowing component crests to align naturally.
3. Keeping a coherent dominant swell direction.
4. Using a separate smaller cross-swell/wind-sea partition.
5. Avoiding arbitrary per-wave scale changes that pop from one crest to the next.

Do not add an animated “big wave every 20 seconds” mesh. The natural interference will already create sets. If a rare gameplay event needs a larger set, smoothly raise the long-swell partition's amplitude over several cycles while preserving its phase, then decay it after the event. This is a game event layered over a continuous sea, not a replacement for wave-group physics.

A rogue/freak wave is a statistical outlier, not a regular large wave that repeats at a fixed interval. If the game uses such an event, make it rare and telegraphed; do not permanently tune the whole ocean to that extreme.

---

## 51. Shallow-water transformation around islands and reefs (optional advanced layer)

The majority of the open storm ocean can use deep-water dispersion. Near islands or shallow banks, depth affects wave speed and shape. The AI can add a low-resolution depth field to influence only the nearshore water.

### 51.1 Finite-depth wavenumber

For a given `omega` and representative depth `h`, solve:

\[
f(k)=gk\tanh(kh)-\omega^2=0
\]

Newton iteration:

\[
k_{n+1}=k_n-\frac{gk_n\tanh(k_nh)-\omega^2}{g\left[\tanh(k_nh)+k_nh\,sech^2(k_nh)\right]}
\]

Initial guess:

`k0 = omega^2 / g` (the deep-water value).

Run 5–8 iterations once when building the zone config, not per vertex. Clamp each iteration to a positive safe `k`.

### 51.2 Shoaling amplitude (optional simplified approximation)

Where no energy is lost and refraction is ignored, wave-energy flux conservation suggests height scales approximately with inverse square root of group velocity:

\[
H_2\approx H_1\sqrt{\frac{c_{g1}}{c_{g2}}}
\]

For a ray that refracts, the ray-tube width/directional factor also matters. Do not use the simple formula as an exact solution around a complicated island. For the game, clamp the shoaling multiplier, for example to `0.8–1.35`, and use it as a gradual artistic effect.

### 51.3 Refraction

As group/phase speed changes with depth, waves bend. A visually useful approximation is to nudge the local wave direction gradually toward alignment with depth contours, but do not recompute direction independently for every mesh vertex. Use a coarse region grid or a few direction zones and blend them smoothly.

### 51.4 Depth-limited breaking

A simplified rule for visual breakers is that a wave cannot grow without bound in shallow water. A common approximate breaker index is `H/h` around `0.78`, though actual values depend on slope, wave period and the breaker type. Use this only as a threshold for foam/whitewater probability, not as a perfect physical solver.

If the open-ocean play area is intentionally deep, this entire section can be deferred. It is mainly useful for coastal islands, beaches, reefs and narrow sea passages.

---

## 52. Breaking waves, crest foam, whitecaps and spray

The ocean should not be uniformly white or covered in foam. Foam belongs where wave crests become steep/break, where wind creates whitecaps, where waves collide with the ship, and where water impacts rock or the waterfall plunge pool.

### 52.1 Deep-water steepness limit

A classical limiting deep-water steepness is approximately:

\[
\frac{H}{\lambda}\approx0.14
\]

A real breaking criterion also depends on water depth, current and nonlinear shape. Use the number as a physical upper-limit reference, not a magic game threshold. A visually useful system should begin adding foam *before* the limit, then increase whitewater as compression/steepness grows.

### 52.2 Combine four inputs for a breaking/foam score

A robust game mask can combine:
1. **Local compression:** from the Gerstner horizontal Jacobian (crest vertices crowd together).
2. **Local steepness:** from surface derivatives and component steepness.
3. **Wind forcing:** stronger storm wind increases small whitecaps even away from a large swell crest.
4. **Depth limit:** shallow areas break more readily when wave height approaches a fraction of depth.

Do not decide whitewater from height alone. A tall, long swell may remain smooth; a shorter steep wind sea may break.

Recommended conceptual score:

```lua
local function calculateFoamScore(data, windFactor, depthFactor)
    local compression = math.clamp(data.Compression or 0, 0, 1)
    local steepness = math.clamp(data.LocalSteepness or 0, 0, 1)
    local wind = math.clamp(windFactor or 0, 0, 1)
    local shallow = math.clamp(depthFactor or 0, 0, 1)

    local crestFoam = math.clamp(
        (compression - 0.10) / 0.42,
        0,
        1
    )
    local steepFoam = math.clamp(
        (steepness - 0.06) / 0.10,
        0,
        1
    )

    local score = math.max(
        crestFoam * steepFoam,
        wind * 0.18,
        shallow * steepFoam
    )

    return math.clamp(score, 0, 1)
end
```

The numeric thresholds are artistic starting points for the chosen Gerstner representation. They are not universal physical constants. Tune by comparing the mask to the existing wave appearance.

### 52.3 Foam visual rules

- Use irregular thin streaks that follow the crest direction.
- Foam patches must have varying length, width, opacity and fade time.
- Make foam appear first near the crest, then break into fragments and wisps downstream.
- Use low-opacity grey-white in a dark storm, not pure white neon.
- Keep the largest continuous whitewater zones near real breaking events.
- Avoid repeated identical foam decals in a visible grid.
- Avoid a continuous white line along every wave crest.
- Do not place foam permanently at a fixed world position while the crest moves.

### 52.4 Foam lifecycle and hysteresis

A simple threshold that turns foam on/off every frame will flicker. Give it a small hysteresis band and a lifetime:
- Birth threshold: `score > 0.58`.
- Continue while score remains above `0.40`.
- Fade with a 1–4 second visual lifetime depending on scale.
- Drift with wave orbital velocity plus background current.
- Stretch along the local tangent/crest direction.
- Pool and reuse emitters/attachments/meshes.

These are initial art values, not fixed engine rules. Use local VFX only; the foam system must not create gameplay collision parts.

### 52.5 Whitecaps versus breaking crest foam

Whitecaps are wind-driven surface turbulence and can appear in small patches across a rough sea. Breaking crest foam is tied to a particular steep wave and should move with it. These must not be the same all-over particle system. Make the wind whitecaps sparse and subtle; reserve bright/large foam for true crest and hull interactions.

---

## 53. Ocean mesh resolution, sampling and visual aliasing

A mathematically perfect wave field can look bad when the visible mesh cannot resolve it. If the shortest geometric wavelength is smaller than the vertex spacing, the surface may flicker, form triangles, shimmer or appear to move in the wrong direction.

### 53.1 Mesh sampling target

For the shortest **geometric** wavelength:
- Minimum target: 6–8 vertex intervals per wavelength.
- Better target: 10–12 intervals for a close camera and high visual quality.
- If the mesh cannot provide this density at distance, remove that high-frequency component from far-field geometry and represent it through the normal map instead.

This is a practical anti-aliasing guideline, not an engine hard limit. The actual requirement depends on the mesh topology, camera distance and vertex deformation method.

### 53.2 Do not put every wave band into geometry

Use:
- Long swell: geometry and physics.
- Medium wind sea: geometry and physics if it can be sampled smoothly.
- Short chop: geometry only when vertex density supports it; otherwise shading/normal detail.
- Micro ripples: normal map only.

The ship should not respond to normal-map ripples. Doing so creates jitter and impossible rapid vertical acceleration.

### 53.3 Distance LOD must preserve the wave horizon

Far-water mesh LOD should not expose gaps between tiles. Use larger, lower-frequency geometry and stable wave silhouettes at distance. Keep the same long-swell phase/time so the horizon does not slide discontinuously when LOD changes. Never create a detached set of wave strips with visible seams.

---

## 54. Ship response: the ship is a dynamic body, not a wave follower

A real ship does not perfectly copy the water surface. Its response depends on mass, inertia, hull shape, displacement, stability, damping, wave period, wave direction, speed and loading. A game ship can approximate these effects with distributed buoyancy, drag, angular damping and good probe placement.

### 54.1 Six degrees of freedom

| Motion | Axis | What the player should see |
|---|---|---|
| Surge | Longitudinal | Ship moves forward/back from propulsion, drag and wave/current effects |
| Sway | Lateral | Ship drifts sideways from wind, wave/current and leeway |
| Heave | Vertical | Whole ship rises/falls with the integrated support under its hull |
| Roll | Longitudinal rotation | Port/starboard deck lean, driven by cross-swell and asymmetric support |
| Pitch | Lateral rotation | Bow/stern rise and fall as crests pass along hull |
| Yaw | Vertical rotation | Heading response from rudder, wind, waves and current |

For this Roblox ship, the first production target is believable heave, pitch and roll. Surge/sway/yaw remain governed by the sailing controller. Do not hard-code the ship's `CFrame` to imitate each of these motions.

### 54.2 The ship's vertical and angular response is a damped system

For one simplified mode (heave, pitch or roll), the seakeeping equation can be written conceptually as:

\[
(M+A)\ddot{x}+B\dot{x}+Cx=F_{wave}(t)
\]

where:
- `M` is rigid-body mass/inertia;
- `A` is hydrodynamic added mass/inertia;
- `B` is hydrodynamic damping;
- `C` is hydrostatic restoring stiffness;
- `F_wave` is wave-exciting force/moment.

The existing distributed buoyancy probes supply the restoring response through changing submergence. The water-relative drag approximates part of damping. A full professional seakeeping solver would also model frequency-dependent added mass, radiation damping, diffraction, viscous roll damping and coupling between modes. That is beyond the right runtime scope for this game. Do not add a second complete spring system on top of the buoyancy controller unless it has a narrowly defined stabilizing role.

### 54.3 Added mass: why a ship feels heavier in water

A hull accelerating through water must also accelerate some surrounding water. This makes the effective inertia larger than the dry rigid-body mass. This is called added mass. Roblox's rigid-body solver does not automatically create full potential-flow added mass for a custom invisible water surface.

For the project, approximate it indirectly:
- Avoid excessive direct vertical lift at individual probes.
- Use water-relative drag and damping.
- Use realistic assembly mass and rotational inertia.
- Tune buoyancy so the ship accelerates smoothly rather than snapping to wave height.
- If the ship still feels too light after calibration, apply moderate hydrodynamic damping rather than artificially changing `AssemblyMass` mid-game.

Do not add an arbitrary extra mass to the visible hull without checking all force/torque consequences.

### 54.4 Buoyancy as displaced volume

The governing idea is Archimedes' principle:

\[
F_b=\rho g V_{displaced}
\]

For the current patch approximation:

\[
V_i=A_i d_i
\]

where `A_i` is the waterplane patch area represented by a probe and `d_i` is local submergence. Total lift is the sum across probes. The total target patch area can be estimated from:

\[
A_{total}\approx\frac{m}{\rho\,draft}
\]

where `m` is assembly mass and `draft` is target mean draft. This is a tuning approximation for a distributed waterplane model; it is not a replacement for a measured hull displacement curve.

### 54.5 Probe layout should follow the hull's waterplane shape

Use 8–12 probes initially:
- 2–3 rows along length: forward, midship, aft;
- port and starboard points at each row;
- optional centreline probes where the hull shape requires support.

Do not place every probe on the keel centreline. Port/starboard separation creates a roll moment. Bow/stern separation creates pitch. Place probes inside the actual buoyant portion of the hull, not at the decorative railings or far outside the hull.

Each attachment should have attributes:
- `AreaWeight`: fraction of total represented waterplane area;
- `MaxSubmergence`: depth limit for its patch;
- `DragArea`: relative wetted area/drag weight;
- optional `ProbeGroup`: `Bow`, `Mid`, `Stern`, `Port`, `Starboard` for debugging.

The `AreaWeight` values must sum to 1.0. Set them by approximate hull planform area, not blindly all equal if the bow tapers sharply.

### 54.6 Damping must oppose relative motion, not world motion

For each probe:

`RelativeVelocity = ShipVelocityAtProbe - WaterVelocityAtProbe`

Use this for vertical damping and drag. If the water rises underneath the ship, the buoyancy system should not behave as though the water is stationary. If the hull moves with the same water motion, relative speed is small and drag should be small.

The current code already uses `root:GetVelocityAtPosition(position)`. Preserve this. Do not replace it with only `root.AssemblyLinearVelocity`, because points away from the centre of mass also have rotational velocity.

### 54.7 Do not align the hull to the local normal

A broad ship straddles several wave slopes at once. A local wave normal at one point is not the correct orientation for the entire hull. Do not use a high-strength `AlignOrientation` to force the hull to match a single normal. Let probe forces create pitch and roll, with carefully tuned angular damping for stability.

---

## 55. Natural periods, stability and why the boat must not feel weightless

A ship has natural response periods in heave, pitch and roll. If the incoming wave encounter frequency is close to a ship's natural response frequency, motion can become amplified. Roll is particularly sensitive because real hull roll damping may be relatively low.

### 55.1 Simplified roll natural period

A small-angle hydrostatic roll stiffness approximation is:

\[
C_{44}=m g GM_T
\]

where `GM_T` is transverse metacentric height. A simplified natural roll period is:

\[
T_{roll}\approx2\pi\sqrt{\frac{I_{xx}+A_{44}}{m g GM_T}}
\]

`Ixx` is rigid-body roll inertia and `A44` represents added roll inertia. In a Roblox approximation, you may not know exact `GM_T` or `A44`; use this equation to understand which tuning changes matter, then calibrate the actual ship in Studio.

- A low centre of mass / stronger positive stability generally increases righting stiffness.
- Excessively high roll stiffness makes the ship snap upright and feel toy-like.
- Too little stability or damping makes the ship stay heeled or capsize too easily.
- Too much angular damping suppresses all natural response and makes the ship sluggish.

### 55.2 Tune with a free-decay test

Before testing in huge waves:
1. Put the ship in still cave water.
2. Apply a modest roll displacement/impulse using a temporary test script.
3. Remove the test input and record the angle over time.
4. Repeat for pitch and heave.
5. Observe whether oscillations decay smoothly, remain constant or grow.
6. Adjust centre of mass and damping separately.

If the ship oscillates for too long, increase damping gradually. If it barely moves or returns upright instantly, reduce damping/restoring stiffness. Do not fix a bad centre of mass by adding a huge artificial angular velocity clamp.

### 55.3 Encounter frequency: the ship meets waves at a different rate while sailing

A moving ship encounters wave crests more or less frequently depending on speed and relative direction. With `mu` defined as the angle between the ship's velocity and the wave's propagation direction:

\[
\omega_e=\omega-kU\cos\mu
\]

Equivalent vector form:

\[
\omega_e=\omega-k(\vec U\cdot\vec D)
\]

This sign convention produces:
- Head seas: wave propagates generally toward the ship, so encounter frequency increases.
- Beam seas: ship velocity is roughly perpendicular to wave travel, so encounter frequency is close to intrinsic frequency.
- Following seas: ship travels with the wave direction, so encounter frequency decreases; the ship can overtake waves.

Do not confuse the wave's intrinsic `omega` with the encounter frequency. The surface itself continues to use intrinsic phase; the ship's response cadence depends on encounter frequency.

### 55.4 Make heading matter

The ship should respond differently in:
- **Head sea:** bow rises into incoming swells; pitching and bow spray are prominent.
- **Following sea:** stern approaches crests; the ship can accelerate/surf slightly but must not be propelled at crest speed.
- **Beam sea:** more roll and side-to-side motion.
- **Quartering sea:** mixed roll, yaw and uneven pitch; this can look especially natural in a storm.

The AI can compute a simplified encounter diagnostic per dominant wave component for telemetry. Do not add a new explicit oscillation force for each encounter component on top of probe buoyancy; the probe forces already respond to the geometry.

### 55.5 Avoid permanent resonance

Do not tune the dominant swell period to exactly match the ship's natural roll period across all play. This can cause exaggerated repetitive roll. Use a spectrum with spread, several encounter headings and proper damping. A rare sequence may approach resonance for dramatic effect, but the game should not hold every sea state at resonance.

---

## 56. The ship riding a big crest for a moment: what causes the dwell

The desired visual behaviour is that a medium/large ship climbs a broad crest, appears to ride high briefly, then slides down the forward/back face. This should come from three combined factors:

1. **Long wavelength relative to hull length.** The crest and surrounding shoulders cover much of the hull at once. The ship does not encounter a sharp short peak at every probe.
2. **Wave group/swell geometry.** Several long components produce a broad uneven crest rather than a perfectly flat platform.
3. **Ship inertia and buoyancy response.** The hull cannot instantly match every local height change; the stern and bow respond with a phase lag.

Do not write a “hold ship at crest for 1.2 seconds” timer. Do not reduce gravity at the top. Do not turn on `AlignPosition` at the crest. Do not change the root CFrame. Those approaches make the ship visibly scripted and disconnect the buoyancy from the water.

### 56.1 Correct tuning sequence

1. Check the dominant swell wavelength relative to hull length. For a roughly 60-stud ship, the existing 150–240-stud long-swell recommendation remains a sensible starting band.
2. Confirm the period from the selected gravity and dispersion relation.
3. Make sure the wave mesh and sampler have the same phase.
4. Tune distributed probe area weights and target draft in calm water.
5. Tune damping with the free-decay test.
6. Test at slow forward speed, then normal sailing speed.
7. Adjust the swell period/wavelength slightly if the crest passes too quickly or feels too slow.
8. Adjust the natural ship response/damping if it bounces or lags excessively.

### 56.2 A broad crest must not be a plateau

The top of a long swell can be broad and rounded, but avoid a dead-flat tabletop. Keep a slight crest curvature and irregular secondary components so the ship continues moving subtly as it passes over the top. The visual should feel heavy and fluid, not as if it has landed on a moving platform.

---

## 57. Hull slamming, bow spray and green-water events

When the bow descends into a steep oncoming wave, the hull may experience a short, high relative-velocity impact. The game should detect and present this as an event rather than applying arbitrary random impulses.

### 57.1 Impact signal

At the bow probes, record:
- relative vertical velocity;
- relative horizontal velocity normal to wave travel;
- local sampled normal/slope;
- local `BreakingPotential`;
- probe submergence change rate.

Build a score:

`ImpactScore = clamp(relativeSpeed * slopeWeight * breakingWeight * wetness, 0, 1)`

Use it to drive:
- bow water burst;
- deck spray and screen droplets;
- low wooden hull thump/creak;
- camera shake with strict amplitude limits;
- optional brief speed loss/force if the collision is severe.

### 57.2 Avoid false slams

- A small normal ripple must not trigger a ship-scale impact.
- A wave crest that simply lifts the bow is not a hull slam.
- Only high relative speed + sufficient submergence/slope should trigger a major effect.
- Add a cooldown or state hysteresis so one wave does not trigger five impact sounds in a few frames.

### 57.3 Green water over the bow

For rare very large head seas, add a visual sheet/spray that briefly crosses the foredeck. Use non-collidable particles/Beams/meshes and fade rapidly. Do not spawn a large physical mass of water Parts. Crew camera droplets remain local ScreenGui overlays as already specified.

---

## 58. Wake physics and water interaction behind the vessel

The ship should leave a wake that is consistent with its actual motion and the local surface:
- A bow wave forms around the bow, not as a static white triangle attached to the ship.
- A stern wake trails behind the ship's actual world velocity.
- Port/starboard wake asymmetry changes with steering and leeway.
- Wake streaks are oriented with the water surface and fade with distance/time.
- Breaking wave foam can interrupt or distort the wake.

Use ship speed through water, not just speed over ground, to estimate wake intensity:

`VelocityThroughWater = ShipVelocity - BackgroundCurrent`

For visual wake placement, sample the same wave field for local height and normal. Keep wake VFX local to the ship and pool them. Do not make the wake alter the global wave field or ship buoyancy.

---

## 59. Multiplayer synchronization and physics authority

All clients need to see the same surface and ship motion. The wave field should therefore be deterministic and time-synchronized, while the physical ship remains one assembly with one effective authority at a time.

### 59.1 Shared wave clock

Use one of:
- `workspace:GetServerTimeNow()` to derive a shared phase clock for client-side visuals and sampler values;
- a server-provided synchronized start time plus deterministic `timeSinceStart` if the game uses a custom clock.

Do not use unrelated `os.clock()` origins on each client. Do not use `tick()` with a different local offset. The exact same shared `waveTime` must be supplied to the visual evaluator and sampler.

### 59.2 Network ownership

The ship is one welded/unanchored assembly. Choose one network ownership policy after testing:
- Server-owned: simplest authority and cheat resistance, potentially higher input/physics latency.
- Host/client-owned (typically the helmsman or a controlled owner): more responsive local simulation, but requires server validation and carefully shared state.

Do not let every crew member locally simulate a different copy of the boat. Do not reassign ownership every frame. If ownership changes during player departure/disconnect, do it through one ship authority manager and log the handoff.

### 59.3 Deterministic visual field, authoritative physical state

Each client can render the same deterministic ocean locally. The authoritative ship position/velocity is replicated by Roblox physics. If visual wave sampling drifts from the server's physics time, passengers may see the ship floating through crests. Use the same phase origin and time scale on server/client, and test several clients at different frame rates.

---

## 60. Performance plan: spend computation on coherent movement, not noisy detail

The largest source of unnecessary cost is often not the number of analytic wave components; it is rebuilding too much geometry, creating many Instances, running redundant raycasts or updating VFX individually.

### 60.1 Recommended runtime work

| Task | Update timing | Guidance |
|---|---|---|
| Visual mesh geometry | Render phase / current ocean renderer | Update only existing mesh vertices; no Part-per-wave approach |
| Wave sampler | Called by physics controller | Pure math, no Instances/raycast |
| Buoyancy forces | `RunService.PreSimulation` | One controller per ship, 8–12 probes |
| Foam patch system | Lower-frequency VFX update | Pool and reuse, use hysteresis |
| Wind/sea-state controller | Heartbeat / weather update | Smooth state variables, not per-vertex logic |
| Sky/cloud/fog weather | WeatherDirector transition | Slow property updates |
| Debug telemetry | 2–5 Hz | Off in production or client opt-in |

### 60.2 Do not duplicate work

- Build wave component constants once.
- Precompute direction, `K`, `Omega`, `Q*A`, phase offsets and any depth-zone constants.
- Avoid allocating a new table for every wave vertex.
- Avoid calling `Workspace:GetServerTimeNow()` hundreds of times per frame. Read the time once per frame/update, then pass it through.
- Do not use `GetPartBoundsInBox` or raycasts for each wave sample.
- Do not create/destroy foam Parts every frame.
- Do not run independent wave math in the ship controller, normal map animator and foam script.

### 60.3 Component count guidance

Start at the lowest number that preserves the current good look. A typical starting budget is:
- 6–10 dominant and medium geometric components;
- +2–4 components only if cross-sea needs more natural variation;
- 8–12 ship probes;
- normal-map detail for micro waves.

The sampler performs approximately `numberOfProbes × numberOfComponents` component evaluations per physics step. For 10 probes and 12 components, that is 120 component calculations per physics step for the boat, a reasonable target for a single ship if the function avoids Instances and allocations. Profile rather than guessing when multiple ships exist.

---

## 61. Wave-field diagnostics and reproducible test tools

The AI must create a temporary `WaveDebug` mode that can be enabled from Studio. It should not require the player to sail blindly while tuning.

### 61.1 Debug display

Show:
- selected unit/gravity path;
- current sea-state name;
- significant height target `Hs`;
- dominant peak period `Tp`;
- dominant wavelength;
- component count;
- wind direction and speed;
- swell direction and wind-sea direction;
- shared wave time/time scale;
- local surface height and normal;
- local surface velocity;
- horizontal Jacobian determinant;
- compression/foam score;
- ship probe wet fraction and buoyancy lift;
- ship velocity relative to water.

### 61.2 Visual test modes

Add a developer-only mode switch:

1. `Flat`: no waves, constant height; tests buoyancy and draft.
2. `SingleSine`: one known component; tests phase, direction and period.
3. `SingleGerstner`: same component with Q; tests sharp crest, derivative and inversion.
4. `CrossingTwoWaves`: two different directions; tests interference and roll.
5. `IrregularSpectrum`: full component set; tests natural ocean.
6. `LargeSwell`: long wave plus low short chop; tests crest dwell.
7. `RoughWindSea`: short, energetic wind sea; tests bow impact and foam.
8. `ShallowZone`: finite depth and shoaling approximation; optional island tests.

### 61.3 Test known formula outputs

With standard-scale gravity ~35.02 studs/s², a 200-stud deep-water wavelength should produce a period near 6 seconds. A single component's crest should travel one wavelength over one period. At a fixed point, one crest should pass every `T` seconds. Group envelope travel should be slower than crest travel in deep water.

For a single Gerstner component:
- Q=0 should remove horizontal choppiness.
- Q>0 should sharpen the crest without changing the component period.
- Setting amplitude to 0 should return a flat field and no foam.
- Reversing the direction should reverse propagation.
- Increasing `K` while preserving consistent dispersion should shorten wavelength and period.

### 61.4 Statistical Hs validation

Sample one fixed point for a long enough deterministic time record (for example 10–20 minutes of simulated time in a test harness, not necessarily real wall-clock time). Detect zero crossings and crest/trough heights. Calculate the average of the highest one-third. Compare this to the intended `Hs` within a reasonable game tolerance. This verifies that the component generator's normalization has not been broken by component count changes or sea-state multipliers.

Do not rely only on a single screenshot to validate wave height. A spectrum is a statistical field.

---

## 62. Troubleshooting by symptom

| Symptom | Likely cause | First correction |
|---|---|---|
| Ocean looks like one slow sheet | Too much energy in only one long component; wind sea too weak | Add/strengthen medium components, keep long swell dominant but not alone |
| All crests move in sync | Same/near-same period or phase | Separate wavelengths, directions and deterministic phases |
| Waves look like random noise | Direction spread too broad; too many similar components; no dominant swell | Narrow primary swell and reduce redundant components |
| Ship barely moves | Buoyancy probes too close together/too central; wave height mismatch; excessive damping | Check sampler parity and probe distribution before changing wave amplitude |
| Ship bounces vertically like a toy | Too much lift/low damping/high frequency force | Reduce patch force or short-wave response; tune damping |
| Ship jitters on short chop | Physics is responding to too-short waves or normal detail | Remove short geometric components from physics; ignore normal map detail |
| Ship slides through crests | Sampler phase/time differs from rendered mesh | Verify shared clock and exact component config |
| Ship flips/rolls wildly | Port/starboard probe imbalance, high CG, low stability, foldover | Check area weights, centre of mass and Jacobian before lowering wave height |
| Ship rides too high | Total displaced area/draft wrong or force applied above waterline | Calibrate calm-water displacement and mass first |
| Ship sinks in still water | Lift area too low, probe not sampling, assembly mass changed or density wrong | Run Flat test and print total buoyancy versus weight |
| Wave crest is a triangle | Mesh resolution too low or Gerstner steepness too high | Increase vertices / lower shortest geometric frequency / lower Q budget |
| Foam flickers | Single threshold; no hysteresis; compression mask unstable | Add birth/hold thresholds and fade lifetime |
| Foam appears on smooth swells | Foam score uses only height | Require steepness/compression and wind/depth contribution |
| Every wave has white edge | Foam threshold too low or alpha too high | Raise threshold and reduce patch coverage |
| Sky-like highlights look gravelly | Normal detail too strong/high-frequency; roughness too low | Keep normal map soft and elongated; broaden roughness |
| Ocean tile seams appear | Component phase uses local coordinates or each tile has own time | Use world-space phase and shared wave clock |
| Sea state changes pop | Wave phases/components are rebuilt | Keep components alive; blend amplitudes only |
| Ship changes response after weather change | Wave time or physics values are scaled separately | One shared WaveFieldConfig and time multiplier |
| New gravity makes character movement wrong | Workspace gravity changed without re-tuning character controller | Roll back or adapt character system; do not mix unit paths |

---

## 63. Required project module map after this wave-mechanics expansion

Keep existing modules where possible. The target architecture is:

```text
ReplicatedStorage
└── SharedSystems
    ├── PhysicsUnits.lua                -- one gravity/length/mass policy
    ├── WaveFieldConfig.lua             -- immutable wave component definitions
    ├── WaveMath.lua                    -- dispersion and group speed helpers
    ├── GerstnerWaveMath.lua             -- pure wave height/normal/velocity sampler
    ├── WaterSurfaceSampler.lua          -- cave/ocean spatial mode dispatcher
    ├── SeaStateProfiles.lua             -- existing sea states, retained
    ├── SeaStateController.lua           -- smooth state multiplier transitions
    ├── WaveSpectrumBuilder.lua          -- optional deterministic authoring helper
    └── WeatherDirector.lua              -- wind and wave partition target values

ServerScriptService
└── ShipSystems
    ├── ShipAuthority.server.lua         -- one authority/network owner policy
    ├── ShipBuoyancyController.server.lua-- one controller per ship
    ├── ShipSailingController.server.lua -- propulsion, rudder, wind and leeway
    └── ShipWaveTelemetry.server.lua     -- optional test-only telemetry

StarterPlayer
└── StarterPlayerScripts
    ├── OceanRenderer.client.lua         -- existing visual mesh renderer
    ├── OceanFoamController.client.lua   -- pooled crest foam / whitecaps
    ├── ShipWakeController.client.lua    -- local wake VFX
    └── WaveDebug.client.lua             -- Studio-only debug display
```

This is a logical target. Do not duplicate an existing module merely to match the filenames. The AI should map old code to these responsibilities and merge where appropriate.

---

## 64. Strict implementation order for the wave mechanics pass

The AI must complete one stage and run its tests before moving to the next. Do not simultaneously change the wave renderer, gravity, ship mass, sea states and foam.

### Stage 1 — Audit and backup
- [ ] Back up the current ocean scripts/config and current ship physics.
- [ ] Record `Workspace.Gravity`, `AssemblyMass`, ship hull length/beam, target draft and existing wave components.
- [ ] Choose PhysicsUnits Path A or B.
- [ ] Record the chosen path and the exact wave gravity.
- [ ] Do not alter wave amplitude yet.

### Stage 2 — Verify wave timing and units
- [ ] Derive each component's wavelength, period and wavenumber.
- [ ] Check `omega = 2*pi/T` and `k = 2*pi/lambda`.
- [ ] Verify the dispersion relationship using selected gravity.
- [ ] Test that each wave travels one wavelength during one period.
- [ ] Check the existing time-scale multiplier is applied exactly once.

### Stage 3 — Validate sampler parity
- [ ] Run the flat test.
- [ ] Run one sine component.
- [ ] Run one Gerstner component.
- [ ] Compare height, normal and velocity with the visible ocean.
- [ ] Fix inverse horizontal sampling and signs before touching ship force tuning.

### Stage 4 — Calibrate the ship in flat water
- [ ] Set flat water mode.
- [ ] Confirm the ship floats at target draft.
- [ ] Confirm total probe lift balances weight at equilibrium.
- [ ] Check area weights sum to 1.0.
- [ ] Check centre of mass and probe placement.
- [ ] Run roll/pitch/heave free-decay tests.

### Stage 5 — Add one dominant swell
- [ ] Add the longest component only.
- [ ] Observe natural heave/pitch as the crest passes.
- [ ] Tune probe response and damping.
- [ ] Confirm the ship does not follow crest speed.
- [ ] Do not add foam yet.

### Stage 6 — Add cross swell and wind sea
- [ ] Add one smaller cross-swell partition.
- [ ] Add medium wind-sea components.
- [ ] Confirm the ship has some irregular roll and pitch but no jitter.
- [ ] Confirm all components remain deterministic.

### Stage 7 — Spectral/sea-state normalization
- [ ] Use the optional JONSWAP-shaped builder only if it helps the current wave mix.
- [ ] Normalize to the desired `Hs` variance.
- [ ] Keep the existing profile values and art direction; calibrate them to the current visual baseline.
- [ ] Confirm transitions alter amplitudes, not phases.

### Stage 8 — Breaking, foam, wakes and spray
- [ ] Add compression/steepness foam scoring.
- [ ] Add hysteresis and patch lifetime.
- [ ] Add sparse wind whitecaps.
- [ ] Add bow/stern wake alignment using the current water normal/velocity.
- [ ] Add bow impact VFX using relative motion, not random impulses.

### Stage 9 — Optional depth and current realism
- [ ] Add finite-depth zones only near islands/reefs where needed.
- [ ] Add background current separately from wave orbital motion.
- [ ] Add Stokes drift only if it improves the visuals/feel.
- [ ] Keep the open sea on the cheaper deep-water path.

### Stage 10 — Performance and multiplayer validation
- [ ] Test one ship with one, two and four crew members.
- [ ] Test at low and high client frame rates.
- [ ] Test that all clients see the same wave phases.
- [ ] Profile with wave debug off/on.
- [ ] Confirm the update does not create per-frame Instances or raycasts.
- [ ] Remove all test-only parts/scripts before release.

---

## 65. New acceptance checklist: a credible storm sea

### Physics and units
- [ ] Wave gravity and Workspace gravity use one documented unit policy.
- [ ] Wavelength, period, wavenumber and angular frequency are derived consistently.
- [ ] Phase speed and group speed are not confused.
- [ ] Hs is treated statistically, not as one sine amplitude.
- [ ] Water density and displaced volume use consistent Roblox units.

### Wave field
- [ ] Long swell remains the dominant broad motion.
- [ ] Wind sea adds medium-frequency energy and feels more lively.
- [ ] Cross-swell contributes occasional diagonal motion, not constant chaos.
- [ ] Phase offsets are stable and deterministic.
- [ ] Different components do not reset during weather changes.
- [ ] Wave groups appear through superposition, not timed fake wave strips.
- [ ] No visible tile seams appear.
- [ ] Short geometric waves are resolvable by the mesh.

### Surface appearance
- [ ] Gerstner crests are slightly sharper than the troughs without foldovers.
- [ ] Horizontal Jacobian remains positive everywhere in normal conditions.
- [ ] Normal map detail remains soft, stretched and secondary to geometry.
- [ ] Reflections shift with actual normals and lighting.
- [ ] Foam appears only on sufficiently steep/strong/windy crest zones.
- [ ] Foam patches are irregular, fade naturally and do not flicker.
- [ ] The ocean is not covered in uniform white lines or gravel-like highlights.

### Ship response
- [ ] Ship floats correctly in flat still water before wave tuning.
- [ ] Probe areas approximate actual hull waterplane support.
- [ ] Water-relative drag uses point velocity at each probe.
- [ ] Long swell drives heave/pitch; cross-swell can drive roll.
- [ ] Short visual ripples do not shake the ship.
- [ ] Ship response changes plausibly with head, beam, following and quartering seas.
- [ ] Ship does not move at the wave crest's phase speed.
- [ ] Large crest dwell comes from wavelength/inertia, not scripted hold logic.
- [ ] No CFrame snapping or hard wave-alignment constraints exist.

---

# PART XLI — RESEARCH NOTES AND TECHNICAL REFERENCES FOR WAVE MECHANICS

The material below is included so the coding AI can trace the implementation choices to the underlying oceanography, rendering and naval-architecture concepts. The guide's numeric art-direction starting values must still be tested against the actual Roblox ship and camera.

## 66. Ocean wave mechanics and spectra

1. [U.S. Army Corps of Engineers, Coastal Engineering Manual — Water Wave Mechanics](https://coastalengineeringmanual.tpub.com/Part-II-Chap1/Part-II-Chap10007.htm) — wave fundamentals, dispersion, wave energy and spectral description.
2. [U.S. Army Corps of Engineers, Coastal Engineering Manual — Parametric Spectrum Models](https://coastalengineeringmanual.tpub.com/Part-II-Chap1/Part-II-Chap10095.htm) — PM/JONSWAP spectrum model background and spectral moments.
3. [U.S. Army Corps of Engineers, Coastal Engineering Manual — Wave Breaking](https://coastalengineeringmanual.tpub.com/Part-II-Chap1/Part-II-Chap10062.htm) — deep-water steepness and depth/wavelength limits on breaking.
4. [U.S. Army Corps of Engineers, Coastal Engineering Manual — Principles of Wave Transformation](https://coastalengineeringmanual.tpub.com/Part-II-Chap3/Part-II-Chap30008.htm) — refraction, shoaling, diffraction, dissipation, wind growth, wave-current interaction and nonlinear wave interaction.
5. [NOAA NDBC — Wind Sea and Swell](https://www.ndbc.noaa.gov/faq/windsea.shtml) — separating wind-sea and swell energy partitions from wave spectra.
6. [NOAA JetStream — Ocean Waves](https://www.noaa.gov/jetstream/ocean/waves) — wind-wave generation and ocean wave overview.
7. [NOAA Western Region — Sea State and Surf Forecaster's Manual, Fundamental Equations](https://www.weather.gov/media/wrh/online_publications/TMs/TM-51.pdf) — deep/shallow-water dispersion, wavelength-period-speed relationship and group velocity.
8. [WEC-Sim — Theory Overview](https://wec-sim.github.io/WEC-Sim/main/theory/theory.html) — PM/JONSWAP spectrum definitions, spectral modelling and six-degree-of-freedom hydrodynamic terminology.
9. [JCSS Probabilistic Model Code — Wave Loads](https://www.jcss-lc.org/pmc/development/part-02/wave-loads/) — PM/JONSWAP spectral equations and statistical sea-state quantities.
10. [NASA SAR Handbook — Ocean Surface Waves and Spectra](https://sarusersmanual.com/ManualPDF/NOAASARManual_CH05_pg139-170.pdf) — wave spectrum, dispersion relation, phase/group speed and water-particle orbital velocities.
11. [LibreTexts / Stewart — Shoaling Waves and Coastal Processes](https://geo.libretexts.org/Bookshelves/Oceanography/Introduction_to_Physical_Oceanography_(Stewart)/17:_Coastal_Processes_and_Tides/17.1:_Shoaling_Waves_and_Coastal_Processes) — shoaling, refraction and depth effects.
12. [Royal Society — Stokes Drift review](https://pmc.ncbi.nlm.nih.gov/articles/PMC5740299/) — difference between orbital velocity and net wave-averaged drift.

## 67. Real-time water rendering and Gerstner implementation

13. [NVIDIA GPU Gems — Effective Water Simulation from Physical Models](https://developer.nvidia.com/gpugems/gpugems/part-i-natural-effects/chapter-1-effective-water-simulation-physical-models) — Gerstner waves, crest sharpening, choppiness constraints, combining geometry with texture waves and efficient real-time water.
14. [Tessendorf — Simulating Ocean Water](https://people.computing.clemson.edu/~jtessen/reports/papers_files/coursenotes2004.pdf) — spectral ocean simulation, wave components and frequency-domain formulation. This is an advanced reference; do not implement a full FFT as the first Roblox solution.
15. [FFT Ocean Tutorial — spectral displacement and Jacobian foam](https://timethy.com/blog/fft-ocean-rendering/) — useful supplemental explanation of horizontal displacement, slopes and Jacobian-derived foam. It is a tutorial, not a Roblox API guarantee.

## 68. Ship hydrodynamics and seakeeping

16. [OpenNAOE — Seakeeping textbook](https://opennaoe.org/books/seakeeping/ch08/) — six ship motions, hydrostatic restoring, natural periods, added mass, damping, wave excitation and encounter frequency.
17. [U.S. Naval Academy — EN455 Ship Dynamics Notes](https://www.usna.edu/NAOE/_files/documents/Courses/EN455/EN455_Course_Notes_Chapter_4_revisedAY21.pdf) — encounter frequency, transfer functions, damping and resonance.
18. [The Contact Patch — Seakeeping](https://www.thecontactpatch.com/marine/m1115-seakeeping) — ship response, roll/pitch natural periods, metacentric stability and damping discussion.
19. [ScienceDirect — Ship Motion Overview](https://www.sciencedirect.com/topics/engineering/ship-motion) — definitions of six degrees of freedom.

## 69. Roblox implementation and unit consistency

20. [Roblox Creator Hub — Roblox Units](https://create.roblox.com/docs/physics/units) — standard stud, RMU, water density and consistent unit policy.
21. [Roblox Creator Hub — RunService](https://create.roblox.com/docs/reference/engine/classes/RunService) — PreSimulation/PreRender timing for physics and rendering updates.
22. [Roblox Creator Hub — VectorForce](https://create.roblox.com/docs/physics/constraints/vector-force) — force application at an attachment and world-relative force configuration.
23. [Roblox Creator Hub — Assemblies](https://create.roblox.com/docs/physics/assemblies) — rigid-body assembly behaviour and mass/centre-of-mass concepts.
24. [Roblox Creator Hub — BasePart](https://create.roblox.com/docs/reference/engine/classes/BasePart) — assembly mass, velocity at a position and network/physics properties.
25. [Roblox Creator Hub — Network Ownership](https://create.roblox.com/docs/physics/network-ownership) — client/server ownership and physics distribution.

**Source hierarchy:** Use Roblox Creator Hub for engine/API behaviour. Use USACE/NOAA/NASA/TU Delft and university seakeeping references for wave physics. Use NVIDIA GPU Gems/Tessendorf for real-time rendering principles. Treat code samples and numerical art controls in this file as a game-ready engineering translation that requires in-Studio calibration, not as a certified naval-hydrodynamics solver.

---

## FINAL WAVE-MECHANICS TARGET FOR TEMPEST TIDE

The open ocean should have a continuous, coherent spectrum of movement. Broad long-period swell carries the ship. Medium wind sea makes the surface feel alive and changes the encounter pattern. Smaller cross-swell occasionally bends the crests and adds natural roll. Short chop lives mostly in shading unless the mesh can resolve it. Foam appears on steep, compressed or wind-roughened crests and fades into broken streaks. The sky and weather influence the wind-sea partition gradually, while the long swell remembers the storm that generated it.

The ship is a real unanchored assembly supported by distributed water displacement. The bow and stern do not rise at exactly the same moment. Port and starboard support differ in crossing seas. Water-relative drag damps motion without pinning the hull to the surface. Its heave, pitch and roll are controlled by mass, centre of gravity, hull support, damping and encounter period. A long crest gives it a brief, natural ride before the hull descends the next face; no timer or CFrame trick is used.

**The key engineering rule is simple: one unit policy, one deterministic wave field, one shared clock, one sampler, one physical ship assembly.** The visible ocean and the ship must never disagree about where the water is.
