local DEFAULTS = {
    debug = false,

    chance = 65,
    breakDistanceMin = 150.0,
    breakDistanceMax = 400.0,
    sputterCount = 4,

    limpSpeedMph = 25.0,
    limpPowerMultiplier = 0.5,
    limpEngineHealth = 120.0,
    stallIntervalMin = 20,
    stallIntervalMax = 30,
    restartHoldTime = 2.0,
    restartControl = 73,
    restartControlName = 'INPUT_VEH_DUCK',

    smokeAsset = 'core',
    smokeEffect = 'ent_amb_smoke_general',
    smokeScale = 1.5,

    repairDistance = 1.8,
    skillControl = 22,
    skillHits = 3,
    skillZoneSizes = { 0.22, 0.15, 0.09 },
    skillSpeed = 1.1,
    skillSpeedUp = 0.25,
    failCooldown = 3.0,

    wantedLevel = 5,

    ditchDistance = 50.0,
    ditchWarnDistance = 30.0,
    storeZoneRadius = 75.0,
}

Config.breakdown = Config.breakdown or {}
local BD = Config.breakdown

for key, value in pairs(DEFAULTS) do
    if BD[key] == nil then
        BD[key] = value
        print(('^3[breakdown] Config.breakdown.%s missing, using default: %s^7'):format(key, tostring(value)))
    end
end

math.randomseed(GetGameTimer())

local MPH_TO_MS = 0.44704
local CONTROL_REPAIR = 38      -- E
local CONTROL_CANCEL = 177     -- Backspace
local BONNET_DOOR = 4
local REPAIR_DICT, REPAIR_ANIM = 'mini@repair', 'fixing_a_player'
local BAR_X, BAR_Y, BAR_W, BAR_H = 0.5, 0.80, 0.30, 0.025

-- idle | ok | driving | breaking | limp | repairing
local state = 'idle'
local getaway = nil
local missionRunning = false
local ruleActive = false

local traveled, breakAt, lastPos = 0.0, 0.0, nil
local stalled, stallTimer, restartHeld = false, 0.0, 0.0
local smokeFx = nil
local repairCooldownUntil = 0
local ditchWarned = false


-- Utilities


local function debugPrint(msg)
    if BD.debug then
        print('[breakdown] ' .. msg)
    end
end

local function notify(text)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandThefeedPostTicker(false, true)
end

local function showHelp(text)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, false, -1)
end

local function drawText(text, x, y, scale)
    SetTextFont(4)
    SetTextScale(0.0, scale)
    SetTextColour(255, 255, 255, 255)
    SetTextOutline()
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(x, y)
end

local function randomFloat(min, max)
    return min + math.random() * (max - min)
end

local function isDriverOf(veh)
    local ped = PlayerPedId()
    return IsPedInVehicle(ped, veh, false) and GetPedInVehicleSeat(veh, -1) == ped
end


-- Engine smoke

local function startSmoke(veh)
    if smokeFx then return end

    RequestNamedPtfxAsset(BD.smokeAsset)
    local timeout = GetGameTimer() + 3000
    while not HasNamedPtfxAssetLoaded(BD.smokeAsset) do
        if GetGameTimer() > timeout then
            debugPrint('Smoke asset failed to load: ' .. BD.smokeAsset)
            return
        end
        Wait(0)
    end

    UseParticleFxAssetNextCall(BD.smokeAsset)
    local bone = GetEntityBoneIndexByName(veh, 'engine')
    if bone ~= -1 then
        smokeFx = StartParticleFxLoopedOnEntityBone(BD.smokeEffect, veh,
            0.0, 0.0, 0.2, 0.0, 0.0, 0.0, bone, BD.smokeScale, false, false, false)
    else
        smokeFx = StartParticleFxLoopedOnEntity(BD.smokeEffect, veh,
            0.0, 2.0, 0.4, 0.0, 0.0, 0.0, BD.smokeScale, false, false, false)
    end

    if not smokeFx or smokeFx == 0 then
        debugPrint('Smoke effect did not start: ' .. BD.smokeEffect)
        smokeFx = nil
    end
end

