local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local Workspace = game:GetService("Workspace")

local moduleConfig = require(ReplicatedStorage:WaitForChild("SpaceTrip"):WaitForChild("ModuleConfig"))

local ShipService = {}
ShipService.__index = ShipService
local MODEL_YAW_OFFSET = math.rad(180)
local MAX_WEAPON_TIER = 3

local MONETIZATION = {
    WeaponLicenseGamePassId = 0, -- Set to real gamepass id to enable Robux purchase prompt.
    EmergencyRearmProductId = 0, -- Set to real developer product id to enable Robux purchase prompt.
}
local RECEIPT_CACHE_LIMIT = 250

local function clampAxis(value)
    return math.clamp(value, -1, 1)
end

local function distanceXZ(a, b)
    local dx = a.X - b.X
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
end

local function distance3(a, b)
    local dx = a.X - b.X
    local dy = a.Y - b.Y
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function pickByUserId(items, userId, salt)
    local index = ((math.abs(userId) + salt) % #items) + 1
    return items[index]
end

local TEMPLATE_NAMES = {
    "ItaacShip",
    "IsaacShip",
    "Itaac",
    "Isaac",
}

local function findNamedModel(parent, names)
    if not parent then
        return nil
    end

    for _, name in ipairs(names) do
        local candidate = parent:FindFirstChild(name)
        if candidate and candidate:IsA("Model") then
            return candidate
        end
    end

    for _, descendant in ipairs(parent:GetDescendants()) do
        if descendant:IsA("Model") then
            for _, name in ipairs(names) do
                if descendant.Name == name then
                    return descendant
                end
            end
        end
    end

    return nil
end

local function firstBasePart(model)
    for _, descendant in ipairs(model:GetDescendants()) do
        if descendant:IsA("BasePart") then
            return descendant
        end
    end
    return nil
end

local function firstSeat(model)
    local driverSeat = model:FindFirstChild("DriverSeat", true)
    if driverSeat and (driverSeat:IsA("Seat") or driverSeat:IsA("VehicleSeat")) then
        return driverSeat
    end

    for _, descendant in ipairs(model:GetDescendants()) do
        if descendant:IsA("Seat") or descendant:IsA("VehicleSeat") then
            return descendant
        end
    end

    return nil
end

function ShipService.new(config)
    local self = setmetatable({}, ShipService)

    self.config = config
    self.shipsByPlayer = {}
    self.characterAddedConnections = {}
    self.processedReceipts = {}
    self.eventState = {
        Id = "None",
        Label = "Clear Space",
        FuelDrainMult = 1,
        DamageMult = 1,
        SpeedCapMult = 1,
        DriftStrength = 0,
    }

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

    local shipInputRemote = remotesFolder:FindFirstChild("ShipInput")
    if not shipInputRemote then
        shipInputRemote = Instance.new("RemoteEvent")
        shipInputRemote.Name = "ShipInput"
        shipInputRemote.Parent = remotesFolder
    end

    self.shipInputRemote = shipInputRemote

    local shipsFolder = Workspace:FindFirstChild("Ships")
    if not shipsFolder then
        shipsFolder = Instance.new("Folder")
        shipsFolder.Name = "Ships"
        shipsFolder.Parent = Workspace
    end
    self.shipsFolder = shipsFolder

    self:_ensureDockArea()

    shipInputRemote.OnServerEvent:Connect(function(player, payload)
        self:_onShipInput(player, payload)
    end)

    local storeActionRemote = remotesFolder:FindFirstChild("StoreAction")
    if not storeActionRemote then
        storeActionRemote = Instance.new("RemoteEvent")
        storeActionRemote.Name = "StoreAction"
        storeActionRemote.Parent = remotesFolder
    end
    self.storeActionRemote = storeActionRemote
    self.lastStorePromptAt = {}

    storeActionRemote.OnServerEvent:Connect(function(player, payload)
        if type(payload) ~= "table" then
            return
        end

        if payload.action == "EmergencyRearmPurchase" then
            local entry = self.shipsByPlayer[player]
            if not entry then
                return
            end

            local state = entry.state
            local stats = entry.modules.Stats
            if state.phase ~= "InFlight" then
                self:_setDockMessage(entry, "Emergency re-arm is only available during flight.")
                self:_syncShipAttributes(entry)
                return
            end

            local atMaxTier = state.weaponTier >= MAX_WEAPON_TIER
            local shieldReady = state.shield >= (stats.MaxShield * 0.95)
            local speedReady = state.speed >= (stats.BaseSpeed * 0.9)
            if atMaxTier and shieldReady and speedReady then
                self:_setDockMessage(entry, "Emergency re-arm not needed right now.")
                self:_syncShipAttributes(entry)
                return
            end

            local now = os.clock()
            local lastAt = self.lastStorePromptAt[player.UserId] or -99
            if now - lastAt < 2.5 then
                return
            end
            self.lastStorePromptAt[player.UserId] = now

            if MONETIZATION.EmergencyRearmProductId > 0 then
                MarketplaceService:PromptProductPurchase(player, MONETIZATION.EmergencyRearmProductId)
            else
                self:GrantEmergencyRearm(player)
            end
        end
    end)

    MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, wasPurchased)
        if gamePassId ~= MONETIZATION.WeaponLicenseGamePassId or not wasPurchased then
            return
        end

        self:GrantPaidWeaponTier(player)
    end)

    MarketplaceService.ProcessReceipt = function(receiptInfo)
        local purchaseId = tostring(receiptInfo.PurchaseId or "")
        if purchaseId ~= "" and self.processedReceipts[purchaseId] then
            return Enum.ProductPurchaseDecision.PurchaseGranted
        end

        local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
        if not player then
            return Enum.ProductPurchaseDecision.NotProcessedYet
        end

        if receiptInfo.ProductId == MONETIZATION.EmergencyRearmProductId then
            self:GrantEmergencyRearm(player)
            if purchaseId ~= "" then
                self.processedReceipts[purchaseId] = os.clock()
            end

            local cacheCount = 0
            for _ in pairs(self.processedReceipts) do
                cacheCount += 1
            end
            if cacheCount > RECEIPT_CACHE_LIMIT then
                local oldestId = nil
                local oldestAt = math.huge
                for id, at in pairs(self.processedReceipts) do
                    if at < oldestAt then
                        oldestAt = at
                        oldestId = id
                    end
                end
                if oldestId then
                    self.processedReceipts[oldestId] = nil
                end
            end

            return Enum.ProductPurchaseDecision.PurchaseGranted
        end

        warn(string.format("Unhandled developer product id: %s", tostring(receiptInfo.ProductId)))
        return Enum.ProductPurchaseDecision.PurchaseGranted
    end

    Players.PlayerAdded:Connect(function(player)
        self:_bindCharacterTracking(player)
        self:_spawnShipForPlayer(player)
    end)

    Players.PlayerRemoving:Connect(function(player)
        local conn = self.characterAddedConnections[player]
        if conn then
            conn:Disconnect()
            self.characterAddedConnections[player] = nil
        end
        self:_despawnShipForPlayer(player)
    end)

    for _, player in ipairs(Players:GetPlayers()) do
        self:_bindCharacterTracking(player)
        self:_spawnShipForPlayer(player)
    end

    RunService.Heartbeat:Connect(function(dt)
        self:_step(dt)
    end)

    return self
