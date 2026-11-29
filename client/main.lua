cashMachineRobbed = {}

local casheer = {}
local isRobberyStarted = {}
local watchStarted = false
local PlayClerkRobbery
local currentBalance = 0
local balanceLoaded = false
local moneyChange = 0
local moneyChangeUntil = 0

local function UpdateBalance(balance)
    if type(balance) ~= "number" then return end

    if balanceLoaded then
        local difference = balance - currentBalance

        if difference ~= 0 then
            moneyChange = difference
            moneyChangeUntil = GetGameTimer() + 2500
        end
    end

    currentBalance = balance
    balanceLoaded = true
end

local function DoRobbery(storeId)
    if isRobberyStarted[storeId] then return end

    PlayClerkRobbery(storeId)
end

local function StartRobberyWatch()
    if watchStarted then return end
    watchStarted = true

    CreateThread(function()
        while true do
            Wait(500)
            for i = 1, #Config.stores do
                local id = Config.stores[i].id
                if not isRobberyStarted[id] and DoesEntityExist(casheer[id]) then
                    if IsPedArmed(PlayerPedId() --[[ Ped ]] , 4 --[[ integer ]] ) and
                        IsPlayerFreeAimingAtEntity(PlayerId() --[[ Player ]] , casheer[id] --[[ Entity ]] ) then
                        print("aiming at casheer", id)
                        CreateThread(function()
                            DoRobbery(id)
                        end)
                    end
                end
            end
        end
    end)
end

local function spawnCasheer(store)
    if casheer[store.id] and DoesEntityExist(casheer[store.id]) then
        print("deleting old casheer", store.id)
        DeleteEntity(casheer[store.id])
    end

    local modelHash = GetHashKey(store.model)
    RequestModel(modelHash)
    while not HasModelLoaded(modelHash) do
        Wait(0)
    end
    print("model loaded", store.id, store.model)

    local ped = CreatePed(1, modelHash --[[ Hash ]] , store.x --[[ number ]] , store.y --[[ number ]] ,
        store.z --[[ number ]] , store.r --[[ number ]] , false --[[ boolean ]] , false --[[ boolean ]] )
    FreezeEntityPosition(ped, true)    
    SetEntityCoordsNoOffset(
        ped,
        store.x,
        store.y,
        store.z,
        false,
        false,
        false
    )
    SetEntityHeading(ped, store.r)
    SetModelAsNoLongerNeeded(modelHash)
    SetEntityInvincible(ped --[[ Entity ]] , true --[[ boolean ]] )
    SetBlockingOfNonTemporaryEvents(ped --[[ Ped ]] , true --[[ boolean ]] )
    SetEntityAsMissionEntity(ped --[[ Entity ]] , true --[[ boolean ]] , true --[[ boolean ]] )

    print("casheer spawned", store.id, store.name)
    return ped
end

local function spawnAllCasheers()
    for i = 1, #Config.stores do
        casheer[Config.stores[i].id] = spawnCasheer(Config.stores[i])
    end

    StartRobberyWatch()
end

CreateThread(function()
    while not NetworkIsSessionStarted() do
        Wait(250)
    end
    spawnAllCasheers()
end)

RegisterCommand('spawncasheer', function()
    spawnAllCasheers()
end, false)

RegisterCommand('balance', function()
    TriggerServerEvent("store-robbery:server:getBalance")
end, false)

RegisterCommand('buy', function(source, args)
    local item = args[1]
    print("trying to buy", item)
    TriggerServerEvent("store-robbery:server:buyItem", item)
end, false)

RegisterCommand("startRobbery", function(_, args)
    local storeId = tonumber(args[1])

    if not storeId or not casheer[storeId] then
        print("[Robbery] Usage: startRobbery <store ID>")
        return
    end

    DoRobbery(storeId)
end, false)

RegisterNetEvent("store-robbery:client:balance")
AddEventHandler("store-robbery:client:balance", function(balance)
    UpdateBalance(balance)
    print("my balance:", balance)
end)

RegisterNetEvent("store-robbery:client:escapeFailed")
AddEventHandler("store-robbery:client:escapeFailed", function(failedStoreId, lostMoney, storeIds)
    for i = 1, #storeIds do
        cashMachineRobbed[storeIds[i]] = nil
        isRobberyStarted[storeIds[i]] = false
        print("store reset after failed escape", storeIds[i])
    end
end)

RegisterNetEvent("store-robbery:client:unknownItem")
AddEventHandler("store-robbery:client:unknownItem", function(item)
    print("unknown item:", item)
end)

