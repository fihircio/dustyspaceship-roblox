local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")
local stationAssistRemote = ReplicatedStorage:WaitForChild("SpaceTrip"):WaitForChild("Remotes"):WaitForChild("StationAssist")

local STUD_TO_KM = 0.00028
local SMOOTH_SPEED = 12
local COMPACT_WIDTH_BREAKPOINT = 1280
local COMPACT_HEIGHT_BREAKPOINT = 760

local hudVisible = true
local compactModeState = "auto"

local function getLocalShipModel()
    local shipsFolder = workspace:FindFirstChild("Ships")
    if not shipsFolder then
        return nil
    end
    return shipsFolder:FindFirstChild(string.format("Ship_%d", localPlayer.UserId))
end

local function createKeyBadge(parent, keyText, actionText, x, y)
    local row = Instance.new("Frame")
    row.Name = "Row_" .. keyText
    row.Size = UDim2.new(0, 260, 0, 28)
    row.Position = UDim2.new(0, x, 0, y)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local key = Instance.new("TextLabel")
    key.Name = "Key"
    key.Size = UDim2.new(0, 50, 0, 24)
    key.Position = UDim2.new(0, 0, 0, 2)
    key.BackgroundColor3 = Color3.fromRGB(30, 49, 78)
    key.BackgroundTransparency = 0.1
    key.TextColor3 = Color3.fromRGB(234, 246, 255)
    key.Text = keyText
    key.Font = Enum.Font.GothamBold
    key.TextSize = 14
    key.Parent = row

    local action = Instance.new("TextLabel")
    action.Name = "Action"
    action.Size = UDim2.new(0, 200, 0, 24)
    action.Position = UDim2.new(0, 58, 0, 2)
    action.BackgroundTransparency = 1
    action.TextXAlignment = Enum.TextXAlignment.Left
    action.TextColor3 = Color3.fromRGB(191, 221, 245)
    action.Text = actionText
    action.Font = Enum.Font.Gotham
    action.TextSize = 14
    action.Parent = row
end

local function createBar(parent, name, labelText, color, y)
    local row = Instance.new("Frame")
    row.Name = name
    row.Size = UDim2.new(1, -20, 0, 44)
    row.Position = UDim2.new(0, 10, 0, y)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local label = Instance.new("TextLabel")
    label.Name = "Label"
    label.Size = UDim2.new(1, 0, 0, 18)
    label.Position = UDim2.new(0, 0, 0, 0)
    label.BackgroundTransparency = 1
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Text = labelText
    label.TextColor3 = Color3.fromRGB(214, 233, 255)
    label.Font = Enum.Font.GothamSemibold
    label.TextSize = 14
    label.Parent = row

    local track = Instance.new("Frame")
    track.Name = "Track"
    track.Size = UDim2.new(1, 0, 0, 18)
    track.Position = UDim2.new(0, 0, 0, 22)
    track.BackgroundColor3 = Color3.fromRGB(26, 36, 54)
    track.BackgroundTransparency = 0.15
    track.Parent = row

    local fill = Instance.new("Frame")
    fill.Name = "Fill"
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = color
    fill.BorderSizePixel = 0
    fill.Parent = track

    local value = Instance.new("TextLabel")
    value.Name = "Value"
    value.Size = UDim2.new(1, -8, 1, 0)
    value.Position = UDim2.new(0, 4, 0, 0)
    value.BackgroundTransparency = 1
    value.TextXAlignment = Enum.TextXAlignment.Right
    value.TextColor3 = Color3.fromRGB(235, 245, 255)
    value.Font = Enum.Font.GothamBold
    value.TextSize = 13
    value.Text = "0/0"
    value.Parent = track

    return row
end

local function smoothTowards(current, target, dt)
    local alpha = 1 - math.exp(-SMOOTH_SPEED * math.max(0, dt))
    return current + ((target - current) * alpha)
end

