local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EventService = {}
EventService.__index = EventService

local function noise01(x, y, z)
    return (math.noise(x, y, z) + 1) * 0.5
end

local function lerp(a, b, t)
    return a + (b - a) * t
end

function EventService.new(config)
    local self = setmetatable({}, EventService)

    self.config = config
    self.rollCounter = 0
    self.nextRollDistance = config.EventRollEveryDistance

    self.current = {
        Id = "None",
        Label = "Clear Space",
        FuelDrainMult = 1,
        DamageMult = 1,
        SpeedCapMult = 1,
        DriftStrength = 0,
        EndDistance = 0,
    }

    local spaceTrip = ReplicatedStorage:FindFirstChild("SpaceTrip") or Instance.new("Folder")
    spaceTrip.Name = "SpaceTrip"
    spaceTrip.Parent = ReplicatedStorage

    local runtime = spaceTrip:FindFirstChild("Runtime")
    if not runtime then
        runtime = Instance.new("Folder")
        runtime.Name = "Runtime"
        runtime.Parent = spaceTrip
    end
    self.runtime = runtime

    return self
end

function EventService:_random01(a, b)
    self.rollCounter += 1
    return noise01(self.config.Seed * 0.002 + a * 0.01, b * 0.013, self.rollCounter * 0.17)
end

function EventService:_pickEvent(leadZ)
    local roll = self:_random01(leadZ, 11)
    if roll < 0.35 then
        return nil
    end

    local typeRoll = self:_random01(leadZ, 23)
    if typeRoll < 0.34 then
        return {
            Id = "SolarStorm",
            Label = "Solar Storm",
            FuelDrainMult = 1.55,
            DamageMult = 1.00,
            SpeedCapMult = 1.00,
            DriftStrength = 0,
        }
    elseif typeRoll < 0.67 then
        return {
            Id = "PiratePressure",
            Label = "Pirate Pressure",
            FuelDrainMult = 1.00,
            DamageMult = 1.35,
            SpeedCapMult = 0.92,
            DriftStrength = 0,
        }
    else
        return {
            Id = "GravityShear",
            Label = "Gravity Shear",
            FuelDrainMult = 1.10,
            DamageMult = 1.00,
            SpeedCapMult = 1.00,
            DriftStrength = 22,
        }
    end
end

function EventService:_publish(leadZ)
    self.runtime:SetAttribute("CurrentEventId", self.current.Id)
    self.runtime:SetAttribute("CurrentEventLabel", self.current.Label)
    self.runtime:SetAttribute("CurrentEventEndDistance", self.current.EndDistance)
    self.runtime:SetAttribute("NextEventRollDistance", self.nextRollDistance)
    self.runtime:SetAttribute("LeadDistance", math.floor(leadZ + 0.5))
end

function EventService:Update(leadZ)
    if self.current.Id ~= "None" and leadZ >= self.current.EndDistance then
        self.current = {
            Id = "None",
            Label = "Clear Space",
            FuelDrainMult = 1,
            DamageMult = 1,
            SpeedCapMult = 1,
            DriftStrength = 0,
            EndDistance = 0,
        }
        self.nextRollDistance = leadZ + self.config.EventRollEveryDistance
    end

    if self.current.Id == "None" and leadZ >= self.nextRollDistance then
        local picked = self:_pickEvent(leadZ)
        if picked then
            local durationAlpha = self:_random01(leadZ, 37)
            local duration = lerp(self.config.EventDurationMin, self.config.EventDurationMax, durationAlpha)

            self.current = {
                Id = picked.Id,
                Label = picked.Label,
                FuelDrainMult = picked.FuelDrainMult,
                DamageMult = picked.DamageMult,
                SpeedCapMult = picked.SpeedCapMult,
                DriftStrength = picked.DriftStrength,
                EndDistance = leadZ + duration,
            }
        else
            self.nextRollDistance = leadZ + self.config.EventRollEveryDistance
        end
    end

    self:_publish(leadZ)
    return self.current
end

return EventService
