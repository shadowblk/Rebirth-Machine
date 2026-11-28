local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local LocalData = require(ReplicatedStorage.Client.Framework.Services.LocalData)
local RebirthMachineUtil = require(ReplicatedStorage.Shared.Utils.RebirthMachineUtil)
local PetsData = require(ReplicatedStorage.Shared.Data.Pets)
local TimeUtil = require(ReplicatedStorage.Shared.Framework.Utilities.Math.Time)
local Remote = require(ReplicatedStorage.Shared.Framework.Network.Remote)

local AUTO_REBIRTH_ENABLED = true
local CHECK_INTERVAL = 5

-- ===== CONFIG =====
-- Which machine to feed into. Options: "RebirthMachine", "CrystalAltar", "SkyAltar", "WinterAltar"
local MACHINE_NAME = "RebirthMachine"

-- Allowed pet names (exact PetsData keys). Pet passes if its name is any key here.
local TARGET_PET_NAMES = {
    ["The Overlord"]     = true
    -- add more names here as needed
}

-- Variant bitflag required. nil = accept ANY variant (still grouped so all inputs share one variant).
-- Options:
--   RebirthMachineUtil.Variant.Shiny
--   RebirthMachineUtil.Variant.Mythic
--   bit32.bor(RebirthMachineUtil.Variant.Shiny, RebirthMachineUtil.Variant.Mythic) -- Shiny Mythic
local TARGET_VARIANT = RebirthMachineUtil.Variant.Normal
-- ==================

task.spawn(function()
    while AUTO_REBIRTH_ENABLED do
        task.wait(CHECK_INTERVAL)

        local playerData = LocalData:Get()
        if not playerData or not playerData.Pets or not playerData.Teams or not playerData.TeamEquipped then
            continue
        end

        -- Per-machine cooldown
        local machine = RebirthMachineUtil:GetMachine(MACHINE_NAME)
        if not machine or not machine.Enabled then
            continue
        end
        local cooldownKey = machine.CooldownKey
        if cooldownKey and playerData[cooldownKey] and TimeUtil.now() < playerData[cooldownKey] then
            continue
        end

        -- Build equipped set
        local equippedPetIds = {}
        local activeTeamIndex = playerData.TeamEquipped
        if activeTeamIndex and playerData.Teams[activeTeamIndex] and playerData.Teams[activeTeamIndex].Pets then
            for _, petId in ipairs(playerData.Teams[activeTeamIndex].Pets) do
                equippedPetIds[petId] = true
            end
        end

        -- Collect eligible pets grouped by variant
        local byVariant = {}
        for _, petData in ipairs(playerData.Pets) do
            if equippedPetIds[petData.Id] or petData.Locked then continue end
            if petData.XL == true then continue end
            if TARGET_PET_NAMES and not TARGET_PET_NAMES[petData.Name] then continue end

            local petInfo = PetsData[petData.Name]
            if not petInfo then continue end

            -- Use the game's own eligibility check (handles AdminAbuse/Celestial/Void/ManualPets per machine)
            if not RebirthMachineUtil:IsPetEligible(MACHINE_NAME, petData) then continue end

            local variant = RebirthMachineUtil:GetPetVariant(petData)
            if TARGET_VARIANT ~= nil and variant ~= TARGET_VARIANT then continue end

            byVariant[variant] = byVariant[variant] or {}
            table.insert(byVariant[variant], petData.Id)
        end

        -- Need NumPetsRequired of the SAME variant
        local required = machine.NumPetsRequired
            or RebirthMachineUtil:GetMaximumPetsRequired(MACHINE_NAME)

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
            Remote:InvokeServer("UseRebirthMachine", MACHINE_NAME, petIdsToSend)
            task.wait(2)
        end
    end
end)