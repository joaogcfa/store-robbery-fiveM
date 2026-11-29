local DEFAULTS = {
    model = 'baller8',
    x = -62.8732, y = -1841.1211, z = 26.6753,
    heading = 317.2530,
    plate = 'GHAYOOR',
    primaryColour = 12,
    secondaryColour = 12,
    windowTint = 1,
    bulletproof = true,
    bulletproofTyres = true,
    blipSprite = 225,
    blipColour = 3,
    sinkLevel = 0.7,
    failDelay = 3000,
}

Config.getaway = Config.getaway or {}
local GA = Config.getaway

for key, value in pairs(DEFAULTS) do
    if GA[key] == nil then
        GA[key] = value
        print(('^3[getaway] Config.getaway.%s missing, using default: %s^7'):format(key, tostring(value)))
    end
end

local car = nil
local blip = nil
local missionRunning = false
local restarting = false
local lastRobbedStore = nil


-- Utilities


local function isDebug()
    return Config.breakdown and Config.breakdown.debug
end

local function debugPrint(msg)
    if isDebug() then
        print('[getaway] ' .. msg)
    end
end

local function notify(text)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandThefeedPostTicker(false, true)
end

local function findStore(storeId)
    for i = 1, #Config.stores do
        if Config.stores[i].id == storeId then
            return Config.stores[i]
        end
    end
    return nil
end


-- Car


local function removeCar()
    if blip then
        RemoveBlip(blip)
        blip = nil
    end
    if car and DoesEntityExist(car) then
        SetEntityAsMissionEntity(car, true, true)
        DeleteVehicle(car)
    end
    car = nil
end

local function customise(veh)
    SetVehicleModKit(veh, 0)
    SetVehicleColours(veh, GA.primaryColour, GA.secondaryColour)
    SetVehicleExtraColours(veh, 0, 0)
    SetVehicleWindowTint(veh, GA.windowTint)
    SetVehicleNumberPlateText(veh, GA.plate)

    if GA.bulletproof then
        SetEntityProofs(veh, true, false, false, false, false, false, false, false)
    end
    if GA.bulletproofTyres then
        SetVehicleTyresCanBurst(veh, false)
    end
end

local function spawnCar()
    removeCar()

    local model = GetHashKey(GA.model)
    if not IsModelInCdimage(model) then
        print('^1[getaway] Unknown car model: ' .. GA.model .. '^7')
        return nil
    end

    RequestModel(model)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(model) do
        if GetGameTimer() > timeout then
            print('^1[getaway] Car model failed to load: ' .. GA.model .. '^7')
            return nil
        end
        Wait(0)
    end

    car = CreateVehicle(model, GA.x, GA.y, GA.z, GA.heading, true, false)
    SetModelAsNoLongerNeeded(model)

    -- Mission entity so GTA never despawns it while the player is away
    SetEntityAsMissionEntity(car, true, true)
    SetVehicleOnGroundProperly(car)
    SetVehicleHasBeenOwnedByPlayer(car, true)
    SetVehicleNeedsToBeHotwired(car, false)
    SetVehicleDoorsLocked(car, 1)
    customise(car)

    blip = AddBlipForEntity(car)
    SetBlipSprite(blip, GA.blipSprite)
    SetBlipColour(blip, GA.blipColour)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('Getaway Car')
    EndTextCommandSetBlipName(blip)

    debugPrint('Car spawned')
    TriggerEvent('store-robbery:client:getawayReady', car)
    return car
end

local function whyCarLost()
    if not car or not DoesEntityExist(car) or IsEntityDead(car) then
        return 'destroyed'
    end
    if GetEntitySubmergedLevel(car) > GA.sinkLevel then
        return 'sunk'
    end
    if not IsVehicleDriveable(car, false) then
        return 'destroyed'
    end
    return nil
end


-- Mission failure


local function failMission(reason)
    if restarting then return end
    restarting = true
    missionRunning = false
    debugPrint('Mission failed, car ' .. reason)

    PlaySoundFrontend(-1, 'Bed', 'WastedSounds', true)
    notify(('~r~Mission failed!~s~ The getaway car was %s. Starting the job again...'):format(reason))
    TriggerEvent('store-robbery:client:missionReset')

    CreateThread(function()
        Wait(GA.failDelay)
        DoScreenFadeOut(800)
        while not IsScreenFadedOut() do
            Wait(0)
        end
        ClearPlayerWantedLevel(PlayerId())
        TriggerServerEvent('store-robbery:server:restartMission')
    end)
end

local function placePlayerAtCar(veh)
    local ped = PlayerPedId()
    ClearPedTasksImmediately(ped)
    if veh then
        local pos = GetOffsetFromEntityInWorldCoords(veh, -2.5, 0.0, 0.0)
        SetEntityCoords(ped, pos.x, pos.y, pos.z, false, false, false, false)
        SetEntityHeading(ped, GA.heading)
    end
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    ClearPlayerWantedLevel(PlayerId())
end


-- Mission events


RegisterNetEvent('store-robbery:client:missionResult')
AddEventHandler('store-robbery:client:missionResult', function(result)
    if result ~= 'started' then return end

    missionRunning = true
    lastRobbedStore = nil

    CreateThread(function()
        local veh = spawnCar()
        if restarting then
            placePlayerAtCar(veh)
            Wait(500)
            DoScreenFadeIn(800)
            restarting = false
        end
    end)
end)

RegisterNetEvent('store-robbery:client:storeRobbed')
AddEventHandler('store-robbery:client:storeRobbed', function(storeId)
    lastRobbedStore = storeId
end)

RegisterNetEvent('store-robbery:client:escaped')
AddEventHandler('store-robbery:client:escaped', function()
    if missionRunning and lastRobbedStore and not findStore(lastRobbedStore + 1) then
        missionRunning = false
        debugPrint('Mission complete')
        TriggerEvent('store-robbery:client:missionComplete')
    end
end)


-- Watcher


CreateThread(function()
    while true do
        Wait(500)

        if car and missionRunning and not restarting then
            local reason = whyCarLost()
            if reason then
                failMission(reason)
            elseif blip then
                local inCar = GetVehiclePedIsIn(PlayerPedId(), false) == car
                SetBlipAlpha(blip, inCar and 0 or 255)
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        removeCar()
        if restarting then
            DoScreenFadeIn(0)
        end
    end
end)


-- Debug commands (Config.breakdown.debug = true)


local function debugCommand(name, handler)
    RegisterCommand(name, function(source, args)
        if isDebug() then
            handler(source, args)
        end
    end, false)
end

debugCommand('ga_tp', function()
    if not car or not DoesEntityExist(car) then
        print('[getaway] No getaway car, start the mission first')
        return
    end
    local pos = GetOffsetFromEntityInWorldCoords(car, -2.5, 0.0, 0.0)
    SetEntityCoords(PlayerPedId(), pos.x, pos.y, pos.z, false, false, false, false)
end)

debugCommand('ga_destroy', function()
    if car and DoesEntityExist(car) then
        SetEntityProofs(car, false, false, false, false, false, false, false, false)
        NetworkExplodeVehicle(car, true, false, false)
    end
end)

debugCommand('ga_done', function()
    missionRunning = false
    TriggerEvent('store-robbery:client:missionComplete')
end)