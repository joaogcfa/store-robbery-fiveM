fx_version 'cerulean'
game 'gta5'

ui_page 'html/phone.html'
file 'html/phone.html'

shared_script 'config.lua'

client_scripts {
    'client/main.lua',
    'client/breakdown.lua',
    'client/getaway.lua',
    'client/weapon_shop.lua',
    'client/safe.lua',
    'client/mission.lua',
    'client/mask.lua',
    'client/phone.lua'
}

server_script 'server/main.lua'