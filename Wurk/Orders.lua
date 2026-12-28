local _, W = ...
local read = W.read
local serial, inTrade = 0, false
local trade = {incoming=0,after=0}

local function makeOrder(seller, sender, key, q)
    local now = GetTime()
    local o = {seller=seller, sender=sender, key=key, name=W.name(sender), id=q.id, fee=q.fee,
        sid=q.sid, tag=q.tag, place=q.place, since=now, expires=now+45, wasSolo=not IsInGroup(),
        received=seller, trades=0, nextPos=now, lastInvite=-10}
    W.order = o
    W.watchFeedback(o)
    if W.beginOrderUI then W.beginOrderUI() end
    return o
end
function W.tell(op,extra)
    local o = W.order
    if not o then return end
    return W.whisper(o.sender, op..":"..o.sid..":"..o.tag..(extra and ":"..extra or ""), true)
end
local function request(o)
    o.sent = GetTime()
    W.tell("B",o.id..":"..o.fee)
end
function W.request(offer)
    if not offer or offer.guildOnly then return end
    if W.order or W.blocked(offer.key) or W.flagged(offer) or not W.current(offer) or W.combat() then return end
    if IsInGroup() and not W.member(offer.key) then W.message("Already grouped") return end
    local o = makeOrder(false, offer.sender, offer.key, offer)
    o.seenIssues=offer.seenIssues
    request(o)
    if W.online then W.withdraw() end
    W.draw()
end
function W.invite()
    local o = W.order
    if not o or not o.seller or W.combat() or W.flagged(o) or W.member(o.key) or GetTime()-o.lastInvite < 3 then return end
    if IsInGroup() and (IsInRaid() or not UnitIsGroupLeader("player") or GetNumGroupMembers() >= 5) then return end
    o.lastInvite = GetTime()
    local fn = C_PartyInfo and C_PartyInfo.InviteUnit or InviteUnit
    if fn then pcall(fn, o.sender) end
end
function W.take(sender,key,q)
    local o = makeOrder(true, sender, key, q)
    W.tell("A")
    W.withdraw()
    if not W.member(key) then W.invite() end
    W.open()
    W.orderTick()
end

local function dismiss(o, version)
    if version ~= serial or W.order ~= o or not o.joined or not StaticPopup_FindVisible then return end
    local popup = read(StaticPopup_FindVisible,"PARTY_INVITE")
    if popup and StaticPopup_Hide then
        popup.inviteAccepted = 1
        pcall(StaticPopup_Hide,"PARTY_INVITE")
    end
end
function W.partyInvite(name)
    serial = serial + 1
    local o = W.order
    if not o or o.seller or o.joined or o.accepted or W.flagged(o) or W.combat() or IsInGroup() or
        W.key(name) ~= o.key or GetTime() >= o.expires or not AcceptGroup then return end
    o.serial = serial
    local ok, accepted = pcall(AcceptGroup)
    o.accepted = ok and accepted ~= false
    -- Wait for the roster to confirm the invitation. A blocked call must leave the native dialog available.
    local v = serial
    C_Timer.After(0.25, function() dismiss(o,v) end)
end

function W.endJob(reason, notify, leave)
    local o = W.order
    if not o then return end
    W.leaveTrade(o)
    if notify then W.tell(reason == "Done" and "D" or "C") end
    W.order = nil
    W.watchFeedback(nil)
    if W.finishOrderUI then W.finishOrderUI(o) end
    if leave and o.wasSolo and o.joined and GetNumGroupMembers() == 2 and W.member(o.key) and not W.combat() then
        local fn = C_PartyInfo and C_PartyInfo.LeaveParty or LeaveParty
        if fn then pcall(fn) end
    end
    if W.online then W.notify = true end
    if not o.seller then W.find(reason ~= "Done" and o.id or nil) end
    if reason and reason ~= "Done" then W.message(reason) else W.draw() end
end
function W.orderMessage(t)
    local op, o = t[1], W.order
    if op == "J" then W.askTrade(o,t)
    elseif op == "P" and #t == 8 then
        local p = W.parsePlace(t,4)
        if p then o.place = p end
    elseif #t == 3 then
        if op == "A" and not o.seller then o.received = true
        elseif op == "N" and not o.seller and not o.received and not o.joined then W.endJob("Unavailable")
        elseif op == "C" then W.endJob("Cancelled")
        elseif op == "D" and o.joined then W.endJob("Done") end
    end
