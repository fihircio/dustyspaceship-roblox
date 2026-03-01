local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer
local camera = workspace.CurrentCamera

local spaceTripFolder = ReplicatedStorage:WaitForChild("SpaceTrip")
local remotes = spaceTripFolder:WaitForChild("Remotes")
local shipInputRemote = remotes:WaitForChild("ShipInput")
local hudVisible = true

local input = {
    throttle = 0,
    steer = 0,
    lift = 0,
    brake = false,
    boost = false,
}

local held = {
    W = false,
    A = false,
    S = false,
    D = false,
    Q = false,
    E = false,
    Space = false,
    LeftShift = false,
}

local function recomputeAxes()
    input.throttle = (held.W and 1 or 0) + (held.S and -1 or 0)
    input.steer = (held.D and 1 or 0) + (held.A and -1 or 0)
    input.lift = (held.E and 1 or 0) + (held.Q and -1 or 0)
    input.brake = held.Space
    input.boost = held.LeftShift
end

local keyMap = {
    [Enum.KeyCode.W] = "W",
    [Enum.KeyCode.A] = "A",
    [Enum.KeyCode.S] = "S",
    [Enum.KeyCode.D] = "D",
    [Enum.KeyCode.Q] = "Q",
    [Enum.KeyCode.E] = "E",
    [Enum.KeyCode.Space] = "Space",
    [Enum.KeyCode.LeftShift] = "LeftShift",
}

UserInputService.InputBegan:Connect(function(io, gameProcessed)
    if UserInputService:GetFocusedTextBox() then
        return
    end
    local mapped = keyMap[io.KeyCode]
    if not mapped then
        return
    end

    held[mapped] = true
    recomputeAxes()
end)

UserInputService.InputEnded:Connect(function(io)
    local mapped = keyMap[io.KeyCode]
    if not mapped then
        return
    end

    held[mapped] = false
    recomputeAxes()
end)

task.spawn(function()
    while true do
        shipInputRemote:FireServer(input)
        task.wait(0.066)
    end
end)

local function getLocalShipModel()
    local shipsFolder = workspace:FindFirstChild("Ships")
    if not shipsFolder then
        return nil
    end
    return shipsFolder:FindFirstChild(string.format("Ship_%d", localPlayer.UserId))
end

local function createHud()
    local playerGui = localPlayer:WaitForChild("PlayerGui")

    local existing = playerGui:FindFirstChild("SpaceTripHUD")
    if existing then
        return existing, existing:FindFirstChild("Stats"), existing:FindFirstChild("Warning")
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "SpaceTripHUD"
    gui.ResetOnSpawn = false
    gui.Parent = playerGui

    local stats = Instance.new("TextLabel")
    stats.Name = "Stats"
    stats.Size = UDim2.new(0, 560, 0, 300)
    stats.Position = UDim2.new(0, 16, 0, 16)
    stats.BackgroundColor3 = Color3.fromRGB(7, 12, 20)
    stats.BackgroundTransparency = 0.2
    stats.TextColor3 = Color3.fromRGB(212, 241, 255)
    stats.TextXAlignment = Enum.TextXAlignment.Left
    stats.TextYAlignment = Enum.TextYAlignment.Top
    stats.TextSize = 18
    stats.Font = Enum.Font.GothamSemibold
    stats.Text = "Initializing ship telemetry..."
    stats.Parent = gui

    local warning = Instance.new("TextLabel")
    warning.Name = "Warning"
    warning.Size = UDim2.new(0, 520, 0, 44)
    warning.Position = UDim2.new(0.5, -260, 0, 18)
    warning.BackgroundTransparency = 0.35
    warning.BackgroundColor3 = Color3.fromRGB(80, 18, 18)
    warning.TextColor3 = Color3.fromRGB(255, 218, 112)
    warning.TextSize = 24
    warning.Font = Enum.Font.GothamBlack
    warning.Text = ""
    warning.Visible = false
    warning.Parent = gui

    local closeButton = Instance.new("TextButton")
    closeButton.Name = "CloseButton"
    closeButton.Size = UDim2.new(0, 34, 0, 34)
    closeButton.Position = UDim2.new(0, 532, 0, 8)
    closeButton.BackgroundColor3 = Color3.fromRGB(28, 48, 78)
    closeButton.BackgroundTransparency = 0.15
    closeButton.TextColor3 = Color3.fromRGB(235, 245, 255)
    closeButton.Text = "X"
    closeButton.TextSize = 18
    closeButton.Font = Enum.Font.GothamBold
    closeButton.Parent = gui

    return gui, stats, warning, closeButton
