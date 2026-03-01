local Workspace = game:GetService("Workspace")

local EnemyService = {}
EnemyService.__index = EnemyService

local MAX_WEAPON_TIER = 3

local ENEMY_ARCHETYPES = {
    Drone = {
        id = "Drone",
        cost = 1,
        size = Vector3.new(6, 3, 8),
        color = Color3.fromRGB(190, 86, 86),
        glowColor = Color3.fromRGB(255, 110, 110),
        speedMul = 1,
    },
    Shooter = {
        id = "Shooter",
        cost = 2,
        size = Vector3.new(7, 3.5, 8),
        color = Color3.fromRGB(155, 114, 224),
        glowColor = Color3.fromRGB(255, 190, 120),
        speedMul = 0.82,
    },
}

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

local function cfg(config, key, fallback)
    local value = config[key]
    if value == nil then
        return fallback
    end
    return value
end

function EnemyService.new(config, shipService)
    local self = setmetatable({}, EnemyService)

    self.config = config
    self.shipService = shipService
    self.waveIndex = 0
    self.lastWaveAt = config.DockZ
    self.lastWeaponCoreAt = config.DockZ
    self.enemies = {}
    self.enemyProjectiles = {}
    self.playerProjectiles = {}
    self.weaponCores = {}

    local folder = Workspace:FindFirstChild("SpaceEnemies")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "SpaceEnemies"
        folder.Parent = Workspace
    end
    self.folder = folder

    return self
end

function EnemyService:_difficultyAtZ(leadZ)
    local progressed = math.max(0, leadZ - self.config.DockZ)
    local maxDistance = cfg(self.config, "EnemyDifficultyDistanceMax", 12000)
    return math.clamp(progressed / math.max(1, maxDistance), 0, 1)
end

function EnemyService:_activeEnemyCost()
    local cost = 0
    for _, enemy in pairs(self.enemies) do
        cost += enemy.cost or 1
    end
    return cost
end

function EnemyService:_destroyEnemy(drone, enemy)
    if enemy and enemy.glow and enemy.glow.Parent then
        enemy.glow:Destroy()
    end
    if drone and drone.Parent then
        drone:Destroy()
    end
    self.enemies[drone] = nil
end

function EnemyService:_pickArchetype(budget, difficulty, roll)
    local unlockDiff = cfg(self.config, "EnemyShooterUnlockDifficulty", 0.25)
    local chanceBase = cfg(self.config, "EnemyShooterChanceBase", 0.18)
    local chanceMax = cfg(self.config, "EnemyShooterChanceMax", 0.62)
    local shooterChance = chanceBase + (chanceMax - chanceBase) * difficulty

    if budget >= ENEMY_ARCHETYPES.Shooter.cost and difficulty >= unlockDiff and roll <= shooterChance then
        return ENEMY_ARCHETYPES.Shooter
    end
    return ENEMY_ARCHETYPES.Drone
end

