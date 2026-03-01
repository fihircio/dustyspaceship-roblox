local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local StationService = {}
StationService.__index = StationService

local SUPPLY_COLORS = {
    FuelPod = Color3.fromRGB(88, 255, 180),
    HullPatch = Color3.fromRGB(255, 220, 87),
    ShieldRelay = Color3.fromRGB(124, 185, 255),
}

local function clamp01(v)
    return math.clamp(v, 0, 1)
end

local function distance3(a, b)
    local dx = a.X - b.X
    local dy = a.Y - b.Y
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function cfg(config, key, fallback)
    local value = config[key]
    if value == nil then
        return fallback
    end
    return value
end

function StationService.new(config, shipService)
    local self = setmetatable({}, StationService)

    self.config = config
    self.shipService = shipService
    self.stationsByPlayer = {}
    self.spawnArmedByPlayer = {}
    self.nextAssistAtByPlayer = {}
    self.rng = Random.new(config.Seed + 411)

    local folder = Workspace:FindFirstChild("BaseStations")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "BaseStations"
        folder.Parent = Workspace
    end
    self.folder = folder

    local spaceTripFolder = ReplicatedStorage:FindFirstChild("SpaceTrip")
    if not spaceTripFolder then
        spaceTripFolder = Instance.new("Folder")
        spaceTripFolder.Name = "SpaceTrip"
        spaceTripFolder.Parent = ReplicatedStorage
    end

    local remotesFolder = spaceTripFolder:FindFirstChild("Remotes")
    if not remotesFolder then
        remotesFolder = Instance.new("Folder")
        remotesFolder.Name = "Remotes"
        remotesFolder.Parent = spaceTripFolder
    end

    local assistRemote = remotesFolder:FindFirstChild("StationAssist")
    if not assistRemote then
        assistRemote = Instance.new("RemoteEvent")
        assistRemote.Name = "StationAssist"
        assistRemote.Parent = remotesFolder
    end
    self.assistRemote = assistRemote

    assistRemote.OnServerEvent:Connect(function(player, action)
        self:_handleAssistRequest(player, action)
    end)

    return self
end

function StationService:_difficultyAtZ(z)
    local progressed = math.max(0, (z or 0) - self.config.DockZ)
    local maxDistance = cfg(self.config, "BaseStationDifficultyDistanceMax", 12000)
    return math.clamp(progressed / math.max(1, maxDistance), 0, 1)
end

function StationService:_setBaseStatus(stationState, text)
    stationState.baseStatus = text
end

function StationService:_defenseWavesRemaining(stationState)
    return math.max(0, self.config.BaseStationDefenseWaveCount - (stationState.wavesLaunched or 0))
end

function StationService:_composeStatus(stationState)
    local status = stationState.baseStatus or "Station online"
    if stationState.threatCount and stationState.threatCount > 0 then
        status = string.format("%s | Threats: %d", status, stationState.threatCount)
    end
    return status
end

function StationService:_setShipStationAttrs(entry, stationState)
    local model = entry.model
    if not model then
        return
    end

    local nextAssistAt = self.nextAssistAtByPlayer[entry.player] or 0
    local cooldownRemaining = math.max(0, nextAssistAt - os.clock())
    model:SetAttribute("StationAssistReady", cooldownRemaining <= 0)
    model:SetAttribute("StationAssistCooldown", cooldownRemaining)

    if stationState then
        model:SetAttribute("BaseStationActive", true)
        model:SetAttribute("BaseStationDistance", stationState.distance)
        model:SetAttribute("BaseStationStatus", self:_composeStatus(stationState))
        model:SetAttribute("BaseStationSuppliesCollected", stationState.collected)
        model:SetAttribute("BaseStationSuppliesNeeded", stationState.needed)
        model:SetAttribute("BaseStationThreats", stationState.threatCount or 0)
        model:SetAttribute("BaseStationFuelTriggerPct", math.floor(self.config.BaseStationFuelThreshold * 100 + 0.5))
    else
        model:SetAttribute("BaseStationActive", false)
        model:SetAttribute("BaseStationDistance", 0)
        model:SetAttribute("BaseStationStatus", "No station")
        model:SetAttribute("BaseStationSuppliesCollected", 0)
        model:SetAttribute("BaseStationSuppliesNeeded", 0)
        model:SetAttribute("BaseStationThreats", 0)
        model:SetAttribute("BaseStationFuelTriggerPct", math.floor(self.config.BaseStationFuelThreshold * 100 + 0.5))
    end
