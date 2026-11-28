local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local LocalData = require(ReplicatedStorage.Client.Framework.Services.LocalData)
local RebirthMachineUtil = require(ReplicatedStorage.Shared.Utils.RebirthMachineUtil)
local PetsData = require(ReplicatedStorage.Shared.Data.Pets)
local TimeUtil = require(ReplicatedStorage.Shared.Framework.Utilities.Math.Time)
local Remote = require(ReplicatedStorage.Shared.Framework.Network.Remote)

local ENABLED = true
local CHECK_INTERVAL = 5

local MACHINE_NAME = "RebirthMachine" -- or "CrystalAltar" / "SkyAltar" / "WinterAltar"

local TARGET_PET_NAMES = {
    ["D.I.Y Dogcat"]      = true,
    ["The Darkenedlord"]  = true
}

-- nil = any variant, or 0 (Normal) / .Shiny / .Mythic / bit32.bor(...)
local TARGET_VARIANT = RebirthMachineUtil.Variant.Normal

task.spawn(function()
    while ENABLED do
        task.wait(CHECK_INTERVAL)
        local pd = LocalData:Get()
        if not pd or not pd.Pets or not pd.Teams or not pd.TeamEquipped then continue end

        local machine = RebirthMachineUtil:GetMachine(MACHINE_NAME)
        if not machine or not machine.Enabled then continue end
        local ck = machine.CooldownKey
        if ck and pd[ck] and TimeUtil.now() < pd[ck] then continue end

        local equipped = {}
        local ti = pd.TeamEquipped
        if ti and pd.Teams[ti] and pd.Teams[ti].Pets then
            for _, id in ipairs(pd.Teams[ti].Pets) do equipped[id] = true end
        end

        local byVariant = {}
        for _, pet in ipairs(pd.Pets) do
            if equipped[pet.Id] or pet.Locked or pet.XL == true then continue end
            if TARGET_PET_NAMES and not TARGET_PET_NAMES[pet.Name] then continue end
            local info = PetsData[pet.Name]
            if not info then continue end
            if not RebirthMachineUtil:IsPetEligible(MACHINE_NAME, pet) then continue end
            local v = RebirthMachineUtil:GetPetVariant(pet)
            if TARGET_VARIANT ~= nil and v ~= TARGET_VARIANT then continue end
            byVariant[v] = byVariant[v] or {}
            table.insert(byVariant[v], pet.Id)
        end

        local required = machine.NumPetsRequired
            or RebirthMachineUtil:GetMaximumPetsRequired(MACHINE_NAME)

        local send = nil
        for _, list in pairs(byVariant) do
            if #list >= required then
                send = {}
                for i = 1, required do table.insert(send, list[i]) end
                break
            end
        end

        if send then
            Remote:InvokeServer("UseRebirthMachine", MACHINE_NAME, send)
            task.wait(2)
        end
    end
end)