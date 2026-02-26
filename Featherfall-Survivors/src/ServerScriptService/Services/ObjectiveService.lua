local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ObjectiveService = {}

local DisasterConfig = require(ReplicatedStorage.Modules.DisasterConfig)

local remotes

local activeState = nil

local function buildLookup(roundPlayers)
    local lookup = {}
    for _, player in ipairs(roundPlayers) do
        lookup[player] = true
    end
    return lookup
end

local function buildObjectiveState()
    local objectiveState = {}
    local objectiveTargets = {}
    for _, objective in ipairs(DisasterConfig.Objectives) do
        objectiveState[objective.Id] = 0
        objectiveTargets[objective.Id] = objective.Needed
    end
    return objectiveState, objectiveTargets
end

local function isAllDone(objectiveState, objectiveTargets)
    for objectiveId, target in pairs(objectiveTargets) do
        if (objectiveState[objectiveId] or 0) < target then
            return false
        end
    end
    return true
end

function ObjectiveService:TrySubmit(player, objectiveId)
    if not activeState then
        return false
    end
    if type(objectiveId) ~= "string" then
        return false
    end
    if not activeState.RoundPlayers[player] then
        return false
    end
    if not activeState.ObjectiveTargets[objectiveId] then
        return false
    end

    local current = activeState.ObjectiveState[objectiveId]
    local target = activeState.ObjectiveTargets[objectiveId]
    if current >= target then
        return false
    end

    activeState.ObjectiveState[objectiveId] = current + 1

    remotes.RoundState:FireAllClients("ObjectiveProgress", {
        ObjectiveId = objectiveId,
        Current = activeState.ObjectiveState[objectiveId],
        Needed = target,
    })

    return true
end

function ObjectiveService:Init(dependencies)
    remotes = dependencies.Remotes

    remotes.InteractObjective.OnServerEvent:Connect(function(player, objectiveId)
        self:TrySubmit(player, objectiveId)
    end)
end

function ObjectiveService:StartRound(roundPlayers)
    local objectiveState, objectiveTargets = buildObjectiveState()

    activeState = {
        ObjectiveState = objectiveState,
        ObjectiveTargets = objectiveTargets,
        RoundPlayers = buildLookup(roundPlayers),
    }

    remotes.RoundState:FireAllClients("ObjectivesAssigned", {
        Objectives = DisasterConfig.Objectives,
    })

    return objectiveState, objectiveTargets
end

function ObjectiveService:IsComplete()
    if not activeState then
        return false
    end
    return isAllDone(activeState.ObjectiveState, activeState.ObjectiveTargets)
end

function ObjectiveService:GetState()
    if not activeState then
        return nil
    end
    return activeState.ObjectiveState, activeState.ObjectiveTargets
end

function ObjectiveService:EndRound()
    activeState = nil
end

return ObjectiveService
