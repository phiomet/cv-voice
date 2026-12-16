fx_version 'cerulean'
game 'gta5'

name 'cv-voice'
description 'Proximity voice, phone, radio and megaphone via TeamSpeak 3 / Positionsabhängige Sprache über TeamSpeak 3'
author 'phiomet'
version '0.4.0'
repository 'https://github.com/phiomet/cv-voice'

lua54 'yes'

ui_page 'nui/index.html'

files {
    'nui/index.html',
    'nui/radio.html',
    'nui/radio.svg',
}

shared_scripts {
    'config.lua',
    'locales.lua',
    'bridge/shared.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/main.lua',
    'client/radio.lua',
    'client/radio_app.lua',
    'client/environment.lua',
}

server_scripts {
    'server/config.lua',
    'bridge/server.lua',
    'server/main.lua',
    'server/radio.lua',
    'server/megaphone.lua',
}