end

function ShipService:_bindCharacterTracking(player)
    local existing = self.characterAddedConnections[player]
    if existing then
        existing:Disconnect()
    end

    self.characterAddedConnections[player] = player.CharacterAdded:Connect(function(character)
        self:_onCharacterAdded(player, character)
    end)

    if player.Character then
        task.defer(function()
            self:_onCharacterAdded(player, player.Character)
        end)
    end
end

function ShipService:_onCharacterAdded(player, character)
    task.delay(0.3, function()
        local entry = self.shipsByPlayer[player]
        if not entry or not entry.model or not entry.model.PrimaryPart then
            return
        end

        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local rootPart = character and character:FindFirstChild("HumanoidRootPart")
        if not humanoid or not rootPart then
            return
        end

        if entry.state.phase == "InFlight" then
            rootPart.CFrame = entry.model.PrimaryPart.CFrame * CFrame.new(0, 6, -8)

            if entry.driverSeat and (entry.driverSeat:IsA("Seat") or entry.driverSeat:IsA("VehicleSeat")) then
                task.delay(0.12, function()
                    if humanoid.Parent == character and entry.driverSeat and entry.driverSeat.Parent then
                        entry.driverSeat:Sit(humanoid)
                    end
                end)
            end
        else
            local dockPad = self.dockyard and self.dockyard:FindFirstChild("DockPad")
            if dockPad and dockPad:IsA("BasePart") then
                rootPart.CFrame = dockPad.CFrame * CFrame.new(0, 8, 0)
            end
        end
    end)
end

