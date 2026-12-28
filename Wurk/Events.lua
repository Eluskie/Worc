local _, W = ...
local events = CreateFrame("Frame")
local ready, timer, tick = false,0,0

local function handle(_,event,...)
    if event == "PLAYER_LOGIN" then
        if ready then return end
        W.init()
        W.connect()
        W.build()
        ready = true
        events:SetScript("OnUpdate",function(_,dt)
            timer = timer+dt
            if timer < .5 then return end
            timer = 0
            tick = (tick+1)%2
            if tick == 0 then W.network() end
            if W.order then W.orderTick()
            elseif W.visible and tick == 0 and not W.combat() then W.draw() end
        end)
        return
    end
    if not ready then return end
    if event == "CHAT_MSG_ADDON" then W.receive(...)
    elseif event == "CHAT_MSG_CHANNEL_NOTICE" then W.channelNotice(...)
    elseif event == "PARTY_INVITE_REQUEST" then W.partyInvite(...)
    elseif event == "GROUP_ROSTER_UPDATE" then W.orderTick()
    elseif event == "GUILD_ROSTER_UPDATE" or event == "PLAYER_GUILD_UPDATE" then
        if W.query then W.guildRoster(event == "PLAYER_GUILD_UPDATE") end
        if W.visible and not W.combat() then W.draw() end
    elseif event == "TRADE_REQUEST" then W.tradeRequest(...)
    elseif event == "TRADE_SHOW" or event == "TRADE_UPDATE" then W.tradeShow()
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then W.tradeBlocked(...)
    elseif event == "TRADE_CLOSED" then W.tradeClose(false)
    elseif event == "TRADE_REQUEST_CANCEL" then W.tradeClose(true)
    elseif event == "UI_INFO_MESSAGE" or event == "UI_ERROR_MESSAGE" then W.tradeInfo(...)
    elseif event == "TRADE_SKILL_SHOW" then
        W.book = true
        W.scheduleScan()
    elseif event == "TRADE_SKILL_CLOSE" then W.book = false
    elseif event == "TRADE_SKILL_LIST_UPDATE" or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" or event == "NEW_RECIPE_LEARNED" then
        if W.book then W.scheduleScan() end
    elseif event == "SKILL_LINES_CHANGED" then
        if not W.pendingSkills then
            W.pendingSkills = true
            C_Timer.After(1,function()
                W.pendingSkills = nil
                local before = W.skills
                W.refreshSkills()
                -- After dropping a profession, relearning it requires a fresh scan.
                for line in pairs(before) do
                    if not W.skills[line] then W.db.skills[line] = nil end
                end
                if W.online and not W.canWork() then W.availability(false) end
                W.draw()
            end)
        end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
        W.me = W.key(W.unit("player"))
        if W.book then W.scheduleScan() end
        W.network()
        W.draw()
    elseif event == "PLAYER_LOGOUT" then
        if W.order then W.tell("C") end
        if W.online then W.withdraw() end
    end
end
events:SetScript("OnEvent",handle)
for _,event in ipairs({
    "PLAYER_LOGIN","PLAYER_ENTERING_WORLD","PLAYER_LOGOUT","CHAT_MSG_ADDON","CHAT_MSG_CHANNEL_NOTICE",
    "PARTY_INVITE_REQUEST","GROUP_ROSTER_UPDATE","GUILD_ROSTER_UPDATE","PLAYER_GUILD_UPDATE",
    "TRADE_REQUEST","TRADE_SHOW","TRADE_UPDATE",
    "ADDON_ACTION_BLOCKED","ADDON_ACTION_FORBIDDEN",
    "TRADE_CLOSED","TRADE_REQUEST_CANCEL","UI_INFO_MESSAGE","UI_ERROR_MESSAGE",
    "TRADE_SKILL_SHOW","TRADE_SKILL_CLOSE","TRADE_SKILL_LIST_UPDATE",
    "TRADE_SKILL_DATA_SOURCE_CHANGED","NEW_RECIPE_LEARNED","SKILL_LINES_CHANGED","PLAYER_REGEN_ENABLED"
}) do events:RegisterEvent(event) end
