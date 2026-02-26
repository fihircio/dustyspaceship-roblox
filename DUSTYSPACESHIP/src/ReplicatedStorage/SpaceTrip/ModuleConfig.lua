local ModuleConfig = {
    Engines = {
        {
            Id = "IonDrive",
            SpeedMult = 1.00,
            TopSpeedMult = 1.00,
            AccelMult = 1.00,
            HandlingMult = 1.00,
            FuelUseMult = 1.00,
        },
        {
            Id = "FusionCore",
            SpeedMult = 1.12,
            TopSpeedMult = 1.18,
            AccelMult = 1.15,
            HandlingMult = 0.95,
            FuelUseMult = 1.18,
        },
        {
            Id = "PulseRunner",
            SpeedMult = 0.94,
            TopSpeedMult = 1.05,
            AccelMult = 1.35,
            HandlingMult = 1.15,
            FuelUseMult = 0.92,
        },
    },
    Hulls = {
        {
            Id = "ScoutHull",
            HullMult = 0.85,
            HandlingMult = 1.16,
            DamageTakenMult = 1.12,
        },
        {
            Id = "FreighterHull",
            HullMult = 1.30,
            HandlingMult = 0.88,
            DamageTakenMult = 0.92,
        },
        {
            Id = "BalancedHull",
            HullMult = 1.00,
            HandlingMult = 1.00,
            DamageTakenMult = 1.00,
        },
    },
    Shields = {
        {
            Id = "StaticShield",
            CapacityMult = 1.00,
            RegenMult = 1.00,
        },
        {
            Id = "RegenShield",
            CapacityMult = 0.80,
            RegenMult = 1.65,
        },
        {
            Id = "FortressShield",
            CapacityMult = 1.45,
            RegenMult = 0.70,
        },
    },
    Cargo = {
        {
            Id = "LightCargo",
            FuelCapacityMult = 0.92,
            SpeedMult = 1.12,
            FuelUseMult = 0.95,
        },
        {
            Id = "SalvageCargo",
            FuelCapacityMult = 1.20,
            SpeedMult = 0.87,
            FuelUseMult = 1.10,
        },
        {
            Id = "UtilityCargo",
            FuelCapacityMult = 1.00,
            SpeedMult = 1.00,
            FuelUseMult = 1.00,
        },
    },
}

return ModuleConfig
