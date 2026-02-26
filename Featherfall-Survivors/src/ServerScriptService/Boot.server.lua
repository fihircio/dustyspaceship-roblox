local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
if not remotesFolder then
    remotesFolder = Instance.new("Folder")
    remotesFolder.Name = "Remotes"
    remotesFolder.Parent = ReplicatedStorage
end

local function ensureRemoteEvent(name)
    local remote = remotesFolder:FindFirstChild(name)
    if remote then
        return remote
    end

    remote = Instance.new("RemoteEvent")
    remote.Name = name
    remote.Parent = remotesFolder
    return remote
end

local remotes = {
    RequestQueueMode = ensureRemoteEvent("RequestQueueMode"),
    RoundState = ensureRemoteEvent("RoundState"),
    InteractObjective = ensureRemoteEvent("InteractObjective"),
    ProfileState = ensureRemoteEvent("ProfileState"),
}

local servicesFolder = script.Parent.Services

local ProfileManager = require(servicesFolder.ProfileManager)
local RewardService = require(servicesFolder.RewardService)
local ObjectiveService = require(servicesFolder.ObjectiveService)
local ObjectivePromptService = require(servicesFolder.ObjectivePromptService)
local WorkspaceSetupService = require(servicesFolder.WorkspaceSetupService)
local CrashService = require(servicesFolder.CrashService)
local RoundService = require(servicesFolder.RoundService)

ProfileManager:Init({
    Remotes = remotes,
})
RewardService:Init({
    ProfileManager = ProfileManager,
})
ObjectiveService:Init({
    Remotes = remotes,
})
ObjectivePromptService:Init({
    ObjectiveService = ObjectiveService,
})
WorkspaceSetupService:Init()
CrashService:Init({
    Remotes = remotes,
    ObjectiveService = ObjectiveService,
})
RoundService:Init({
    Remotes = remotes,
    CrashService = CrashService,
    RewardService = RewardService,
})
