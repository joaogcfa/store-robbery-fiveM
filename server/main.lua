local playerMoney = {}
local lastRobbery = {}
local cashMachineRobbed = {}
local safeOpened = {}

local function addMoney(src, amount)
    if type(amount) ~= "number" or amount <= 0 then
        print("addMoney bad amount", src, amount)
        return false
    end
    playerMoney[src] = (playerMoney[src] or 0) + amount
    return true
end

local function getBalance(src)
    return playerMoney[src] or 0
end

local function takeMoney(src, amount)
    if type(amount) ~= "number" or amount <= 0 then
        print("takeMoney bad amount", src, amount)
        return false
    end
    if getBalance(src) >= amount then
        playerMoney[src] = getBalance(src) - amount
        return true
    end
    return false
end

local function findStore(storeId)
    for i = 1, #Config.stores do
        if Config.stores[i].id == storeId then
            return Config.stores[i]
        end
    end
    return nil
end

local riskMoney = {}
local riskStores = {}
local riskSince = {}

local function addRisk(src, storeId, amount)
    if riskMoney[src] == nil then
        riskMoney[src] = 0
        riskStores[src] = {}
    end
    riskMoney[src] = riskMoney[src] + amount
    table.insert(riskStores[src], storeId)
    riskSince[src] = GetGameTimer()
    print("money at risk", src, riskMoney[src], "stores", #riskStores[src])
end

RegisterNetEvent("store-robbery:server:robberyStarted")
AddEventHandler("store-robbery:server:robberyStarted", function(storeId)
    local src = source
    local now = GetGameTimer()
    print("robbery event from", src, "store", storeId)

    local store = findStore(storeId)
    if store == nil then
        print("robbery refused, bad store id", src, storeId)
        return
    end

    local playerCoords = GetEntityCoords(GetPlayerPed(src))
    local distance = #(playerCoords - vector3(store.x, store.y, store.z))
    print("player coords", playerCoords, "distance to store", distance)
    if distance > 10.0 then
        print("robbery refused, too far from store", src, storeId)
        return
    end

    local key = src .. "_" .. storeId

    if lastRobbery[key] and now - lastRobbery[key] < Config.robberyCooldown then
        print("robbery refused, still on cooldown", key)
        return
    end

    local payout = store.payout or Config.robberyPayout
    print("store payout", storeId, payout)
    addMoney(src, payout)
    lastRobbery[key] = now
    cashMachineRobbed[key] = true
    addRisk(src, storeId, payout)
    TriggerClientEvent("store-robbery:client:storeRobbed", src, storeId)
    TriggerClientEvent("store-robbery:client:balance", src, getBalance(src))
    print("new balance", src, getBalance(src))
end)

RegisterNetEvent("store-robbery:server:safeCracked")
AddEventHandler("store-robbery:server:safeCracked", function(storeId)
    local src = source
    print("safe cracked event from", src, "store", storeId)

    local store = findStore(storeId)
    if store == nil or store.safe == nil then
        print("safe refused, bad store id or no safe", src, storeId)
        TriggerClientEvent("store-robbery:client:safeResult", src, false, storeId, "bad store")
        return
    end

    local playerCoords = GetEntityCoords(GetPlayerPed(src))
    local distance = #(playerCoords - vector3(store.safe.x, store.safe.y, store.safe.z))
    print("distance to safe", distance)
    if distance > 3.0 then
        print("safe refused, too far from safe", src, storeId)
        TriggerClientEvent("store-robbery:client:safeResult", src, false, storeId, "too far")
        return
    end

    local key = src .. "_" .. storeId
    if not cashMachineRobbed[key] then
        print("safe refused, cash machine not robbed", key)
        TriggerClientEvent("store-robbery:client:safeResult", src, false, storeId, "rob the cash machine first")
        return
    end

    if safeOpened[key] then
        print("safe refused, already opened by this player", key)
        TriggerClientEvent("store-robbery:client:safeResult", src, false, storeId, "already open")
        return
    end

    addMoney(src, Config.safePayout)
    safeOpened[key] = true
    addRisk(src, storeId, Config.safePayout)
    print("safe paid", src, storeId, "new balance", getBalance(src))
    TriggerClientEvent("store-robbery:client:balance", src, getBalance(src))
    TriggerClientEvent("store-robbery:client:safeResult", src, true, storeId, "safe opened")
end)

RegisterNetEvent("store-robbery:server:getBalance")
AddEventHandler("store-robbery:server:getBalance", function()
    local src = source
    local balance = getBalance(src)
    print("balance asked", src, balance)
    TriggerClientEvent("store-robbery:client:balance", src, balance)
end)

RegisterNetEvent("store-robbery:server:buyItem")
AddEventHandler("store-robbery:server:buyItem", function(item)
    local src = source
    local price = Config.items[item]
    if price == nil then
        print("unknown item", src, item)
        TriggerClientEvent("store-robbery:client:unknownItem", src, item)
        return
    end

    local ok = takeMoney(src, price)
    print("buy", src, item, price, ok, getBalance(src))
    TriggerClientEvent("store-robbery:client:buyResult", src, ok, item, getBalance(src))
end)

-- Car breakdown (Suryaveer): the player ditched their getaway car, so they lose the robbery cash
RegisterNetEvent("store-robbery:server:loseRobberyCash")
AddEventHandler("store-robbery:server:loseRobberyCash", function()
    local src = source
    local lost = getBalance(src)
    if lost > 0 then
        takeMoney(src, lost)
    end

    -- Nothing is "at risk" any more, so escaping later doesn't claim the money is safe
    if riskMoney[src] then
        riskMoney[src] = 0
    end

    TriggerClientEvent("store-robbery:client:balance", src, getBalance(src))
    print("ditched getaway car, lost everything", src, lost)
end)
    

local lastWeaponPurchase = {}

RegisterNetEvent("store-robbery:server:buyWeapon", function(name)
    local src = source

    if type(name) ~= "string" then return end

    local item = Config.weaponShop.weapons[name]
    if not item then return end

    -- Limit repeated purchase requests.
    local now = GetGameTimer()

    if lastWeaponPurchase[src]
        and now - lastWeaponPurchase[src] < 1000 then
        return
    end

    lastWeaponPurchase[src] = now

    local ped = GetPlayerPed(src)
    if ped == 0 or not DoesEntityExist(ped) then return end

    -- Validate the player's position on the server.
    local position = GetEntityCoords(ped)

    if #(position - Config.weaponShop.position) > 7.0 then
        TriggerClientEvent(
            "store-robbery:client:weaponPurchase",
            src, false, name, "You are too far from the dealer."
        )
        return
    end

    -- Read the price from server configuration.
    if not takeMoney(src, item.price) then
        TriggerClientEvent(
            "store-robbery:client:weaponPurchase",
            src, false, name, "Not enough cash."
        )
        return
    end

    TriggerClientEvent(
        "store-robbery:client:balance",
        src, getBalance(src)
    )

    TriggerClientEvent(
        "store-robbery:client:weaponPurchase",
        src, true, name, "Purchased " .. name .. "."
    )

    print(("[Weapon Shop] Player %d purchased %s for $%d.")
        :format(src, name, item.price))
end)

AddEventHandler("playerDropped", function()
    lastWeaponPurchase[source] = nil
end)

local missionStarted = {}

RegisterNetEvent("store-robbery:server:startMission")
AddEventHandler("store-robbery:server:startMission", function()
    local src = source
    print("start mission event from", src)

    if missionStarted[src] then
        print("mission already started", src)
        TriggerClientEvent("store-robbery:client:missionResult", src, "already started")
        return
    end

    addMoney(src, Config.mission.startMoney)
    missionStarted[src] = true
    TriggerClientEvent("store-robbery:client:balance", src, getBalance(src))
    TriggerClientEvent("store-robbery:client:missionResult", src, "started")
    print("mission started", src, "new balance", getBalance(src))
end)

AddEventHandler("playerDropped", function()
    missionStarted[source] = nil
    riskMoney[source] = nil
    riskStores[source] = nil
    riskSince[source] = nil
    print("player dropped, mission cleared", source)
end)

local function escapeFailed(src)
    local lost = math.min(riskMoney[src], getBalance(src))
    if lost > 0 then
        takeMoney(src, lost)
    end

    local stores = riskStores[src]
    for i = 1, #stores do
        local key = src .. "_" .. stores[i]
        lastRobbery[key] = nil
        cashMachineRobbed[key] = nil
        safeOpened[key] = nil
    end

    print("escape failed", src, "lost", lost, "back to store", stores[1])
    TriggerClientEvent("store-robbery:client:balance", src, getBalance(src))
    TriggerClientEvent("store-robbery:client:escapeFailed", src, stores[1], lost, stores)

    riskMoney[src] = nil
    riskStores[src] = nil
    riskSince[src] = nil
end

local function escapeDone(src)
    print("escape done", src, "money is safe", riskMoney[src])
    TriggerClientEvent("store-robbery:client:escaped", src, riskMoney[src])
    riskMoney[src] = nil
    riskStores[src] = nil
    riskSince[src] = nil
end

CreateThread(function()
    while true do
        Wait(500)
        for src, money in pairs(riskMoney) do
            local ped = GetPlayerPed(src)
            if ped ~= 0 then
                local health = GetEntityHealth(ped)
                local wanted = GetPlayerWantedLevel(src)

                if health <= 100 then
                    print("player dead while money at risk", src, "health", health, "wanted", wanted)
                    escapeFailed(src)
                elseif wanted == 0 and GetGameTimer() - riskSince[src] > 10000 then
                    escapeDone(src)
                end
            end
        end
    end
end)

RegisterNetEvent("store-robbery:server:restartMission")
AddEventHandler("store-robbery:server:restartMission", function()
    local src = source
    if not missionStarted[src] then
        return
    end

    -- Every store can be robbed again
    for i = 1, #Config.stores do
        local key = src .. "_" .. Config.stores[i].id
        lastRobbery[key] = nil
        cashMachineRobbed[key] = nil
        safeOpened[key] = nil
    end

    -- Nothing at risk any more
    riskMoney[src] = nil
    riskStores[src] = nil
    riskSince[src] = nil

    -- Back to the starting money, then start the mission exactly like the first time
    playerMoney[src] = 0
    addMoney(src, Config.mission.startMoney)
    TriggerClientEvent("store-robbery:client:balance", src, getBalance(src))
    TriggerClientEvent("store-robbery:client:missionResult", src, "started")
    print("mission restarted (getaway car destroyed)", src)
end)