end

local hudGui, statsLabel, warningLabel, closeButton = createHud()

local playerGui = localPlayer:WaitForChild("PlayerGui")
local toggleGui = Instance.new("ScreenGui")
toggleGui.Name = "SpaceTripHUDToggle"
toggleGui.ResetOnSpawn = false
toggleGui.Parent = playerGui

local openButton = Instance.new("TextButton")
openButton.Name = "OpenHudButton"
openButton.Size = UDim2.new(0, 92, 0, 34)
openButton.Position = UDim2.new(0, 16, 0, 16)
openButton.BackgroundColor3 = Color3.fromRGB(28, 48, 78)
openButton.BackgroundTransparency = 0.18
openButton.TextColor3 = Color3.fromRGB(235, 245, 255)
openButton.Text = "Ship HUD"
openButton.TextSize = 16
openButton.Font = Enum.Font.GothamBold
openButton.Visible = false
openButton.Parent = toggleGui

local function setHudVisibility(visible)
    hudVisible = visible
    hudGui.Enabled = visible
    openButton.Visible = not visible

    for _, child in ipairs(playerGui:GetChildren()) do
        if child:IsA("ScreenGui") and child ~= hudGui then
            local lowered = string.lower(child.Name)
            local shouldToggle = lowered == "shipstatus" or lowered == "ship_status" or lowered == "shiphud" or lowered == "hudcontroller"

            if not shouldToggle then
                for _, node in ipairs(child:GetDescendants()) do
                    if node:IsA("TextLabel") or node:IsA("TextButton") then
                        local text = string.lower(node.Text or "")
                        if string.find(text, "ship status", 1, true) then
                            shouldToggle = true
                            break
                        end
                    end
                end
            end

            if shouldToggle then
                child.Enabled = visible
            end
        end
    end
end

local function suppressLegacyHud()
    for _, child in ipairs(playerGui:GetChildren()) do
        if child:IsA("ScreenGui") and child ~= hudGui and child ~= toggleGui then
            local lowered = string.lower(child.Name)
            local shouldSuppress = lowered == "shipstatus" or lowered == "ship_status" or lowered == "shiphud" or lowered == "hudcontroller"

            if not shouldSuppress then
                for _, node in ipairs(child:GetDescendants()) do
                    if node:IsA("TextLabel") or node:IsA("TextButton") then
                        local text = string.lower(node.Text or "")
                        if string.find(text, "ship status", 1, true) or string.find(text, "parts:", 1, true) then
                            shouldSuppress = true
                            break
                        end
                    end
                end
            end

            if shouldSuppress then
                child.Enabled = false
                for _, node in ipairs(child:GetDescendants()) do
                    if node:IsA("LocalScript") and string.find(string.lower(node.Name), "hud", 1, true) then
                        node.Enabled = false
                    end
                end
            end
        end
    end
end

local function attachLegacyCloseButtons()
    for _, child in ipairs(playerGui:GetChildren()) do
        if child:IsA("ScreenGui") and child ~= hudGui and child ~= toggleGui then
            local foundShipStatus = false
            for _, node in ipairs(child:GetDescendants()) do
                if node:IsA("TextLabel") or node:IsA("TextButton") then
                    local text = string.lower(node.Text or "")
                    if string.find(text, "ship status", 1, true) then
                        foundShipStatus = true
                        break
                    end
                end
            end

            if foundShipStatus and not child:FindFirstChild("LegacyCloseButton") then
                local close = Instance.new("TextButton")
                close.Name = "LegacyCloseButton"
                close.Size = UDim2.new(0, 34, 0, 34)
                close.Position = UDim2.new(1, -40, 0, 8)
                close.AnchorPoint = Vector2.new(0, 0)
                close.BackgroundColor3 = Color3.fromRGB(28, 48, 78)
                close.BackgroundTransparency = 0.15
                close.TextColor3 = Color3.fromRGB(235, 245, 255)
                close.Text = "X"
                close.TextSize = 18
                close.Font = Enum.Font.GothamBold
                close.ZIndex = 100
                close.Parent = child

                close.Activated:Connect(function()
                    child.Enabled = false
                    openButton.Visible = true
                end)
            end
        end
    end
end

