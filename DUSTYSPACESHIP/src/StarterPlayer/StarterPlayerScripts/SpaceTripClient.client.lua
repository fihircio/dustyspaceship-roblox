local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer
local camera = workspace.CurrentCamera

local spaceTripFolder = ReplicatedStorage:WaitForChild("SpaceTrip")
local remotes = spaceTripFolder:WaitForChild("Remotes")
local shipInputRemote = remotes:WaitForChild("ShipInput")
local storeActionRemote = remotes:WaitForChild("StoreAction")

local input = {
    throttle = 0,
    steer = 0,
    lift = 0,
    brake = false,
    boost = false,
    fire = false,
}
local lastRearmRequestAt = -99

local held = {
    W = false,
    A = false,
    S = false,
    D = false,
    Q = false,
    E = false,
    Space = false,
    LeftShift = false,
    F = false,
    Mouse1 = false,
}

local function recomputeAxes()
    input.throttle = (held.W and 1 or 0) + (held.S and -1 or 0)
    input.steer = (held.D and 1 or 0) + (held.A and -1 or 0)
    input.lift = (held.E and 1 or 0) + (held.Q and -1 or 0)
    input.brake = held.Space
    input.boost = held.LeftShift
    input.fire = held.F or held.Mouse1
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
    [Enum.KeyCode.F] = "F",
}

UserInputService.InputBegan:Connect(function(io)
    if UserInputService:GetFocusedTextBox() then
        return
    end

    if io.KeyCode == Enum.KeyCode.R then
        local phase = localPlayer:GetAttribute("Phase")
        local now = os.clock()
        if phase ~= "InFlight" or (now - lastRearmRequestAt) < 1.2 then
            return
        end
        lastRearmRequestAt = now
        storeActionRemote:FireServer({
            action = "EmergencyRearmPurchase",
        })
        return
    end

    local mapped = keyMap[io.KeyCode]
    if mapped then
        held[mapped] = true
        recomputeAxes()
        return
    end

    if io.UserInputType == Enum.UserInputType.MouseButton1 then
        held.Mouse1 = true
        recomputeAxes()
    end
end)

UserInputService.InputEnded:Connect(function(io)
    local mapped = keyMap[io.KeyCode]
    if mapped then
        held[mapped] = false
        recomputeAxes()
        return
    end

    if io.UserInputType == Enum.UserInputType.MouseButton1 then
        held.Mouse1 = false
        recomputeAxes()
    end
end)

-- Fixed-rate input stream to keep network traffic predictable.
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

local function isShipPiloting(ship)
    if not ship then
        return false
    end
    return ship:GetAttribute("IsPiloting") == true and ship:GetAttribute("Phase") == "InFlight"
end

RunService.RenderStepped:Connect(function()
    local ship = getLocalShipModel()
    local root = ship and ship.PrimaryPart
    if not root then
        camera.CameraType = Enum.CameraType.Custom
        return
    end

    camera.CameraType = Enum.CameraType.Scriptable
    if isShipPiloting(ship) then
        local cameraPos = root.Position + Vector3.new(0, 3.1, 0)
        local lookAt = cameraPos + Vector3.new(0, 0, 120)
        camera.CFrame = CFrame.new(cameraPos, lookAt)
    else
        local lookAt = root.Position + Vector3.new(0, 4, 25)
        local cameraPos = root.Position + Vector3.new(0, 13, -35)
        camera.CFrame = CFrame.new(cameraPos, lookAt)
    end
end)
