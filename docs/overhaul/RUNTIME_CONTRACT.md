# Tempest Tide V1.2 runtime contract

Isolated feature branch from reviewed main 775b668a676547d565a650189e96033709c9849c.
No public place, asset ID or old production save is changed. Read the full
3,210-line GDD, especially §§8,9,16,20,26,33–40 and final §42. Latest user
instruction: **six players maximum, six personal spacious aquarium plots
on ONE shared harbor island**. Earlier 2–4 test language and proposed
10 capacity are superseded; solo remains valid.

## Mode and single owners

- Immutable, place-authored Workspace attribute TT_GameplayExperience =
  "SubmarineV12" enables V1.2; nil or other value fails closed in this V1.2-only branch. The original sailing branch is retained separately.
  Set in Edit DataModel before boot. Never toggle live or by a remote.
- Preserve MenuBoot, MenuExperience, existing approved title
  HeroBoard/parchment composition, settings, camera/audio,
  VoyageMenuServer/LobbyServer/GameValidator handoff. Menu/lobby do not start
  submarine world; central bootstrap waits for server-validated Game
  player (VoyageMode == "Game", nonempty valid VoyageSessionId), then starts
  once. Explicit TT_SubmarineQA == true plus RunService:IsStudio() permits
  standalone fixture, never a production fallback.
- TT_V12WorldSessionId is server world identity; each accepted player owns
  one plot and one active submarine; no shared ship helm/hull. Existing
  VoyageConfig cap is six in this branch, with private current-place and universe validation only.
- Workspace.TT_SubmarineRuntimeReady only after world/service/remotes
  initialized. Per-player phase/vehicle/admission/generation published
  after real durable profile admission (or explicit Studio fixture).
  V1.2 MenuBoot arrival waits on actual new world/runtime/admission and
  local controller, not ExistingShip/Tunnel/Gerstner/weather telemetry.
- src/submarine: pure/shared/client modules installed in
  ReplicatedStorage.SubmarineShared; server modules in
  ServerScriptService.SubmarineServer. Exactly one new SubmarineBootstrap
  Script and one SubmarineClient LocalScript. Central deployment manifest
  registers actual classes. This cleanup branch excludes obsolete sailing and
  rod-fishing runtime, HUD, free-swim, storm renderer and tunnel departure.
  Retained title cloud and background school dependencies are intentional.
  V1.2 entry guards fail closed before side effects on incorrect routing.
  Reuse adapted ambient fauna separately, never two movement/visual owners.
- ReplicatedStorage.TempestTide.V12.Remotes created by central Bootstrap.
  Domain modules declare name/class and attach, no duplicate owners,
  no reused HelmInput or rod-fishing remote names.

## World and model fit

Workspace.TempestTideV12World: server shared island/regions; direct
Launches/Plot01..Plot06 and PlotSpawns/Plot01..Plot06 anchored BasePart CFrame
markers. Launch root underwater and oriented outward; avatar marker safely
above island ground. Plot assignments ephemeral, not saved coordinates.
Workspace.V12Submarines: actual active per-owner models. Actual imported
templates folder ReplicatedStorage.TempestTide.V12.Templates.Submarines with
exact frame IDs, SubRoot marker/PrimaryPart; fallback explicitly labelled
greybox, no invented asset ID.

Roblox runtime axes +X starboard, +Y up, -Z forward. GUPPY hull proxy roughly
(6.5,6,12) studs separate from cosmetic articulated capture arm, pod/bubbles,
two decorative equipment sockets. Art author +X forward converts once
through the actual fitted SubRoot marker. CaptureMount and visible pods
match final capture validation volume (domain owner). Intentionally one
game metre = one stud, arcade, not old 0.28m physically scaled sailing.
GUPPY max depth60; MANTA75/TORTOISE90/KRAKEN160 initial tuning proposals
subject to world fit. Freshwater and Saltwater only; future Brackish and
DeepPressure (rating, not salinity) preserved.

## Authoritative vehicle service

SubmarineSessionService.new(dependencies) sole owner of actual per-user
vehicle/movement lifecycle. World placement, region/depth/swept solid
adapter, profile gateway, transport and trusted clock injected by central
bootstrap. One fixed-step server loop at 30Hz, max six owners; no per-vehicle
Heartbeat connections. Server-controlled anchored kinematic arcade assembly,
finite acceleration/angular velocity, swept solid collision/rotation checks
and certification/depth boundaries. Client never supplies pose, velocity or
outcome. Anchored assembly has no client physics ownership. Only root moves
incrementally; do not use complex naval forces or client CFrame writes.
Cosmetics don't collide or act as physics. No player PvP collision damage.

Copied canonical per-owner snapshot:
OwnerUserId:number, WorldSessionId:string, VehicleId:string,
Generation:number, InputEpoch:number, Revision:number, FrameId exact
GUPPY-01/MANTA-02/TORTOISE-03/KRAKEN-04,
Phase:Docked/Flight/Capture/Docking/Recall, Pose:CFrame, Position:Vector3,
Velocity:Vector3, RegionId:string, WaterType:string, DepthMeters:number,
Hull:number, Shield:number, AutoStabilise:boolean, DockId:string.
Include CanBoard/CanDock and actual distance to own dock for UI; no far
teleport return button. Replicated root movement is visible to others;
targeted own snapshots only for owner UI/control.

Trusted server-only methods:
- GetState(uid) snapshot, GetVehicleRoot(uid,generation) actual read-only
  root ref, IsActive(uid,generation) Flight/Capture, CanCapture(uid,generation)
  Capture current approved owner, IsDocked(uid,generation) actual own dock.