setHudVisibility(true)
closeButton.Activated:Connect(function()
    setHudVisibility(false)
end)
openButton.Activated:Connect(function()
    setHudVisibility(true)
end)
task.spawn(function()
    while true do
        attachLegacyCloseButtons()
        suppressLegacyHud()
        task.wait(0.5)
    end
end)

RunService.RenderStepped:Connect(function()
    local ship = getLocalShipModel()
    local root = ship and ship.PrimaryPart
    if not root then
        statsLabel.Text = "Spawning ship..."
        warningLabel.Visible = false
        return
    end

    camera.CameraType = Enum.CameraType.Scriptable

    local lookAt = root.Position + Vector3.new(0, 4, 25)
    local cameraPos = root.Position + Vector3.new(0, 13, -35)
    camera.CFrame = CFrame.new(cameraPos, lookAt)

    local speed = ship:GetAttribute("Speed") or 0

    local hull = ship:GetAttribute("Hull") or 0
    local maxHull = math.max(1, ship:GetAttribute("MaxHull") or 1)

    local fuel = ship:GetAttribute("Fuel") or 0
    local maxFuel = math.max(1, ship:GetAttribute("MaxFuel") or 1)

    local shield = ship:GetAttribute("Shield") or 0
    local maxShield = math.max(1, ship:GetAttribute("MaxShield") or 1)

    local distance = ship:GetAttribute("Distance") or 0
    local checkpoint = ship:GetAttribute("CheckpointZ") or 0

    local biomeId = ship:GetAttribute("BiomeId") or "Unknown"
    local eventId = ship:GetAttribute("EventId") or "None"

    local moduleEngine = ship:GetAttribute("ModuleEngine") or "-"
    local moduleHull = ship:GetAttribute("ModuleHull") or "-"
    local moduleShield = ship:GetAttribute("ModuleShield") or "-"
    local moduleCargo = ship:GetAttribute("ModuleCargo") or "-"

    local phase = ship:GetAttribute("Phase") or "Docked"
    local isPiloting = ship:GetAttribute("IsPiloting") == true
    local itemsCollected = ship:GetAttribute("ItemsCollected") or 0
    local itemsRequired = ship:GetAttribute("ItemsRequired") or 0
    local launchReady = ship:GetAttribute("LaunchReady") == true
    local dockMessage = ship:GetAttribute("DockMessage") or ""

    local critical = ship:GetAttribute("Critical") == true

    statsLabel.Text = string.format(
        "Phase: %s  |  Piloting: %s  |  LaunchReady: %s\nMission: %d/%d parts\nDock: %s\n\nSpeed: %03d\nHull: %03d/%03d\nShield: %03d/%03d\nFuel: %03d/%03d\nDistance: %07d\nCheckpoint: %07d\nBiome: %s\nEvent: %s\nModules: %s | %s | %s | %s\n\nControls: W/S throttle, A/D steer, Q/E altitude, Space brake, LeftShift boost, X button hide HUD",
        tostring(phase),
        isPiloting and "Yes" or "No",
        launchReady and "Yes" or "No",
        math.floor(itemsCollected + 0.5),
        math.floor(itemsRequired + 0.5),
        tostring(dockMessage),
        math.floor(speed + 0.5),
        math.floor(hull + 0.5),
        math.floor(maxHull + 0.5),
        math.floor(shield + 0.5),
        math.floor(maxShield + 0.5),
        math.floor(fuel + 0.5),
        math.floor(maxFuel + 0.5),
        math.floor(distance + 0.5),
        math.floor(checkpoint + 0.5),
        tostring(biomeId),
        tostring(eventId),
        tostring(moduleEngine),
        tostring(moduleHull),
        tostring(moduleShield),
        tostring(moduleCargo)
    )

    warningLabel.Visible = false

    if phase == "Docked" then
        warningLabel.Visible = true
        warningLabel.Text = "Collect dock parts, sit DriverSeat, then press E at Launch Console"
    elseif critical then
        warningLabel.Visible = true
        local fuelRatio = fuel / maxFuel
        local hullRatio = hull / maxHull

        if fuelRatio <= hullRatio then
            warningLabel.Text = "WARNING: LOW FUEL"
        else
            warningLabel.Text = "WARNING: HULL CRITICAL"
        end
    end
end)

UserInputService.InputBegan:Connect(function(io, gameProcessed)
    if UserInputService:GetFocusedTextBox() then
        return
    end
    if io.KeyCode == Enum.KeyCode.H then
        setHudVisibility(not hudVisible)
    end
end)
