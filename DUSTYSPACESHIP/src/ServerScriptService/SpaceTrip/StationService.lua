local Debris = game:GetService("Debris")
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

function StationService.new(config, shipService)
    local self = setmetatable({}, StationService)

    self.config = config
    self.shipService = shipService
    self.stationsByPlayer = {}
    self.spawnArmedByPlayer = {}
    self.rng = Random.new(config.Seed + 411)

    local folder = Workspace:FindFirstChild("BaseStations")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "BaseStations"
        folder.Parent = Workspace
    end
    self.folder = folder

    return self
end

function StationService:_setBaseStatus(stationState, text)
    stationState.baseStatus = text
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

function StationService:_spawnRaider(stationState)
    if not stationState.root then
        return
    end

    local angle = self.rng:NextNumber(0, math.pi * 2)
    local radius = self.config.BaseStationEnemySpawnRadius
    local x = stationState.root.Position.X + math.cos(angle) * radius
    local y = stationState.root.Position.Y + self.rng:NextNumber(10, 32)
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

    table.insert(stationState.enemies, {
        part = raider,
        glow = engine,
        hp = math.max(1, self.config.BaseStationEnemyHull),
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

    if not stationState.completed and not stationState.combatStarted and stationDistance <= self.config.BaseStationCombatStartDistance then
        stationState.combatStarted = true
        stationState.nextWaveAt = 0
        self:_setBaseStatus(stationState, "Enemy raiders incoming. Hold position")
    end

    if not stationState.completed and stationState.combatStarted and os.clock() >= stationState.nextWaveAt then
        local count = self.rng:NextInteger(self.config.BaseStationEnemyWaveMin, self.config.BaseStationEnemyWaveMax)
        for _ = 1, count do
            self:_spawnRaider(stationState)
        end
        stationState.nextWaveAt = os.clock() + self.config.BaseStationEnemyWaveInterval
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

            local wobble = math.sin(os.clock() * enemy.wobble + enemy.wobblePhase) * 7
            local lateral = Vector3.new(direction.Z, 0, -direction.X) * wobble
            local nextPos = currentPos + (direction * self.config.BaseStationEnemySpeed + lateral) * dt

            enemy.part.CFrame = CFrame.new(nextPos, targetPos)
            if enemy.glow and enemy.glow.Parent then
                enemy.glow.CFrame = enemy.part.CFrame * CFrame.new(0, 0, -4)
            end

            local hitDistance = distance3(nextPos, shipPos)
            if hitDistance <= self.config.BaseStationEnemyHitRadius then
                self.shipService:ApplyExternalDamage(player, self.config.BaseStationEnemyDamage, 0.82)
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
end

function StationService:_spawnStation(entry)
    local player = entry.player
    local state = entry.state

    self:_destroyStationForPlayer(player)

    local model = Instance.new("Model")
    model.Name = string.format("Station_%d", player.UserId)

    local stationX = math.clamp(state.x, -self.config.LaneHalfWidth + 25, self.config.LaneHalfWidth - 25)
    local stationY = self.config.TrackY
    local stationZ = state.z + self.config.BaseStationSpawnAhead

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
        distance = self.config.BaseStationSpawnAhead,
        completed = false,
        combatStarted = false,
        nextWaveAt = 0,
        enemies = {},
        enemiesFolder = enemiesFolder,
        turrets = {},
        threatCount = 0,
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
                self:_setBaseStatus(
                    stationState,
                    string.format("Collected supplies %d/%d", stationState.collected, stationState.needed)
                )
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
        end
    end
end

return StationService