local function createHud()
    local existing = playerGui:FindFirstChild("ShipHUD")
    if existing then
        return existing
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "ShipHUD"
    gui.ResetOnSpawn = false
    gui.Parent = playerGui

    local panel = Instance.new("Frame")
    panel.Name = "Panel"
    panel.Size = UDim2.new(0, 900, 0, 320)
    panel.Position = UDim2.new(0, 14, 0, 14)
    panel.BackgroundColor3 = Color3.fromRGB(8, 14, 24)
    panel.BackgroundTransparency = 0.18
    panel.BorderColor3 = Color3.fromRGB(79, 130, 196)
    panel.Parent = gui

    local title = Instance.new("TextLabel")
    title.Name = "Title"
    title.Size = UDim2.new(0, 240, 0, 32)
    title.Position = UDim2.new(0, 16, 0, 8)
    title.BackgroundTransparency = 1
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "SHIP COMMAND"
    title.TextColor3 = Color3.fromRGB(220, 239, 255)
    title.Font = Enum.Font.GothamBlack
    title.TextSize = 24
    title.Parent = panel

    local closeButton = Instance.new("TextButton")
    closeButton.Name = "CloseButton"
    closeButton.Size = UDim2.new(0, 36, 0, 30)
    closeButton.Position = UDim2.new(1, -44, 0, 8)
    closeButton.BackgroundColor3 = Color3.fromRGB(34, 56, 89)
    closeButton.BackgroundTransparency = 0.1
    closeButton.TextColor3 = Color3.fromRGB(235, 245, 255)
    closeButton.Text = "X"
    closeButton.TextSize = 18
    closeButton.Font = Enum.Font.GothamBold
    closeButton.Parent = panel

    local speedFrame = Instance.new("Frame")
    speedFrame.Name = "Speedometer"
    speedFrame.Size = UDim2.new(0, 180, 0, 120)
    speedFrame.Position = UDim2.new(0, 14, 0, 52)
    speedFrame.BackgroundColor3 = Color3.fromRGB(12, 24, 42)
    speedFrame.BackgroundTransparency = 0.08
    speedFrame.Parent = panel

    local speedLabel = Instance.new("TextLabel")
    speedLabel.Name = "SpeedValue"
    speedLabel.Size = UDim2.new(1, 0, 0, 52)
    speedLabel.Position = UDim2.new(0, 0, 0, 12)
    speedLabel.BackgroundTransparency = 1
    speedLabel.Text = "000"
    speedLabel.TextColor3 = Color3.fromRGB(170, 235, 255)
    speedLabel.Font = Enum.Font.GothamBlack
    speedLabel.TextSize = 42
    speedLabel.Parent = speedFrame

    local speedUnit = Instance.new("TextLabel")
    speedUnit.Name = "SpeedUnit"
    speedUnit.Size = UDim2.new(1, 0, 0, 16)
    speedUnit.Position = UDim2.new(0, 0, 0, 68)
    speedUnit.BackgroundTransparency = 1
    speedUnit.Text = "SPEED"
    speedUnit.TextColor3 = Color3.fromRGB(190, 214, 237)
    speedUnit.Font = Enum.Font.GothamBold
    speedUnit.TextSize = 12
    speedUnit.Parent = speedFrame

    local speedTrack = Instance.new("Frame")
    speedTrack.Name = "SpeedTrack"
    speedTrack.Size = UDim2.new(1, -16, 0, 10)
    speedTrack.Position = UDim2.new(0, 8, 1, -18)
    speedTrack.BackgroundColor3 = Color3.fromRGB(24, 33, 49)
    speedTrack.Parent = speedFrame

    local speedFill = Instance.new("Frame")
    speedFill.Name = "SpeedFill"
    speedFill.Size = UDim2.new(0.05, 0, 1, 0)
    speedFill.BackgroundColor3 = Color3.fromRGB(92, 212, 255)
    speedFill.BorderSizePixel = 0
    speedFill.Parent = speedTrack

    local statusFrame = Instance.new("Frame")
    statusFrame.Name = "StatusBars"
    statusFrame.Size = UDim2.new(0, 300, 0, 170)
    statusFrame.Position = UDim2.new(0, 210, 0, 52)
    statusFrame.BackgroundColor3 = Color3.fromRGB(12, 24, 42)
    statusFrame.BackgroundTransparency = 0.08
    statusFrame.Parent = panel

    createBar(statusFrame, "HullBar", "HULL", Color3.fromRGB(255, 121, 121), 8)
    createBar(statusFrame, "ShieldBar", "SHIELD", Color3.fromRGB(124, 185, 255), 58)
    createBar(statusFrame, "FuelBar", "FUEL", Color3.fromRGB(122, 243, 188), 108)

    local missionFrame = Instance.new("Frame")
    missionFrame.Name = "Mission"
    missionFrame.Size = UDim2.new(0, 300, 0, 84)
    missionFrame.Position = UDim2.new(0, 210, 0, 230)
    missionFrame.BackgroundColor3 = Color3.fromRGB(12, 24, 42)
    missionFrame.BackgroundTransparency = 0.08
    missionFrame.Parent = panel

    local missionText = Instance.new("TextLabel")
    missionText.Name = "MissionText"
    missionText.Size = UDim2.new(1, -12, 0, 44)
    missionText.Position = UDim2.new(0, 6, 0, 36)
    missionText.BackgroundTransparency = 1
    missionText.TextXAlignment = Enum.TextXAlignment.Left
    missionText.TextYAlignment = Enum.TextYAlignment.Top
    missionText.TextColor3 = Color3.fromRGB(220, 239, 255)
    missionText.Font = Enum.Font.GothamSemibold
    missionText.TextSize = 13
    missionText.Text = "Mission"
    missionText.Parent = missionFrame

    local weaponStrip = Instance.new("Frame")
    weaponStrip.Name = "WeaponStrip"
    weaponStrip.Size = UDim2.new(1, -12, 0, 24)
    weaponStrip.Position = UDim2.new(0, 6, 0, 6)
    weaponStrip.BackgroundColor3 = Color3.fromRGB(26, 36, 54)
    weaponStrip.BackgroundTransparency = 0.12
    weaponStrip.Parent = missionFrame

    local weaponLabel = Instance.new("TextLabel")
    weaponLabel.Name = "WeaponLabel"
    weaponLabel.Size = UDim2.new(0, 70, 1, 0)
    weaponLabel.Position = UDim2.new(0, 6, 0, 0)
    weaponLabel.BackgroundTransparency = 1
    weaponLabel.TextXAlignment = Enum.TextXAlignment.Left
    weaponLabel.Text = "WEAPON"
    weaponLabel.TextColor3 = Color3.fromRGB(196, 219, 244)
    weaponLabel.Font = Enum.Font.GothamBold
    weaponLabel.TextSize = 12
    weaponLabel.Parent = weaponStrip

    local weaponState = Instance.new("TextLabel")
    weaponState.Name = "WeaponState"
    weaponState.Size = UDim2.new(1, -80, 1, 0)
    weaponState.Position = UDim2.new(0, 74, 0, 0)
    weaponState.BackgroundTransparency = 1
    weaponState.TextXAlignment = Enum.TextXAlignment.Right
    weaponState.Text = "T0 OFFLINE"
    weaponState.TextColor3 = Color3.fromRGB(255, 223, 130)
    weaponState.Font = Enum.Font.GothamBold
    weaponState.TextSize = 12
    weaponState.Parent = weaponStrip

    local weaponCoreTrack = Instance.new("Frame")
    weaponCoreTrack.Name = "WeaponCoreTrack"
    weaponCoreTrack.Size = UDim2.new(1, -12, 0, 4)
    weaponCoreTrack.Position = UDim2.new(0, 6, 0, 31)
    weaponCoreTrack.BackgroundColor3 = Color3.fromRGB(26, 36, 54)
    weaponCoreTrack.BorderSizePixel = 0
    weaponCoreTrack.Parent = missionFrame

    local weaponCoreFill = Instance.new("Frame")
    weaponCoreFill.Name = "WeaponCoreFill"
    weaponCoreFill.Size = UDim2.new(0, 0, 1, 0)
    weaponCoreFill.BackgroundColor3 = Color3.fromRGB(255, 223, 130)
    weaponCoreFill.BorderSizePixel = 0
    weaponCoreFill.Parent = weaponCoreTrack

    local metaFrame = Instance.new("Frame")
    metaFrame.Name = "Meta"
    metaFrame.Size = UDim2.new(0, 180, 0, 262)
    metaFrame.Position = UDim2.new(0, 526, 0, 52)
    metaFrame.BackgroundColor3 = Color3.fromRGB(12, 24, 42)
    metaFrame.BackgroundTransparency = 0.08
    metaFrame.Parent = panel

    local metaText = Instance.new("TextLabel")
    metaText.Name = "MetaText"
    metaText.Size = UDim2.new(1, -12, 1, -8)
    metaText.Position = UDim2.new(0, 6, 0, 4)
    metaText.BackgroundTransparency = 1
    metaText.TextXAlignment = Enum.TextXAlignment.Left
    metaText.TextYAlignment = Enum.TextYAlignment.Top
    metaText.TextColor3 = Color3.fromRGB(196, 219, 244)
    metaText.Font = Enum.Font.GothamSemibold
    metaText.TextSize = 13
    metaText.Text = "Meta"
    metaText.Parent = metaFrame

    local controlsFrame = Instance.new("Frame")
    controlsFrame.Name = "Controls"
    controlsFrame.Size = UDim2.new(0, 180, 0, 262)
    controlsFrame.Position = UDim2.new(0, 716, 0, 52)
    controlsFrame.BackgroundColor3 = Color3.fromRGB(12, 24, 42)
    controlsFrame.BackgroundTransparency = 0.08
    controlsFrame.Parent = panel

    local controlsTitle = Instance.new("TextLabel")
    controlsTitle.Name = "ControlsTitle"
    controlsTitle.Size = UDim2.new(1, -12, 0, 24)
    controlsTitle.Position = UDim2.new(0, 6, 0, 6)
    controlsTitle.BackgroundTransparency = 1
    controlsTitle.TextXAlignment = Enum.TextXAlignment.Left
    controlsTitle.Text = "DRIVE CONTROLS"
    controlsTitle.TextColor3 = Color3.fromRGB(215, 235, 255)
    controlsTitle.Font = Enum.Font.GothamBold
    controlsTitle.TextSize = 14
    controlsTitle.Parent = controlsFrame

    createKeyBadge(controlsFrame, "W/S", "Throttle", 8, 34)
    createKeyBadge(controlsFrame, "A/D", "Steer", 8, 64)
    createKeyBadge(controlsFrame, "Q/E", "Altitude", 8, 94)
    createKeyBadge(controlsFrame, "SPACE", "Brake", 8, 124)
    createKeyBadge(controlsFrame, "SHIFT", "Boost", 8, 154)
    createKeyBadge(controlsFrame, "H", "Hide HUD", 8, 184)
    createKeyBadge(controlsFrame, "C", "HUD Mode", 8, 214)

    local assistFrame = Instance.new("Frame")
    assistFrame.Name = "Assist"
    assistFrame.Size = UDim2.new(0, 300, 0, 84)
    assistFrame.Position = UDim2.new(0, 14, 0, 230)
    assistFrame.BackgroundColor3 = Color3.fromRGB(12, 24, 42)
    assistFrame.BackgroundTransparency = 0.08
    assistFrame.Parent = panel

    local recallButton = Instance.new("TextButton")
    recallButton.Name = "RecallButton"
    recallButton.Size = UDim2.new(0, 138, 0, 34)
    recallButton.Position = UDim2.new(0, 8, 0, 8)
    recallButton.BackgroundColor3 = Color3.fromRGB(31, 67, 107)
    recallButton.BackgroundTransparency = 0.1
    recallButton.TextColor3 = Color3.fromRGB(229, 242, 255)
    recallButton.Text = "Recall Station"
    recallButton.TextSize = 14
    recallButton.Font = Enum.Font.GothamBold
    recallButton.Parent = assistFrame

    local towButton = Instance.new("TextButton")
    towButton.Name = "TowButton"
    towButton.Size = UDim2.new(0, 138, 0, 34)
    towButton.Position = UDim2.new(0, 154, 0, 8)
    towButton.BackgroundColor3 = Color3.fromRGB(84, 74, 33)
    towButton.BackgroundTransparency = 0.1
    towButton.TextColor3 = Color3.fromRGB(255, 240, 205)
    towButton.Text = "Emergency Tow"
    towButton.TextSize = 14
    towButton.Font = Enum.Font.GothamBold
    towButton.Parent = assistFrame

    local assistHint = Instance.new("TextLabel")
    assistHint.Name = "AssistHint"
    assistHint.Size = UDim2.new(1, -12, 0, 30)
    assistHint.Position = UDim2.new(0, 6, 0, 46)
    assistHint.BackgroundTransparency = 1
    assistHint.TextXAlignment = Enum.TextXAlignment.Left
    assistHint.TextColor3 = Color3.fromRGB(195, 219, 242)
    assistHint.Font = Enum.Font.GothamSemibold
    assistHint.TextSize = 12
    assistHint.Text = "Use assist if station is missed"
    assistHint.Parent = assistFrame

    local warning = Instance.new("TextLabel")
    warning.Name = "Warning"
    warning.Size = UDim2.new(0, 700, 0, 34)
    warning.Position = UDim2.new(0.5, -350, 0, 12)
    warning.BackgroundColor3 = Color3.fromRGB(85, 26, 26)
    warning.BackgroundTransparency = 0.2
    warning.TextColor3 = Color3.fromRGB(255, 219, 109)
    warning.Text = ""
    warning.Visible = false
    warning.Font = Enum.Font.GothamBlack
    warning.TextSize = 18
    warning.ZIndex = 20
    warning.Parent = gui

    return gui
