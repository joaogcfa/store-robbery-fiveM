maskOn = false

local maskObject = nil
local maskBusy = false

local function PlayMaskAnim(dict, anim)
    if IsPedInAnyVehicle(PlayerPedId(), false) then
        return
    end

    RequestAnimDict(dict)
    local attempts = 0
    while not HasAnimDictLoaded(dict) do
        Wait(10)
        attempts = attempts + 1
        if attempts > 100 then
            print("mask anim failed to load", dict)
            return
        end
    end

    TaskPlayAnim(PlayerPedId(), dict, anim, 8.0, -8.0, 800, 48, 0.0, false, false, false)
    Wait(800)
    RemoveAnimDict(dict)
end

local function RemoveMask()
    if maskObject and DoesEntityExist(maskObject) then
        DeleteEntity(maskObject)
    end
    maskObject = nil
    maskOn = false
    print("mask off")
end

local function PutMask()
    local model = GetHashKey(Config.mask.model)
    if not IsModelInCdimage(model) then
        print("mask model not found", Config.mask.model)
        return
    end

    RequestModel(model)
    local attempts = 0
    while not HasModelLoaded(model) do
        Wait(10)
        attempts = attempts + 1
        if attempts > 300 then
            print("mask model failed to load", Config.mask.model)
            return
        end
    end

    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    maskObject = CreateObject(model, coords.x, coords.y, coords.z, true, true, false)
    SetEntityCollision(maskObject, false, false)
    AttachEntityToEntity(maskObject, ped, GetPedBoneIndex(ped, 31086), Config.mask.x, Config.mask.y, Config.mask.z,
        Config.mask.rx, Config.mask.ry, Config.mask.rz, true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(model)
    maskOn = true
    print("mask on", maskObject)
end

RegisterCommand('skimask', function()
    if maskBusy or IsEntityDead(PlayerPedId()) then
        return
    end
    maskBusy = true

    if maskObject then
        PlayMaskAnim("missfbi4", "takeoff_mask")
        RemoveMask()
    else
        PlayMaskAnim("mp_masks@on_foot", "put_on_mask")
        PutMask()
    end

    maskBusy = false
end, false)

RegisterKeyMapping('skimask', 'Put ski mask on and off', 'keyboard', 'K')

AddEventHandler("playerSpawned", function()
    if maskObject then
        RemoveMask()
    end
end)

AddEventHandler("onResourceStop", function(resourceName)
    if resourceName == GetCurrentResourceName() and maskObject then
        RemoveMask()
    end
end)