end

function StationService:_startAssistCooldown(player)
    self.nextAssistAtByPlayer[player] = os.clock() + cfg(self.config, "BaseStationAssistCooldown", 20)
end

function StationService:_destroyStationForPlayer(player)
    local existing = self.stationsByPlayer[player]
    if not existing then
        return
    end

    if existing.model and existing.model.Parent then
        existing.model:Destroy()
    end

    self.stationsByPlayer[player] = nil
end

function StationService:_handleAssistRequest(player, action)
    if action ~= "RecallStation" and action ~= "TowToStation" then
        return
    end

    local entries = self.shipService:GetShipEntries()
    local entry = entries[player]
    if not entry or entry.state.phase ~= "InFlight" then
        return
    end

    local nextAssistAt = self.nextAssistAtByPlayer[player] or 0
    if os.clock() < nextAssistAt then
        return
    end

    if action == "RecallStation" then
        self:_destroyStationForPlayer(player)
        self:_spawnStation(entry, entry.state.z + cfg(self.config, "BaseStationRecallAhead", 320))
        local recalled = self.stationsByPlayer[player]
        if recalled then
            self:_setBaseStatus(recalled, "Station recalled ahead")
        end
    else
        local stationState = self.stationsByPlayer[player]
        if not stationState or not stationState.root or not stationState.root.Parent then
            self:_spawnStation(entry, entry.state.z + cfg(self.config, "BaseStationTowSpawnAhead", 180))
            stationState = self.stationsByPlayer[player]
        end

        if stationState and stationState.root then
            entry.state.x = stationState.root.Position.X
            entry.state.y = math.clamp(self.config.TrackY + 8, self.config.MinFlightY, self.config.MaxFlightY)
            entry.state.z = stationState.root.Position.Z - cfg(self.config, "BaseStationTowOffset", 64)
            entry.state.speed = math.min(entry.state.speed, entry.modules.Stats.BaseSpeed * 0.45)
            entry.state.dockMessage = "Emergency tow complete. Station ahead."
            if entry.model then
                entry.model:SetAttribute("DockMessage", entry.state.dockMessage)
            end
            self:_setBaseStatus(stationState, "Tow complete. Collect supplies at station")
        end
    end

    self:_startAssistCooldown(player)
end

function StationService:_spawnTurrets(stationState, rootPart)
    local turretCount = math.max(1, self.config.BaseStationTurretCount)

    for i = 1, turretCount do
        local turret = Instance.new("Part")
        turret.Name = string.format("DefenseTurret_%d", i)
        turret.Size = Vector3.new(3, 5, 3)
        turret.Anchored = true
        turret.Material = Enum.Material.Metal
        turret.Color = Color3.fromRGB(99, 118, 153)

        local angle = (i - 1) * ((math.pi * 2) / turretCount)
        local radius = 14
        turret.CFrame = rootPart.CFrame * CFrame.new(math.cos(angle) * radius, 2, math.sin(angle) * radius)
        turret.Parent = stationState.model

        table.insert(stationState.turrets, {
            part = turret,
            nextShotAt = 0,
        })
    end
end