end

local hudGui = createHud()
local panel = hudGui:WaitForChild("Panel")
local closeButton = panel:WaitForChild("CloseButton")
local warningLabel = hudGui:WaitForChild("Warning")
local speedFrame = panel:WaitForChild("Speedometer")
local speedValue = speedFrame:WaitForChild("SpeedValue")
local speedFill = speedFrame:WaitForChild("SpeedTrack"):WaitForChild("SpeedFill")
local statusBars = panel:WaitForChild("StatusBars")
local hullBar = statusBars:WaitForChild("HullBar")
local shieldBar = statusBars:WaitForChild("ShieldBar")
local fuelBar = statusBars:WaitForChild("FuelBar")
local titleLabel = panel:WaitForChild("Title")
local controlsFrame = panel:WaitForChild("Controls")
local controlsTitle = controlsFrame:WaitForChild("ControlsTitle")
local assistFrame = panel:WaitForChild("Assist")
local recallButton = assistFrame:WaitForChild("RecallButton")
local towButton = assistFrame:WaitForChild("TowButton")
local assistHint = assistFrame:WaitForChild("AssistHint")
local missionFrame = panel:WaitForChild("Mission")
local missionText = missionFrame:WaitForChild("MissionText")
local weaponStrip = missionFrame:WaitForChild("WeaponStrip")
local weaponStateText = weaponStrip:WaitForChild("WeaponState")
local weaponCoreFill = missionFrame:WaitForChild("WeaponCoreTrack"):WaitForChild("WeaponCoreFill")
local metaText = panel:WaitForChild("Meta"):WaitForChild("MetaText")