function EnemyService:_spawnEnemy(leadZ, slot, budget, archetype, difficulty)
    self.waveIndex += 1

    local z = leadZ + randomRange(
        self.config.Seed,
        self.waveIndex,
        11 + slot,
        cfg(self.config, "EnemySpawnAheadMin", 180),
        cfg(self.config, "EnemySpawnAheadMax", 320)
    )
    local x = randomRange(
        self.config.Seed,
        self.waveIndex,
        21 + slot,
        -self.config.LaneHalfWidth + 15,
        self.config.LaneHalfWidth - 15
    )
    local y = randomRange(
        self.config.Seed,
        self.waveIndex,
        31 + slot,
        self.config.TrackY + cfg(self.config, "EnemySpawnYOffsetMin", 10),
        self.config.TrackY + cfg(self.config, "EnemySpawnYOffsetMax", 95)
    )

    local drone = Instance.new("Part")
    drone.Name = string.format("%s_%d", archetype.id, self.waveIndex)
    drone.Size = archetype.size
    drone.Anchored = true
    drone.CanCollide = false
    drone.Material = Enum.Material.Metal
    drone.Color = archetype.color
    drone.CFrame = CFrame.new(x, y, z)
    drone.Parent = self.folder

    local glow = Instance.new("Part")
    glow.Name = "Glow"
    glow.Size = Vector3.new(2, 2, 2)
    glow.Shape = Enum.PartType.Ball
    glow.Material = Enum.Material.Neon
    glow.Color = archetype.glowColor
    glow.Anchored = true
    glow.CanCollide = false
    glow.CFrame = drone.CFrame * CFrame.new(0, 0, -4.5)
    glow.Parent = self.folder

    local speedDifficultyScale = cfg(self.config, "EnemySpeedDifficultyScaleMax", 0.30)
    local baseSpeed = randomRange(self.config.Seed, self.waveIndex, 41 + slot, self.config.EnemySpeedMin, self.config.EnemySpeedMax)
    local speed = baseSpeed * archetype.speedMul * (1 + speedDifficultyScale * difficulty)

    local wobbleAmpBase = cfg(self.config, "EnemyLateralWaveAmplitudeBase", 10)
    local wobbleAmpMax = cfg(self.config, "EnemyLateralWaveAmplitudeMax", 18)
    local wobbleAmplitude = wobbleAmpBase + (wobbleAmpMax - wobbleAmpBase) * difficulty

    local damageScale = 1 + cfg(self.config, "EnemyDamageDifficultyScaleMax", 0.25) * difficulty
    local collisionDamage = self.config.EnemyDamage * damageScale

    local health
    local fireCooldown
    local projectileSpeed
    local projectileDamage
    local fireRange

    if archetype.id == "Shooter" then
        health = cfg(self.config, "EnemyShooterHealth", 55)
        local baseCooldown = cfg(self.config, "EnemyShooterFireCooldown", 1.25)
        local cooldownScale = cfg(self.config, "EnemyShooterFireCooldownScaleMax", 0.20)
        local cooldownMin = cfg(self.config, "EnemyShooterFireCooldownMin", 0.75)
        fireCooldown = math.max(cooldownMin, baseCooldown * (1 - cooldownScale * difficulty))

        local projectileBase = cfg(self.config, "EnemyProjectileSpeed", 165)
        local projectileSpeedScale = cfg(self.config, "EnemyProjectileSpeedDifficultyScaleMax", 0.15)
        projectileSpeed = projectileBase * (1 + projectileSpeedScale * difficulty)

        local projectileDamageBase = cfg(self.config, "EnemyProjectileDamage", 9)
        local projectileDamageScale = cfg(self.config, "EnemyProjectileDamageDifficultyScaleMax", 0.20)
        projectileDamage = projectileDamageBase * (1 + projectileDamageScale * difficulty)
        fireRange = cfg(self.config, "EnemyShooterFireRange", 185)
    else
        health = cfg(self.config, "EnemyDroneHealth", 40)
    end

    local enemy = {
        drone = drone,
        glow = glow,
        speed = speed,
        wobble = randomRange(self.config.Seed, self.waveIndex, 51 + slot, 0.5, 1.9),
        wobbleAmplitude = wobbleAmplitude,
        slot = slot,
        cost = archetype.cost,
        health = health,
        collisionDamage = collisionDamage,
        fireCooldown = fireCooldown,
        projectileSpeed = projectileSpeed,
        projectileDamage = projectileDamage,
        fireRange = fireRange,
        nextFireAt = os.clock() + randomRange(self.config.Seed, self.waveIndex, 61 + slot, 0.4, 1.5),
    }

    self.enemies[drone] = enemy
    return budget - archetype.cost
end

function EnemyService:_spawnWave(leadZ, difficulty)
    local currentCost = self:_activeEnemyCost()
    local budgetMin = cfg(self.config, "EnemyThreatBudgetMin", 2)
    local budgetMax = cfg(self.config, "EnemyThreatBudgetMax", 8)
    local budgetRange = budgetMax - budgetMin
    local randomRangeMax = cfg(self.config, "EnemyThreatBudgetRandomRange", 2.9)

    local budget = math.floor(budgetMin + budgetRange * difficulty + randomRange(self.config.Seed, self.waveIndex + 1, 101, 0, randomRangeMax))
    budget = math.clamp(budget, budgetMin, budgetMax)

    if currentCost >= (budgetMax - 1) then
        self.lastWaveAt = leadZ
        return
    end

    local slot = 1
    while budget > 0 and slot <= 9 do
        local roll = randomRange(self.config.Seed, self.waveIndex + slot, 111 + slot, 0, 1)
        local archetype = self:_pickArchetype(budget, difficulty, roll)
        budget = self:_spawnEnemy(leadZ, slot, budget, archetype, difficulty)
        slot += 1
    end

    self.lastWaveAt = leadZ
