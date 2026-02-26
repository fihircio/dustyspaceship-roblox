local Workspace = game:GetService("Workspace")

local WorkspaceSetupService = {}

local CRASH_MAP_NAME = "CrashMap"
local OBJECTIVE_MARKERS_NAME = "ObjectiveMarkers"
local OBJECTIVES_FOLDER_NAME = "Objectives"
local LEGACY_OBJECTIVES_FOLDER_NAME = "CrashObjectives"

local objectivePartDefs = {
    {
        Name = "RepairPanelPart",
        ObjectiveId = "RepairPanel",
        PromptText = "Repair Panel",
        FallbackOffset = Vector3.new(0, 4, 0),
    },
    {
        Name = "FindParachutePart",
        ObjectiveId = "FindParachute",
        PromptText = "Find Parachute",
        FallbackOffset = Vector3.new(10, 4, 0),
    },
    {
        Name = "RescuePassengerPart",
        ObjectiveId = "RescuePassenger",
        PromptText = "Rescue Passenger",
        FallbackOffset = Vector3.new(-10, 4, 0),
    },
}

local function findCrashMapRoot()
    local crashMap = Workspace:FindFirstChild(CRASH_MAP_NAME)
    if crashMap and (crashMap:IsA("Model") or crashMap:IsA("Folder")) then
        return crashMap
    end
    return nil
end

local function getPivotPosition(root)
    if root and root:IsA("Model") then
        return root:GetPivot().Position
    end
    return Vector3.new(0, 0, 0)
end

local function ensureObjectivesFolder(root)
    local parent = root or Workspace
    local name = root and OBJECTIVES_FOLDER_NAME or LEGACY_OBJECTIVES_FOLDER_NAME

    local folder = parent:FindFirstChild(name)
    if folder and folder:IsA("Folder") then
        return folder
    end

    -- If we previously created legacy folder, move it under CrashMap to preserve edits.
    if root then
        local legacyFolder = Workspace:FindFirstChild(LEGACY_OBJECTIVES_FOLDER_NAME)
        if legacyFolder and legacyFolder:IsA("Folder") then
            legacyFolder.Name = OBJECTIVES_FOLDER_NAME
            legacyFolder.Parent = root
            return legacyFolder
        end
    end

    folder = Instance.new("Folder")
    folder.Name = name
    folder.Parent = parent
    return folder
end

local function getMarkerContainer(root)
    if not root then
        return nil
    end
    return root:FindFirstChild(OBJECTIVE_MARKERS_NAME)
end

local function markerPosition(marker)
    if marker:IsA("Attachment") then
        return marker.WorldPosition
    end
    if marker:IsA("BasePart") then
        return marker.Position
    end
    return nil
end

local function findMarkerPosition(markerContainer, def)
    if not markerContainer then
        return nil
    end

    local candidateNames = {
        def.ObjectiveId,
        def.ObjectiveId .. "Marker",
        def.Name,
    }

    for _, markerName in ipairs(candidateNames) do
        local marker = markerContainer:FindFirstChild(markerName, true)
        if marker then
            local pos = markerPosition(marker)
            if pos then
                return pos
            end
        end
    end

    return nil
end

local function ensurePrompt(part, def)
    local prompt = part:FindFirstChildOfClass("ProximityPrompt")
    if not prompt then
        prompt = Instance.new("ProximityPrompt")
        prompt.Parent = part
    end

    prompt.ActionText = def.PromptText
    prompt.ObjectText = def.Name
    prompt.HoldDuration = 0.35
    prompt.MaxActivationDistance = 12
    prompt.RequiresLineOfSight = false

    prompt:SetAttribute("IsCrashObjective", true)
    prompt:SetAttribute("ObjectiveId", def.ObjectiveId)
end

local function ensurePart(folder, def, position)
    local part = folder:FindFirstChild(def.Name)
    if not part then
        part = Instance.new("Part")
        part.Name = def.Name
        part.Parent = folder
    end

    part.Size = Vector3.new(6, 1.5, 6)
    part.Anchored = true
    part.CanCollide = true
    part.Position = position
    part.Color = Color3.fromRGB(70, 110, 160)

    ensurePrompt(part, def)
end

function WorkspaceSetupService:Init()
    local crashRoot = findCrashMapRoot()
    local objectiveFolder = ensureObjectivesFolder(crashRoot)
    local markers = getMarkerContainer(crashRoot)
    local pivot = getPivotPosition(crashRoot)

    for _, def in ipairs(objectivePartDefs) do
        local pos = findMarkerPosition(markers, def) or (pivot + def.FallbackOffset)
        ensurePart(objectiveFolder, def, pos)
    end
end

return WorkspaceSetupService
