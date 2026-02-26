local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CrashService = {}

local DisasterConfig = require(ReplicatedStorage.Modules.DisasterConfig)

local remotes
local objectiveService

function CrashService:Init(dependencies)
    remotes = dependencies.Remotes
    objectiveService = dependencies.ObjectiveService
end

function CrashService:RunRound(roundPlayers)
    objectiveService:StartRound(roundPlayers)

    remotes.RoundState:FireAllClients("RoundStarted", {
        Mode = "CrashSurvival",
        Duration = DisasterConfig.RoundDuration,
    })

    local elapsed = 0
    for _, event in ipairs(DisasterConfig.Events) do
        remotes.RoundState:FireAllClients("DisasterEvent", {
            Name = event.Name,
            Duration = event.Duration,
        })
        task.wait(event.Duration)
        elapsed += event.Duration

        if objectiveService:IsComplete() then
            break
        end
    end

    if not objectiveService:IsComplete() and elapsed < DisasterConfig.RoundDuration then
        task.wait(DisasterConfig.RoundDuration - elapsed)
    end

    local survivedLookup = {}
    for _, player in ipairs(roundPlayers) do
        survivedLookup[player] = objectiveService:IsComplete()
    end

    objectiveService:EndRound()

    return survivedLookup
end

return CrashService
