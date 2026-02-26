local Workspace = game:GetService("Workspace")

local SegmentService = {}
SegmentService.__index = SegmentService

local BIOMES = {
    {
        Id = "DeepSpace",
        AsteroidMult = 0.75,
        InLaneAsteroidChanceMult = 0.7,
        StarsMult = 1.35,
        FuelCellMult = 1.2,
        RepairKitMult = 0.8,
        MineChance = 0.0,
        StarColor = Color3.fromRGB(194, 228, 255),
        FogColor = Color3.fromRGB(30, 42, 80),
    },
    {
        Id = "DebrisField",
        AsteroidMult = 1.45,
        InLaneAsteroidChanceMult = 1.25,
        StarsMult = 0.9,
        FuelCellMult = 0.8,
        RepairKitMult = 1.25,
        MineChance = 0.06,
        StarColor = Color3.fromRGB(228, 214, 191),
        FogColor = Color3.fromRGB(77, 68, 55),
    },
    {
        Id = "NebulaPass",
        AsteroidMult = 0.9,
        InLaneAsteroidChanceMult = 0.85,
        StarsMult = 1.1,
        FuelCellMult = 1.4,
        RepairKitMult = 0.8,
        MineChance = 0.0,
        StarColor = Color3.fromRGB(171, 239, 255),
        FogColor = Color3.fromRGB(68, 30, 80),
    },
    {
        Id = "PirateZone",
        AsteroidMult = 1.15,
        InLaneAsteroidChanceMult = 1.1,
        StarsMult = 0.75,
        FuelCellMult = 0.75,
        RepairKitMult = 0.75,
        MineChance = 0.14,
        StarColor = Color3.fromRGB(255, 161, 147),
        FogColor = Color3.fromRGB(89, 32, 26),
    },
}

local function noise01(x, y, z)
    return (math.noise(x, y, z) + 1) * 0.5
end

local function randomRange(seed, segmentIndex, salt, minValue, maxValue)
    local alpha = noise01(seed * 0.001 + segmentIndex * 0.173, salt * 0.719, seed * 0.037)
    return minValue + (maxValue - minValue) * alpha
end

local function randomBool(seed, segmentIndex, salt, chance)
    return randomRange(seed, segmentIndex, salt, 0, 1) <= chance
end

function SegmentService.new(config)
    local self = setmetatable({}, SegmentService)

    self.config = config
    self.active = {}

    local container = Workspace:FindFirstChild("ProceduralSpace")
    if not container then
        container = Instance.new("Folder")
        container.Name = "ProceduralSpace"
        container.Parent = Workspace
    end
    self.container = container

    return self
end

local function createPart(name, size, cf, material, color, anchored, canCollide, parent)
    local part = Instance.new("Part")
    part.Name = name
    part.Size = size
    part.CFrame = cf
    part.Material = material
    part.Color = color
    part.Anchored = anchored
    part.CanCollide = canCollide
    part.Parent = parent
    return part
end

function SegmentService:_pickBiome(segmentIndex)
    local roll = randomRange(self.config.Seed, segmentIndex, 51, 0, 1)
    if roll < 0.38 then
        return BIOMES[1]
    elseif roll < 0.66 then
        return BIOMES[2]
    elseif roll < 0.86 then
        return BIOMES[3]
    else
        return BIOMES[4]
    end
end