function ShipService:_ensureDockArea()
    local dockyard = Workspace:FindFirstChild("Dockyard")
    if not dockyard then
        dockyard = Instance.new("Folder")
        dockyard.Name = "Dockyard"
        dockyard.Parent = Workspace
    end
    self.dockyard = dockyard

    local pad = dockyard:FindFirstChild("DockPad")
    if not pad then
        pad = Instance.new("Part")
        pad.Name = "DockPad"
        pad.Size = Vector3.new(380, 4, 220)
        pad.Anchored = true
        pad.Material = Enum.Material.Metal
        pad.Color = Color3.fromRGB(52, 58, 72)
        pad.CFrame = CFrame.new(0, self.config.TrackY - 3, self.config.DockZ)
        pad.Parent = dockyard
    end

    local missions = dockyard:FindFirstChild("Missions")
    if not missions then
        missions = Instance.new("Folder")
        missions.Name = "Missions"
        missions.Parent = dockyard
    end
    self.missionsFolder = missions
end

function ShipService:SetEventState(eventState)
    if type(eventState) ~= "table" then
        return
    end
    self.eventState = eventState
end

function ShipService:_deriveLoadout(player)
    local engine = pickByUserId(moduleConfig.Engines, player.UserId, 3)
    local hull = pickByUserId(moduleConfig.Hulls, player.UserId, 7)
    local shield = pickByUserId(moduleConfig.Shields, player.UserId, 11)
    local cargo = pickByUserId(moduleConfig.Cargo, player.UserId, 19)

    local stats = {
        BaseSpeed = self.config.BaseSpeed * engine.SpeedMult,
        MaxSpeed = self.config.MaxSpeed * engine.TopSpeedMult * cargo.SpeedMult,
        Acceleration = self.config.Acceleration * engine.AccelMult,
        LateralSpeed = self.config.LateralSpeed * hull.HandlingMult * engine.HandlingMult,

        MaxHull = self.config.MaxHull * hull.HullMult,
        MaxFuel = self.config.MaxFuel * cargo.FuelCapacityMult,
        MaxShield = self.config.MaxShield * shield.CapacityMult,
        ShieldRegen = self.config.BaseShieldRegen * shield.RegenMult,

        FuelDrainMult = engine.FuelUseMult * cargo.FuelUseMult,
        DamageTakenMult = hull.DamageTakenMult,
    }

    return {
        Engine = engine,
        Hull = hull,
        Shield = shield,
        Cargo = cargo,
        Stats = stats,
    }
end

function ShipService:_buildShipModel(player)
    local shipName = string.format("Ship_%d", player.UserId)

    local template =
        findNamedModel(Workspace, TEMPLATE_NAMES)
        or findNamedModel(ReplicatedStorage, TEMPLATE_NAMES)
        or findNamedModel(ServerStorage, TEMPLATE_NAMES)

    if template then
        local cloned = template:Clone()
        cloned.Name = shipName

        local pivotPart = cloned.PrimaryPart or firstBasePart(cloned)
        if not pivotPart then
            pivotPart = Instance.new("Part")
            pivotPart.Name = "Root"
            pivotPart.Size = Vector3.new(1, 1, 1)
            pivotPart.Anchored = true
            pivotPart.CanCollide = false
            pivotPart.Transparency = 1
            pivotPart.Parent = cloned
        end
        cloned.PrimaryPart = pivotPart

        for _, descendant in ipairs(cloned:GetDescendants()) do
            if descendant:IsA("BasePart") then
                descendant.Anchored = true
                descendant.CanCollide = false
            end
        end

        local seat = firstSeat(cloned)
        if not seat then
            seat = Instance.new("Seat")
            seat.Name = "DriverSeat"
            seat.Size = Vector3.new(4, 1, 4)
            seat.Anchored = true
            seat.CanCollide = true
            seat.CFrame = cloned:GetPivot() * CFrame.new(0, 3, -2)
            seat.Parent = cloned
        else
            seat.Name = "DriverSeat"
            seat.Anchored = true
            seat.CanCollide = true
        end

        cloned.Parent = self.shipsFolder
        return cloned, seat
    end

    local shipModel = Instance.new("Model")
    shipModel.Name = shipName

    local hull = Instance.new("Part")
    hull.Name = "Hull"
    hull.Size = Vector3.new(10, 3, 18)
    hull.Material = Enum.Material.Metal
    hull.Color = Color3.fromRGB(177, 181, 189)
    hull.Anchored = true
    hull.CanCollide = false
    hull.Parent = shipModel

    local cockpit = Instance.new("Part")
    cockpit.Name = "Cockpit"
    cockpit.Size = Vector3.new(6, 2, 8)
    cockpit.Material = Enum.Material.Glass
    cockpit.Color = Color3.fromRGB(152, 231, 255)
    cockpit.Transparency = 0.2
    cockpit.Anchored = true
    cockpit.CanCollide = false
    cockpit.Parent = shipModel

    local thruster = Instance.new("Part")
    thruster.Name = "Thruster"
    thruster.Size = Vector3.new(4, 2, 2)
    thruster.Material = Enum.Material.Neon
    thruster.Color = Color3.fromRGB(255, 170, 43)
    thruster.Anchored = true
    thruster.CanCollide = false
    thruster.Parent = shipModel

    local driverSeat = Instance.new("Seat")
    driverSeat.Name = "DriverSeat"
    driverSeat.Size = Vector3.new(4, 1, 4)
    driverSeat.Anchored = true
    driverSeat.CanCollide = true
    driverSeat.Parent = shipModel

    local root = Instance.new("Part")
    root.Name = "Root"
    root.Size = Vector3.new(1, 1, 1)
    root.Transparency = 1
    root.CanCollide = false
    root.Anchored = true
    root.Parent = shipModel

    shipModel.PrimaryPart = root
    shipModel.Parent = self.shipsFolder

    return shipModel, driverSeat
