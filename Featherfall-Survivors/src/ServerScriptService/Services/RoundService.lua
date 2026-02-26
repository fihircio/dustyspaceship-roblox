local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RoundService = {}

local DisasterConfig = require(ReplicatedStorage.Modules.DisasterConfig)

local remotes
local crashService
local rewardService

local queue = {}
local inQueueLookup = {}
local roundActive = false

local function getQueuedPlayers()
    local players = {}
    for player, _ in pairs(inQueueLookup) do
        if player.Parent == Players then
            table.insert(players, player)
        end
    end
    return players
end

local function clearQueue()
    table.clear(queue)
    table.clear(inQueueLookup)
end

local function addToQueue(player)
    if roundActive or inQueueLookup[player] then
        return false
    end
    inQueueLookup[player] = true
    table.insert(queue, player)
    return true
end

local function removeFromQueue(player)
    if not inQueueLookup[player] then
        return
    end

    inQueueLookup[player] = nil
    for i = #queue, 1, -1 do
        if queue[i] == player then
            table.remove(queue, i)
            break
        end
    end
end

function RoundService:TryStartRound()
    if roundActive then
        return
    end

    local queuedPlayers = getQueuedPlayers()
    if #queuedPlayers < 1 then
        return
    end

    roundActive = true
    clearQueue()

    remotes.RoundState:FireAllClients("QueueLocked", {
        Duration = DisasterConfig.QueueDuration,
        Players = #queuedPlayers,
    })

    task.wait(DisasterConfig.QueueDuration)

    local survivedLookup = crashService:RunRound(queuedPlayers)
    rewardService:GrantCrashRewards(queuedPlayers, survivedLookup)

    remotes.RoundState:FireAllClients("RoundEnded", {
        Mode = "CrashSurvival",
        Players = #queuedPlayers,
    })

    roundActive = false
end

function RoundService:Init(dependencies)
    remotes = dependencies.Remotes
    crashService = dependencies.CrashService
    rewardService = dependencies.RewardService

    remotes.RequestQueueMode.OnServerEvent:Connect(function(player, modeName)
        if modeName ~= "CrashSurvival" then
            return
        end

        local added = addToQueue(player)
        if added then
            remotes.RoundState:FireClient(player, "QueueJoined", {
                Mode = modeName,
            })
            task.spawn(function()
                self:TryStartRound()
            end)
        end
    end)

    Players.PlayerRemoving:Connect(function(player)
        removeFromQueue(player)
    end)
end

return RoundService