end

function EnemyService:_spawnEnemyProjectile(enemy, shipPos)
    local origin = enemy.drone.Position + Vector3.new(0, 0, -5)
    local direction = shipPos - origin
    local directionUnit = direction.Magnitude > 0.01 and direction.Unit or Vector3.new(0, 0, -1)

    local bolt = Instance.new("Part")
    bolt.Name = "EnemyBolt"
    bolt.Shape = Enum.PartType.Ball
    bolt.Size = Vector3.new(1.6, 1.6, 1.6)
    bolt.Anchored = true
    bolt.CanCollide = false
    bolt.Material = Enum.Material.Neon
    bolt.Color = Color3.fromRGB(255, 108, 108)
    bolt.CFrame = CFrame.new(origin)
    bolt.Parent = self.folder

    self.enemyProjectiles[bolt] = {
        velocity = directionUnit * (enemy.projectileSpeed or cfg(self.config, "EnemyProjectileSpeed", 165)),
        damage = enemy.projectileDamage or cfg(self.config, "EnemyProjectileDamage", 9),
        radius = cfg(self.config, "EnemyProjectileRadius", 3.8),
        expiresAt = os.clock() + cfg(self.config, "EnemyProjectileLifetime", 5),
    }
end

function EnemyService:_spawnPlayerProjectile(entry, xOffset)
    local tier = math.clamp(entry.state.weaponTier or 0, 1, MAX_WEAPON_TIER)
    local shipPos = Vector3.new(entry.state.x + xOffset, entry.state.y, entry.state.z)
    local origin = shipPos + Vector3.new(0, 0, 9)

    local bolt = Instance.new("Part")
    bolt.Name = "PlayerBolt"
    bolt.Shape = Enum.PartType.Ball
    bolt.Size = Vector3.new(1.2, 1.2, 1.2)
    bolt.Anchored = true
    bolt.CanCollide = false
    bolt.Material = Enum.Material.Neon
    bolt.Color = Color3.fromRGB(112, 233, 255)
    bolt.CFrame = CFrame.new(origin)
    bolt.Parent = self.folder

    local speeds = cfg(self.config, "EnemyPlayerProjectileDamageByTier", { 22, 17, 15 })
    self.playerProjectiles[bolt] = {
        velocity = Vector3.new(0, 0, cfg(self.config, "EnemyPlayerProjectileSpeed", 280)),
        damage = speeds[tier] or speeds[1],
        expiresAt = os.clock() + cfg(self.config, "EnemyPlayerProjectileLifetime", 3.5),
    }
end

function EnemyService:_trySpawnWeaponCore(leadZ, ships, difficulty)
    local baseDistance = cfg(self.config, "EnemyWeaponCoreSpawnDistanceBase", 700)
    local minDistance = cfg(self.config, "EnemyWeaponCoreSpawnDistanceMin", 380)
    local scaleMax = cfg(self.config, "EnemyWeaponCoreSpawnDistanceScaleMax", 0.40)
    local dynamicDistance = math.max(minDistance, baseDistance * (1 - scaleMax * difficulty))

    if leadZ - self.lastWeaponCoreAt < dynamicDistance then
        return
    end

    local shouldSpawn = false
    for _, entry in pairs(ships) do
        if entry.state.phase == "InFlight"
            and entry.state.speed >= cfg(self.config, "EnemyWeaponCoreMinSpeed", 105)
            and (entry.state.weaponTier or 0) < MAX_WEAPON_TIER
        then
            shouldSpawn = true
            break
        end
    end

    if not shouldSpawn then
        return
    end

    self.waveIndex += 1

    local z = leadZ + randomRange(self.config.Seed, self.waveIndex, 401, 160, 280)
    local x = randomRange(
        self.config.Seed,
        self.waveIndex,
        411,
        -self.config.LaneHalfWidth + 20,
        self.config.LaneHalfWidth - 20
    )
    local y = randomRange(self.config.Seed, self.waveIndex, 421, self.config.TrackY + 20, self.config.TrackY + 85)

    local core = Instance.new("Part")
    core.Name = "WeaponCore"
    core.Shape = Enum.PartType.Ball
    core.Size = Vector3.new(3.4, 3.4, 3.4)
    core.Anchored = true
    core.CanCollide = false
    core.Material = Enum.Material.Neon
    core.Color = Color3.fromRGB(255, 210, 120)
    core.CFrame = CFrame.new(x, y, z)
    core.Parent = self.folder

    self.weaponCores[core] = {
        bornAt = os.clock(),
        expiresAt = os.clock() + cfg(self.config, "EnemyWeaponCoreLifetime", 14),
    }

    self.lastWeaponCoreAt = leadZ
