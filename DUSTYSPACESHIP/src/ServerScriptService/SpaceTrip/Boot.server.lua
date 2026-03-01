local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local spaceTripFolder = ReplicatedStorage:FindFirstChild("SpaceTrip")
if not spaceTripFolder then
    spaceTripFolder = Instance.new("Folder")
    spaceTripFolder.Name = "SpaceTrip"
    spaceTripFolder.Parent = ReplicatedStorage
end

local Config = require(spaceTripFolder:WaitForChild("Config"))

local SegmentService = require(script.Parent.SegmentService)
local ShipService = require(script.Parent.ShipService)
local EventService = require(script.Parent.EventService)
local EnemyService = require(script.Parent.EnemyService)
local StationService = require(script.Parent.StationService)

local segmentService = SegmentService.new(Config)
local shipService = ShipService.new(Config)
local eventService = EventService.new(Config)
local enemyService = EnemyService.new(Config, shipService)
local stationService = StationService.new(Config, shipService)

local accumulator = 0
RunService.Heartbeat:Connect(function(dt)
    accumulator += dt
    if accumulator < 0.2 then
        return
    end

    local stepDt = accumulator
    accumulator = 0

    local leadZ = shipService:GetLeadZ()
    local eventState = eventService:Update(leadZ)

    shipService:SetEventState(eventState)
    segmentService:Update(leadZ)
    enemyService:Update(leadZ, stepDt)
    stationService:Update(stepDt)
end)