end

function ShipService:_updatePilotState(entry)
    local state = entry.state
    state.piloting = false

    if entry.driverSeat and (entry.driverSeat:IsA("Seat") or entry.driverSeat:IsA("VehicleSeat")) then
        local occupant = entry.driverSeat.Occupant
        if occupant and occupant.Parent == entry.player.Character then
            state.piloting = true
            return
        end
    end

    local character = entry.player.Character
    if not character then
        return
    end

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid then
        return
    end

    state.piloting = humanoid.SeatPart == entry.driverSeat
end

function ShipService:_setDockMessage(entry, message)
    entry.state.dockMessage = message
    entry.model:SetAttribute("DockMessage", message)
end

function ShipService:_syncPaidWeaponAccess(player, entry)
    if MONETIZATION.WeaponLicenseGamePassId <= 0 then
        return
    end

    local target = entry or self.shipsByPlayer[player]
    if not target then
        return
    end

    local ok, owns = pcall(function()
        return MarketplaceService:UserOwnsGamePassAsync(player.UserId, MONETIZATION.WeaponLicenseGamePassId)
    end)

    if ok and owns then
        self:GrantPaidWeaponTier(player)
    end
end

function ShipService:_setupDockMission(entry)
    if entry.missionFolder then
        entry.missionFolder:Destroy()
        entry.missionFolder = nil
    end

    local folder = Instance.new("Folder")
    folder.Name = string.format("Mission_%d", entry.player.UserId)
    folder.Parent = self.missionsFolder
    entry.missionFolder = folder

    local baseX = entry.state.x
    local baseY = self.config.TrackY + 1
    local baseZ = self.config.DockZ

    local copiesPerItem = math.max(1, self.config.DockItemCopiesPerType or 1)
    local radiusMin = self.config.DockItemRadiusMin or 14
    local radiusStep = self.config.DockItemRadiusStep or 6

    for index, itemName in ipairs(self.config.RequiredDockItems) do
        entry.state.spawnedParts[itemName] = {}

        for copyIndex = 1, copiesPerItem do
            local part = Instance.new("Part")
            part.Name = string.format("%s_%d", itemName, copyIndex)
            part.Size = Vector3.new(4, 4, 4)
            part.Shape = Enum.PartType.Block
            part.Anchored = true
            part.CanCollide = false
            part.Material = Enum.Material.Neon
            part.Color = Color3.fromRGB(114, 230, 255)

            local angle = ((index - 1) * 2.1) + ((copyIndex - 1) * 0.62)
            local radius = radiusMin + ((copyIndex - 1) * radiusStep)
            local offset = Vector3.new(math.cos(angle) * radius, 1.8, math.sin(angle) * radius)
            part.CFrame = CFrame.new(baseX + offset.X, baseY + offset.Y, baseZ + offset.Z)
            part.Parent = folder
            table.insert(entry.state.spawnedParts[itemName], part)

            local prompt = Instance.new("ProximityPrompt")
            prompt.Name = "CollectPrompt"
            prompt.ActionText = "Collect"
            prompt.ObjectText = itemName
            prompt.KeyboardKeyCode = Enum.KeyCode.E
            prompt.MaxActivationDistance = 14
            prompt.Parent = part

            prompt.Triggered:Connect(function(player)
                if player ~= entry.player then
                    return
                end
                if entry.state.collected[itemName] then
                    return
                end

                entry.state.collected[itemName] = true
                entry.state.itemsCollected += 1

                local spawned = entry.state.spawnedParts[itemName]
                if spawned then
                    for _, spawnedPart in ipairs(spawned) do
                        if spawnedPart and spawnedPart.Parent then
                            spawnedPart:Destroy()
                        end
                    end
                end

                if entry.state.itemsCollected >= entry.state.itemsRequired then
                    entry.state.launchReady = true
                    self:_setDockMessage(entry, "All parts ready. Sit DriverSeat, then launch.")
                else
                    self:_setDockMessage(
                        entry,
                        string.format("Collected %d/%d parts.", entry.state.itemsCollected, entry.state.itemsRequired)
                    )
                end

                self:_syncShipAttributes(entry)
            end)
        end
    end

    local console = Instance.new("Part")
    console.Name = "LaunchConsole"
    console.Size = Vector3.new(6, 6, 6)
    console.Anchored = true
    console.CanCollide = true
    console.Material = Enum.Material.Metal
    console.Color = Color3.fromRGB(62, 83, 128)
    console.CFrame = CFrame.new(baseX, baseY + 3, baseZ + 28)
    console.Parent = folder

    local launchPrompt = Instance.new("ProximityPrompt")
    launchPrompt.Name = "LaunchPrompt"
    launchPrompt.ActionText = "Launch Ship"
    launchPrompt.ObjectText = "Dock Console"
    launchPrompt.KeyboardKeyCode = Enum.KeyCode.E
    launchPrompt.MaxActivationDistance = 12
    launchPrompt.Parent = console

    local weaponTerminal = Instance.new("Part")
    weaponTerminal.Name = "WeaponLicenseTerminal"
    weaponTerminal.Size = Vector3.new(4, 4, 4)
    weaponTerminal.Anchored = true
    weaponTerminal.CanCollide = true
    weaponTerminal.Material = Enum.Material.Metal
    weaponTerminal.Color = Color3.fromRGB(103, 70, 41)
    weaponTerminal.CFrame = CFrame.new(baseX + 14, baseY + 2, baseZ + 24)
    weaponTerminal.Parent = folder

    local weaponPrompt = Instance.new("ProximityPrompt")
    weaponPrompt.Name = "WeaponPrompt"
    weaponPrompt.ActionText = "Unlock Weapon"
    weaponPrompt.ObjectText = "Weapon License"
    weaponPrompt.KeyboardKeyCode = Enum.KeyCode.F
    weaponPrompt.MaxActivationDistance = 10
    weaponPrompt.Parent = weaponTerminal

    weaponPrompt.Triggered:Connect(function(player)
        if player ~= entry.player then
            return
        end

        if entry.state.weaponTier >= 1 then
            self:_setDockMessage(entry, "Weapon already unlocked.")
            self:_syncShipAttributes(entry)
            return
        end

        if MONETIZATION.WeaponLicenseGamePassId > 0 then
            MarketplaceService:PromptGamePassPurchase(player, MONETIZATION.WeaponLicenseGamePassId)
            self:_setDockMessage(entry, "Purchase prompt opened for Weapon License.")
        else
            self:GrantPaidWeaponTier(player)
        end

        self:_syncShipAttributes(entry)
    end)

    launchPrompt.Triggered:Connect(function(player)
        if player ~= entry.player then
            return
        end

        if not entry.state.launchReady then
            self:_setDockMessage(
                entry,
                string.format("Need parts %d/%d.", entry.state.itemsCollected, entry.state.itemsRequired)
            )
            self:_syncShipAttributes(entry)
            return
        end

        entry.state.phase = "InFlight"
        entry.state.speed = entry.modules.Stats.BaseSpeed * 0.6
        entry.state.checkpointZ = 0
        self:_setDockMessage(entry, "Launch confirmed.")

        if entry.missionFolder then
            entry.missionFolder:Destroy()
            entry.missionFolder = nil
        end

        self:_syncShipAttributes(entry)
    end)

    self:_setDockMessage(entry, "Collect parts. F at weapon terminal unlocks firing. Launch from console when ready.")