function StationService:_spawnRaider(stationState, difficulty)
    if not stationState.root then
        return
    end

    local angle = self.rng:NextNumber(0, math.pi * 2)
    local radius = cfg(self.config, "BaseStationEnemySpawnRadius", 120)
    local x = stationState.root.Position.X + math.cos(angle) * radius
    local y = stationState.root.Position.Y + self.rng:NextNumber(
        cfg(self.config, "BaseStationEnemySpawnYMinOffset", 10),
        cfg(self.config, "BaseStationEnemySpawnYMaxOffset", 32)
    )
    local z = stationState.root.Position.Z + math.sin(angle) * radius

    local raider = Instance.new("Part")
    raider.Name = "StationRaider"
    raider.Size = Vector3.new(5, 3, 7)
    raider.Anchored = true
    raider.CanCollide = false
    raider.Material = Enum.Material.Metal
    raider.Color = Color3.fromRGB(194, 82, 82)
    raider.CFrame = CFrame.new(x, y, z)
    raider.Parent = stationState.enemiesFolder

    local engine = Instance.new("Part")
    engine.Name = "EngineGlow"
    engine.Size = Vector3.new(2, 2, 2)
    engine.Shape = Enum.PartType.Ball
    engine.Anchored = true
    engine.CanCollide = false
    engine.Material = Enum.Material.Neon
    engine.Color = Color3.fromRGB(255, 115, 115)
    engine.CFrame = raider.CFrame * CFrame.new(0, 0, -4)
    engine.Parent = stationState.enemiesFolder

    local speedScale = 1 + cfg(self.config, "BaseStationEnemySpeedDifficultyScaleMax", 0.32) * difficulty
    local damageScale = 1 + cfg(self.config, "BaseStationEnemyDamageDifficultyScaleMax", 0.28) * difficulty
    local hullScale = 1 + cfg(self.config, "BaseStationEnemyHullDifficultyScaleMax", 0.45) * difficulty

    local wobbleBase = cfg(self.config, "BaseStationEnemyWobbleAmplitudeBase", 7)
    local wobbleMax = cfg(self.config, "BaseStationEnemyWobbleAmplitudeMax", 12)
    local wobbleAmplitude = wobbleBase + (wobbleMax - wobbleBase) * difficulty

    table.insert(stationState.enemies, {
        part = raider,
        glow = engine,
        hp = math.max(1, math.floor(self.config.BaseStationEnemyHull * hullScale + 0.5)),
        speed = self.config.BaseStationEnemySpeed * speedScale,
        damage = self.config.BaseStationEnemyDamage * damageScale,
        wobbleAmplitude = wobbleAmplitude,
        wobble = self.rng:NextNumber(0.7, 2.1),
        wobblePhase = self.rng:NextNumber(0, math.pi * 2),
    })
    stationState.threatCount = #stationState.enemies
end

function StationService:_destroyEnemy(stationState, enemyIndex)
    local enemy = stationState.enemies[enemyIndex]
    if not enemy then
        return
    end

    if enemy.glow and enemy.glow.Parent then
        enemy.glow:Destroy()
    end
    if enemy.part and enemy.part.Parent then
        enemy.part:Destroy()
    end

    table.remove(stationState.enemies, enemyIndex)
    stationState.threatCount = #stationState.enemies
end

function StationService:_fireTurretAt(stationState, turret, enemy)
    turret.nextShotAt = os.clock() + self.config.BaseStationTurretFireInterval

    if turret.part and turret.part.Parent then
        turret.part.Color = Color3.fromRGB(133, 214, 255)
        task.delay(0.09, function()
            if turret.part and turret.part.Parent then
                turret.part.Color = Color3.fromRGB(99, 118, 153)
            end
        end)

        local beam = Instance.new("Part")
        beam.Name = "TurretBeam"
        beam.Anchored = true
        beam.CanCollide = false
        beam.Material = Enum.Material.Neon
        beam.Color = Color3.fromRGB(110, 226, 255)
        beam.Size = Vector3.new(0.5, 0.5, (enemy.part.Position - turret.part.Position).Magnitude)
        beam.CFrame = CFrame.new(turret.part.Position, enemy.part.Position) * CFrame.new(0, 0, -beam.Size.Z * 0.5)
        beam.Parent = stationState.model
        Debris:AddItem(beam, 0.08)
    end

    enemy.hp -= self.config.BaseStationTurretDamage
end