local function stopSmoke()
    if smokeFx then
        StopParticleFxLooped(smokeFx, false)
        smokeFx = nil
    end
end


-- Breakdown

local function enterLimpMode(veh)
    SetVehicleEngineHealth(veh, BD.limpEngineHealth)
    SetEntityMaxSpeed(veh, BD.limpSpeedMph * MPH_TO_MS)
    CreateThread(function() startSmoke(veh) end)

    stalled = false
    restartHeld = 0.0
    stallTimer = randomFloat(BD.stallIntervalMin, BD.stallIntervalMax)
    state = 'limp'

    notify('~r~Engine failing!~s~ Pull over and fix it at the bonnet.')
    debugPrint(('Limp mode, first stall in %.0f s'):format(stallTimer))
end

local function startBreakdown()
    state = 'breaking'
    local veh = getaway
    debugPrint(('Breaking down after %.0f m'):format(traveled))
    notify('~o~The engine is making a horrible noise...')

    -- Stops GTA's own damage model overriding the engine health we set
    SetVehicleEngineCanDegrade(veh, false)

    CreateThread(function()
        local startHealth = 700.0
        local step = (startHealth - BD.limpEngineHealth) / BD.sputterCount

        for i = 1, BD.sputterCount do
            if not DoesEntityExist(veh) then return end

            SetVehicleEngineOn(veh, false, true, true)
            Wait(250)
            SetVehicleEngineOn(veh, true, true, false)
            SetVehicleEngineHealth(veh, startHealth - step * i)
            Wait(math.random(400, 900))
        end

        if DoesEntityExist(veh) and state == 'breaking' then
            enterLimpMode(veh)
        end
    end)
end

local function rollForBreakdown()
    if state ~= 'ok' or not getaway or not DoesEntityExist(getaway) then
        debugPrint(('No roll, state=%s'):format(state))
        return
    end

    local roll = math.random(1, 100)
    if roll > BD.chance then
        debugPrint(('Rolled %d, car holds up'):format(roll))
        return
    end

    breakAt = randomFloat(BD.breakDistanceMin, BD.breakDistanceMax)
    traveled = 0.0
    lastPos = GetEntityCoords(getaway)
    state = 'driving'
    debugPrint(('Rolled %d, breaking after %.0f m'):format(roll, breakAt))
end

local function trackDistance()
    local pos = GetEntityCoords(getaway)
    if isDriverOf(getaway) then
        traveled = traveled + #(pos - lastPos)
    end
    lastPos = pos

    if traveled >= breakAt then
        startBreakdown()
    end
end


-- Repair minigame


local function getBonnetPos(veh)
    local _, max = GetModelDimensions(GetEntityModel(veh))
    return GetOffsetFromEntityInWorldCoords(veh, 0.0, max.y + 0.4, 0.0)
end

local function isNearBonnet(veh)
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then return false end
    return #(GetEntityCoords(ped) - getBonnetPos(veh)) <= BD.repairDistance
end

local function playRepairAnim(ped)
    RequestAnimDict(REPAIR_DICT)
    local timeout = GetGameTimer() + 2000
    while not HasAnimDictLoaded(REPAIR_DICT) and GetGameTimer() < timeout do
        Wait(0)
    end
    if HasAnimDictLoaded(REPAIR_DICT) then
        TaskPlayAnim(ped, REPAIR_DICT, REPAIR_ANIM, 8.0, -8.0, -1, 1, 0, false, false, false)
    end
end

local function drawSkillBar(marker, zoneCenter, zoneSize, hits)
    local left = BAR_X - BAR_W / 2
    DrawRect(BAR_X, BAR_Y, BAR_W + 0.006, BAR_H + 0.012, 0, 0, 0, 190)
    DrawRect(left + zoneCenter * BAR_W, BAR_Y, zoneSize * BAR_W, BAR_H, 80, 200, 90, 230)
    DrawRect(left + marker * BAR_W, BAR_Y, 0.003, BAR_H + 0.014, 255, 255, 255, 255)
    drawText(('Fix the engine: press ~g~SPACE~s~ in the green zone  (%d/%d)'):format(hits, BD.skillHits),
        BAR_X, BAR_Y - 0.06, 0.45)
    drawText('~c~Backspace to stop', BAR_X, BAR_Y + 0.022, 0.32)