end

function ShipService:_spawnShipForPlayer(player)
    self:_despawnShipForPlayer(player)

    local shipModel, driverSeat = self:_buildShipModel(player)
    local laneIndex = 0
    for _ in pairs(self.shipsByPlayer) do
        laneIndex += 1
    end
    local laneOffset = ((laneIndex % 3) - 1) * 42

    local loadout = self:_deriveLoadout(player)
    local stats = loadout.Stats

    local entry = {
        player = player,
        model = shipModel,
        driverSeat = driverSeat,
        modules = loadout,
        missionFolder = nil,
        input = {
            throttle = 0,
            steer = 0,
            lift = 0,
            brake = false,
            boost = false,
            fire = false,
        },
        state = {
            phase = "Docked",
            speed = 0,
            z = self.config.DockZ,
            x = laneOffset,
            y = self.config.TrackY,
            hull = stats.MaxHull,
            fuel = stats.MaxFuel,
            shield = stats.MaxShield,
            checkpointZ = 0,
            lastHitAt = -99,
            biome = "Dock",
            itemsRequired = #self.config.RequiredDockItems,
            itemsCollected = 0,
            launchReady = false,
            piloting = false,
            dockMessage = "",
            collected = {},
            spawnedParts = {},
            repairCollected = 0,
            fuelCollected = 0,
            weaponTier = 0,
            weaponCoreProgress = 0,
            paidWeapon = false,
            nextShotAt = 0,
        },
    }

    self.shipsByPlayer[player] = entry

    self:_syncPaidWeaponAccess(player, entry)
    self:_renderShip(entry)
    self:_setupDockMission(entry)
    self:_syncShipAttributes(entry)
