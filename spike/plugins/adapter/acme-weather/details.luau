local p = require("./adapter.luau").panel("weather", "details")
function onOpen() p.open() end
function onIpc(event, payload) p.ipc(event, payload) end