end

local function newZone(size)
    local margin = size / 2 + 0.03
    return margin + math.random() * (1.0 - 2 * margin)
end

local function failRepair(veh)
    PlaySoundFrontend(-1, 'Hack_Failed', 'DLC_HEIST_BIOLAB_PREP_HACKING_SOUNDS', true)
    ShakeGameplayCam('SMALL_EXPLOSION_SHAKE', 0.3)
    SetVehicleEngineHealth(veh, 60.0)
    repairCooldownUntil = GetGameTimer() + BD.failCooldown * 1000
    notify('~r~Bang!~s~ You messed it up. Let it cool off and try again.')

    CreateThread(function()
        Wait(math.floor(BD.failCooldown * 1000))
        if state == 'limp' and DoesEntityExist(veh) then
            SetVehicleEngineHealth(veh, BD.limpEngineHealth)
        end
    end)
end

local function finishRepair(veh)
    stopSmoke()
    RemoveParticleFxFromEntity(veh)
    SetVehicleDoorShut(veh, BONNET_DOOR, false)
    SetVehicleEngineCanDegrade(veh, true)
    SetVehicleEngineHealth(veh, 1000.0)
    SetEntityMaxSpeed(veh, 999.0)
    SetVehicleEngineOn(veh, true, false, false)
    stalled = false
    state = 'ok'
    PlaySoundFrontend(-1, 'Hack_Success', 'DLC_HEIST_BIOLAB_PREP_HACKING_SOUNDS', true)

    local player = PlayerId()
    SetPlayerWantedLevel(player, BD.wantedLevel, false)
    SetPlayerWantedLevelNow(player, false)

    notify(('~g~Engine fixed!~s~ But someone saw you... ~r~%d stars!'):format(BD.wantedLevel))
    debugPrint('Repaired')
end

