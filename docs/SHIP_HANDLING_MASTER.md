# TEMPEST TIDE — Ship Handling, Steering & Seakeeping (controlling addendum)

This addendum supersedes earlier tuning where conflicting. Target: heavy displacement wooden sailing vessel; no hidden motor; server-authoritative shared ship; fix excessive yaw/spin then add weight and seakeeping.

## Locked P0 starting values (`src/ship/ShipConfig.luau`)
- `LowSpeedYawAssist = 0.0` (no propeller wash / no pivot-in-place)
- `RudderAccel = 0.0020`, `RudderMaxAccel = 1.25`
- `RudderResponse = 1.8`
- `RudderMaxAngleDeg = 24`, `RudderDeadzone = 0.06`, `RudderCurveExponent = 1.25`
- `YawDampingLinear = 0.75` (s^-1), `YawDampingQuadratic = 0.12` (s^-1 per rad/s)
- `RudderDragRatio = 0.18`
- `MaxNormalYawRate = 0.15` rad/s, `YawSoftLimitStart = 0.16` rad/s, `YawSoftLimitGain = 2.5` s^-1
- Keep `MaxForwardSpeed=32`, `MaxReverseSpeed=8`, `AuxMotorEnabled=false`, `KeelLinearAccel=0.9`, `KeelQuadraticAccel=0.16`, `KeelMaxAccel=7.5`, ten buoyancy probes, ballast, stability roll/pitch separation, server ownership (`allowHelmOwnership=false`).

## Required physics
- Rudder force = empirical signed `u*|u|` with `RudderAccel`/`RudderMaxAccel`, applied at stern `RudderForceReference`, `ApplyAtCenterOfMass=false`. Zero force at zero forward flow; astern reverses sign.
- Dedicated world-Y `YawHydrodynamicTorque` at root centre: `accel = -c1*r - c2*r*|r| - softLimitGain*excess`, torque = `I_y * accel`, `I_y` estimated from root dims (same box estimate used by controller). Always opposes yaw; zero at zero yaw; smooth above `YawSoftLimitStart`. Keep it out of roll/pitch `StabilityTorque`.
- Low-speed yaw assist disabled in production (YawAssistTorque zero/unused).
- Turn-induced drag opposite water-relative horizontal velocity, proportional to |rudder side accel| * `RudderDragRatio`, capped, zero at neutral rudder.
- Preserve sail polar/apparent wind, keel lateral resistance, leeway/water-relative point velocities, no velocity overwrite, no CFrame steering.
- Telemetry (~10 Hz): `ShipYawRateRad`, `ShipYawRateDeg`, `ShipYawDampingTorque`, `ShipYawDampingAccel`, `ShipRudderInput`, `ShipRudderCommandDeg`, `ShipRudderSideAccel`, `ShipWaterForwardSpeed`, `ShipWaterLateralSpeed`, `ShipSideslipDeg`, `ShipTurnRadiusEstimate` (R=|V|/|r|, safe sentinel at r~0), `ShipTurnDragAccel`; keep existing fields.
- Controller must expose public `step(dt, context)` for `ShipPhysicsCoordinator`; if `context.Now` provided use it for water sampler time; support being started externally (coordinator owns the one PreSimulation connection) without double-running.

## Handling acceptance
- Stationary + full rudder, calm/furled: negligible yaw (~0). 2–5 studs/s: ~0–1.5°/s steady yaw. 8–12: ~1.5–4°/s. 18–22: ~4.5–7°/s. 24–32: <= ~8.6°/s sustained. Half rudder ~<=half full rate.
- Release rudder: decays gradually, keeps new heading, no snap. Opposite rudder checks yaw before reversing. Astern reverses rudder sign.
- Full 90° turn at ~20 studs/s: 12–18 s, broad arc, ~8–18% speed loss. No centre pivot, no yaw-rate spike.
- Head/following/beam/quartering seas produce independent heave/pitch/roll/sway/yaw; neutral rudder in beam sea does not spiral.

## Input / camera / wake / audio
- Deadzone 0.06 + exponent 1.25 after normalizing gamepad stick X; proportional touch steering centred; released input returns to zero; no camera-to-rudder coupling.
- Camera yaw follow slight lag ~0.25–0.45 s, horizon mostly stable, preserve orbit/collision/sea clearance/impact shake.
- Wake uses actual trajectory/water-relative velocity, existing patches stay behind previous positions, asymmetric side spray by immersion/sideslip, single owner `ShipWakeController`.
- Turn/rudder load audio only through existing `ShipAudioController` with suitable existing sounds; no new audio owner, no fake art.

## Anchor / deck water
- Anchor: store fixed world anchor point + bow attachment, compliant scope/tether (RopeConstraint or damped spring with max tension), swing under wind/current/waves within scope, load then existing drag hysteresis; no CFrame snapping; keep MaxLowerSpeed=6 and state machine; raising releases gradually.
- Deck water/damage add weight gradually via existing physical mass paths, no spin impulse; secured hatches default true, pumps/bilge preserved.

## Verification
- Pure Lune tests must cover zero-flow rudder, speed scaling, saturation only high speed, astern sign, zero low-speed assist, damping both signs/zero/quadratic/soft smoothness, deadzone/exponent/response symmetry, release neutral, turn drag, no NaN/inf.
- Studio: speed matrix 0/5/10/20/24/32 studs/s, 90°/180° turns, release/opposite rudder, astern, sea-state matrix, helm transfer/disconnect, 2/4-client shared ship; export telemetry and captures. Do not call complete unless these pass.
