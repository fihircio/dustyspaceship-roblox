local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local ProfileManager = {}

local PROFILE_STORE = DataStoreService:GetDataStore("FeatherfallProfile_v1")

local DEFAULT_PROFILE = {
    Level = 1,
    XP = 0,
    Coins = 100,
    Pets = { "SparrowScout" },
    EquippedPet = "SparrowScout",
    Gear = {},
    Cosmetics = {},
    NestItems = {},
}

local profiles = {}
local remotes

local function deepCopy(tbl)
    local copy = {}
    for key, value in pairs(tbl) do
        if type(value) == "table" then
            copy[key] = deepCopy(value)
        else
            copy[key] = value
        end
    end
    return copy
end

local function sanitizeProfile(data)
    local result = deepCopy(DEFAULT_PROFILE)
    if type(data) ~= "table" then
        return result
    end

    for key, value in pairs(result) do
        if data[key] ~= nil and type(data[key]) == type(value) then
            result[key] = data[key]
        end
    end

    return result
end

local function saveProfile(userId, profile)
    local ok, err = pcall(function()
        PROFILE_STORE:SetAsync(tostring(userId), profile)
    end)
    if not ok then
        warn("[ProfileManager] Save failed for", userId, err)
    end
end

function ProfileManager:GetProfile(player)
    return profiles[player]
end

function ProfileManager:SyncProfile(player)
    if not remotes then
        return
    end

    local profile = profiles[player]
    if not profile then
        return
    end

    remotes.ProfileState:FireClient(player, {
        Level = profile.Level,
        XP = profile.XP,
        Coins = profile.Coins,
        EquippedPet = profile.EquippedPet,
    })
end

function ProfileManager:AdjustCoins(player, delta)
    local profile = profiles[player]
    if not profile then
        return
    end
    profile.Coins = math.max(0, profile.Coins + delta)
    self:SyncProfile(player)
end

function ProfileManager:AddXP(player, amount)
    local profile = profiles[player]
    if not profile then
        return
    end

    profile.XP += amount
    while profile.XP >= 100 do
        profile.XP -= 100
        profile.Level += 1
    end
    self:SyncProfile(player)
end

function ProfileManager:Init(dependencies)
    remotes = dependencies.Remotes

    Players.PlayerAdded:Connect(function(player)
        local ok, data = pcall(function()
            return PROFILE_STORE:GetAsync(tostring(player.UserId))
        end)

        if ok then
            profiles[player] = sanitizeProfile(data)
        else
            warn("[ProfileManager] Load failed for", player.UserId, data)
            profiles[player] = deepCopy(DEFAULT_PROFILE)
        end

        self:SyncProfile(player)
    end)

    Players.PlayerRemoving:Connect(function(player)
        local profile = profiles[player]
        if profile then
            saveProfile(player.UserId, profile)
            profiles[player] = nil
        end
    end)

    game:BindToClose(function()
        for player, profile in pairs(profiles) do
            saveProfile(player.UserId, profile)
        end
    end)

    for _, player in ipairs(Players:GetPlayers()) do
        local ok, data = pcall(function()
            return PROFILE_STORE:GetAsync(tostring(player.UserId))
        end)
        profiles[player] = ok and sanitizeProfile(data) or deepCopy(DEFAULT_PROFILE)
        self:SyncProfile(player)
    end
end

return ProfileManager
