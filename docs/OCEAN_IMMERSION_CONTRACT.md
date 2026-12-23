# TEMPEST TIDE — Ocean Correctness, Storm Immersion & Runtime Hardening — Shared Implementation Contract

Source of truth: the user's 1225-line **Ocean Correctness, Storm Immersion & Runtime Hardening** plan (latest, overrides older `newwork.md` where conflicting). Preserve existing dark slate/navy art direction; do not duplicate systems that already exist (one Atmosphere owner, one Clouds, one lens ScreenGui, one storm audio graph, one weather director, existing ocean geometry, existing tunnel/waterfall/lens contracts).

## Shared APIs and replicated state (owners must match these names)

- **OceanWaves / WaterSurfaceSampler**
  - `OceanWaves.SurfaceSample` gains `velocity: Vector3`.
  - `OceanWaves.getSurfaceState(waveSet, x, z, t, opts?, out?)` returns a fused sample: `y`, `normal`, `velocity`, `jacobian`, `foamSource`, `breaking`, `foamMask`, `depth`, `baseX/baseZ`, residual/confidence fields. One `invertHorizontal()` + one fused `evaluate(... wantVelocity=true, wantNormal=true, wantJacobian=true)`.
  - `WaterSurfaceSampler.sampleOcean()` calls `getSurfaceState()` once (module-scope reusable scratch), adds `meanWaterLevel` and `currentVelocity` exactly once. Keep `getSurfaceInfo`/`getFlow` backwards compatible.
- **StormOceanRenderer**
  - Full finite-difference tangents and Jacobian per vertex: `tangentX=(1+dXdx,yx,dZdx)`, `tangentZ=(dXdz,yz,1+dZdz)`, `normal=tangentZ:Cross(tangentX).Unit` (+Y), `jac=(1+dXdx)(1+dZdz)-dXdz*dZdx`. No clamping negative J; no NaN normals.
  - Time-based cadence accumulators: `TargetUvHz=13`, `TargetShadeHz=10`, capped catch-up; flash immediate. Keep geometry budget.
  - Snapshot/simulation timestamps recorded + diagnostics attributes.
  - Cave exclusion mask driven by live `Workspace.Tunnel/WaterChannel/StillSurface` (fallback `PlungePool`): exclude triangles intersecting pool local XZ rectangle + small margin; rebuild only on recenter/pool CFrame/Size change; preserve attributes/UV/normals/colors.
  - Diagnostics in `Workspace.PoolDebug`: `NearMs, UpdateMs, GeoChunkMs, GeoSnapshotMs, ShadeMs, UvMs, ShadeHz, UvHz, SnapshotHz, SnapshotFrames, SnapshotTime, SnapshotCommitTime, SimulationSampleTime, SnapshotLeadMs, OceanHoleFaces, OceanFaceCount, CavePoolFound, CaveMaskVersion`. Remove fake zero metrics or make them real.
  - `StormOceanConfig` comments updated to actual measured cell spacing/Nyquist; `StormWaveSet` rare packet group speed scale `1.0`.
- **SeaState**
  - `SeaStateController.setWindSeaScale(scale)` / `SeaStateController.clearWindSeaScale()` transiently multiply only WindSea+Chop (preserve LongSwell/CrossSwell phase), for eerie calm.
  - Tests validate all seven `SeaStateProfiles` persistent background Hs bands using `PhysicsUnits` (baseHs or documented estimator); tune only if failing and keep steepness/foldover budgets.
- **Weather fronts / eye relief (StormWeatherDirector)**
  - Replicated Workspace attrs: `StormFrontActive, StormFrontRevision, StormFrontStartTime, StormFrontDuration, StormFrontDirX, StormFrontDirZ, StormFrontStrength, StormFrontProgress, StormFrontStage, StormFrontTimeToArrival, StormFrontWindSpeed`.
  - Front prelude over existing FullStorm -> Squall transition; use `Workspace:GetServerTimeNow()`; no second director/loop; no Atmosphere writes outside director; existing `StormWeather:setRainIntensity()`; wind blend from `Workspace.GlobalWind`.
  - EyeRelief rare calm event preserves long swell via SeaStateController wind-sea scale; coordinates with WeatherDirector existing states.
  - Keep publishing `Workspace.StormLightningFrequencyMultiplier`; sanitize server-side.
- **Lightning**
  - `StormLightningServer.nextGapSeconds()` main gaps divided by sanitized multiplier clamped `[0.5, 1.5]`; cluster gaps unchanged; preserve `MIN_BROADCAST_SPACING` and `MAX_SERVER_RATE_PER_MINUTE`.
  - Landmark reveals: tag existing exterior rocks/islands (never cave/ship) `StormRevealLandmark` with optional attrs; `StormLightningClient` caches tagged set, listens add/remove, shortlists forward cone/distance/cooldown on real lightning payloads, subtle client-local brightness/local light bounded to flash envelope; no fake models/UI; no reveal when indoors/cave.