end

function EnemyService:_updateWeaponCores(leadZ, ships)
    local now = os.clock()
    for core, data in pairs(self.weaponCores) do
        if (not core.Parent) or now >= data.expiresAt or core.Position.Z < (leadZ - self.config.EnemyDespawnBehind) then
            if core.Parent then
                core:Destroy()
            end
            self.weaponCores[core] = nil
        else
            local bob = math.sin((now - data.bornAt) * 4.5) * 1.2
            core.CFrame = core.CFrame * CFrame.Angles(0, 0.07, 0) + Vector3.new(0, bob * 0.02, 0)

            for player, entry in pairs(ships) do
                if entry.state.phase == "InFlight" and entry.state.speed >= cfg(self.config, "EnemyWeaponCoreMinSpeed", 105) then
                    local shipPos = Vector3.new(entry.state.x, entry.state.y, entry.state.z)
                    if distance3(shipPos, core.Position) <= cfg(self.config, "EnemyWeaponCorePickupRadius", 10) then
                        self.shipService:GrantWeaponCore(player, 1)
                        core:Destroy()
                        self.weaponCores[core] = nil
                        break
                    end
                end
            end
        end
    end
end

function EnemyService:_updateEnemyProjectiles(leadZ, dt, ships)
    local now = os.clock()
    for bolt, data in pairs(self.enemyProjectiles) do
        if (not bolt.Parent) or now >= data.expiresAt then
            if bolt.Parent then
                bolt:Destroy()
            end
            self.enemyProjectiles[bolt] = nil
        else
            local nextPos = bolt.Position + data.velocity * dt
            bolt.CFrame = CFrame.new(nextPos)

            local hit = false
            for player, entry in pairs(ships) do
                if entry.state.phase == "InFlight" then
                    local shipPos = Vector3.new(entry.state.x, entry.state.y, entry.state.z)
                    if distance3(shipPos, nextPos) <= (data.radius or 3.8) then
                        self.shipService:ApplyExternalDamage(player, data.damage, 0.92)
                        hit = true
                        break
                    end
                end
            end

            if hit or bolt.Position.Z < (leadZ - self.config.EnemyDespawnBehind) then
                bolt:Destroy()
                self.enemyProjectiles[bolt] = nil
            end
        end
    end
end

function EnemyService:_updatePlayerProjectiles(leadZ, dt)
    local now = os.clock()
    for bolt, data in pairs(self.playerProjectiles) do
        if (not bolt.Parent) or now >= data.expiresAt then
            if bolt.Parent then
                bolt:Destroy()
            end
            self.playerProjectiles[bolt] = nil
        else
            local nextPos = bolt.Position + data.velocity * dt
            bolt.CFrame = CFrame.new(nextPos)

            local destroyed = false
            for drone, enemy in pairs(self.enemies) do
                if drone.Parent and distance3(nextPos, drone.Position) <= self.config.EnemyCollisionRadius + 1.8 then
                    enemy.health -= data.damage
                    if enemy.health <= 0 then
                        self:_destroyEnemy(drone, enemy)
                    end
                    destroyed = true
                    break
                end
            end

            if destroyed or bolt.Position.Z > (leadZ + cfg(self.config, "EnemyPlayerProjectileMaxAhead", 420)) then
                bolt:Destroy()
                self.playerProjectiles[bolt] = nil
            end
        end
    end
end

