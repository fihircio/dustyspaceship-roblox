local ProximityPromptService = game:GetService("ProximityPromptService")

local ObjectivePromptService = {}

local objectiveService

function ObjectivePromptService:Init(dependencies)
    objectiveService = dependencies.ObjectiveService

    ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
        if not prompt:GetAttribute("IsCrashObjective") then
            return
        end

        local objectiveId = prompt:GetAttribute("ObjectiveId")
        objectiveService:TrySubmit(player, objectiveId)
    end)
end

return ObjectivePromptService
