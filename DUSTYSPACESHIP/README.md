# DustySpaceship - Vertical Slice Scaffold

This project now includes an end-to-end parallel set:
- `Track A`: biome-based procedural generation
- `Track B`: ship module loadouts and stat-driven handling
- `Track C`: distance-based event director

## Controls (prototype)
- `W/S`: throttle forward/back
- `A/D`: steer left/right
- `Space`: brake
- `LeftShift`: boost

## Implemented systems

### 1) Survival core
- In-lane asteroids + pirate mines as hazards.
- Hull, shield, and fuel loops.
- Fuel drain scales with speed and active event.
- Checkpoint reset when hull/fuel reaches zero.

### 2) Biome templates (Track A)
- `DeepSpace`
- `DebrisField`
- `NebulaPass`
- `PirateZone`

Each biome changes:
- hazard density
- in-lane hazard chance
- pickup frequency
- visual treatment (star tint + fog in nebula)

### 3) Ship module system (Track B)
Deterministic player loadout from:
- Engine
- Hull
- Shield
- Cargo

Modules affect:
- acceleration/top speed/handling
- fuel capacity and usage
- hull/shield capacity and regen
- damage taken

### 4) Event director (Track C)
Distance-driven events:
- `SolarStorm` (fuel pressure)
- `PiratePressure` (higher damage + speed cap)
- `GravityShear` (lateral drift force)

Server publishes event state and each ship applies event modifiers live.

## HUD telemetry
Current HUD displays:
- speed
- hull/max hull
- shield/max shield
- fuel/max fuel
- distance + checkpoint
- current biome
- current event
- active module IDs

## Key files
- `src/ReplicatedStorage/SpaceTrip/Config.lua`
- `src/ReplicatedStorage/SpaceTrip/ModuleConfig.lua`
- `src/ServerScriptService/SpaceTrip/SegmentService.lua`
- `src/ServerScriptService/SpaceTrip/ShipService.lua`
- `src/ServerScriptService/SpaceTrip/EventService.lua`
- `src/ServerScriptService/SpaceTrip/Boot.server.lua`
- `src/StarterPlayer/StarterPlayerScripts/SpaceTripClient.client.lua`

## Sync in Studio (Rojo)
From `DUSTYSPACESHIP/` run:
- `rojo serve`
- open Roblox Studio place and connect

Project file:
- `DUSTYSPACESHIP/default.project.json`

## Next parallel set suggestion
1. `Track A`: biome-specific prefab sets (gates, ruins, stations).
2. `Track B`: true inventory + equip UI for modules.
3. `Track C`: event objective chains (escort, defend, salvage) with rewards.