function SegmentService:_buildSegment(segmentIndex)
    local biome = self:_pickBiome(segmentIndex)

    local model = Instance.new("Model")
    model.Name = string.format("Segment_%d", segmentIndex)
    model:SetAttribute("SegmentIndex", segmentIndex)
    model:SetAttribute("BiomeId", biome.Id)

    local zStart = segmentIndex * self.config.SegmentLength
    local zCenter = zStart + self.config.SegmentLength * 0.5

    local laneGuide = createPart(
        "LaneGuide",
        Vector3.new(self.config.LaneHalfWidth * 2, 2, self.config.SegmentLength),
        CFrame.new(0, self.config.TrackY, zCenter),
        Enum.Material.SmoothPlastic,
        Color3.fromRGB(255, 255, 255),
        true,
        false,
        model
    )
    laneGuide.Transparency = 1

    if biome.Id == "NebulaPass" then
        local nebulaFog = createPart(
            "NebulaFog",
            Vector3.new(self.config.LaneHalfWidth * 2.6, 70, self.config.SegmentLength * 0.92),
            CFrame.new(0, self.config.TrackY + 12, zCenter),
            Enum.Material.ForceField,
            biome.FogColor,
            true,
            false,
            model
        )
        nebulaFog.Transparency = 0.84
    end

    local starCount = math.max(8, math.floor(self.config.StarsPerSegment * biome.StarsMult))
    for starIndex = 1, starCount do
        local star = createPart(
            "Star",
            Vector3.new(1, 1, 1) * randomRange(self.config.Seed, segmentIndex, starIndex, 0.4, 1.8),
            CFrame.new(
                randomRange(self.config.Seed, segmentIndex, 100 + starIndex, -500, 500),
                randomRange(self.config.Seed, segmentIndex, 200 + starIndex, self.config.TrackY + 30, self.config.TrackY + 220),
                randomRange(self.config.Seed, segmentIndex, 300 + starIndex, zStart, zStart + self.config.SegmentLength)
            ),
            Enum.Material.Neon,
            biome.StarColor,
            true,
            false,
            model
        )
        star.Shape = Enum.PartType.Ball
    end

    local asteroidMin = math.max(1, math.floor(self.config.AsteroidsMin * biome.AsteroidMult))
    local asteroidMax = math.max(asteroidMin + 1, math.floor(self.config.AsteroidsMax * biome.AsteroidMult))
    local asteroidCount = math.floor(randomRange(
        self.config.Seed,
        segmentIndex,
        900,
        asteroidMin,
        asteroidMax + 1
    ))

    for asteroidIndex = 1, asteroidCount do
        local size = randomRange(self.config.Seed, segmentIndex, 1000 + asteroidIndex, 6, 22)

        local inLaneChance = math.clamp(self.config.InLaneAsteroidChance * biome.InLaneAsteroidChanceMult, 0.1, 0.95)
        local inLane = randomBool(self.config.Seed, segmentIndex, 1050 + asteroidIndex, inLaneChance)

        local x
        if inLane then
            x = randomRange(
                self.config.Seed,
                segmentIndex,
                1100 + asteroidIndex,
                -(self.config.LaneHalfWidth - 18),
                self.config.LaneHalfWidth - 18
            )
        else
            local laneGap = randomRange(self.config.Seed, segmentIndex, 1200 + asteroidIndex, 35, 90)
            local sideSign = randomRange(self.config.Seed, segmentIndex, 1300 + asteroidIndex, -1, 1) > 0 and 1 or -1
            x = sideSign * (self.config.LaneHalfWidth + laneGap)
        end

        local asteroid = createPart(
            "Asteroid",
            Vector3.new(size, size, size),
            CFrame.new(
                x,
                randomRange(self.config.Seed, segmentIndex, 1400 + asteroidIndex, self.config.TrackY - 14, self.config.TrackY + 40),
                randomRange(self.config.Seed, segmentIndex, 1500 + asteroidIndex, zStart + 12, zStart + self.config.SegmentLength - 12)
            ),
            Enum.Material.Slate,
            Color3.fromRGB(101, 96, 96),
            true,
            true,
            model
        )
        asteroid.Shape = Enum.PartType.Ball
        asteroid:SetAttribute("Kind", "Asteroid")

        if biome.MineChance > 0 and randomBool(self.config.Seed, segmentIndex, 1600 + asteroidIndex, biome.MineChance) then
            local mine = createPart(
                "Mine",
                Vector3.new(5, 5, 5),
                asteroid.CFrame * CFrame.new(0, randomRange(self.config.Seed, segmentIndex, 1700 + asteroidIndex, -5, 5), randomRange(self.config.Seed, segmentIndex, 1800 + asteroidIndex, -14, 14)),
                Enum.Material.Neon,
                Color3.fromRGB(255, 80, 80),
                true,
                true,
                model
            )
            mine.Shape = Enum.PartType.Ball
            mine:SetAttribute("Kind", "Mine")
        end
    end

    local fuelCells = math.floor(randomRange(
        self.config.Seed,
        segmentIndex,
        1900,
        self.config.FuelCellsMin,
        self.config.FuelCellsMax * biome.FuelCellMult + 1
    ))

    for pickupIndex = 1, fuelCells do
        local fuelCell = createPart(
            "FuelCell",
            Vector3.new(4, 4, 4),
            CFrame.new(
                randomRange(self.config.Seed, segmentIndex, 2000 + pickupIndex, -(self.config.LaneHalfWidth - 24), self.config.LaneHalfWidth - 24),
                self.config.TrackY + randomRange(self.config.Seed, segmentIndex, 2100 + pickupIndex, 0, 8),
                randomRange(self.config.Seed, segmentIndex, 2200 + pickupIndex, zStart + 18, zStart + self.config.SegmentLength - 18)
            ),
            Enum.Material.Neon,
            Color3.fromRGB(88, 255, 180),
            true,
            false,
            model
        )
        fuelCell.Shape = Enum.PartType.Ball
        fuelCell:SetAttribute("Kind", "FuelCell")
    end

    local repairKits = math.floor(randomRange(
        self.config.Seed,
        segmentIndex,
        2900,
        self.config.RepairKitsMin,
        self.config.RepairKitsMax * biome.RepairKitMult + 1
    ))

    for pickupIndex = 1, repairKits do
        local repairKit = createPart(
            "RepairKit",
            Vector3.new(4, 4, 4),
            CFrame.new(
                randomRange(self.config.Seed, segmentIndex, 3000 + pickupIndex, -(self.config.LaneHalfWidth - 24), self.config.LaneHalfWidth - 24),
                self.config.TrackY + randomRange(self.config.Seed, segmentIndex, 3100 + pickupIndex, 0, 8),
                randomRange(self.config.Seed, segmentIndex, 3200 + pickupIndex, zStart + 18, zStart + self.config.SegmentLength - 18)
            ),
            Enum.Material.Neon,
            Color3.fromRGB(255, 220, 87),
            true,
            false,
            model
        )
        repairKit:SetAttribute("Kind", "RepairKit")
    end

    model.Parent = self.container
    self.active[segmentIndex] = model
end

function SegmentService:Update(anchorZ)
    local currentSegment = math.floor(anchorZ / self.config.SegmentLength)
    local minIndex = currentSegment - self.config.SegmentsBehind
    local maxIndex = currentSegment + self.config.SegmentsAhead

    for segmentIndex = minIndex, maxIndex do
        if not self.active[segmentIndex] then
            self:_buildSegment(segmentIndex)
        end
    end

    for segmentIndex, segmentModel in pairs(self.active) do
        if segmentIndex < minIndex or segmentIndex > maxIndex then
            segmentModel:Destroy()
            self.active[segmentIndex] = nil
        end
    end
end

return SegmentService
