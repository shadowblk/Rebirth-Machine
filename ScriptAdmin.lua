local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local LocalData = require(ReplicatedStorage.Client.Framework.Services.LocalData)
local AdminRebirthMachineUtil = require(ReplicatedStorage.Shared.Utils.AdminRebirthMachineUtil)
local PetsData = require(ReplicatedStorage.Shared.Data.Pets)
local TimeUtil = require(ReplicatedStorage.Shared.Framework.Utilities.Math.Time)
local Remote = require(ReplicatedStorage.Shared.Framework.Network.Remote)

local AUTO_REBIRTH_ENABLED = true
local CHECK_INTERVAL = 5

-- ===== CONFIG =====
-- Add as many pet names as you want (exact PetsData keys, case-sensitive)
local TARGET_PET_NAMES = {
    ["The Darkenedlord"] = true
    -- add / remove freely
}

-- Variant bitflag to require. Options:
--   AdminRebirthMachineUtil.Variant.Shiny
--   AdminRebirthMachineUtil.Variant.Mythic
--   bit32.bor(AdminRebirthMachineUtil.Variant.Shiny, AdminRebirthMachineUtil.Variant.Mythic) -- Shiny Mythic
--   nil = accept ANY variant (still grouped so all inputs share the same variant)
local TARGET_VARIANT = AdminRebirthMachineUtil.Variant.Normal
-- ==================

task.spawn(function()
    while AUTO_REBIRTH_ENABLED do
        task.wait(CHECK_INTERVAL)
        local playerData = LocalData:Get()
        if not playerData or not playerData.Pets or not playerData.Teams or not playerData.TeamEquipped then
            continue
        end
        if TimeUtil.now() < playerData.NextAdminRebirthMachineUse then
            continue
        end

        local equippedPetIds = {}
        local activeTeamIndex = playerData.TeamEquipped
        if activeTeamIndex and playerData.Teams[activeTeamIndex] and playerData.Teams[activeTeamIndex].Pets then
            for _, petId in ipairs(playerData.Teams[activeTeamIndex].Pets) do
                equippedPetIds[petId] = true
            end
        end

        local eligible = {}
        for _, petData in ipairs(playerData.Pets) do
            if equippedPetIds[petData.Id] or petData.Locked then continue end
            if petData.XL == true then continue end

            -- multi-name check
            if not TARGET_PET_NAMES[petData.Name] then continue end

            local petInfo = PetsData[petData.Name]
            if not petInfo then continue end
            if petInfo.Rarity ~= "Secret" then continue end
            if petInfo.Infinity or petInfo.Celestial or petInfo.Void then continue end
            if not petInfo.AdminAbuse then continue end

            local variant = AdminRebirthMachineUtil:GetPetVariant(petData)
            if TARGET_VARIANT ~= nil and variant ~= TARGET_VARIANT then continue end

            table.insert(eligible, { Id = petData.Id, Variant = variant })
        end

        -- All 4 inputs MUST share the same exact variant, so group by variant
        local byVariant = {}
        for _, entry in ipairs(eligible) do
            byVariant[entry.Variant] = byVariant[entry.Variant] or {}
            table.insert(byVariant[entry.Variant], entry.Id)
        end

        local required = AdminRebirthMachineUtil.NUM_SECRETS_REQUIRED
        local petIdsToSend = nil
        for _, idList in pairs(byVariant) do
            if #idList >= required then
                petIdsToSend = {}
                for i = 1, required do
                    table.insert(petIdsToSend, idList[i])
                end
                break
            end
        end

        if petIdsToSend then
            Remote:InvokeServer("UseAdminRebirthMachine", petIdsToSend)
            task.wait(2)
        end
    end
end)