RegisterNetEvent("store-robbery:client:buyResult")
AddEventHandler("store-robbery:client:buyResult", function(ok, item, balance)
    UpdateBalance(balance)
    if ok then
        print("bought", item, "balance now:", balance)
    else
        print("cant buy", item, "balance still:", balance)
    end
end)


CreateThread(function()
    while not NetworkIsSessionStarted() do
        Wait(250)
    end

    TriggerServerEvent("store-robbery:server:getBalance")
end)

CreateThread(function()
    while true do
        Wait(0)

        if balanceLoaded and not IsPauseMenuActive() then
            local margin = (1.0 - GetSafeZoneSize()) * 0.5
            local rightEdge = 0.985 - margin
            local topEdge = 0.045 + margin

            SetTextFont(7)
            SetTextScale(0.0, 0.65)
            SetTextColour(114, 204, 114, 255)
            SetTextOutline()
            SetTextRightJustify(true)
            SetTextWrap(0.0, rightEdge)

            BeginTextCommandDisplayText("STRING")
            AddTextComponentSubstringPlayerName(
                "$" .. tostring(currentBalance)
            )
            EndTextCommandDisplayText(rightEdge, topEdge)

            local remaining = moneyChangeUntil - GetGameTimer()

            if remaining > 0 then
                
                local alpha = math.floor(
                    255 * math.min(1.0, remaining / 500.0)
                )

                local text

                if moneyChange > 0 then
                    SetTextColour(114, 204, 114, alpha)
                    text = "+$" .. tostring(moneyChange)
                else
                    SetTextColour(224, 50, 50, alpha)
                    text = "-$" .. tostring(math.abs(moneyChange))
                end

                SetTextFont(7)
                SetTextScale(0.0, 0.5)
                SetTextOutline()
                SetTextRightJustify(true)
                SetTextWrap(0.0, rightEdge)

                BeginTextCommandDisplayText("STRING")
                AddTextComponentSubstringPlayerName(text)
                EndTextCommandDisplayText(
                    rightEdge,
                    topEdge + 0.045
                )
            end
        end
    end
end)

RegisterCommand('coords', function()
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)

    print(("x = %.4f, y = %.4f, z = %.4f, r = %.4f")
        :format(coords.x, coords.y, coords.z, heading))
end, false)