end
function W.openRecipe()
    local o = W.order
    if o and o.seller and not W.combat() and C_TradeSkillUI then
        if C_TradeSkillUI.OpenRecipe then pcall(C_TradeSkillUI.OpenRecipe,o.id)
        elseif C_TradeSkillUI.OpenTradeSkill then pcall(C_TradeSkillUI.OpenTradeSkill,W.recipes[o.id][1]) end
    end
end

-- Only the crafter sends a native request. The buyer's button asks that
-- crafter, using the same sender and booking IDs as the rest of the order.
-- InitiateTrade returns before TRADE_SHOW, including when no window ever opens.
local WAIT,REST = 8,2
local function shown()
    return TradeFrame and read(TradeFrame.IsShown,TradeFrame)==true
end
local function popup()
    if read(StaticPopup_Visible,"TRADE") then return true end
    local f=read(StaticPopup_FindVisible,"TRADE")
    return f and f.which=="TRADE" and read(f.IsShown,f)~=false
end
local function occupied()
    return inTrade or shown() or popup() or GetTime()<trade.incoming
end
W.tradeOccupied = occupied
local function clearRequest(o)
    trade.out=nil
    if o then o.wait,o.requested,o.reset=nil,nil,nil end
end
local function pause()
    trade.after=GetTime()+REST
end
-- Never close a visible trade or an incoming offer. After a collision the
-- earlier request could belong to the player, so only a click can reset it.
local function withdraw(o,manual)
    if not o or o~=W.order or W.combat() or occupied() then return end
    if not manual and (not trade.out or trade.out.order~=o or o.reset) then return end
    if manual and not o.reset then return end
    clearRequest(o)
    pause()
    local ok=CancelTrade and pcall(CancelTrade)
    if not ok then o.reset=GetTime()+REST end
end
function W.leaveTrade(o)
    if trade.out and trade.out.order==o then withdraw(o,false) end
    clearRequest(o)
end
function W.tradeState(o)
    if o.trading then return "Trading" end
    if inTrade or shown() then return "Trade in progress" end
    if occupied() then return "Trade requested" end
    local now=GetTime()
    if o.reset then return now>=o.reset and "Reset trade" or "Waiting..." end
    if trade.out or (o.wait and o.wait>now) then return "Waiting..." end
    if now<trade.after then return "Cooling" end
end
local function startTrade(o,automatic)
    if not o or not o.seller or not o.joined or W.flagged(o) or W.combat() or W.tradeState(o) then return end
    local u=W.member(o.key)
    if not u or read(CheckInteractDistance,u,2)~=true then return end
    o.tried=true
    if automatic and trade.clickOnly then return end
    if not InitiateTrade then return end
    local pending={order=o,at=GetTime()}
    trade.out=pending
    o.requested=nil
    -- Establish ownership before the native call. Events may fire synchronously.
    trade.sending=true
    local ok,res=pcall(InitiateTrade,u)
    trade.sending=nil
    if (not ok or W.plain(res)==false) and trade.out==pending then
        trade.out=nil
        if automatic then trade.clickOnly=true end
        o.requested=GetTime()+WAIT
    end
    W.draw()
end
-- A manual request from the game menu or another addon is never ours to
-- retract, even if it replaced our pending request before TRADE_SHOW.
if hooksecurefunc and InitiateTrade then
    pcall(hooksecurefunc,"InitiateTrade",function()
        if trade.sending or inTrade or not W.order then return end
        trade.out=nil
        if not W.order.reset then trade.incoming=GetTime()+WAIT end
        W.order.tried=true
    end)
end
function W.trade()
    local o=W.order
    if not o or not o.joined or W.flagged(o) or W.combat() then return end
    local state=W.tradeState(o)
    if state=="Reset trade" then
        withdraw(o,true)
    elseif not state then
        if o.seller then startTrade(o,false)
        else
            local u=W.member(o.key)
            if not u or read(CheckInteractDistance,u,2)~=true then return end
            o.wait=GetTime()+WAIT
            if not W.tell("J",o.trades..":"..W.token()) then o.wait=nil end
        end
    end
    W.draw()
end
function W.askTrade(o,t)
    if not o.seller or not o.joined or W.combat() or #t~=5 or
        W.number(t[4],9999)~=o.trades or not W.number(t[5],99999999) or o.lastAsk==t[5] then return end
    o.lastAsk=t[5]
    if W.tradeState(o) or GetTime()-(o.askedAt or -100)<WAIT then return end
    o.askedAt=GetTime()
    o.requested=GetTime()+WAIT
    startTrade(o,true)
    W.draw()