end

function ShipService:_despawnShipForPlayer(player)
    local entry = self.shipsByPlayer[player]
    if not entry then
        return
    end

    if entry.missionFolder then
        entry.missionFolder:Destroy()
    end

    if entry.model then
        entry.model:Destroy()
    end

    self.shipsByPlayer[player] = nil
end

function ShipService:_onShipInput(player, payload)
    local entry = self.shipsByPlayer[player]
    if not entry or type(payload) ~= "table" then
        return
    end

    entry.input.throttle = clampAxis(tonumber(payload.throttle) or 0)
    entry.input.steer = clampAxis(tonumber(payload.steer) or 0)
    entry.input.lift = clampAxis(tonumber(payload.lift) or 0)
    entry.input.brake = payload.brake == true
    entry.input.boost = payload.boost == true
    entry.input.fire = payload.fire == true
end

function ShipService:_syncShipAttributes(entry)
    local model = entry.model
    local state = entry.state
    local stats = entry.modules.Stats

    model:SetAttribute("Speed", state.speed)
    model:SetAttribute("Hull", state.hull)
    model:SetAttribute("MaxHull", stats.MaxHull)
    model:SetAttribute("Fuel", state.fuel)
    model:SetAttribute("MaxFuel", stats.MaxFuel)
    model:SetAttribute("Shield", state.shield)
    model:SetAttribute("MaxShield", stats.MaxShield)
    model:SetAttribute("Distance", state.z)
    model:SetAttribute("CheckpointZ", state.checkpointZ)
    model:SetAttribute("BiomeId", state.biome)
    model:SetAttribute("EventId", self.eventState.Id)
    model:SetAttribute("ModuleEngine", entry.modules.Engine.Id)
    model:SetAttribute("ModuleHull", entry.modules.Hull.Id)
    model:SetAttribute("ModuleShield", entry.modules.Shield.Id)
    model:SetAttribute("ModuleCargo", entry.modules.Cargo.Id)

    model:SetAttribute("Phase", state.phase)
    model:SetAttribute("IsPiloting", state.piloting)
    model:SetAttribute("ItemsCollected", state.itemsCollected)
    model:SetAttribute("ItemsRequired", state.itemsRequired)
    model:SetAttribute("LaunchReady", state.launchReady)
    model:SetAttribute("DockMessage", state.dockMessage)
    model:SetAttribute("WeaponTier", state.weaponTier)
    model:SetAttribute("WeaponCoreProgress", state.weaponCoreProgress)
    model:SetAttribute("WeaponReady", state.weaponTier > 0)

    model:SetAttribute("Critical", state.hull <= self.config.CriticalHullThreshold or state.fuel <= self.config.CriticalFuelThreshold)

    entry.player:SetAttribute("Phase", state.phase)
    entry.player:SetAttribute("ItemsCollected", state.itemsCollected)
    entry.player:SetAttribute("ItemsRequired", state.itemsRequired)
    entry.player:SetAttribute("LaunchReady", state.launchReady)
    entry.player:SetAttribute("DockMessage", state.dockMessage)
end

