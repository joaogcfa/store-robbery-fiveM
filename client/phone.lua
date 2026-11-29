local phoneOpen = false
local phoneMessages = {}

local function OpenPhone()
    phoneOpen = true
    print("phone open, messages", #phoneMessages)
    SendNUIMessage({
        action = "open",
        sender = Config.mission.senderName,
        subject = Config.mission.subject,
        time = string.format("%02d:%02d", GetClockHours(), GetClockMinutes()),
        messages = phoneMessages
    })
end

local function ClosePhone()
    phoneOpen = false
    print("phone closed")
    SendNUIMessage({ action = "close" })
end

function ClearPhoneMessages()
    phoneMessages = {}
    if phoneOpen then
        OpenPhone()
    end
end

function AddPhoneMessage(message)
    table.insert(phoneMessages, message)
    print("phone message added", #phoneMessages)

    if phoneOpen then
        OpenPhone()
    else
        BeginTextCommandDisplayHelp("STRING")
        AddTextComponentSubstringPlayerName("Press ~b~UP ARROW~s~ to open your phone")
        EndTextCommandDisplayHelp(0, false, false, 5000)
    end
end

RegisterCommand('missionphone', function()
    if IsEntityDead(PlayerPedId()) or IsPauseMenuActive() then
        return
    end

    PlaySoundFrontend(-1, "Menu_Accept", "Phone_SoundSet_Default", true)
    if phoneOpen then
        ClosePhone()
    else
        OpenPhone()
    end
end, false)

RegisterKeyMapping('missionphone', 'Open the mission phone', 'keyboard', 'UP')

CreateThread(function()
    while true do
        Wait(200)
        if phoneOpen and (IsEntityDead(PlayerPedId()) or IsPauseMenuActive()) then
            ClosePhone()
        end
    end
end)
