local DisasterConfig = {
    RoundDuration = 480,
    QueueDuration = 20,
    Events = {
        { Name = "Turbulence", Duration = 35 },
        { Name = "EngineFire", Duration = 45 },
        { Name = "CabinSmoke", Duration = 40 },
        { Name = "EmergencyDescent", Duration = 50 },
    },
    Objectives = {
        { Id = "RepairPanel", Needed = 1 },
        { Id = "FindParachute", Needed = 1 },
        { Id = "RescuePassenger", Needed = 1 },
    },
}

return DisasterConfig