function ShipService:_renderShip(entry)
    local model = entry.model
    local state = entry.state

    local rootCf = CFrame.new(state.x, state.y, state.z) * CFrame.Angles(0, MODEL_YAW_OFFSET, 0)
    model:PivotTo(rootCf)

    local hull = model:FindFirstChild("Hull")
    local cockpit = model:FindFirstChild("Cockpit")
    local thruster = model:FindFirstChild("Thruster")
    local driverSeat = model:FindFirstChild("DriverSeat")

    if hull then
        hull.CFrame = rootCf
    end
    if cockpit then
        cockpit.CFrame = rootCf * CFrame.new(0, 2.1, -2)
    end
    if thruster then
        thruster.CFrame = rootCf * CFrame.new(0, 0, 9)
        if entry.input.boost and state.phase == "InFlight" and state.piloting then
            thruster.Color = Color3.fromRGB(94, 221, 255)
        else
            thruster.Color = Color3.fromRGB(255, 170, 43)
        end
    end
    if driverSeat then
        driverSeat.CFrame = rootCf * CFrame.new(0, 2.2, -1.5)
    end
end

function ShipService:_applyDamage(entry, rawDamage, now)
    local state = entry.state

    local damage = rawDamage * entry.modules.Stats.DamageTakenMult * self.eventState.DamageMult

    if state.shield > 0 then
        local absorbed = math.min(state.shield, damage)
        state.shield -= absorbed
        damage -= absorbed
    end

    if damage > 0 then
        state.hull = math.max(0, state.hull - damage)
    end

    state.lastHitAt = now
end

function ShipService:_checkInteractions(entry, now)
    local state = entry.state
    local shipPos = Vector3.new(state.x, state.y, state.z)

    local currentSegment = math.floor(state.z / self.config.SegmentLength)
    local proceduralSpace = Workspace:FindFirstChild("ProceduralSpace")
    if not proceduralSpace then
        return
    end

    for segmentIndex = currentSegment - 1, currentSegment + 1 do
        local segmentModel = proceduralSpace:FindFirstChild(string.format("Segment_%d", segmentIndex))
        if segmentModel then
            state.biome = segmentModel:GetAttribute("BiomeId") or state.biome

            for _, obj in ipairs(segmentModel:GetChildren()) do
                if obj:IsA("BasePart") then
                    local objKind = obj:GetAttribute("Kind")
                    local hitRadius = (obj.Size.X * 0.5) + self.config.CollisionRadius

                    if (objKind == "Asteroid" or objKind == "Mine") and distance3(obj.Position, shipPos) <= hitRadius then
                        if now - state.lastHitAt >= self.config.CollisionHitCooldown then
                            local baseDamage = self.config.AsteroidDamageBase + obj.Size.X * self.config.AsteroidDamageScale
                            if objKind == "Mine" then
                                baseDamage *= self.config.MineDamageMultiplier
                            end
                            self:_applyDamage(entry, baseDamage, now)
                            state.speed = math.max(state.speed * 0.58, entry.modules.Stats.BaseSpeed * 0.2)
                        end
                    elseif objKind == "FuelCell" and distance3(obj.Position, shipPos) <= hitRadius then
                        state.fuel = math.min(entry.modules.Stats.MaxFuel, state.fuel + self.config.FuelCellRestore)
                        state.fuelCollected += 1
                        obj:Destroy()
                    elseif objKind == "RepairKit" and distance3(obj.Position, shipPos) <= hitRadius then
                        state.hull = math.min(entry.modules.Stats.MaxHull, state.hull + self.config.RepairKitRestore)
                        state.repairCollected += 1
                        obj:Destroy()
                    end
                end
            end
        end
    end
end

function ShipService:GetShipEntries()
    return self.shipsByPlayer
end

function ShipService:ApplyExternalDamage(player, damage, speedFactor)
    local entry = self.shipsByPlayer[player]
    if not entry then
        return
    end

    self:_applyDamage(entry, damage, os.clock())
    if speedFactor then
        entry.state.speed = entry.state.speed * speedFactor
    end
end

function ShipService:GrantWeaponCore(player, amount)
    local entry = self.shipsByPlayer[player]
    if not entry then
        return false
    end

    local state = entry.state
    if state.weaponTier >= MAX_WEAPON_TIER then
        return false
    end

    state.weaponCoreProgress += math.max(1, math.floor(amount or 1))

    local changed = false
    while state.weaponTier < MAX_WEAPON_TIER and state.weaponCoreProgress >= 2 do
        state.weaponCoreProgress -= 2
        state.weaponTier += 1
        changed = true
    end

    if changed then
        state.dockMessage = string.format("Weapon tier upgraded to %d.", state.weaponTier)
    else
        state.dockMessage = string.format("Weapon core collected (%d/2).", state.weaponCoreProgress)
    end

    self:_syncShipAttributes(entry)
    return true
end

