-- Run from the project root using texlua tests/trade-integration.lua.
-- Set up two independent client environments using the normal booking UI.
local Client=dofile("tests/client.lua")
local cases,checks,failures=0,0,{}
local function eq(actual,expected,label)
    checks=checks+1
    assert(actual==expected,("%s: expected %s, got %s"):format(label or "value",tostring(expected),tostring(actual)))
end
local function test(name,fn)
    cases=cases+1
    local ok,err=xpcall(fn,debug.traceback)
    if not ok then failures[#failures+1]=name.."\n"..err end
end
local function click(b)
    assert(b:IsVisible() and b:IsEnabled(),"button unavailable")
    b:RunScript("OnMouseDown","LeftButton")
    b:RunScript("OnMouseUp","LeftButton")
    b:Click()
end
local function transfer(src,dst)
    local delivered={}
    for _,p in ipairs(src:drain()) do
        if p.channel=="WHISPER" and p.target==dst.name
        or p.channel=="CHANNEL" and p.channelName and p.channelName==dst.channelName
        or p.channel=="GUILD" and dst.guild
        or p.channel=="PARTY" and dst.ns.member(src.ns.me) then
            dst:receive(p)
            table.insert(delivered,p)
        end
    end
    return delivered
end
local function user(name,opts)
    opts=opts or {}
    local original=opts.setup
    opts.setup=function(sim)
        if original then original(sim) end
        local e=sim.env
        e.hooksecurefunc=function(name,callback)
            local native=e[name]
            e[name]=function(...)
                local res=native(...)
                callback(...)
                return res
            end
        end
    end
    local c=Client.new(name,opts):login()
    c.ui=c.ns.ui
    return c
end
local function buyer(name)
    local c=user(name or "Pepa Bunny")
    c.env.SlashCmdList.WURK("")
    c.ui.search:Input("CruSAder")
    click(c.ui.rows[1])
    assert(c.ns.query.id==20034)
    return c
end
local function seller()
    local c=user("Pepa Mint",{profession=333,recipes={[20034]=true,[13898]=true},subzone="Trade District",x=.55,y=.66})
    click(c.env.WurkButton)
    click(c.ui.workTab)
    assert(c.ui.professions[1].count:GetText()=="Scan")
    c.env.C_TradeSkillUI.OpenTradeSkill=function(line)
        assert(line==333)
        c:event("TRADE_SKILL_SHOW")
        c:event("TRADE_SKILL_LIST_UPDATE")
    end
    click(c.ui.professions[1])
    c:step(.5)
    c:event("TRADE_SKILL_CLOSE")
    assert(c.ui.professions[1].count:GetText()=="2 recipes")
    c.ui.fee:Input("2,50")
    click(c.ui.toggle)
    assert(c.ns.online and c.ns.db.fee==250)
    click(c.env.WurkButton)
    assert(not c.ns.visible and c.ns.online)
    c:drain()
    return c
end
local function quote(b,s)
    transfer(b,s)
    transfer(s,b)
    local row=b.ui.rows[1]
    assert(row:IsVisible() and row.nameText:GetText()==s.name and row.fee:GetText()=="2g 50s")
    return row
end
local function booked()
    local b,s=buyer(),seller()
    click(quote(b,s))
    local request=transfer(b,s)[1]
    transfer(s,b)
    assert(b.ns.order and s.ns.order and b.ns.order.received)
    return b,s,request
end
local function join(b,s)
    b:event("PARTY_INVITE_REQUEST",s.name)
    s:setGroup({b.name})
    b:setGroup({s.name})
    s:step(.7)
    b:step(.7)
    transfer(s,b)
    transfer(b,s)
    assert(s.ns.order.joined and b.ns.order.joined)
end

-- WoW can accept a request without opening its frame immediately. Keep those
-- actions separate and record even protected calls swallowed by a pcall.
local function watch(c)
    local e=c.env
    c.cancelled,c.closed,c.confirmed=0,0,0
    e.ERR_ALREADY_TRADING="You are already trading"
    e.TradeFrame=e.CreateFrame("Frame",nil,e.UIParent)
    e.TradeFrame:Hide()
    e.StaticPopup_FindVisible=function(kind)
        if kind=="TRADE" then return c.popup end
    end
    e.StaticPopup_Visible=function(kind) return e.StaticPopup_FindVisible(kind)~=nil end
    e.CancelTrade=function()
        c.cancelled=c.cancelled+1
        c:event("TRADE_REQUEST_CANCEL")
    end
    e.CloseTrade=function() c.closed=c.closed+1 end
    e.AcceptTrade=function() c.confirmed=c.confirmed+1 end
    e.C_SecureTransfer={AcceptTrade=e.AcceptTrade}
end
local function paired()
    local b,s=booked()
    join(b,s)
    for _,c in ipairs({b,s}) do
        watch(c)
        c.inRange=true
        c:step(.65)
    end
    return b,s
end
local function tryTrade(c)
    local button=c.ui.job.primary
    if button:IsVisible() and button:IsEnabled() then
        click(button)
        return true
    end
    return false
end
local function pending()
    local b,s=paired()
    click(s.ui.job.primary)
    eq(#s.trades,1,"first request")
    eq(s.trades[1],"party1","trade unit")
    return b,s
end
local function untouched(c)
    eq(c.cancelled,0,"cancelled another trade")
    eq(c.closed,0,"closed another trade")
    eq(c.begins,0,"answered the native request")
    eq(c.confirmed,0,"accepted the transaction")
end

test("double click while waiting for server",function()
    local b,s=pending()
    tryTrade(s)
    s:step(1.1)
    tryTrade(s)
    s:step(2)
    eq(#s.trades,1,"duplicate trade before TRADE_SHOW")
    untouched(s)
end)

test("buyer and crafter press before messages or trade frame arrive",function()
    local b,s=paired()
    tryTrade(b)
    tryTrade(s)
    transfer(b,s)
    transfer(s,b)
    for i=1,4 do
        b:step(.7)
        s:step(.7)
        transfer(b,s)
        transfer(s,b)
    end
    eq(#b.trades,0,"buyer initiated a competing trade")
    eq(#s.trades,1,"crafter should issue only one request")
    untouched(b)
    untouched(s)
end)

test("buyer request reaches crafter before automatic proximity trigger",function()
    local b,s=paired()
    click(b.ui.job.primary)
    eq(#b.trades,0,"buyer initiated trade")
    local packets=transfer(b,s)
    eq(#s.trades,1,"buyer request did not reach the crafter")
    for _,packet in ipairs(packets) do s:receive(packet) end
    s:step(4)
    eq(#s.trades,1,"replayed request or automatic attempt opened another trade")
    untouched(b)
    untouched(s)
end)

test("buyer request in flight as crafter opens automatically",function()
    local b,s=paired()
    click(b.ui.job.primary)
    s:step(3)
    eq(#s.trades,1,"crafter proximity trigger")
    transfer(b,s)
    s:step(2)
    eq(#s.trades,1,"delayed buyer request reopened trade")
    eq(#b.trades,0,"buyer initiated trade")
    untouched(s)
end)

test("blocked proximity call falls back to one manual click",function()
    local b,s=paired()
    local initiate=s.env.InitiateTrade
    local blocked=0
    s.env.InitiateTrade=function()
        blocked=blocked+1
        s:event("ADDON_ACTION_BLOCKED","Wurk","InitiateTrade()")
    end
    s:step(12)
    eq(blocked,1,"repeated blocked attempts")
    untouched(s)
    s.env.InitiateTrade=initiate
    click(s.ui.job.primary)
    eq(#s.trades,1,"manual fallback")
end)

test("already trading without a window waits for a deliberate reset",function()
    local b,s=pending()
    s:event("UI_ERROR_MESSAGE",237,s.env.ERR_ALREADY_TRADING)
    s:step(1)
    tryTrade(s)
    s:step(9)
    untouched(s)
    eq(#s.trades,1,"retry before reset")
    click(s.ui.job.primary)
    eq(s.cancelled,1,"reset did not withdraw stale trade")
    eq(#s.trades,1,"reset and retry collided")
    s:step(3)
    click(s.ui.job.primary)
    eq(#s.trades,2,"retry after reset")
end)

test("native confirmation stays in control for both players",function()
    local b,s=paired()
    for _,c in ipairs({b,s}) do
        c.popup={}
        c:event("TRADE_REQUEST",c==b and s.name or b.name)
        c:step(3)
        eq(#c.trades,0,"competing request while popup was visible")
        eq(c.hiddenPopup=="TRADE",false,"hid trade confirmation")
        untouched(c)
    end
end)

test("one unanswered request expires after eight seconds",function()
    local b,s=pending()
    s:step(7.7)
    eq(s.cancelled,0,"premature withdrawal")
    s:step(1.2)
    eq(s.cancelled,1,"unanswered request never retracted")
    s:step(12)
    eq(#s.trades,1,"timer reissued a request")
    eq(s.cancelled,1,"duplicate withdrawal")
    eq(s.ns.order.trades,0,"aborted trade credited")
    click(s.ui.job.primary)
    eq(#s.trades,2,"manual retry after timeout")
end)

for _,kind in ipairs({"incoming","popup","window","TRADE_SHOW","TRADE_UPDATE"}) do
    test("timeout respects "..kind,function()
        local b,s=pending()
        s:step(6.5)
        if kind=="incoming" then
            s:event("TRADE_REQUEST","Pepa Honey")
        elseif kind=="popup" then
            s.popup={}
        elseif kind=="window" then
            s.env.TradeFrame:Show()
        else
            s.tradePartner=b.name
            s:event(kind)
        end
        s:step(4)
        untouched(s)
        eq(#s.trades,1,"replacement request")
    end)
end

for _,event in ipairs({"TRADE_SHOW","TRADE_UPDATE"}) do
    test("busy error followed by "..event.." during recovery",function()
        local b,s=pending()
        s:event("UI_ERROR_MESSAGE",237,s.env.ERR_ALREADY_TRADING)
        s:step(.4)
        untouched(s)
        s.tradePartner="Pepa Honey"
        s:event(event)
        s:step(2)
        s:closeTrade(true)
        s:step(9)
        untouched(s)
        eq(s.ns.order.trades,0,"unrelated exchange counted")
    end)
end

for _,event in ipairs({"TRADE_REQUEST_CANCEL","TRADE_CLOSED"}) do
    test(event.." blocks immediate retry and permits a later click",function()
        local b,s=pending()
        if event=="TRADE_CLOSED" then s:openTrade(b.name) end
        s:event(event)
        s.tradePartner=nil
        tryTrade(s)
        s:step(1.3)
        tryTrade(s)
        eq(#s.trades,1,"early retry")
        s:step(1.5)
        click(s.ui.job.primary)
        eq(#s.trades,2,"retry still blocked")
        s:step(5.8)
        untouched(s) -- The first request's timeout must not cancel the second.
    end)
end

test("trade is only counted after real confirmation, never accepted by Wurk",function()
    local b,s=pending()
    for _,c in ipairs({b,s}) do
        c.env.TradeFrame:Show()
        c:openTrade(c==b and s.name or b.name)
        c:event("TRADE_UPDATE")
        c:event("TRADE_ACCEPT_UPDATE",1,1)
        c:step(9)
        eq(c.ns.order.trades,0,"premature completion")
        untouched(c)
        c.env.TradeFrame:Hide()
        c:closeTrade(true)
        c:event("UI_INFO_MESSAGE",231,c.env.ERR_TRADE_COMPLETE)
        eq(c.ns.order.trades,1,"duplicate or missing completion")
        untouched(c)
    end
end)

test("buyer requests next trade after a quick material handoff",function()
    local b,s=paired()
    click(b.ui.job.primary)
    transfer(b,s)
    eq(#s.trades,1,"materials")
    b:openTrade(s.name) s:openTrade(b.name)
    b:closeTrade(true) s:closeTrade(true)
    b:step(2.6) s:step(2.6)
    click(b.ui.job.primary)
    transfer(b,s)
    eq(#s.trades,2,"enchant")
    eq(#b.trades,0,"client opened a duplicate")
end)

test("manual third-party request supersedes our timeout",function()
    local b,s=pending()
    s:step(4)
    s.env.InitiateTrade("party2")
    s:step(9)
    untouched(s)
end)

test("unknown NPC name at SHOW is resolved at UPDATE",function()
    local b,s=pending()
    s.env.TradeFrame:Show()
    s:event("TRADE_SHOW")
    s.tradePartner=b.name
    s:event("TRADE_UPDATE")
    eq(s.ns.order.trading,true,"late name")
    s:event("UI_INFO_MESSAGE",231,s.env.ERR_TRADE_COMPLETE)
    s:event("TRADE_UPDATE")
    s.env.TradeFrame:Hide()
    s:closeTrade(true)
    eq(s.ns.order.trades,1,"trade completion with updates")
    untouched(s)
end)

test("game busy with no Wurk call never cancels on its own",function()
    local b,s=paired()
    b:event("UI_ERROR_MESSAGE",237,b.env.ERR_ALREADY_TRADING)
    b:step(10)
    untouched(b)
    eq(b.ui.job.action:GetText(),"Reset trade","explicit reset available")
    click(b.ui.job.primary)
    eq(b.cancelled,1,"explicit reset")
    eq(#b.trades,0,"no hidden retry")
end)

for _,err in ipairs(failures) do print(err) end
print(("Pending trade: %d/%d cases passed, %d checks"):format(cases-#failures,cases,checks))
assert(#failures==0,"pending trade test failed")