function StationService:_stepStationCombat(player, entry, stationState, dt)
    local shipPos = Vector3.new(entry.state.x, entry.state.y, entry.state.z)
    local stationDistance = stationState.distance or math.huge
    local difficulty = self:_difficultyAtZ(entry.state.z)

    if not stationState.completed and not stationState.combatStarted and stationDistance <= self.config.BaseStationCombatStartDistance then
        stationState.combatStarted = true
        stationState.nextWaveAt = 0
        self:_setBaseStatus(stationState, "Enemy raiders incoming. Hold position")
    end

    local shouldSpawnWave = not stationState.completed
        and stationState.combatStarted
        and not stationState.defenseCleared
        and os.clock() >= stationState.nextWaveAt
        and stationState.wavesLaunched < self.config.BaseStationDefenseWaveCount

    if shouldSpawnWave then
        local bonusMax = cfg(self.config, "BaseStationEnemyWaveBonusMax", 2)
        local bonus = math.floor(bonusMax * difficulty + 0.5)
        local waveMin = self.config.BaseStationEnemyWaveMin + math.floor(bonus * 0.5)
        local waveMax = self.config.BaseStationEnemyWaveMax + bonus

        local count = self.rng:NextInteger(waveMin, waveMax)
        for _ = 1, count do
            self:_spawnRaider(stationState, difficulty)
        end
        stationState.wavesLaunched += 1

        local waveScale = self.config.BaseStationWaveIntervalScalePerWave ^ (stationState.wavesLaunched - 1)
        local nextInterval = self.config.BaseStationEnemyWaveInterval * math.max(0.5, waveScale) * (1 - 0.35 * difficulty)
        nextInterval = math.max(cfg(self.config, "BaseStationEnemyWaveIntervalMin", 1.7), nextInterval)
        stationState.nextWaveAt = os.clock() + nextInterval

        local wavesRemaining = self:_defenseWavesRemaining(stationState)
        if wavesRemaining > 0 then
            self:_setBaseStatus(stationState, string.format("Defense in progress. Waves left: %d", wavesRemaining))
        else
            self:_setBaseStatus(stationState, "Final wave active. Clear remaining raiders")
        end
    end

    for index = #stationState.enemies, 1, -1 do
        local enemy = stationState.enemies[index]
        if not enemy.part or not enemy.part.Parent then
            self:_destroyEnemy(stationState, index)
        else
            local currentPos = enemy.part.Position
            local targetPos = shipPos + Vector3.new(0, 4, 0)
            local toTarget = targetPos - currentPos
            local distance = math.max(0.001, toTarget.Magnitude)
            local direction = toTarget / distance

            local wobble = math.sin(os.clock() * enemy.wobble + enemy.wobblePhase) * (enemy.wobbleAmplitude or 7)
            local lateral = Vector3.new(direction.Z, 0, -direction.X) * wobble
            local nextPos = currentPos + (direction * (enemy.speed or self.config.BaseStationEnemySpeed) + lateral) * dt

            enemy.part.CFrame = CFrame.new(nextPos, targetPos)
            if enemy.glow and enemy.glow.Parent then
                enemy.glow.CFrame = enemy.part.CFrame * CFrame.new(0, 0, -4)
            end

            local hitDistance = distance3(nextPos, shipPos)
            if hitDistance <= self.config.BaseStationEnemyHitRadius then
                self.shipService:ApplyExternalDamage(player, enemy.damage or self.config.BaseStationEnemyDamage, 0.82)
                self:_destroyEnemy(stationState, index)
            elseif stationState.root and (nextPos.Z < stationState.root.Position.Z - self.config.BaseStationEnemyDespawnBehind) then
                self:_destroyEnemy(stationState, index)
            end
        end
    end

    for _, turret in ipairs(stationState.turrets) do
        if turret.part and turret.part.Parent and os.clock() >= turret.nextShotAt then
            local bestIndex = nil
            local bestDistance = self.config.BaseStationTurretRange

            for index, enemy in ipairs(stationState.enemies) do
                if enemy.part and enemy.part.Parent then
                    local d = distance3(turret.part.Position, enemy.part.Position)
                    if d < bestDistance then
                        bestDistance = d
                        bestIndex = index
                    end
                end
            end

            if bestIndex then
                local enemy = stationState.enemies[bestIndex]
                self:_fireTurretAt(stationState, turret, enemy)
                if enemy.hp <= 0 then
                    self:_destroyEnemy(stationState, bestIndex)
                end
            end
        end
    end

    stationState.threatCount = #stationState.enemies

    if stationState.combatStarted and not stationState.defenseCleared then
        if stationState.wavesLaunched >= self.config.BaseStationDefenseWaveCount and stationState.threatCount <= 0 then
            stationState.defenseCleared = true
            self:_setBaseStatus(stationState, "Defense clear. You may collect station supplies")
        end
    end