- SetCaptureMode(uid,generation,enabled) server state adjusts flight to
  small controlled corrections; no automated catches.
- ApplyDamage(uid,generation,amount,reason) trusted bounded fictional game
  health, shield first, hull0 emergency recall to own safe dock (preserve
  sealed specimens, only unfinished attempt lost).
- ApplyMovementModifier(uid,generation,key,scale,expiresAt) bounded trusted
  event/control extension; no client pose/input privilege or permanent hold.
- AquariumService provides Admit(uid)->{UserId,PlotId,Generation} after
  durable profile lock and GetOwnerState. Plot generation distinct from
  vehicle generation; bootstrap reconciles. AquariumService alone writes
  owned state, SecureSpecimen trusted transaction, Unload only after
  actual IsDocked. No arbitrary client grant or writes to old profile.
- Other capture/gameplay services inject this one vehicle instance;
  capture session identity derived from WorldSessionId, Generation,
  VehicleId; InputEpoch independent.

## Movement/action transport

ReplicatedStorage.TempestTide.V12.Remotes:

| Name | Class | Meaning |
|---|---|---|
| SubInput | UnreliableRemoteEvent | owner -> server 20Hz normalized held state, max receive 35/s |
| SubRelease | RemoteEvent | Generation, InputEpoch reliable neutral/reissue |
| SubAction | RemoteEvent | own Generation, RequestId, Action, Value; rate/identity validated |
| SubResult | RemoteEvent | targeted authoritative action ack/reason/revision |
| SubState | RemoteEvent | targeted own snapshot ~10Hz |

SubInput fields {Generation, InputEpoch, Sequence, Surge, Strafe, Heave,
Yaw, Pitch, Roll, Brake}. Signed axes [-1,1], Brake[0,1], finite numbers,
missing axes neutral, malformed reject. uint32 wrapping monotonic newer
sequence (delta less than 2^31), true RemoteEvent Player owner, current
admission phase/generation/epoch. 0.35s dead-man. Old/duplicated/flooded
packets can't preserve input; reliable release/phase/reconnect bumps epoch.
No remote accepts CFrame, AssemblyLinearVelocity, game health loss or reward.
SubAction whitelist Board, Dock, CaptureMode(bool), AutoStabilise(bool),
ReLevel. Board requires living avatar near actual verified own dock,
owned compatible selected frame. Dock requires physical near + slow
own marker, bounded short alignment then durable unload. Ability/sonar/
capture domains own separate explicit actions; no automated targeting or
capture. All gameplay effects are fictional, not literal hardware guidance.

## Client and comfort

One local player's flight controller (no per-other-player connection):
setHeldAxis(axis,value,source?), invoke(action,value), setInputEnabled(bool),
getState(), lifecycle subscription. Desktop W/S, A/D, Space/L Ctrl,
vehicle-look mouse yaw/pitch, Z/C roll, X Re-Level, Q contextual capture/net, LeftShift cancel, J/K explicit left/right equipped gadget Tap/Hold/Release, R sonar, F ability/dock, L light, M chart, T menu. These are default keys; saved custom bindings and deterministic conflict-free migration stay authoritative. Empty slots, stale held keys and unavailable capture/sonar never fall through into another action. Gamepad sticks,
triggers/shoulders and touch regions supplied by UI. Capture context
separates small flight correction from tool aim, firing/grab primary
action owned by respective UI/capture domain, no simultaneous trigger
heave + grab. Explicit neutral on window loss, modal, phase/epoch/admission
loss. Camera third-person external only, independent orbit, smooth,
solid obstruction clamp and model clearance; world-readable horizon
default even rolling, optional roll-follow. Acquire only Flight/Capture/
Docking; restore exact prior camera on disembark/menu/death. No fighting
title camera. Player avatar not welded to moving vehicle; on board
freeze/hide at safe own dock, restore on exit/recall; server replication
focus follows active vehicle if needed.

Axis-angle/local rotation vector integration, unrestricted full 360°
yaw/pitch/roll, no clamp Euler pitch. Auto-Stabilise returns roll only
when no roll input, fades near vertical forward axis, never prevents
yaw/pitch/inversion. Re-Level smoothly rotates to upright horizontal
heading without teleport, cancels on explicit rotation. Capture mode
slows/stabilises independently but allows small corrections. Fictional
vehicle inputs and all movement authority remain server-owned.

## Verification

1. Pure six-axis math finite bounds/diagonals/flips, roll-only comfort,
   near vertical/inverted relevel, capture slow, fixed-step invariance,
   collision/cert checks. Six distinct simulated owners, concurrency,
   stale packet/session/epoch, wrong-owner actions, release, disconnect,
   no duplicate vehicle/remote, one central step.
2. Native Roblox properties/rig construction and actual world adapters
   where testable. Lune mock tests verify math and wiring, not Studio
   engine contact/latency.
3. Deployment manifest and official Roblox Luau type/lint gate, preserve
   old tests and default rollback. No automated Studio edit/publication.
4. Authorized actual Studio title->Begin->own dock->board->three-axis
   flips->capture->return->aquarium->second dive; six concurrent owners,
   other players observe motion, no duplicates/reconnect, mobile physical
   device/PC/gamepad. Performance measure server step, network snapshots,
   culling (8 visible representative visitors per visited aquarium, not
   48 heavyweight server Humanoids), low-phone readability.
5. Published private six-player test only after explicit user authorization.
   Do not claim live readiness from headless checks or retire old code yet.