- **Lens droplets (WaterLensDroplets)**
  - `WaterLensDroplets.setEnvironment({rainFactor, rainIntensity, shelter, underwater, wind})` and `WaterLensDroplets.onSurfaceSplash(strength, wind?)` module facade + Controller methods. Pure exported `WaterLensDroplets.computeExposure(rainFactor, rainIntensity, shelter, underwater)`.
  - Ambient rain drops at 5-10Hz accumulator cadence, pooled sprites, ~2-3/s max full exposure, edge-biased, wind-projected clamped drift; zero when dry/underwater/full shelter; existing bow/hull/stern tunnel events unchanged; QA attrs/scenarios (`RainLight, RainHeavy, SplashMedium, SplashStrong, Sheltered, DryClear, UnderwaterClear`).
- **StormOceanClient / underwater / cave audio**
  - Persistent gate resolver (`DescendantAdded/Removing`, `AncestryChanged`, `GetPropertyChangedSignal("CFrame")`/`Size` if useful), canonical gate state + `GateVersion`; configure renderer+sampler; no 30s giveup.
  - Underwater hysteresis: enter below surface-0.25, exit above surface+0.12, hold 0.10s; smooth tint/bubbles/audio/lens; no chatter.
  - Cave indoor probe reads live `Workspace.Tunnel` attrs (`TunnelOrigin`, `TunnelLength` etc.) + arch bounds; publish `Workspace.StormIndoorFactor`; feed audio/foley/lens shelter.
  - Environment snapshot at 5-10Hz from replicated attrs: `StormRainFactor`, `StormWeatherRainIntensity`, `GlobalWind`, `StormIndoorFactor`, underwater, camera; feed `WaterLensDroplets.setEnvironment`, `StormAudio:setEnvironment`, `StormFoley:setEnvironment`; `StormBoatImpact` and crest edge -> `WaterLensDroplets.onSurfaceSplash`.
  - Fix `NearMs=nearMs` (not `updateMs`); publish diagnostics.
- **StormAudio / StormFoley**
  - `StormAudio:setEnvironment(opts)` with `{underwater:boolean, indoorFactor:number, rainExposure:number, intensity:number}`; add dedicated modern `AudioEqualizer` in wire chain (feature-detected) / legacy `SoundGroup` effects fallback; one AudioListener; no duplicate beds; smooth 0.35-0.7s transitions; underwater lowers highs/increases low rumble, cave reduces highs/rain/wind.
  - `StormFoley:setEnvironment(indoor:boolean, zone:string?)` preserve API, integrate with existing one-shots.
  - Spatial cave waterfall source: parent legacy Sound (or AudioEmitter) to tunnel waterfall anchor using uploaded ID `rbxassetid://73608289157591` (`assets/ship_audio/waterfall_roar_loop.wav`), bounded rolloff, graceful if missing; do not make a second full-screen loop.
- **VFX culler / ship VFX adapter**
  - `DecorativeVfxCuller` per-root `DescendantAdded/DescendantRemoving` listeners, disconnect/restore on unregister/destroy; only tagged decorative instances.
  - `StormBoatVfx` + `ShipWakeController`: resolve optional named attachments `BowVfxAttachment, SternVfxAttachment, PortWaterlineAttachment, StarboardWaterlineAttachment, DeckRainAttachment, MastRiggingAttachment` with safe fallback to existing refs (placeholder); sample `WaterSurfaceSampler` for relative velocity/normal impact/breaking; no final placeholder dimensions claimed, no authoritative client damage.

## Tests required
`tests/test_surface_state_parity.luau`, `tests/test_ocean_renderer_math.luau`, extended `tests/test_sea_state_system.luau`, `tests/test_front_timeline.luau`, `tests/test_lens_exposure.luau`, `tests/test_lightning_multiplier.luau`, plus pure helper tests for underwater/indoor/immersion where possible. Existing `tests/test_wave_system.luau`, `tests/test_ship_physics.luau`, `tests/test_ship_intro.luau`, `tests/test_tunnel_system.luau` must keep passing.

## Constraints
- No new top-level weather/audio/lens managers; extend existing files only. No new src modules needed; keep sync script mapping unchanged unless unavoidable.
- No Studio MCP calls by subagents; parent owns deploy/Play/screenshots. Subagents edit only and skip compile/lint/format runs; parent verifies.
