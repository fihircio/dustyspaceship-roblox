local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RewardService = {}

local RewardTables = require(ReplicatedStorage.Modules.RewardTables)

local profileManager

function RewardService:Init(dependencies)
    profileManager = dependencies.ProfileManager
end

function RewardService:GrantCrashRewards(players, survivedLookup)
    for _, player in ipairs(players) do
        local base = RewardTables.CrashSurvival.Participation
        local reward = {
            Coins = base.Coins,
            XP = base.XP,
        }

        if survivedLookup[player] then
            reward.Coins += RewardTables.CrashSurvival.Survived.Coins
            reward.XP += RewardTables.CrashSurvival.Survived.XP
        end

        profileManager:AdjustCoins(player, reward.Coins)
        profileManager:AddXP(player, reward.XP)
    end
end

return RewardService
