Config = {
    stores = {
        {
            id = 1,
            name = "LTD Little Seoul",
            payout = 1000,
            model = "s_m_m_autoshop_01",
            x = -705.7612,
            y = -913.1068,
            z = 19.2156,
            r = 87.7578,
            respawn = {
                x = -767.5980,
                y = -944.9216,
                z = 17.1660,
                r = 256.0790
            }
        },
        {
            id = 2,
            name = "Liquor Shop",
            model = "s_m_m_autoshop_01",
            x = 1134.1088,
            y = -983.1397,
            z = 46.4159,
            r = 283.2967,
            respawn = {
                x = 1093.0906,
                y = -950.8244,
                z = 46.6770,
                r = 240.8701
            },
            safe = {
                x = 1126.85,
                y = -980.19,
                z = 45.42,
                marker = {
                    x = 1126.82,
                    y = -980.15,
                    z = 44.44
                }
            }
        },
        {
            id = 3,
            name = "Market",
            model = "s_m_m_autoshop_01",
            x = 372.6080,
            y = 328.1206,
            z = 103.5664,
            r = 256.3492,
            respawn = {
                x = 388.3150,
                y = 286.7844,
                z = 103.0098,
                r = 256.0790
            },
            safe = {
                x = 378.07,
                y = 333.31,
                z = 103.57,
                marker = {
                    x = 378.08,
                    y = 333.20,
                    z = 102.59
                }
            }
        }
    },
    robberyPayout = 500,
    handsUpDuration = 8000,
    robberyCooldown = 60000,
    safePayout = 2000,
    items = {
        water = 200,
        burger = 400
    }
}

--Car Breakdown (Veer)
Config.breakdown = {
    debug = false,

    chance = 65,                             -- % chance per robbery
    breakDistanceMin = 150.0,                -- metres driven before it breaks
    breakDistanceMax = 400.0,
    sputterCount = 4,

    limpSpeedMph = 25.0,
    limpPowerMultiplier = 0.5,
    limpEngineHealth = 120.0,                -- lower = thicker smoke
    stallIntervalMin = 20,                   -- seconds
    stallIntervalMax = 30,
    restartHoldTime = 2.0,                   -- seconds
    restartControl = 73,                     -- X
    restartControlName = 'INPUT_VEH_DUCK',

    smokeAsset = 'core',
    smokeEffect = 'ent_amb_smoke_general',
    smokeScale = 1.5,

    repairDistance = 1.8,                    -- metres from the bonnet
    skillHits = 3,
    skillZoneSizes = { 0.22, 0.15, 0.09 },   -- green zone width per hit (0-1)
    skillSpeed = 1.1,
    skillSpeedUp = 0.25,
    failCooldown = 3.0,                      -- seconds

    wantedLevel = 4,

    ditchDistance = 50.0,                    -- metres
    ditchWarnDistance = 30.0,
    storeZoneRadius = 75.0,
}

Config.weaponShop = {
    position = vector3(110.0450, -1949.8994, 20.6405),
    weapons = {
        ["Pistol"] = {
            weapon = "WEAPON_PISTOL",
            price = 500,
            ammo = 72
        },
        ["Micro SMG"] = {
            weapon = "WEAPON_MICROSMG",
            price = 1000,
            ammo = 180
        },
        ["Pump Shotgun"] = {
            weapon = "WEAPON_PUMPSHOTGUN",
            price = 1500,
            ammo = 48
        }
    }
}

Config.mission = {
    startMoney = 500,
    senderName = "Ghayoor Habibi",
    subject = "Rival stores",
    picture = "CHAR_BLOCKED",
    messages = {
        "My shop is empty and that rival of mine keeps growing. ENOUGH! I have a job for you: rob them.",
        "Here's cash for a gun. Buy it at the gun van, it's on your map. Then go steal your first store.",
        "I also saved the getaway car for you. It's parked close to the gun shop. Don't get caught.",
        "3 stores in total. The last 2 have safes, so extra cash for you. Don't embarrass me!"
    },
    firstStoreId = 1,
    wantedLevel = 2
}

Config.mask = {
    model = "p_trev_ski_mask_s",
    x = 0.0,
    y = 0.05,
    z = 0.0,
    rx = 0.0,
    ry = 90.0,
    rz = 180.0
}

Config.getaway = {
    model = 'baller8',                       -- Baller ST-D
    x = -62.8732, y = -1841.1211, z = 26.6753,
    heading = 317.2530,
    plate = 'GHAYOOR',
    primaryColour = 12,                      -- matte black
    secondaryColour = 12,
    windowTint = 1,                          -- pure black
    bulletproof = true,
    bulletproofTyres = true,
    blipSprite = 225,
    blipColour = 3,
    sinkLevel = 0.7,                         -- how far under water (0-1) before the car is lost
    failDelay = 3000,
}