local function runSkillCheck(veh)
    state = 'repairing'
    local ped = PlayerPedId()

    TaskTurnPedToFaceEntity(ped, veh, 1000)
    Wait(800)
    SetVehicleDoorOpen(veh, BONNET_DOOR, false, true)
    playRepairAnim(ped)
    FreezeEntityPosition(ped, true)

    local hits = 0
    local marker, direction = 0.0, 1
    local speed = BD.skillSpeed
    local size = BD.skillZoneSizes[1]
    local zone = newZone(size)
    local result = nil

    while not result do
        if state ~= 'repairing' or not DoesEntityExist(veh) or IsEntityDead(ped) then
            result = 'cancel'
            break
        end

        marker = marker + direction * speed * GetFrameTime()
        if marker >= 1.0 then
            marker, direction = 1.0, -1
        elseif marker <= 0.0 then
            marker, direction = 0.0, 1
        end

        DisableControlAction(0, BD.skillControl, true)
        DisableControlAction(0, CONTROL_REPAIR, true)
        DisableControlAction(0, CONTROL_CANCEL, true)

        if GetVehicleDoorAngleRatio(veh, BONNET_DOOR) < 0.95 then
            SetVehicleDoorOpen(veh, BONNET_DOOR, false, true)
        end

        drawSkillBar(marker, zone, size, hits)

        if IsDisabledControlJustPressed(0, BD.skillControl) then
            if math.abs(marker - zone) <= size / 2 then
                hits = hits + 1
                if hits >= BD.skillHits then
                    result = 'success'
                else
                    PlaySoundFrontend(-1, 'SELECT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
                    size = BD.skillZoneSizes[hits + 1] or size
                    zone = newZone(size)
                    speed = speed + BD.skillSpeedUp
                end
            else
                result = 'fail'
            end
        elseif IsDisabledControlJustPressed(0, CONTROL_CANCEL) then
            result = 'cancel'
        end

        Wait(0)
    end

    FreezeEntityPosition(ped, false)
    ClearPedTasks(ped)

    if result == 'success' then
        finishRepair(veh)
        return
    end

    if DoesEntityExist(veh) then
        SetVehicleDoorShut(veh, BONNET_DOOR, false)
        if result == 'fail' then
            failRepair(veh)
        end
    end
    if state == 'repairing' then
        state = 'limp'
    end
end


-- Limp mode (runs every frame)


local function updateLimp()
    local veh = getaway

    -- Keep it smoking without letting it catch fire
    local hp = GetVehicleEngineHealth(veh)
    if hp > BD.limpEngineHealth then
        SetVehicleEngineHealth(veh, BD.limpEngineHealth)
    elseif hp < 50.0 then
        SetVehicleEngineHealth(veh, 50.0)
    end

    -- Power multipliers only last one frame and GTA can reset the speed cap
    SetEntityMaxSpeed(veh, BD.limpSpeedMph * MPH_TO_MS)
    SetVehicleCheatPowerIncrease(veh, BD.limpPowerMultiplier)

    if isNearBonnet(veh) then
        local wait = repairCooldownUntil - GetGameTimer()
        if wait > 0 then
            showHelp(('The engine is too hot. Try again in %d s'):format(math.ceil(wait / 1000)))
        else
            showHelp('Press ~INPUT_CONTEXT~ to fix the engine')
            if IsControlJustPressed(0, CONTROL_REPAIR) then
                state = 'repairing'
                CreateThread(function() runSkillCheck(veh) end)
            end
        end
        return
    end

    if not isDriverOf(veh) then return end

    local dt = GetFrameTime()

    if stalled then
        if GetIsVehicleEngineRunning(veh) then
            SetVehicleEngineOn(veh, false, true, true)
        end

        showHelp(('Engine stalled! Hold ~%s~ to restart'):format(BD.restartControlName))
        DisableControlAction(0, BD.restartControl, true)

        if IsDisabledControlPressed(0, BD.restartControl) then
            restartHeld = restartHeld + dt
        else
            restartHeld = 0.0
        end

        if restartHeld >= BD.restartHoldTime then
            SetVehicleEngineOn(veh, true, false, false)
            stalled = false
            restartHeld = 0.0
            stallTimer = randomFloat(BD.stallIntervalMin, BD.stallIntervalMax)
        end
    else
        stallTimer = stallTimer - dt
        if stallTimer <= 0 then
            stalled = true
            restartHeld = 0.0
            SetVehicleEngineOn(veh, false, true, true)
        end
    end
end


-- Staying with the getaway car


local function isNearAnyStore(pos)
    for i = 1, #Config.stores do
        local store = Config.stores[i]
        if #(pos - vector3(store.x, store.y, store.z)) <= BD.storeZoneRadius then
            return true
        end
    end
    return false
end

local function ditch(reason)
    debugPrint('Ditched: ' .. reason)
    TriggerServerEvent('store-robbery:server:loseRobberyCash')
    notify('~r~You ditched the getaway car!~s~ You lost all your money.')
    ruleActive = false
    ditchWarned = false
end

local function checkDitching()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)

    if veh ~= 0 and veh ~= getaway then
        ditch('another vehicle')
        return
    end

    if veh ~= 0 then return end

    local pos = GetEntityCoords(ped)
    if isNearAnyStore(pos) then
        ditchWarned = false
        return
    end

    local dist = #(pos - GetEntityCoords(getaway))
    if dist > BD.ditchDistance then
        ditch(('%.0f m away on foot'):format(dist))
    elseif dist > BD.ditchWarnDistance then
        if not ditchWarned then
            ditchWarned = true
            notify(('~o~Don\'t leave the getaway car!~s~ Go more than %.0f m and you lose your money.')
                :format(BD.ditchDistance))
        end
    else
        ditchWarned = false
    end
end

local function updateRule()
    if not missionRunning or not getaway or not DoesEntityExist(getaway) then
        ruleActive = false
        return
    end

    local ped = PlayerPedId()

    -- Respawning puts the player away from the car, so the rule waits until they're back in it
    if IsEntityDead(ped) then
        ruleActive = false
        return
    end

    if not ruleActive and GetVehiclePedIsIn(ped, false) == getaway then
        ruleActive = true
        debugPrint('Rule active')
    end

    if ruleActive then
        checkDitching()
    end
end


