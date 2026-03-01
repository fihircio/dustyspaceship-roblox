local Config = {
    Seed = 42713,

    -- Space lane generation.
    SegmentLength = 320,
    SegmentsAhead = 10,
    SegmentsBehind = 3,
    LaneHalfWidth = 140,
    TrackY = 80,

    -- Dock/start flow.
    DockZ = -30,
    RequiredDockItems = {
        "PowerCell",
        "NavCore",
        "FuelCanister",
    },
    DockItemCopiesPerType = 4,
    DockItemRadiusMin = 14,
    DockItemRadiusStep = 6,

    -- Ship movement baseline.
    BaseSpeed = 90,
    MaxSpeed = 240,
    Acceleration = 55,
    BrakeDeceleration = 110,
    NaturalDeceleration = 15,
    LateralSpeed = 130,
    VerticalSpeed = 85,
    MinFlightY = 45,
    MaxFlightY = 260,

    -- Survival loop.
    MaxHull = 100,
    MaxFuel = 100,
    MaxShield = 60,
    BaseShieldRegen = 4,
    FuelDrainPerSecondAtBaseSpeed = 1.35,
    AsteroidDamageBase = 14,
    AsteroidDamageScale = 0.45,
    MineDamageMultiplier = 1.6,
    CollisionRadius = 7,
    CollisionHitCooldown = 0.45,
    RepairKitRestore = 26,
    FuelCellRestore = 34,
    CriticalFuelThreshold = 25,
    CriticalHullThreshold = 25,
    CheckpointInterval = 1200,

    -- Segment visuals + gameplay objects.
    AsteroidsMin = 5,
    AsteroidsMax = 10,
    InLaneAsteroidChance = 0.55,
    StarsPerSegment = 24,
    FuelCellsMin = 1,
    FuelCellsMax = 3,
    RepairKitsMin = 0,
    RepairKitsMax = 2,

    -- Event director cadence.
    EventRollEveryDistance = 900,
    EventDurationMin = 700,
    EventDurationMax = 1400,

    -- Enemy challenge.
    EnemyWaveDistance = 950,
    EnemyPerWaveMin = 2,
    EnemyPerWaveMax = 4,
    EnemySpeedMin = 38,
    EnemySpeedMax = 62,
    EnemyDamage = 12,
    EnemyCollisionRadius = 8,
    EnemyDespawnBehind = 220,

    -- Base station support loop.
    BaseStationFuelThreshold = 0.30,
    BaseStationRearmsAtFuelPercent = 0.60,
    BaseStationSpawnAhead = 360,
    BaseStationApproachDistance = 160,
    BaseStationDespawnBehind = 190,
    BaseStationCleanupBehind = 120,
    BaseStationSupplyTypes = {
        "FuelPod",
        "HullPatch",
        "ShieldRelay",
    },
    BaseStationFuelRestorePercent = 0.75,
    BaseStationHullRestorePercent = 0.60,
    BaseStationShieldRestorePercent = 0.90,
    BaseStationCombatStartDistance = 260,
    BaseStationEnemyWaveInterval = 3.8,
    BaseStationEnemyWaveMin = 2,
    BaseStationEnemyWaveMax = 4,
    BaseStationEnemySpawnRadius = 120,
    BaseStationEnemySpeed = 56,
    BaseStationEnemyHitRadius = 10,
    BaseStationEnemyDamage = 11,
    BaseStationEnemyHull = 2,
    BaseStationEnemyDespawnBehind = 180,
    BaseStationTurretCount = 2,
    BaseStationTurretRange = 180,
    BaseStationTurretFireInterval = 0.42,
    BaseStationTurretDamage = 1,
}

return Config
