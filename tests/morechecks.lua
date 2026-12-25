local C=dofile("tests/client.lua")
local function buyer(opt)
    local c=C.new("Pepa Bunny",opt):login()
    c.env.SlashCmdList.WURK("")
    c.ns.find(20034)
    return c
end
local function seller(opt)
    opt=opt or {}
    opt.recipes=opt.recipes or {[20034]=true}
    local c=C.new("Iris Ash",opt):login()
    c:event("TRADE_SKILL_SHOW") c:step(.5) c:event("TRADE_SKILL_CLOSE")
    c.env.WurkButton:Click()
    c.ns.ui.workTab:Click()
    c.ns.ui.toggle:Click()
    return c
end
local function send(from,to,only)
    for _,p in ipairs(from:drain()) do
        if not only or only==p.channel then
            if p.channel~="WHISPER" or p.target==to.name then to:receive(p) end
        end
    end
end
local function msg(c,s)
    local t=table.concat(c.prints,"\n")
    assert(t:find(s,1,true),t)
end
local function pair(b,s,n)
    for i=1,n*5 do
        send(b,s,"WHISPER") send(s,b,"WHISPER")
        b:step(.2) s:step(.2)
    end
end
local function assertone(b)
    local t=b.ns.results()
    assert(#t==1 and t[1].name=="Iris Ash")
end
do
    local c=seller()
    assert(not c.ns.workSignal())
    send(c,c)
    assert(c.ns.workSignal())
    c.afk=true
    assert(not c.ns.workSignal())
    c.afk=false
    c.env.SlashCmdList.WURK('test')
    send(c,c)
    msg(c,"Channel echo OK")
    assert(#c.ns.results()==0)
    print("echo and presence indicator OK")
end
do
    local c=buyer()
    c:step(4)
    local function notice(kind,base)
        c:event("CHAT_MSG_CHANNEL_NOTICE",kind,nil,nil,"4. "..base,nil,nil,0,4,base)
    end
    notice("NOT_ALLOWED_IN_CHANNEL","General")
    assert(c.ns.status()=="No replies yet")
    notice("NOT_ALLOWED_IN_CHANNEL","WurkAlliance")
    assert(c.ns.status()=="Channel unavailable")
    notice("YOU_JOINED","WurkAlliance")
    c:step(2)
    assert(c.ns.status()=="No replies yet")
    print("asynchronous rejection and recovery OK")
end
do
    local b,s=buyer({noChannel=true}),seller({noChannel=true})
    b.env.SlashCmdList.WURK("test Iris Ash")
    local token=assert(b.sent[1].text:match("^T:(%d+):20034$"))
    b.ns.receive("WURK1","R:"..token..":1","WHISPER","Iris Other")
    b.ns.receive("WURK1","R:0:1","WHISPER","Iris Ash")
    assert(#b.prints==1 and #b.ns.results()==0)
    pair(b,s,2)
    msg(b,"Iris Ash connected")
    assertone(b)
    b.ns.ui.rows[1]:Click()
    pair(b,s,2)
    assert(s.invites[1]==b.name and b.ns.order.received)
    b:event("PARTY_INVITE_REQUEST","Iris Other")
    assert(b.accepts==0)
    b:event("PARTY_INVITE_REQUEST","Iris Ash")
    assert(b.accepts==1)
    b:setGroup({s.name}) s:setGroup({b.name})
    pair(b,s,2)
    assert(b.ns.order.joined and s.ns.order.joined)
    b:openTrade(s.name) s:openTrade(b.name)
    b:closeTrade(true) s:closeTrade(true)
    b.ns.ui.job.finish:Click()
    pair(b,s,2)
    assert(not s.ns.order and not b.ns.order)
    print("two-way whispers, forged diagnostics, direct booking, trade and completion OK")
end
do
    local b,s=buyer({noChannel=true}),seller({noChannel=true,recipes={[13898]=true}})
    b.env.SlashCmdList.WURK("test Iris Ash")
    pair(b,s,2)
    msg(b,"recipe not listed")
    assert(#b.ns.results()==0)
    b.ns.find(13898)
    pair(b,s,2)
    assertone(b)
    print("connected, missing recipe and switching recipes OK")
end
do
    local b,s=buyer(),seller()
    send(b,s) send(s,b)
    assertone(b)
    pair(b,s,60)
    assertone(b)
    assert(#s.invites==0)
    print('automatic whisper refresh after channel loss OK')
end
do
    local b=buyer({sendResult=8})
    b:step(5)
    assert(b.ns.status()=="Channel unavailable")
    b.sendResult=0
    b:step(7)
    assert(b.ns.status()=="No replies yet")
    print("throttling and retry OK")
end
do
    local c=C.new("Iris Ash"):login()
    c.env.SlashCmdList.WURK("test")
    c:drain()
    c:step(4)
    send(c,c)
    c:step(3)
    msg(c,"Channel echo OK")
    assert(not table.concat(c.prints):find("No channel echo"))
    print("first diagnostic lost during admission, second echo confirmed OK")
end