-- Main loop


CreateThread(function()
    while true do
        local sleep = 500

        if getaway and not DoesEntityExist(getaway) and state ~= 'idle' then
            stopSmoke()
            stalled = false
            state = 'ok'
        end

        updateRule()

        if state == 'driving' then
            sleep = 250
            trackDistance()
        elseif state == 'limp' then
            sleep = 0
            updateLimp()
        end

        Wait(sleep)
    end
end)


-- Events


AddEventHandler('store-robbery:client:getawayReady', function(veh)
    stopSmoke()
    getaway = veh
    state = 'ok'
    stalled = false
    ditchWarned = false
    ruleActive = false
    missionRunning = true
end)

AddEventHandler('store-robbery:client:robberyFinished', function()
    rollForBreakdown()
end)

AddEventHandler('store-robbery:client:missionComplete', function()
    missionRunning = false
    ruleActive = false
end)

AddEventHandler('store-robbery:client:missionReset', function()
    stopSmoke()
    state = 'idle'
    getaway = nil
    stalled = false
    ditchWarned = false
    ruleActive = false
    missionRunning = false
end)


-- Debug commands (Config.breakdown.debug = true)


local function debugCommand(name, handler)
    RegisterCommand(name, function(source, args)
        if BD.debug then
            handler(source, args)
        end
    end, false)
end

debugCommand('bd_test', function()
    TriggerEvent('store-robbery:client:robberyFinished')
end)

debugCommand('bd_break', function()
    if not (getaway and DoesEntityExist(getaway)) then
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then
            print('[breakdown] No getaway car, get in a car as the driver first')
            return
        end
        getaway = veh
    end
    traveled = 0.0
    startBreakdown()
end)

debugCommand('bd_reset', function()
    if getaway and DoesEntityExist(getaway) then
        SetVehicleEngineCanDegrade(getaway, true)
        SetVehicleEngineHealth(getaway, 1000.0)
        SetEntityMaxSpeed(getaway, 999.0)
        RemoveParticleFxFromEntity(getaway)
        SetVehicleEngineOn(getaway, true, true, false)
    end
    stopSmoke()
    stalled = false
    state = getaway and 'ok' or 'idle'
end)

debugCommand('bd_state', function()
    local info = ('state=%s | mission=%s | rule=%s | wanted=%d')
        :format(state, tostring(missionRunning), tostring(ruleActive), GetPlayerWantedLevel(PlayerId()))
    if state == 'driving' then
        info = info .. (' | driven %.0f/%.0f m'):format(traveled, breakAt)
    elseif state == 'limp' then
        info = info .. (' | stalled=%s | next stall %.0f s'):format(tostring(stalled), stallTimer)
    end
    if getaway and DoesEntityExist(getaway) then
        local pos = GetEntityCoords(PlayerPedId())
        info = info .. (' | %.0f mph | engine %.0f | car %.0f m | bonnet %.1f m'):format(
            GetEntitySpeed(getaway) / MPH_TO_MS, GetVehicleEngineHealth(getaway),
            #(pos - GetEntityCoords(getaway)), #(pos - getBonnetPos(getaway)))
    end
    print('[breakdown] ' .. info)
end)

debugCommand('bd_car', function(_, args)
    local model = GetHashKey(args[1] or 'sultan')
    if not IsModelInCdimage(model) then
        print('[breakdown] Unknown car model')
        return
    end
    RequestModel(model)
    while not HasModelLoaded(model) do
        Wait(0)
    end
    local ped = PlayerPedId()
    local pos = GetOffsetFromEntityInWorldCoords(ped, 0.0, 4.0, 0.0)
    local veh = CreateVehicle(model, pos.x, pos.y, pos.z, GetEntityHeading(ped), true, false)
    SetModelAsNoLongerNeeded(model)
    TaskWarpPedIntoVehicle(ped, veh, -1)
end)

debugCommand('bd_nowanted', function()
    ClearPlayerWantedLevel(PlayerId())
end)

debugCommand('bd_gun', function()
    GiveWeaponToPed(PlayerPedId(), GetHashKey('WEAPON_PISTOL'), 100, false, true)
end)