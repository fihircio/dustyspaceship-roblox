local Workspace = game:GetService("Workspace")

local EnemyService = {}
EnemyService.__index = EnemyService

local function noise01(x, y, z)
    return (math.noise(x, y, z) + 1) * 0.5
end

local function randomRange(seed, waveIndex, salt, minValue, maxValue)
    local alpha = noise01(seed * 0.001 + waveIndex * 0.171, salt * 0.733, seed * 0.047)
    return minValue + (maxValue - minValue) * alpha
end

local function distance3(a, b)
    local dx = a.X - b.X
    local dy = a.Y - b.Y
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function EnemyService.new(config, shipService)
    local self = setmetatable({}, EnemyService)

    self.config = config
    self.shipService = shipService
    self.waveIndex = 0
    self.lastWaveAt = config.DockZ
    self.enemies = {}

    local folder = Workspace:FindFirstChild("SpaceEnemies")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "SpaceEnemies"
        folder.Parent = Workspace
    end
    self.folder = folder

    return self
end

function EnemyService:_spawnEnemy(leadZ, slot, count)
    self.waveIndex += 1

    local z = leadZ + randomRange(self.config.Seed, self.waveIndex, 11 + slot, 160, 300)
    local x = randomRange(self.config.Seed, self.waveIndex, 21 + slot, -self.config.LaneHalfWidth + 15, self.config.LaneHalfWidth - 15)
    local y = randomRange(self.config.Seed, self.waveIndex, 31 + slot, self.config.TrackY + 10, self.config.TrackY + 90)

    local drone = Instance.new("Part")
    drone.Name = string.format("Drone_%d", self.waveIndex)
    drone.Size = Vector3.new(6, 3, 8)
    drone.Anchored = true
    drone.CanCollide = false
    drone.Material = Enum.Material.Metal
    drone.Color = Color3.fromRGB(190, 86, 86)
    drone.CFrame = CFrame.new(x, y, z)
    drone.Parent = self.folder

    local glow = Instance.new("Part")
    glow.Name = "Glow"
    glow.Size = Vector3.new(2, 2, 2)
    glow.Shape = Enum.PartType.Ball
    glow.Material = Enum.Material.Neon
    glow.Color = Color3.fromRGB(255, 110, 110)
    glow.Anchored = true
    glow.CanCollide = false
    glow.CFrame = drone.CFrame * CFrame.new(0, 0, -4.5)
    glow.Parent = self.folder

    local speed = randomRange(self.config.Seed, self.waveIndex, 41 + slot, self.config.EnemySpeedMin, self.config.EnemySpeedMax)

    self.enemies[drone] = {
        drone = drone,
        glow = glow,
        speed = speed,
        wobble = randomRange(self.config.Seed, self.waveIndex, 51 + slot, 0.5, 1.8),
        slot = slot,
        count = count,
    }
end

function EnemyService:_spawnWave(leadZ)
    local count = math.floor(randomRange(
        self.config.Seed,
        self.waveIndex + 1,
        101,
        self.config.EnemyPerWaveMin,
        self.config.EnemyPerWaveMax + 1
    ))

    for slot = 1, count do
        self:_spawnEnemy(leadZ, slot, count)
    end

    self.lastWaveAt = leadZ
end

function EnemyService:Update(leadZ, dt)
    if leadZ <= self.config.DockZ then
        return
    end

    if leadZ - self.lastWaveAt >= self.config.EnemyWaveDistance then
        self:_spawnWave(leadZ)
    end

    local ships = self.shipService:GetShipEntries()

    for drone, enemy in pairs(self.enemies) do
        if not drone or not drone.Parent then
            self.enemies[drone] = nil
        else
            local pos = drone.Position
            local lateralWave = math.sin(os.clock() * enemy.wobble + enemy.slot * 1.7) * 10
            local nextPos = Vector3.new(pos.X + lateralWave * dt, pos.Y, pos.Z - enemy.speed * dt)
            drone.CFrame = CFrame.new(nextPos)

            if enemy.glow and enemy.glow.Parent then
                enemy.glow.CFrame = drone.CFrame * CFrame.new(0, 0, -4.5)
            end

            for player, entry in pairs(ships) do
                if entry.state.phase == "InFlight" then
                    local shipPos = Vector3.new(entry.state.x, entry.state.y, entry.state.z)
                    if distance3(shipPos, nextPos) <= self.config.EnemyCollisionRadius then
                        self.shipService:ApplyExternalDamage(player, self.config.EnemyDamage, 0.65)
                        if enemy.glow and enemy.glow.Parent then
                            enemy.glow:Destroy()
                        end
                        drone:Destroy()
                        self.enemies[drone] = nil
                        break
                    end
                end
            end

            if drone.Parent and drone.Position.Z < (leadZ - self.config.EnemyDespawnBehind) then
                if enemy.glow and enemy.glow.Parent then
                    enemy.glow:Destroy()
                end
                drone:Destroy()
                self.enemies[drone] = nil
            end
        end
    end
end

return EnemyService