local displayedSpeedRatio = 0
local displayedHullRatio = 0
local displayedShieldRatio = 0
local displayedFuelRatio = 0
local displayedWeaponCoreRatio = 0
local displayedWeaponColor = Color3.fromRGB(255, 223, 130)
local compactApplied = nil

local function getAutoCompact()
    local camera = workspace.CurrentCamera
    if not camera then
        return false
    end
    local viewport = camera.ViewportSize
    return viewport.X < COMPACT_WIDTH_BREAKPOINT or viewport.Y < COMPACT_HEIGHT_BREAKPOINT
end

local function isCompactMode()
    if compactModeState == "compact" then
        return true
    end
    if compactModeState == "full" then
        return false
    end
    return getAutoCompact()
end

local function applyCompactHudLayout(compact)
    if compactApplied == compact then
        return
    end
    compactApplied = compact

    if compact then
        panel.Size = UDim2.new(0, 740, 0, 280)
        warningLabel.Size = UDim2.new(0, 520, 0, 30)
        warningLabel.Position = UDim2.new(0.5, -260, 0, 8)
        speedValue.TextSize = 34
        missionText.TextSize = 11
        metaText.TextSize = 11
        controlsTitle.TextSize = 12
    else
        panel.Size = UDim2.new(0, 900, 0, 320)
        warningLabel.Size = UDim2.new(0, 700, 0, 34)
        warningLabel.Position = UDim2.new(0.5, -350, 0, 12)
        speedValue.TextSize = 42
        missionText.TextSize = 13
        metaText.TextSize = 13
        controlsTitle.TextSize = 14
    end

    if compactModeState == "auto" then
        titleLabel.Text = compact and "SHIP COMMAND [AUTO-COMPACT]" or "SHIP COMMAND [AUTO-FULL]"
    elseif compactModeState == "compact" then
        titleLabel.Text = "SHIP COMMAND [COMPACT]"
    else
        titleLabel.Text = "SHIP COMMAND [FULL]"
    end
