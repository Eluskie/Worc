-- Run from the project root using texlua tests/connection.lua.
-- Drive the slash command, real UI and events. Route only WoW addon packets;
-- matching local channel IDs alone do not imply shared channel membership.
local Client=dofile("tests/client.lua")
local cases,checks,failures=0,0,{}
local function check(ok,msg)
    checks=checks+1
    assert(ok,msg)
end
local function eq(got,want,label)
    check(got==want,("%s: expected %s, got %s"):format(label,tostring(want),tostring(got)))
end
local function test(label,fn)
    cases=cases+1
    local ok,reason=pcall(fn)
    if not ok then failures[#failures+1]=label.." — "..tostring(reason) end
end
local function client(name,opt)
    opt=opt or {}
    local c=Client.new(name,{
        guild=opt.guild~=nil, noChannel=opt.noChannel, recipes=opt.recipes or {},
        channelID=opt.slot, setup=function(v)
            v.pool,v.guildKey=opt.pool or "EU-A",opt.guild
            v.attempts={}
            local chat=v.env.C_ChatInfo
            if opt.noPrefix then chat.RegisterAddonMessagePrefix=function() return 3 end end
            local send=chat.SendAddonMessage
            chat.SendAddonMessage=function(p,text,kind,target)
                v.attempts[kind]=(v.attempts[kind] or 0)+1
                if kind=="CHANNEL" and opt.reject then return 7 end
                return send(p,text,kind,target)
            end
        end
    }):login()
    c.ui=c.ns.ui
    return c
end
local function buyer(opts)
    local c=client("Pepa Bunny",opts)
    c.env.SlashCmdList.WURK("")
    c.ui.search:Input("Crusader")
    c.ui.rows[1]:Click()
    assert(c.ui.recipeName:GetText()=="Crusader" and c.ui.back:IsVisible())
    return c
end
local function seller(opts)
    opts=opts or {}
    opts.recipes=opts.recipes or {[20034]=true}
    opts.slot=opts.slot or 6
    local c=client("Iris Ash",opts)
    c:event("TRADE_SKILL_SHOW")
    c:event("TRADE_SKILL_LIST_UPDATE")
    c:step(1)
    c:event("TRADE_SKILL_CLOSE")
    c.env.WurkButton:Click()
    c.ui.workTab:Click()
    c.ui.fee:Input("4.25")
    c.ui.toggle:Click()
    assert(c.ui.dot:IsVisible(),"seller setup failed")
    c.env.WurkButton:Click()
    -- This provider was already working before the buyer opened the phone.
    c:step(5)
    c:drain()
    return c
end
local function transmit(a,b,cut)
    for _,packet in ipairs(a:drain()) do
        if not cut then
            local kind=packet.channel
            local allowed=(kind=="WHISPER" and packet.target==b.name)
                or (kind=="GUILD" and a.guildKey and a.guildKey==b.guildKey)
                or (kind=="CHANNEL" and a.pool==b.pool and b.channelName and packet.channelName==b.channelName)
            if (kind=="GUILD" or kind=="CHANNEL") and a.prefixes[packet.prefix] then a:receive(packet) end
            if allowed and b.prefixes[packet.prefix] then
                if kind=="WHISPER" then b.whispers=(b.whispers or 0)+1 end
                b:receive(packet)
            end
        end
    end
end
local function run(b,s,seconds,cut)
    for _=1,math.ceil(seconds*10) do
        transmit(b,s,cut)
        transmit(s,b,cut)
        b:step(.1)
        s:step(.1)
    end
end
local function listed(b,expected)
    check(b.ui.phone:IsVisible() and b.ui.back:IsVisible(),"active search was closed")
    local found=0
    for _,row in ipairs(b.ui.rows) do
        if row:IsVisible() then
            found=found+1
            eq(row.nameText:GetText(),"Iris Ash","seller name")
            eq(row.fee:GetText(),"4g 25s","service fee")
        end
    end
    eq(found,expected and 1 or 0,"visible providers")
end
local function isolated()
    local b=buyer({pool="EU-1",guild="A"})
    local s=seller({pool="EU-2",guild="B"})
    run(b,s,4)
    listed(b,false)
    return b,s
end

test("valid channel with no provider",function()
    local b=buyer()
    b:step(7)
    eq(b.ui.empty:GetText(),"No replies yet","quiet channel")
end)
test("invalid channel despite assigned local ID",function()
    local b=buyer({reject=true})
    b:step(7)
    check((b.attempts.CHANNEL or 0)>0,"no channel send attempted")
    eq(b.ui.empty:GetText(),"Channel unavailable","rejected channel")
end)
test("rejected channel still permits guild delivery",function()
    local b=buyer({reject=true,guild="G"})
    b:step(7)
    check((b.attempts.GUILD or 0)>0,"guild fallback not attempted")
    eq(b.ui.empty:GetText(),"No replies yet","accepted guild route")
    local s=seller({pool="EU-2",guild="G",reject=true})
    run(b,s,16)
    listed(b,true)
end)
test("prefix registration exhausted",function()
    local b=buyer({noPrefix=true,guild="G"})
    b:step(7)
    eq(b.ui.empty:GetText(),"Messaging unavailable","unregistered prefix")
end)
for _,notice in ipairs({false,true}) do
    test("admission delayed 2.8s "..(notice and "with YOU_JOINED" or "without notice"),function()
        local s,b=seller(),buyer()
        run(b,s,2.8,true)
        check(b.channelName and b.channelID>0,"client has no local channel ID")
        listed(b,false)
        if notice then
            b:event("CHAT_MSG_CHANNEL_NOTICE","YOU_JOINED","","",b.channelID..". "..b.channelName,
                "","",0,b.channelID,b.channelName)
        end
        run(b,s,notice and 4 or 7)
        listed(b,true)
    end)
end
test("diagnostics identify Wurk",function()
    local b=buyer()
    b.env.SlashCmdList.WURK("test")
    b:step(5)
    check(table.concat(b.prints," "):find("Wurk",1,true),"diagnostics omitted Wurk")
end)
test("explicit check crosses separate channels and guilds, then withdraws",function()
    local b,s=isolated()
    b.env.SlashCmdList.WURK("test Iris Ash")
    run(b,s,7)
    check((s.whispers or 0)>0 and (b.whispers or 0)>0,"no two-way addon whispers")
    listed(b,true)
    eq(#s.invites,0,"a connectivity check is not a booking")
    s.env.WurkButton:Click()
    s.ui.toggle:Click()
    run(b,s,6)
    listed(b,false)
end)
test("nonexistent target is not a listing",function()
    local b,s=isolated()
    b.env.SlashCmdList.WURK("test Iris Oak")
    run(b,s,9)
    listed(b,false)
    eq(s.whispers or 0,0,"addressed wrong person")
end)
test("contactable crafter without requested skill is not listed",function()
    local b=buyer({pool="EU-1"})
    local s=seller({pool="EU-2",recipes={[13898]=true}})
    b.env.SlashCmdList.WURK("test Iris Ash")
    run(b,s,7)
    check((s.whispers or 0)>0,"direct check did not reach provider")
    listed(b,false)
end)
test("away provider remains hidden",function()
    local b,s=isolated()
    s.afk=true
    s:event("PLAYER_FLAGS_CHANGED","player")
    b.env.SlashCmdList.WURK("test Iris Ash")
    run(b,s,8)
    listed(b,false)
    eq(#s.invites,0,"away crafter invited buyer")
end)
test("interrupted direct connection expires without a withdrawal",function()
    local b,s=isolated()
    b.env.SlashCmdList.WURK("test Iris Ash")
    run(b,s,7)
    listed(b,true)
    run(b,s,45,true)
    listed(b,false)
end)
test("channel listing expires after crafter goes away",function()
    local b,s=buyer(),seller()
    run(b,s,6)
    listed(b,true)
    s.afk=true
    s:event("PLAYER_FLAGS_CHANGED","player")
    run(b,s,45)
    listed(b,false)
end)
for _,failure in ipairs(failures) do print(failure) end
print(("Connections: %d/%d cases passed, %d checks"):format(cases-#failures,cases,checks))
assert(#failures==0,"connection test failed")