function ShipService:GrantPaidWeaponTier(player)
    local entry = self.shipsByPlayer[player]
    if not entry then
        return false
    end

    local state = entry.state
    state.paidWeapon = true
    if state.weaponTier < 1 then
        state.weaponTier = 1
    end
    state.dockMessage = "Dock weapon license active."
    self:_syncShipAttributes(entry)
    return true
end

function ShipService:GrantEmergencyRearm(player)
    local entry = self.shipsByPlayer[player]
    if not entry then
        return false
    end

    local state = entry.state
    local stats = entry.modules.Stats
    local baselineTier = state.paidWeapon and 1 or 0

    state.weaponTier = math.min(MAX_WEAPON_TIER, math.max(state.weaponTier, baselineTier) + 1)
    state.weaponCoreProgress = 0
    state.nextShotAt = 0
    state.shield = math.min(stats.MaxShield, state.shield + (stats.MaxShield * 0.35))
    state.speed = math.max(state.speed, stats.BaseSpeed * 0.85)
    self:_setDockMessage(entry, string.format("Emergency re-arm applied. Weapon tier %d.", state.weaponTier))
    self:_syncShipAttributes(entry)
    return true
end

function ShipService:_step(dt)
    local now = os.clock()

    for _, entry in pairs(self.shipsByPlayer) do
        local input = entry.input
        local state = entry.state
        local stats = entry.modules.Stats

        self:_updatePilotState(entry)

        local controlsActive = state.phase == "InFlight"

        if controlsActive then
            if input.brake then
                state.speed = math.max(0, state.speed - self.config.BrakeDeceleration * dt)
            else
                state.speed = math.max(0, state.speed - self.config.NaturalDeceleration * dt)
                state.speed = state.speed + (input.throttle * stats.Acceleration * dt)
            end
        else
            state.speed = math.max(0, state.speed - self.config.BrakeDeceleration * 0.8 * dt)
        end

        local boostedTopSpeed = controlsActive and input.boost and (stats.MaxSpeed * 1.25) or stats.MaxSpeed
        local eventTopSpeed = boostedTopSpeed * self.eventState.SpeedCapMult
        state.speed = math.clamp(state.speed, 0, eventTopSpeed)

        local drift = 0
        if state.phase == "InFlight" and self.eventState.DriftStrength > 0 then
            drift = math.sin(now * 1.9 + state.z * 0.003) * self.eventState.DriftStrength
        end

        if state.phase == "InFlight" then
            local steerAxis = input.steer
            state.x = state.x + (steerAxis * stats.LateralSpeed + drift) * dt
            state.x = math.clamp(state.x, -self.config.LaneHalfWidth, self.config.LaneHalfWidth)
            state.y = state.y + (input.lift * self.config.VerticalSpeed * dt)
            state.y = math.clamp(state.y, self.config.MinFlightY, self.config.MaxFlightY)
            state.z = state.z + state.speed * dt
        end

        if state.phase == "InFlight" and state.z >= state.checkpointZ + self.config.CheckpointInterval then
            state.checkpointZ = math.floor(state.z / self.config.CheckpointInterval) * self.config.CheckpointInterval
        end

        if state.phase == "InFlight" then
            local normalizedSpeed = state.speed / math.max(stats.BaseSpeed, 1)
            local drain = self.config.FuelDrainPerSecondAtBaseSpeed
                * math.max(0.35, normalizedSpeed)
                * stats.FuelDrainMult
                * self.eventState.FuelDrainMult
                * dt
            state.fuel = math.max(0, state.fuel - drain)

            state.shield = math.min(stats.MaxShield, state.shield + stats.ShieldRegen * dt)
            self:_checkInteractions(entry, now)

            if state.hull <= 0 or state.fuel <= 0 then
                local minTierAfterRespawn = state.paidWeapon and 1 or 0
                state.weaponTier = math.max(minTierAfterRespawn, state.weaponTier - 1)
                state.weaponCoreProgress = 0
                state.z = state.checkpointZ
                state.x = 0
                state.y = self.config.TrackY
                state.speed = stats.BaseSpeed * 0.7
                state.hull = stats.MaxHull
                state.fuel = stats.MaxFuel * 0.8
                state.shield = stats.MaxShield * 0.5
                state.lastHitAt = now
                self:_setDockMessage(entry, string.format("Respawned. Weapon tier now %d.", state.weaponTier))
            end
        end

        self:_syncShipAttributes(entry)
        self:_renderShip(entry)
    end
end

function ShipService:GetLeadZ()
    local lead = self.config.DockZ
    for _, entry in pairs(self.shipsByPlayer) do
        if entry.state.phase == "InFlight" and entry.state.z > lead then
            lead = entry.state.z
        end
    end
    return lead
end

return ShipService