end

local function createCockpitHud()
    local existing = playerGui:FindFirstChild("ShipCockpitHUD")
    if existing then
        return existing
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "ShipCockpitHUD"
    gui.ResetOnSpawn = false
    gui.Parent = playerGui

    local overlay = Instance.new("Frame")
    overlay.Name = "Overlay"
    overlay.Size = UDim2.new(1, 0, 1, 0)
    overlay.BackgroundTransparency = 1
    overlay.Visible = false
    overlay.Parent = gui

    local topStrip = Instance.new("Frame")
    topStrip.Name = "TopStrip"
    topStrip.Size = UDim2.new(1, -32, 0, 44)
    topStrip.Position = UDim2.new(0, 16, 0, 16)
    topStrip.BackgroundColor3 = Color3.fromRGB(10, 17, 31)
    topStrip.BackgroundTransparency = 0.24
    topStrip.Parent = overlay

    local flightText = Instance.new("TextLabel")
    flightText.Name = "FlightText"
    flightText.Size = UDim2.new(1, -12, 1, -10)
    flightText.Position = UDim2.new(0, 6, 0, 5)
    flightText.BackgroundTransparency = 1
    flightText.TextXAlignment = Enum.TextXAlignment.Left
    flightText.TextColor3 = Color3.fromRGB(197, 229, 255)
    flightText.Font = Enum.Font.GothamSemibold
    flightText.TextSize = 16
    flightText.Text = "COCKPIT"
    flightText.Parent = topStrip

    local crosshair = Instance.new("Frame")
    crosshair.Name = "Crosshair"
    crosshair.Size = UDim2.new(0, 28, 0, 28)
    crosshair.Position = UDim2.new(0.5, -14, 0.5, -14)
    crosshair.BackgroundTransparency = 1
    crosshair.Parent = overlay

    local hLine = Instance.new("Frame")
    hLine.Name = "HLine"
    hLine.Size = UDim2.new(0, 28, 0, 2)
    hLine.Position = UDim2.new(0, 0, 0.5, -1)
    hLine.BackgroundColor3 = Color3.fromRGB(84, 220, 255)
    hLine.BorderSizePixel = 0
    hLine.Parent = crosshair

    local vLine = Instance.new("Frame")
    vLine.Name = "VLine"
    vLine.Size = UDim2.new(0, 2, 0, 28)
    vLine.Position = UDim2.new(0.5, -1, 0, 0)
    vLine.BackgroundColor3 = Color3.fromRGB(84, 220, 255)
    vLine.BorderSizePixel = 0
    vLine.Parent = crosshair

    local quickGuide = Instance.new("Frame")
    quickGuide.Name = "QuickGuide"
    quickGuide.Size = UDim2.new(0, 256, 0, 78)
    quickGuide.Position = UDim2.new(0, 18, 1, -98)
    quickGuide.BackgroundColor3 = Color3.fromRGB(10, 17, 31)
    quickGuide.BackgroundTransparency = 0.24
    quickGuide.Parent = overlay

    local guideText = Instance.new("TextLabel")
    guideText.Name = "GuideText"
    guideText.Size = UDim2.new(1, -12, 1, -10)
    guideText.Position = UDim2.new(0, 6, 0, 5)
    guideText.BackgroundTransparency = 1
    guideText.TextXAlignment = Enum.TextXAlignment.Left
    guideText.TextYAlignment = Enum.TextYAlignment.Top
    guideText.TextColor3 = Color3.fromRGB(197, 229, 255)
    guideText.Font = Enum.Font.GothamSemibold
    guideText.TextSize = 13
    guideText.Text = "W/S THROTTLE\\nA/D STEER\\nQ/E ALTITUDE"
    guideText.Parent = quickGuide

    return gui