end

function StationService:_spawnStation(entry, forceZ)
    local player = entry.player
    local state = entry.state

    self:_destroyStationForPlayer(player)

    local model = Instance.new("Model")
    model.Name = string.format("Station_%d", player.UserId)

    local stationX = math.clamp(state.x, -self.config.LaneHalfWidth + 25, self.config.LaneHalfWidth - 25)
    local stationY = self.config.TrackY
    local stationZ = forceZ or (state.z + self.config.BaseStationSpawnAhead)

    local root = Instance.new("Part")
    root.Name = "Root"
    root.Size = Vector3.new(2, 2, 2)
    root.Transparency = 1
    root.CanCollide = false
    root.Anchored = true
    root.CFrame = CFrame.new(stationX, stationY, stationZ)
    root.Parent = model
    model.PrimaryPart = root

    local pad = Instance.new("Part")
    pad.Name = "DockPad"
    pad.Size = Vector3.new(34, 2, 34)
    pad.Anchored = true
    pad.Material = Enum.Material.Metal
    pad.Color = Color3.fromRGB(75, 86, 112)
    pad.CFrame = root.CFrame * CFrame.new(0, -1, 0)
    pad.Parent = model

    local ring = Instance.new("Part")
    ring.Name = "BeaconRing"
    ring.Size = Vector3.new(40, 1, 40)
    ring.Anchored = true
    ring.Material = Enum.Material.Neon
    ring.Color = Color3.fromRGB(137, 198, 255)
    ring.Transparency = 0.35
    ring.CFrame = root.CFrame * CFrame.new(0, 3, 0)
    ring.Parent = model

    local tower = Instance.new("Part")
    tower.Name = "ControlTower"
    tower.Size = Vector3.new(8, 16, 8)
    tower.Anchored = true
    tower.Material = Enum.Material.Metal
    tower.Color = Color3.fromRGB(44, 55, 82)
    tower.CFrame = root.CFrame * CFrame.new(0, 7, -12)
    tower.Parent = model

    local enemiesFolder = Instance.new("Folder")
    enemiesFolder.Name = "Raiders"
    enemiesFolder.Parent = model

    local needed = #self.config.BaseStationSupplyTypes
    local stationState = {
        model = model,
        root = root,
        baseStatus = "Approach station and collect supplies",
        collected = 0,
        needed = needed,
        distance = stationZ - state.z,
        completed = false,
        combatStarted = false,
        defenseCleared = false,
        wavesLaunched = 0,
        nextWaveAt = 0,
        enemies = {},
        enemiesFolder = enemiesFolder,
        turrets = {},
        threatCount = 0,
        rewardGranted = false,
    }

    self:_spawnTurrets(stationState, root)

    for i, supplyName in ipairs(self.config.BaseStationSupplyTypes) do
        local supply = Instance.new("Part")
        supply.Name = supplyName
        supply.Size = Vector3.new(4, 4, 4)
        supply.Anchored = true
        supply.CanCollide = false
        supply.Material = Enum.Material.Neon
        supply.Color = SUPPLY_COLORS[supplyName] or Color3.fromRGB(170, 229, 255)

        local angle = (i - 1) * ((math.pi * 2) / math.max(1, needed))
        local radius = 12
        local offset = Vector3.new(math.cos(angle) * radius, 2.5, math.sin(angle) * radius)
        supply.CFrame = root.CFrame * CFrame.new(offset)
        supply.Parent = model

        local prompt = Instance.new("ProximityPrompt")
        prompt.Name = "CollectPrompt"
        prompt.ActionText = "Collect"
        prompt.ObjectText = supplyName
        prompt.KeyboardKeyCode = Enum.KeyCode.E
        prompt.MaxActivationDistance = 16
        prompt.Parent = supply

        prompt.Triggered:Connect(function(triggeringPlayer)
            if triggeringPlayer ~= player then
                return
            end
            if not supply.Parent then
                return
            end
            if not stationState.defenseCleared then
                local wavesRemaining = self:_defenseWavesRemaining(stationState)
                self:_setBaseStatus(stationState, string.format("Clear station raiders first. Waves left: %d", wavesRemaining))
                return
            end

            supply:Destroy()
            stationState.collected += 1

            if stationState.collected >= stationState.needed then
                stationState.completed = true
                self:_setBaseStatus(stationState, "Resupply complete. Fuel, hull and shield restored")

                local stats = entry.modules.Stats
                entry.state.fuel = math.min(stats.MaxFuel, entry.state.fuel + stats.MaxFuel * self.config.BaseStationFuelRestorePercent)
                entry.state.hull = math.min(stats.MaxHull, entry.state.hull + stats.MaxHull * self.config.BaseStationHullRestorePercent)
                entry.state.shield = math.min(stats.MaxShield, entry.state.shield + stats.MaxShield * self.config.BaseStationShieldRestorePercent)

                self.spawnArmedByPlayer[player] = false
            else
                self:_setBaseStatus(stationState, string.format("Collected supplies %d/%d", stationState.collected, stationState.needed))
            end
        end)
    end

    model.Parent = self.folder
    self.stationsByPlayer[player] = stationState
    self.spawnArmedByPlayer[player] = false