PlayClerkRobbery = function(storeId)
    local clerk = storeId and casheer[storeId]

    if not clerk or not DoesEntityExist(clerk) then
        print("[Robbery] Usage: testclerk <store ID>")
        return
    end

    local distance = #(
        GetEntityCoords(PlayerPedId()) - GetEntityCoords(clerk)
    )

    if distance > 5.0 then
        print("[Robbery] Move closer to the clerk.")
        return
    end

    if isRobberyStarted[storeId] then
        print("[Robbery] This clerk is already busy.")
        return
    end

    isRobberyStarted[storeId] = true

    local dictionary = "mp_am_hold_up"
    local animation = "holdup_victim_20s"

    RequestAnimDict(dictionary)

    local deadline = GetGameTimer() + 10000

    while not HasAnimDictLoaded(dictionary) do
        Wait(50)

        if GetGameTimer() > deadline then
            print("[Robbery] Failed to load clerk animation.")
            isRobberyStarted[storeId] = false
            return
        end
    end

    local originalPosition = GetEntityCoords(clerk)
    local originalHeading = GetEntityHeading(clerk)

    ClearPedTasksImmediately(clerk)

    local bagModel = GetHashKey("prop_poly_bag_01")
    RequestModel(bagModel)

    local bagDeadline = GetGameTimer() + 10000

    while not HasModelLoaded(bagModel) do
        Wait(50)

        if GetGameTimer() > bagDeadline then
            print("[Robbery] Failed to load money bag.")
            isRobberyStarted[storeId] = false

            SetEntityCoordsNoOffset(
                clerk,
                originalPosition.x,
                originalPosition.y,
                originalPosition.z,
                false, false, false
            )
            SetEntityHeading(clerk, originalHeading)
            return
        end
    end

    FreezeEntityPosition(clerk, false)

    -- Preview the clerk animation without paying a reward.
    TaskPlayAnim(
        clerk,
        dictionary,
        animation,
        4.0,
        -4.0,
        20000,
        0,
        0.0,
        false,
        false,
        false
    )

    print("[Robbery] Clerk animation preview started.")

    -- Wait for the clerk to reach the bagging part of the animation.
    Wait(10800)

    local position = GetEntityCoords(clerk)

    local previewBag = CreateObjectNoOffset(
        bagModel,
        position.x,
        position.y,
        position.z,
        false,
        false,
        false
    )

    SetModelAsNoLongerNeeded(bagModel)

    if DoesEntityExist(previewBag) then
        SetEntityAsMissionEntity(previewBag, true, true)

        -- Attach the bag to the clerk's left hand.
        AttachEntityToEntity(
            previewBag,
            clerk,
            GetPedBoneIndex(clerk, 60309),
            0.10, -0.11, 0.08,
            0.0, -75.0, -75.0,
            false, false, false, true, 2, true
        )

        print("[Robbery] Money bag attached.")

        -- Release near the end of the clerk animation.
        Wait(9000)

        local startPosition = GetEntityCoords(previewBag)
        local targetPosition = GetEntityCoords(PlayerPedId())

        DetachEntity(previewBag, true, false)

        -- Move the bag along a controlled arc without hitting the counter.
        SetEntityCollision(previewBag, false, false)
        FreezeEntityPosition(previewBag, true)

        local flightStart = GetGameTimer()
        local flightDuration = 850
        local collected = false

        while DoesEntityExist(previewBag) do
            local progress = math.min(
                (GetGameTimer() - flightStart) / flightDuration,
                1.0
            )
        
            local arcHeight = math.sin(progress * math.pi) * 0.55
        
            local position = vector3(
                startPosition.x
                    + (targetPosition.x - startPosition.x) * progress,
                startPosition.y
                    + (targetPosition.y - startPosition.y) * progress,
                startPosition.z
                    + (targetPosition.z - startPosition.z) * progress
                    + arcHeight
            )
        
            SetEntityCoordsNoOffset(
                previewBag,
                position.x,
                position.y,
                position.z,
                false, false, false
            )
        
            -- Only collect near the end of the throw.
            if progress >= 0.75
                and not IsEntityDead(PlayerPedId())
                and #(GetEntityCoords(PlayerPedId()) - position) < 0.9 then
                collected = true
                break
            end
        
            if progress >= 1.0 then
                break
            end
        
            Wait(0)
        end

        if DoesEntityExist(previewBag) and not collected then
            -- If the player moved away, let the bag fall to the ground.
            FreezeEntityPosition(previewBag, false)
            SetEntityCollision(previewBag, true, true)
            SetEntityDynamic(previewBag, true)
            ActivatePhysics(previewBag)
        
            local pickupDeadline = GetGameTimer() + 30000
        
            while DoesEntityExist(previewBag)
                and GetGameTimer() < pickupDeadline do
                
                local distance = #(
                    GetEntityCoords(PlayerPedId())
                    - GetEntityCoords(previewBag)
                )
            
                if not IsEntityDead(PlayerPedId()) and distance < 1.2 then
                    collected = true
                    break
                end
            
                Wait(50)
            end
        end

        if collected then
            -- The server validates distance and cooldown before paying.
            TriggerServerEvent(
                "store-robbery:server:robberyStarted",
                storeId
            )
        
            print("[Robbery] Bag collected; reward requested.")
        else
            print("[Robbery] Bag pickup expired.")
        end

        if DoesEntityExist(previewBag) then
            DeleteEntity(previewBag)
        end
    else
        print("[Robbery] Failed to create money bag.")
    end

    -- Restore the clerk after the preview.
    if DoesEntityExist(clerk) then
    ClearPedTasksImmediately(clerk)

    FreezeEntityPosition(clerk, true)

    SetEntityCoordsNoOffset(
        clerk,
        originalPosition.x,
        originalPosition.y,
        originalPosition.z,
        false,
        false,
        false
    )

    SetEntityHeading(clerk, originalHeading)
    end

    RemoveAnimDict(dictionary)

    print("[Robbery] Clerk sequence finished.")

    -- Keep the clerk unavailable during the robbery cooldown.
    Wait(Config.robberyCooldown)

    isRobberyStarted[storeId] = false
    print("[Robbery] Clerk is available again.")
    end

    RegisterNetEvent("store-robbery:client:storeRobbed", function(storeId)
    if source ~= 65535 then return end

    cashMachineRobbed[storeId] = true

    -- Start the police response after the reward is confirmed.
    local player = PlayerId()
    local wantedLevel = math.max(
        GetPlayerWantedLevel(player),
        Config.mission.wantedLevel
    )

    SetPlayerWantedLevel(player, wantedLevel, false)
    SetPlayerWantedLevelNow(player, false)

    TriggerEvent("store-robbery:client:robberyFinished")

    print("[Robbery] Reward confirmed for store " .. tostring(storeId))
end)

AddEventHandler("store-robbery:client:missionReset", function()
    for i = 1, #Config.stores do
        local id = Config.stores[i].id
        cashMachineRobbed[id] = nil
        isRobberyStarted[id] = false
    end
end)