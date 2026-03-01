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

function StationService.new(config, shipService)
    local self = setmetatable({}, StationService)

    self.config = config
    self.shipService = shipService
    self.stationsByPlayer = {}
    self.spawnArmedByPlayer = {}

    local folder = Workspace:FindFirstChild("BaseStations")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "BaseStations"
        folder.Parent = Workspace
    end
    self.folder = folder

    return self
end

function StationService:_setShipStationAttrs(entry, stationState)
    local model = entry.model
    if not model then
        return
    end

    if stationState then
        model:SetAttribute("BaseStationActive", true)
        model:SetAttribute("BaseStationDistance", stationState.distance)
        model:SetAttribute("BaseStationStatus", stationState.status)
        model:SetAttribute("BaseStationSuppliesCollected", stationState.collected)
        model:SetAttribute("BaseStationSuppliesNeeded", stationState.needed)
        model:SetAttribute("BaseStationFuelTriggerPct", math.floor(self.config.BaseStationFuelThreshold * 100 + 0.5))
    else
        model:SetAttribute("BaseStationActive", false)
        model:SetAttribute("BaseStationDistance", 0)
        model:SetAttribute("BaseStationStatus", "No station")
        model:SetAttribute("BaseStationSuppliesCollected", 0)
        model:SetAttribute("BaseStationSuppliesNeeded", 0)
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

    local needed = #self.config.BaseStationSupplyTypes
    local stationState = {
        model = model,
        status = "Approach station and collect supplies",
        collected = 0,
        needed = needed,
        distance = self.config.BaseStationSpawnAhead,
        completed = false,
    }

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
                stationState.status = "Resupply complete. Fuel and hull restored"

                local stats = entry.modules.Stats
                entry.state.fuel = math.min(stats.MaxFuel, entry.state.fuel + stats.MaxFuel * self.config.BaseStationFuelRestorePercent)
                entry.state.hull = math.min(stats.MaxHull, entry.state.hull + stats.MaxHull * self.config.BaseStationHullRestorePercent)
                entry.state.shield = math.min(stats.MaxShield, entry.state.shield + stats.MaxShield * self.config.BaseStationShieldRestorePercent)

                -- Keep threshold logic stable by requiring fuel to recover above re-arm target before spawning another station.
                self.spawnArmedByPlayer[player] = false
            else
                stationState.status = string.format("Collected supplies %d/%d", stationState.collected, stationState.needed)
            end
        end)
    end

    model.Parent = self.folder
    self.stationsByPlayer[player] = stationState
    self.spawnArmedByPlayer[player] = false
end

function StationService:Update()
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
                    elseif distance <= self.config.BaseStationApproachDistance and stationState.status == "Approach station and collect supplies" then
                        stationState.status = "Station in range. Slow down and collect supplies"
                    end
                elseif distance < -self.config.BaseStationCleanupBehind then
                    self:_destroyStationForPlayer(player)
                    stationState = nil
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