end

function StationService:Update(dt)
    local stepDt = dt or 0.2
    local entries = self.shipService:GetShipEntries()

    for player, entry in pairs(entries) do
        local state = entry.state
        local stats = entry.modules.Stats

        local fuelRatio = clamp01(state.fuel / math.max(1, stats.MaxFuel))
        local stationState = self.stationsByPlayer[player]

        if state.phase ~= "InFlight" then
            self:_destroyStationForPlayer(player)
            self.spawnArmedByPlayer[player] = true
            self:_setShipStationAttrs(entry, nil)
        else
            if self.spawnArmedByPlayer[player] == nil then
                self.spawnArmedByPlayer[player] = true
            end

            if not stationState and fuelRatio >= self.config.BaseStationRearmsAtFuelPercent then
                self.spawnArmedByPlayer[player] = true
            end

            if not stationState and self.spawnArmedByPlayer[player] and fuelRatio <= self.config.BaseStationFuelThreshold then
                self:_spawnStation(entry)
                stationState = self.stationsByPlayer[player]
            end

            if stationState and stationState.model and stationState.model.Parent and stationState.model.PrimaryPart then
                local distance = stationState.model.PrimaryPart.Position.Z - state.z
                stationState.distance = distance

                if not stationState.completed then
                    if distance < -self.config.BaseStationDespawnBehind then
                        self:_destroyStationForPlayer(player)
                        stationState = nil
                    elseif distance <= self.config.BaseStationApproachDistance and stationState.baseStatus == "Approach station and collect supplies" then
                        self:_setBaseStatus(stationState, "Station in range. Slow down and collect supplies")
                    end
                elseif distance < -self.config.BaseStationCleanupBehind then
                    self:_destroyStationForPlayer(player)
                    stationState = nil
                end

                if stationState then
                    self:_stepStationCombat(player, entry, stationState, stepDt)
                end

                if stationState and stationState.completed and stationState.defenseCleared and not stationState.rewardGranted then
                    stationState.rewardGranted = true

                    entry.state.z += self.config.BaseStationCompletionJumpDistance
                    if type(self.shipService.GrantWeaponCore) == "function" then
                        self.shipService:GrantWeaponCore(player, self.config.BaseStationWeaponCoreReward)
                    end

                    self:_setBaseStatus(
                        stationState,
                        string.format(
                            "Station contract complete. Warp jump +%dm and weapon core reward granted",
                            self.config.BaseStationCompletionJumpDistance
                        )
                    )
                end
            else
                stationState = nil
                self.stationsByPlayer[player] = nil
            end

            self:_setShipStationAttrs(entry, stationState)
        end
    end

    for player in pairs(self.stationsByPlayer) do
        if not entries[player] then
            self:_destroyStationForPlayer(player)
            self.spawnArmedByPlayer[player] = nil
            self.nextAssistAtByPlayer[player] = nil
        end
    end
end

return StationService