function EnemyService:_handlePlayerFiring(ships)
    local now = os.clock()
    local cooldownByTier = cfg(self.config, "EnemyPlayerShotCooldownByTier", { 0.42, 0.25, 0.18 })

    for _, entry in pairs(ships) do
        local state = entry.state
        local input = entry.input
        local tier = state.weaponTier or 0

        if state.phase == "InFlight" and state.piloting and tier > 0 and input.fire == true and now >= (state.nextShotAt or 0) then
            local cooldown = cooldownByTier[tier] or cooldownByTier[1]
            state.nextShotAt = now + cooldown

            if tier == 1 then
                self:_spawnPlayerProjectile(entry, 0)
            elseif tier == 2 then
                self:_spawnPlayerProjectile(entry, -2.2)
                self:_spawnPlayerProjectile(entry, 2.2)
            else
                self:_spawnPlayerProjectile(entry, -2.2)
                self:_spawnPlayerProjectile(entry, 0)
                self:_spawnPlayerProjectile(entry, 2.2)
            end
        end
    end
end

function EnemyService:Update(leadZ, dt)
    if leadZ <= self.config.DockZ then
        return
    end

    local difficulty = self:_difficultyAtZ(leadZ)
    local waveBase = cfg(self.config, "EnemyWaveDistanceBase", 950)
    local waveMin = cfg(self.config, "EnemyWaveDistanceMin", 420)
    local waveReduction = cfg(self.config, "EnemyWaveDistanceReductionMax", 0.45)
    local dynamicWaveDistance = math.max(waveMin, waveBase * (1 - waveReduction * difficulty))

    if leadZ - self.lastWaveAt >= dynamicWaveDistance then
        self:_spawnWave(leadZ, difficulty)
    end

    local ships = self.shipService:GetShipEntries()
    local now = os.clock()

    self:_trySpawnWeaponCore(leadZ, ships, difficulty)
    self:_updateWeaponCores(leadZ, ships)
    self:_handlePlayerFiring(ships)

    for drone, enemy in pairs(self.enemies) do
        if not drone or not drone.Parent then
            self.enemies[drone] = nil
        else
            local pos = drone.Position
            local lateralWave = math.sin(now * enemy.wobble + enemy.slot * 1.7) * (enemy.wobbleAmplitude or 10)
            local nextPos = Vector3.new(pos.X + lateralWave * dt, pos.Y, pos.Z - enemy.speed * dt)
            drone.CFrame = CFrame.new(nextPos)

            if enemy.glow and enemy.glow.Parent then
                enemy.glow.CFrame = drone.CFrame * CFrame.new(0, 0, -4.5)
            end

            for player, entry in pairs(ships) do
                if entry.state.phase == "InFlight" then
                    local shipPos = Vector3.new(entry.state.x, entry.state.y, entry.state.z)
                    if distance3(shipPos, nextPos) <= self.config.EnemyCollisionRadius then
                        self.shipService:ApplyExternalDamage(player, enemy.collisionDamage or self.config.EnemyDamage, 0.65)
                        self:_destroyEnemy(drone, enemy)
                        break
                    end
                end
            end

            if self.enemies[drone] and enemy.fireCooldown and now >= enemy.nextFireAt then
                local bestTargetPos = nil
                local bestDistance = (enemy.fireRange or 185) + 1

                for _, entry in pairs(ships) do
                    if entry.state.phase == "InFlight" then
                        local shipPos = Vector3.new(entry.state.x, entry.state.y, entry.state.z)
                        local d = distance3(shipPos, nextPos)
                        if d <= (enemy.fireRange or 185) and d < bestDistance then
                            bestDistance = d
                            bestTargetPos = shipPos
                        end
                    end
                end

                if bestTargetPos then
                    self:_spawnEnemyProjectile(enemy, bestTargetPos)
                    if enemy.glow and enemy.glow.Parent then
                        enemy.glow.Color = Color3.fromRGB(255, 78, 78)
                    end
                end

                enemy.nextFireAt = now + enemy.fireCooldown + randomRange(self.config.Seed, self.waveIndex, 201 + enemy.slot, 0.05, 0.35)
            elseif enemy.glow and enemy.glow.Parent then
                local blend = 0.65 + math.sin(now * 8 + enemy.slot) * 0.18
                enemy.glow.Transparency = math.clamp(1 - blend, 0.15, 0.65)
            end

            if drone.Parent and drone.Position.Z < (leadZ - self.config.EnemyDespawnBehind) then
                self:_destroyEnemy(drone, enemy)
            end
        end
    end

    self:_updateEnemyProjectiles(leadZ, dt, ships)
    self:_updatePlayerProjectiles(leadZ, dt)
end

return EnemyService
