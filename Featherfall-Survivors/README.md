# Featherfall Survivors - MVP Scaffold

This scaffold gives you a clean starting point for:
- Sanctuary hub flow
- Queue + round lifecycle
- Crash Survival mode event sequencing
- Crash objective interactions (repair/parachute/rescue)
- Basic player profile/currency data
- DataStore-backed profile persistence + client profile sync
- Shared configs for fast balancing

## Structure

- `src/ReplicatedStorage/Modules`: shared configs
- `src/ServerScriptService/Services`: server systems
- `src/ServerScriptService/Boot.server.lua`: bootstraps server services/remotes
- `src/StarterPlayer/StarterPlayerScripts/ClientBoot.client.lua`: lightweight runtime HUD + queue/objective buttons
- `src/Workspace`: optional mapped workspace subtree (`Workspace/ObjectiveScaffold`)

## Next build steps

1. Replace temporary HUD buttons with world interactions + designed GUI
2. Migrate DataStore layer to ProfileService for session locking
3. Connect objective triggers to physical map parts/proximity prompts
4. Connect rewards to inventory/equipment UI

## Studio: World Objective Setup

1. Create three parts in your crash map (for repair/parachute/rescue).
2. Insert a `ProximityPrompt` inside each part.
3. Set prompt attributes:
   - `IsCrashObjective` (Boolean) = `true`
   - `ObjectiveId` (String) = one of:
     - `RepairPanel`
     - `FindParachute`
     - `RescuePassenger`
4. Play test, queue Crash Survival, and trigger each prompt once.

## Auto Objective Scaffold

- On server boot, `WorkspaceSetupService` now prefers `Workspace/CrashMap/Objectives`.
- If `CrashMap` does not exist, it falls back to `Workspace/CrashObjectives`.
- It adds three anchored parts with prompts and correct objective attributes.
- This is idempotent: it updates existing scaffold parts/prompts instead of duplicating them.

## Marker-Based Placement

If you create `Workspace/CrashMap/ObjectiveMarkers`, scaffolded objective parts will snap to marker positions.

- Supported marker instance types: `BasePart`, `Attachment`
- Supported marker names per objective:
  - `RepairPanel`, `RepairPanelMarker`, `RepairPanelPart`
  - `FindParachute`, `FindParachuteMarker`, `FindParachutePart`
  - `RescuePassenger`, `RescuePassengerMarker`, `RescuePassengerPart`