end
function W.tradeBlocked(addon,fn)
    if W.plain(addon)~="Wurk" or type(W.plain(fn))~="string" or not fn:find("InitiateTrade",1,true) then return end
    trade.clickOnly=true
    local o=W.order
    if o and trade.out and trade.out.order==o then
        trade.out=nil
        o.requested=GetTime()+WAIT
        W.draw()
    end
end
function W.tradeRequest(name)
    -- WoW owns the Yes/No popup. Any incoming trade supersedes our timeout,
    -- including one from a different player while our request was travelling.
    if inTrade or shown() then return end
    local o=W.order
    clearRequest(o)
    trade.incoming=GetTime()+WAIT
    if o and W.key(name)==o.key then o.tried=true end
    W.draw()
end
local function matches(o)
    local u=W.member(o.key)
    return (u and read(UnitIsUnit,"NPC",u)==true) or W.key(W.unit("NPC"))==o.key
end
function W.tradeShow()
    local o=W.order
    if not inTrade then
        trade.opened=GetTime()
        inTrade=true
        trade.incoming=0
        clearRequest(o)
        if o then o.closed,o.trading,o.counted=nil,false,false end
    end
    -- NPC can be missing on the initial event. Do not reset the completion
    -- latch on the TRADE_UPDATE events for the same window.
    if o and o.joined and not o.trading and matches(o) then
        o.trading,o.tried=true,true
    end
    W.draw()
end
function W.tradeClose(cancelled)
    if cancelled and (inTrade or shown()) then return end
    local o=W.order
    inTrade,trade.incoming=false,0
    clearRequest(o)
    pause()
    if not o then return end
    if o.trading then o.closed=GetTime() end
    o.trading=false
    W.draw()
end
function W.tradeInfo(a,b)
    local o,msg=W.order,W.plain(b) or W.plain(a)
    if not o or not msg then return end
    if msg==ERR_ALREADY_TRADING or msg=="You are already trading" or msg=="You are already trading." then
        if o.joined and not inTrade and not shown() and not popup() then
            trade.out=nil
            o.tried=true
            o.reset=GetTime()+REST
            W.draw()
        end
        return
    end
    if msg==ERR_TRADE_CANCELLED or msg==ERR_TRADE_TOO_FAR or msg==ERR_TRADE_TARGET_DEAD then
        if not inTrade and not shown() then W.tradeClose(true) end
        if msg==ERR_TRADE_CANCELLED then o.closed=nil end
        return
    end
    if msg==ERR_TRADE_COMPLETE and not o.counted and (o.trading or (o.closed and GetTime()-o.closed<4)) then
        -- Materials can be the first of two trades. Only the game confirms one.
        o.counted=true
        o.askedAt=nil
        o.trades=o.trades+1
        W.recordTrade(o)
        o.expires=GetTime()+900
        W.draw()
    end
end
local function checkTrade(o,now)
    if inTrade and TradeFrame and read(TradeFrame.IsShown,TradeFrame)==false and now-trade.opened>1
        and not W.unit("NPC") then
        W.tradeClose(false)
    end
    if trade.out then
        if occupied() then
            trade.out=nil
        elseif now-trade.out.at>=WAIT or not W.member(o.key) then
            withdraw(o,false)
        end
    end
end
function W.orderTick()
    local o, now = W.order, GetTime()
    if not o or W.combat() then return end
    checkTrade(o,now)
    if now >= o.expires and not inTrade then W.endJob("Expired",true) return end
    local u = W.member(o.key)
    if u and (o.seller or o.received or o.accepted) then
        if not o.joined then
            o.joined, o.expires = true, now+900
            if o.serial then dismiss(o,o.serial) end
        end
        o.lost = nil
        local near = read(CheckInteractDistance,u,2)
        o.near = near
        if o.seller and not o.tried and near==true and not W.tradeState(o) then
            o.nearSince = o.nearSince or now
            if now-o.nearSince >= 2 then startTrade(o,true) end
        else o.nearSince = nil end
    elseif o.joined then
        o.lost = o.lost or now
        if now-o.lost >= 3 then W.endJob(o.trades > 0 and "Done" or "Left group") return end
    elseif not o.seller and not o.received and not o.accepted then
        if now-o.since > 12 then W.endJob("No response",true) return end
        if now-o.sent >= 4 then request(o) end
    end
    if o.received and now >= o.nextPos then
        local p = W.position()
        if p ~= o.previous and W.tell("P",p) then o.previous = p end
        o.nextPos = now + 5
    end
    W.draw()
end
