local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local localPlayer = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local requestQueueMode = remotes:WaitForChild("RequestQueueMode")
local roundState = remotes:WaitForChild("RoundState")
local interactObjective = remotes:WaitForChild("InteractObjective")
local profileState = remotes:WaitForChild("ProfileState")

local playerGui = localPlayer:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "MainHUD"
gui.ResetOnSpawn = false
gui.Parent = playerGui

local frame = Instance.new("Frame")
frame.Name = "Panel"
frame.Size = UDim2.fromOffset(300, 220)
frame.Position = UDim2.fromOffset(20, 20)
frame.BackgroundColor3 = Color3.fromRGB(18, 22, 28)
frame.BackgroundTransparency = 0.15
frame.Parent = gui

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -20, 0, 28)
statusLabel.Position = UDim2.fromOffset(10, 10)
statusLabel.BackgroundTransparency = 1
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Font = Enum.Font.GothamSemibold
statusLabel.TextSize = 14
statusLabel.TextColor3 = Color3.fromRGB(235, 235, 235)
statusLabel.Text = "Status: In Hub"
statusLabel.Parent = frame

local profileLabel = Instance.new("TextLabel")
profileLabel.Size = UDim2.new(1, -20, 0, 26)
profileLabel.Position = UDim2.fromOffset(10, 38)
profileLabel.BackgroundTransparency = 1
profileLabel.TextXAlignment = Enum.TextXAlignment.Left
profileLabel.Font = Enum.Font.Gotham
profileLabel.TextSize = 13
profileLabel.TextColor3 = Color3.fromRGB(200, 220, 255)
profileLabel.Text = "Level 1 | Coins 100"
profileLabel.Parent = frame

local function makeButton(name, y, text)
    local button = Instance.new("TextButton")
    button.Name = name
    button.Size = UDim2.new(1, -20, 0, 32)
    button.Position = UDim2.fromOffset(10, y)
    button.BackgroundColor3 = Color3.fromRGB(45, 78, 120)
    button.TextColor3 = Color3.fromRGB(255, 255, 255)
    button.Font = Enum.Font.GothamBold
    button.TextSize = 13
    button.Text = text
    button.Parent = frame
    return button
end

local queueButton = makeButton("QueueButton", 70, "Queue Crash Survival")
local repairButton = makeButton("RepairButton", 108, "Do Objective: Repair Panel")
local parachuteButton = makeButton("ParachuteButton", 146, "Do Objective: Find Parachute")
local rescueButton = makeButton("RescueButton", 184, "Do Objective: Rescue Passenger")

queueButton.MouseButton1Click:Connect(function()
    requestQueueMode:FireServer("CrashSurvival")
end)

repairButton.MouseButton1Click:Connect(function()
    interactObjective:FireServer("RepairPanel")
end)

parachuteButton.MouseButton1Click:Connect(function()
    interactObjective:FireServer("FindParachute")
end)

rescueButton.MouseButton1Click:Connect(function()
    interactObjective:FireServer("RescuePassenger")
end)

profileState.OnClientEvent:Connect(function(payload)
    profileLabel.Text = string.format("Level %d | Coins %d | XP %d", payload.Level, payload.Coins, payload.XP)
end)

roundState.OnClientEvent:Connect(function(eventName, payload)
    if eventName == "QueueJoined" then
        statusLabel.Text = "Status: Queued"
    elseif eventName == "QueueLocked" then
        statusLabel.Text = string.format("Status: Starting (%ds)", payload.Duration)
    elseif eventName == "RoundStarted" then
        statusLabel.Text = "Status: Crash Round Active"
    elseif eventName == "DisasterEvent" then
        statusLabel.Text = string.format("Event: %s", payload.Name)
    elseif eventName == "ObjectivesAssigned" then
        statusLabel.Text = "Status: Complete all objectives"
    elseif eventName == "ObjectiveProgress" then
        statusLabel.Text = string.format("Objective %s (%d/%d)", payload.ObjectiveId, payload.Current, payload.Needed)
    elseif eventName == "RoundEnded" then
        statusLabel.Text = "Status: Round Ended"
    end
end)