end

local cockpitGui = createCockpitHud()
local cockpitOverlay = cockpitGui:WaitForChild("Overlay")
local cockpitFlightText = cockpitOverlay:WaitForChild("TopStrip"):WaitForChild("FlightText")

local toggleGui = playerGui:FindFirstChild("ShipHUDToggle")
if not toggleGui then
    toggleGui = Instance.new("ScreenGui")
    toggleGui.Name = "ShipHUDToggle"
    toggleGui.ResetOnSpawn = false
    toggleGui.Parent = playerGui
end

local openButton = toggleGui:FindFirstChild("OpenHudButton")
if not openButton then
    openButton = Instance.new("TextButton")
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
end

local function isLegacyShipHud(screenGui)
    local lowered = string.lower(screenGui.Name)
    if lowered == "shipstatus" or lowered == "ship_status" or lowered == "spacetriphud" or lowered == "spacetriphudtoggle" then
        return true
    end

    for _, node in ipairs(screenGui:GetDescendants()) do
        if node:IsA("TextLabel") or node:IsA("TextButton") then
            local text = string.lower(node.Text or "")
            if string.find(text, "ship status", 1, true) or string.find(text, "parts:", 1, true) then
                return true
            end
        end
    end

    return false
end

local function setHudVisibility(visible)
    hudVisible = visible
    hudGui.Enabled = visible
    openButton.Visible = not visible

    for _, child in ipairs(playerGui:GetChildren()) do
        if child:IsA("ScreenGui") and child ~= hudGui and child ~= toggleGui and isLegacyShipHud(child) then
            child.Enabled = visible
        end
    end
end

local function suppressLegacyHud()
    for _, child in ipairs(playerGui:GetChildren()) do
        if child:IsA("ScreenGui") and child ~= hudGui and child ~= toggleGui and isLegacyShipHud(child) then
            child.Enabled = false
        end
    end
end

local function setBar(barRow, ratio, value, maxValue)
    local safeMax = math.max(1, maxValue)
    barRow.Track.Fill.Size = UDim2.new(ratio, 0, 1, 0)
    barRow.Track.Value.Text = string.format("%d/%d", math.floor(value + 0.5), math.floor(safeMax + 0.5))
end

setHudVisibility(true)

closeButton.Activated:Connect(function()
    setHudVisibility(false)
end)

openButton.Activated:Connect(function()
    setHudVisibility(true)
end)

recallButton.Activated:Connect(function()
    stationAssistRemote:FireServer("RecallStation")
end)

towButton.Activated:Connect(function()
    stationAssistRemote:FireServer("TowToStation")
end)

task.spawn(function()
    while true do
        suppressLegacyHud()
        task.wait(0.5)
    end
end)

RunService.RenderStepped:Connect(function(dt)
    applyCompactHudLayout(isCompactMode())

    local ship = getLocalShipModel()
    local root = ship and ship.PrimaryPart
    if not root then
        speedValue.Text = "---"
        warningLabel.Visible = false
        cockpitOverlay.Visible = false
        return
    end

    local speed = ship:GetAttribute("Speed") or 0
    local hull = ship:GetAttribute("Hull") or 0
    local maxHull = math.max(1, ship:GetAttribute("MaxHull") or 1)
    local fuel = ship:GetAttribute("Fuel") or 0
    local maxFuel = math.max(1, ship:GetAttribute("MaxFuel") or 1)
    local shield = ship:GetAttribute("Shield") or 0
    local maxShield = math.max(1, ship:GetAttribute("MaxShield") or 1)
    local distanceStuds = ship:GetAttribute("Distance") or 0
    local checkpointStuds = ship:GetAttribute("CheckpointZ") or 0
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
    local weaponTier = ship:GetAttribute("WeaponTier") or 0
    local weaponCoreProgress = ship:GetAttribute("WeaponCoreProgress") or 0
    local weaponReady = ship:GetAttribute("WeaponReady") == true
    local critical = ship:GetAttribute("Critical") == true
    local stationActive = ship:GetAttribute("BaseStationActive") == true
    local stationDistanceStuds = ship:GetAttribute("BaseStationDistance") or 0
    local stationStatus = ship:GetAttribute("BaseStationStatus") or "No station"
    local stationSuppliesCollected = ship:GetAttribute("BaseStationSuppliesCollected") or 0
    local stationSuppliesNeeded = ship:GetAttribute("BaseStationSuppliesNeeded") or 0
    local stationThreats = ship:GetAttribute("BaseStationThreats") or 0
    local stationAssistReady = ship:GetAttribute("StationAssistReady") == true
    local stationAssistCooldown = ship:GetAttribute("StationAssistCooldown") or 0

    local distanceKm = math.max(0, distanceStuds * STUD_TO_KM)
    local checkpointKm = math.max(0, checkpointStuds * STUD_TO_KM)
    local stationDistanceKm = math.max(0, stationDistanceStuds * STUD_TO_KM)

    local speedRatio = math.clamp(speed / 300, 0, 1)
    local hullRatio = math.clamp(hull / maxHull, 0, 1)
    local shieldRatio = math.clamp(shield / maxShield, 0, 1)
    local fuelRatio = math.clamp(fuel / maxFuel, 0, 1)
    local weaponCoreRatio = math.clamp(weaponCoreProgress / 2, 0, 1)

    displayedSpeedRatio = smoothTowards(displayedSpeedRatio, speedRatio, dt)
    displayedHullRatio = smoothTowards(displayedHullRatio, hullRatio, dt)
    displayedShieldRatio = smoothTowards(displayedShieldRatio, shieldRatio, dt)
    displayedFuelRatio = smoothTowards(displayedFuelRatio, fuelRatio, dt)
    displayedWeaponCoreRatio = smoothTowards(displayedWeaponCoreRatio, weaponCoreRatio, dt)

    speedValue.Text = string.format("%03d", math.floor(speed + 0.5))
    speedFill.Size = UDim2.new(displayedSpeedRatio, 0, 1, 0)

    setBar(hullBar, displayedHullRatio, hull, maxHull)
    setBar(shieldBar, displayedShieldRatio, shield, maxShield)
    setBar(fuelBar, displayedFuelRatio, fuel, maxFuel)

    weaponCoreFill.Size = UDim2.new(displayedWeaponCoreRatio, 0, 1, 0)
    local targetWeaponColor
    if weaponReady then
        weaponStateText.Text = string.format("T%d ONLINE  |  CORE %d/2", math.floor(weaponTier + 0.5), math.floor(weaponCoreProgress + 0.5))
        targetWeaponColor = Color3.fromRGB(145, 255, 190)
    else
        weaponStateText.Text = string.format("T%d OFFLINE  |  CORE %d/2", math.floor(weaponTier + 0.5), math.floor(weaponCoreProgress + 0.5))
        targetWeaponColor = Color3.fromRGB(255, 223, 130)
    end
    displayedWeaponColor = displayedWeaponColor:Lerp(targetWeaponColor, 1 - math.exp(-10 * math.max(0, dt)))
    weaponStateText.TextColor3 = displayedWeaponColor
    weaponCoreFill.BackgroundColor3 = displayedWeaponColor

    local objectiveText = string.format("OBJECTIVE: Parts %d/%d  |  Supplies %d/%d", math.floor(itemsCollected + 0.5), math.floor(itemsRequired + 0.5), math.floor(stationSuppliesCollected + 0.5), math.floor(stationSuppliesNeeded + 0.5))
    local statusText = string.format("STATUS: %s  |  Launch %s  |  Pilot %s", tostring(phase), launchReady and "READY" or "NOT READY", isPiloting and "YES" or "NO")
    local dockText = tostring(dockMessage)
    if dockText == "" then
        dockText = "Awaiting command input."
    end
    missionText.Text = string.format("%s\n%s\n%s", objectiveText, statusText, dockText)

    metaText.Text = string.format(
        "Distance: %.2f km\nCheckpoint: %.2f km\nBiome: %s\nEvent: %s\nStation: %s (%.2f km)\nThreats: %d\nStatus: %s\n\nEngine: %s\nHull: %s\nShield: %s\nCargo: %s",
        distanceKm,
        checkpointKm,
        tostring(biomeId),
        tostring(eventId),
        stationActive and "ACTIVE" or "OFFLINE",
        stationDistanceKm,
        math.floor(stationThreats + 0.5),
        tostring(stationStatus),
        tostring(moduleEngine),
        tostring(moduleHull),
        tostring(moduleShield),
        tostring(moduleCargo)
    )

    local fuelPct = math.floor((fuel / maxFuel) * 100 + 0.5)
    local hullPct = math.floor((hull / maxHull) * 100 + 0.5)
    local altitude = math.floor(root.Position.Y + 0.5)
    cockpitOverlay.Visible = isPiloting and phase == "InFlight"
    cockpitFlightText.Text = string.format(
        "COCKPIT MODE  |  SPD %03d  |  ALT %d  |  FUEL %d%%  |  HULL %d%%",
        math.floor(speed + 0.5),
        altitude,
        fuelPct,
        hullPct
    )

    local inFlight = phase == "InFlight"
    local hasMissedStation = stationActive and stationDistanceStuds < -8
    local lowFuel = (fuel / maxFuel) <= 0.45
    assistFrame.Visible = inFlight
    recallButton.Visible = inFlight
    towButton.Visible = inFlight

    if stationAssistReady then
        recallButton.Text = "Recall Station"
        towButton.Text = "Emergency Tow"
        recallButton.AutoButtonColor = true
        towButton.AutoButtonColor = true
    else
        local cooldownText = string.format("Cooldown %ds", math.ceil(stationAssistCooldown))
        recallButton.Text = cooldownText
        towButton.Text = cooldownText
        recallButton.AutoButtonColor = false
        towButton.AutoButtonColor = false
    end

    if hasMissedStation then
        assistHint.Text = "You passed station. Tap Recall to spawn one ahead."
    elseif lowFuel then
        assistHint.Text = "Low fuel: Emergency Tow moves ship near station."
    else
        assistHint.Text = "Assist tools available if station is missed."
    end

    local warningPriority = 0
    local warningText = ""
    local warningTextColor = Color3.fromRGB(255, 219, 109)
    local warningBgColor = Color3.fromRGB(85, 26, 26)
    local warningBgTransparency = 0.2

    if critical then
        warningPriority = 4
        if fuel / maxFuel <= hull / maxHull then
            warningText = "CRITICAL: LOW FUEL (R: Emergency Re-arm)"
        else
            warningText = "CRITICAL: HULL BREACH RISK (R: Emergency Re-arm)"
        end
        warningTextColor = Color3.fromRGB(255, 215, 215)
        warningBgColor = Color3.fromRGB(128, 32, 32)
        warningBgTransparency = 0.1
    elseif phase == "InFlight" and not weaponReady then
        warningPriority = 3
        warningText = "Weapon offline. Collect moving Weapon Cores. R: Emergency Re-arm"
        warningTextColor = Color3.fromRGB(255, 236, 176)
        warningBgColor = Color3.fromRGB(112, 70, 20)
        warningBgTransparency = 0.14
    elseif hasMissedStation then
        warningPriority = 2
        warningText = "Station missed. Use Recall Station to spawn a new stop ahead."
        warningTextColor = Color3.fromRGB(214, 238, 255)
        warningBgColor = Color3.fromRGB(24, 54, 90)
        warningBgTransparency = 0.14
    elseif phase == "Docked" then
        warningPriority = 1
        warningText = "Collect dock parts. E: Launch console, F: Weapon terminal"
        warningTextColor = Color3.fromRGB(220, 239, 255)
        warningBgColor = Color3.fromRGB(22, 45, 76)
        warningBgTransparency = 0.2
    end

    warningLabel.Visible = warningPriority > 0
    warningLabel.Text = warningText
    warningLabel.TextColor3 = warningTextColor
    warningLabel.BackgroundColor3 = warningBgColor
    warningLabel.BackgroundTransparency = warningBgTransparency
end)

UserInputService.InputBegan:Connect(function(io)
    if UserInputService:GetFocusedTextBox() then
        return
    end
    if io.KeyCode == Enum.KeyCode.H then
        setHudVisibility(not hudVisible)
    elseif io.KeyCode == Enum.KeyCode.C then
        if compactModeState == "auto" then
            compactModeState = "compact"
        elseif compactModeState == "compact" then
            compactModeState = "full"
        else
            compactModeState = "auto"
        end
        applyCompactHudLayout(isCompactMode())
    end
end)
