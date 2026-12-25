-- Run from the project root with `texlua tests/directory.lua`.
-- Read the real manifest in order, loading only the three units under test.
local modules = {["Recipes.lua"]=true, ["Core.lua"]=true, ["Directory.lua"]=true}
local function manifest(path)
    local nextLine = io.lines(path)
    return function()
        local line = nextLine()
        while line and not modules[line:match("^%s*(.-)%s*$")] do line=nextLine() end
        return line
    end
end
local sandbox = setmetatable({io={lines=manifest}}, {__index=_G})
local Client = assert(loadfile("tests/client.lua","t",sandbox))()
local count, failed, checks = 0, {}, 0
local function eq(actual,expected,label)
    checks=checks+1
    assert(actual==expected,("%s: expected %s, got %s"):format(label or "value",tostring(expected),tostring(actual)))
end
local function test(name,fn)
    count=count+1
    local ok,err=xpcall(fn,debug.traceback)
    if not ok then failed[#failed+1]=name.."\n"..err end
end

local function new(name,opts)
    local c=Client.new(name,opts):login()
    local w=c.ns
    w.draw=function() c.draws=(c.draws or 0)+1 end
    w.take=function(sender,key,q) c.booking={sender=sender,key=key,quote=q} end
    w.init()
    w.connect()
    local f=c.env.CreateFrame("Frame")
    f:RegisterEvent("CHAT_MSG_ADDON")
    f:SetScript("OnEvent",function(_,_,...) w.receive(...) end)
    return c
end
local function seller(name,fee,opts)
    opts=opts or {}
    opts.recipes=opts.recipes or {[20034]=true}
    local c=new(name,opts)
    c.ns.book=true
    assert(c.ns.scan(),"expected a learned recipe")
    c.ns.book=false
    c.ns.feeChanged(fee)
    c.ns.availability(true)
    return c
end
local function search(c,id)
    c.ns.visible=true
    c.ns.find(id or 20034)
    return c.ns.query.sid
end
local function deliver(from,to)
    local messages=from:drain()
    for _,packet in ipairs(messages) do
        if packet.channel=="CHANNEL" and to.channelName and packet.channelName==to.channelName
        or packet.channel=="GUILD" and to.guild
        or packet.channel=="WHISPER" and packet.target==to.name
        or (packet.channel=="PARTY" or packet.channel=="RAID") and to.ns.member(from.ns.me) then
            to:receive(packet)
        end
    end
    return messages
end
local function request(buyer,crafter)
    crafter:drain()
    search(buyer)
    deliver(buyer,crafter)
    return deliver(crafter,buyer)
end
local function inject(c,text,from,via)
    c.ns.receive("WURK1",text,via or "WHISPER",from or "Other Player")
end
local function names(c)
    local result={}
    for i,r in ipairs(c.ns.results()) do result[i]=r.name end
    return table.concat(result,",")
end

test("canonical names and two-part identity",function()
    local c=new("Pepa Bunny")
    local w=c.ns
    eq(w.unit("player"),"Pepa Bunny")
    eq(w.me,"pepa bunny")
    eq(w.name("  Pepa Bunny  "),"Pepa Bunny")
    eq(w.name("Pepa-Bunny"),"Pepa Bunny")
    eq(w.name("Pepa Bunny-CAMWOW EU4 Realm 7 PvE"),"Pepa Bunny")
    eq(w.name("Pepa-Bunny-CAMWOW1"),"Pepa Bunny")
    eq(w.name("Àlex Martínez"),"Àlex Martínez")
    eq(w.name("Pepa O'Neil"),"Pepa O'Neil")
    eq(w.name(c.secret),nil)
    eq(w.name("Pepa|r"),nil)
    eq(w.name("Pepa\nBunny"),nil)
    eq(w.name(("a"):rep(97)),nil)
    eq(w.name("  "),nil)
    c:setGroup({"Pepa Honey","Pepa Money"})
    eq(w.member("pepa money"),"party2")
    eq(w.member("pepa bunny"),nil)
    eq(w.member("pepa"),nil)
end)

test("fees, input limits and display",function()
    local c=new("Pepa Bunny")
    local w=c.ns
    for _,row in ipairs({
        {"0",0,"0","Free"},{".01",1,"0.01","1s"},{"0,8",80,"0.8","80s"},
        {"5",500,"5","5g"},{"12.30",1230,"12.3","12g 30s"},
        {"009.09",909,"9.09","9g 9s"},{"99999.99",9999999,"99999.99","99999g 99s"},
    }) do
        eq(w.fee(row[1]),row[2],row[1])
        eq(w.gold(row[2]),row[3])
        eq(w.price(row[2]),row[4])
        eq(w.fee(w.gold(row[2])),row[2])
    end
    for _,text in ipairs({""," ",",",".","1.005","-1","+1","1g","e5","1e3","100000","free","1,5.3","2 5"}) do
        eq(w.fee(text),nil,"invalid fee "..text)
    end
end)

test("catalog, linked books, delayed scan, profession change",function()
    local c=new("Pepa Bunny",{recipes={[20034]=true,[13898]=true,[13890]={learned=false},[17187]=true}})
    local w=c.ns
    eq(w.search("CRUSADER")[1].id,20034)
    eq(w.search("Enchant Weapon - Cru")[1].id,20034)
    eq(w.search("20034")[1].id,20034)
    eq(w.search("ArcANite transmute")[1].id,17187)
    eq(#w.search("Doesnotexist"),0)
    w.availability(true)
    eq(w.online,false)
    w.book,c.linked=true,true
    w.scan()
    eq(w.canWork(),false)
    c.linked=false
    c.changing=true
    c.filtered={13898}
    w.scheduleScan()
    c:step(.4)
    eq(w.canWork(),false)
    c.changing=false
    c:step(1)
    eq(w.count(333),2)
    eq(w.knows(20034),true)
    eq(not w.knows(13890),true)
    eq(not w.knows(17187),true)
    c.recipes[20034]={learned=false}
    w.scan()
    eq(w.count(333),1)
    c.profession=nil
    w.refreshSkills()
    eq(w.canWork(),false)
end)

test("one search and precise recipe offer for each profession",function()
    local b=new("Pepa Bunny")
    for _,row in ipairs({
        {129,18630,"Heavy Runecloth Bandage"},{164,16994,"Arcanite Reaper"},
        {165,19084,"Devilsaur Gauntlets"},{171,17574,"Greater Fire Protection Potion"},
        {185,18240,"Grilled Squid"},{186,16153,"Smelt Thorium"},{197,18405,"Runecloth Bag"},
        {202,12760,"Goblin Sapper Charge"},{333,20034,"Crusader"},
    }) do
        local line,id,query=table.unpack(row)
        local s=seller("Pepa Mint",50,{profession=line,recipes={[id]=true}})
        s:drain()
        eq(b.ns.search(query)[1].id,id,query)
        b:step(1)
        search(b,id)
        deliver(b,s)
        deliver(s,b)
        eq(#b.ns.results(),1)
        eq(b.ns.results()[1].id,id)
        eq(b.ns.recipes[id][1],line)
    end
end)

test("localized recipe name and English alias use the same ID",function()
    local b=new("Pepa Bunny",{locale="deDE",recipes={[20034]="Waffe verzaubern - Kreuzfahrer"}})
    eq(b.ns.search("Crusader")[1].id,20034)
    eq(b.ns.search("Kreuzfahrer")[1].id,20034)
    local s=seller("Pepa Mint",100)
    request(b,s)
    eq(names(b),s.name)
end)

test("discovery via channel, guild, party duplicate and live quote",function()
    local b=new("Pepa Bunny",{guild=true,group={"Pepa Knot"}})
    local s=seller("Pepa Knot",250,{guild=true,group={"Pepa Bunny"},x=.537,y=.673,subzone="Trade District"})
    eq(s.channelName,"WurkAlliance")
    s:drain()
    search(b)
    local queries=deliver(b,s)
    eq(#queries,3)
    eq(queries[1].channel,"CHANNEL")
    eq(queries[2].channel,"GUILD")
    eq(queries[3].channel,"PARTY")
    local offers=deliver(s,b)
    eq(#offers,1,"deduplicated response")
    eq(offers[1].channel,"WHISPER")
    eq(offers[1].target,b.name)
    b:receive(offers[1])
    local r=b.ns.results()
    eq(#r,1,"deduplicated display")
    eq(r[1].fee,250)
    eq(r[1].id,20034)
    eq(r[1].name,s.name)
    eq(r[1].place.x,.54)
    eq(r[1].place.y,.67)
    eq(b.ns.where(r[1].place),"Stormwind City · Trade District")
    eq(b.ns.current(r[1]),true)
    inject(s,table.concat({"B",r[1].sid,r[1].tag,20034,250},":"),b.name)
    eq(s.booking.key,b.ns.me)
    eq(s.booking.quote.fee,250)
end)

test("channel absent with guild fallback, faction separation and idle leave",function()
    local b=new("Pepa Bunny",{guild=true,noChannel=true})
    local s=seller("Pepa Mint",0,{guild=true,noChannel=true})
    local offers=request(b,s)
    eq(#offers,1)
    eq(#b.ns.results(),1)
    eq(b.ns.results()[1].fee,0)
    local ally=new("Pepa Honey")
    local horde=seller("Other Side",5,{faction="Horde"})
    eq(horde.channelName,"WurkHorde")
    eq(#request(ally,horde),0)
    ally.ns.visible=false
    ally:step(31)
    ally.ns.network()
    eq(ally.channelName,nil)
end)

test("nearest first, area, price and alphabetical tie breaks",function()
    local b=new("Pepa Bunny",{x=.5,y=.5})
    local sellers={
        seller("Far Away",1,{map=1454}),
        seller("Second Zone",0,{map=1429}),
        seller("First Zone",900,{map=1455}),
        seller("Farther Same",0,{x=.20}),
        seller("Near Expensive",350,{x=.55}),
        seller("Zed Cheap",100,{x=.55}),
        seller("Ana Cheap",100,{x=.55}),
        seller("Closest Here",900,{x=.51}),
    }
    search(b)
    local query=b:drain()[1]
    for _,s in ipairs(sellers) do
        s:drain()
        s:receive(query)
        deliver(s,b)
    end
    eq(names(b),"Closest Here,Ana Cheap,Zed Cheap,Near Expensive,Farther Same,First Zone,Second Zone,Far Away")
    b.x=.20
    eq(b.ns.results()[1].name,"Farther Same")
    b.map=1454
    eq(b.ns.results()[1].name,"Far Away")
end)

test("availability, fee change and stale quote rejection",function()
    local b=new("Pepa Bunny")
    local s=seller("Pepa Mint",300)
    request(b,s)
    local old=b.ns.results()[1]
    local function book(fee,id)
        s:step(.25)
        inject(s,table.concat({"B",old.sid,old.tag,id or 20034,fee},":"),b.name)
        eq(s.booking,nil,"invalid order")
        eq(s:drain()[1].text,"N:"..old.sid..":"..old.tag)
    end
    book(299)
    book(300,13898)
    s.ns.feeChanged(360)
    s.ns.network()
    deliver(s,b)
    eq(#b.ns.results(),0)
    eq(b.ns.current(old),false)
    book(300)
    b:step(1)
    s:step(1)
    b.ns.network()
    deliver(b,s)
    deliver(s,b)
    eq(b.ns.results()[1].fee,360)
    s.ns.availability(false)
    deliver(s,b)
    eq(#b.ns.results(),0)
    s:step(2)
    b:step(2)
    eq(#request(b,s),0)
end)

test("missing logout notice and stale reply",function()
    local b=new("Pepa Bunny")
    local s=seller("Pepa Mint",15)
    local offer=request(b,s)[1]
    local row=b.ns.results()[1]
    b:step(25.9)
    eq(b.ns.current(row),true)
    b:step(.2)
    eq(#b.ns.results(),0)
    eq(b.ns.current(row),false)
    b.ns.network()
    s:step(36)
    inject(s,table.concat({"B",row.sid,row.tag,row.id,row.fee},":"),b.name)
    eq(s.booking,nil)
    search(b,13898)
    b:receive(offer)
    eq(#b.ns.results(),0)
end)

test("polling updates locations without duplicating names or replacing the booking tag",function()
    local b=new("Pepa Bunny")
    local s=seller("Pepa Mint",50)
    request(b,s)
    local old=b.ns.results()[1]
    s.map,s.x,s.y,s.subzone=1455,.35,.4,"The Commons"
    b:step(12.1)
    s:step(12.1)
    b.ns.network()
    deliver(b,s)
    deliver(s,b)
    local rows=b.ns.results()
    eq(#rows,1)
    eq(rows[1].tag,old.tag)
    eq(rows[1].place.map,1455)
    eq(b.ns.where(rows[1].place),"Ironforge · The Commons")
    b.ns.find(nil)
    eq(#b.ns.results(),0)
end)

test("no coordinates and restricted maps fall back to zone name",function()
    local b=new("Pepa Bunny")
    local s=seller("Pepa Mint",50,{instance=true})
    request(b,s)
    local row=b.ns.results()[1]
    eq(row.place.x,nil)
    eq(row.place.y,nil)
    eq(row.bucket,0)
    eq(b.ns.where(row.place),"Stormwind City")
end)

test("unlearned recipe, combat, AFK and busy restrictions",function()
    local b=new("Pepa Bunny")
    local s=seller("Pepa Mint",10)
    s:drain()
    search(b,13898)
    deliver(b,s)
    eq(#s.sent,0)
    for _,p in ipairs({"combat","lockdown","afk","dead","raid"}) do
        b:step(1)
        s:step(1)
        if p=="raid" then s.group={"Some One"} end
        s[p]=true
        eq(#request(b,s),0,p)
        s[p]=false
        s.group={}
    end
    b:step(1)
    s:step(1)
    s.group={"Other Person"}
    s.leader=false
    eq(#request(b,s),0)
    b.combat=true
    b:step(2)
    search(b)
    eq(#b.sent,0)
    eq(b.ns.status(),"Paused")
end)

test("reject malformed or unrelated messages",function()
    local b=new("Pepa Bunny")
    local s=seller("Pepa Mint",15)
    local sid=search(b)
    s:drain()
    local start="O:"..sid..":"
    local place=":1453:55:61:City:Sub"
    local valid=start.."21:250"..place
    local malformed={
        "","O","O:1","O:999999999:21:250"..place,
        start.."21:250:1453:55:61:City", start.."21:250:1453:55:61:City:Sub:extra",
        start.."21:250:1453:55:61:City:Sub:extra:more",
        start.."21:250:1453:102:61:City:Sub",
        start.."21:250:1453:0.1:61:City:Sub",
        start.."21:250:-1:55:61:City:Sub",
        start.."21:250:1453:55:61:City:"..string.rep("A",89),
        start.."21:250:1453:55:61:City:|cffff0000",
        start.."21:250:1453:55:61:City:Bad\nLine",
        start.."21:-1"..place,start.."21:10000000"..place,
        start.."21:1.0"..place,start.."21:1e2"..place,start.."abc:250"..place,
        string.rep("a",241),b.secret,
    }
    for i,v in ipairs(malformed) do
        inject(b,v)
        eq(#b.ns.results(),0,"bad offer "..i)
    end
    inject(b,valid,b.name)
    inject(b,valid,b.secret)
    inject(b,valid,"Pepa|c11111111Mint")
    inject(b,valid,s.name,"CHANNEL")
    b.ns.receive("WRONG",valid,"WHISPER",s.name)
    b.ns.receive("WURK1",valid,b.secret,s.name)
    b.ns.receive(b.secret,valid,"WHISPER",s.name)
    eq(#b.ns.results(),0)
    for _,v in ipairs({"Q","Q::20034","Q:1:20034:extra","Q:2:20034\0","Q:1:1e23","Q:1:20034.0","Q:1:999999999"}) do
        inject(s,v,b.name,"CHANNEL")
    end
    inject(s,"Q:1:20034",b.name,"WHISPER")
    eq(#s.sent,0)
    inject(b,valid,s.name)
    eq(#b.ns.results(),1)
    inject(b,"X","Some Other","GUILD")
    eq(#b.ns.results(),1)
    inject(b,"X",s.name,"WHISPER")
    eq(#b.ns.results(),1)
    inject(b,"X:extra",s.name,"CHANNEL")
    eq(#b.ns.results(),1,"malformed withdrawal")
end)

test("preserve the game-provided routing address for replies",function()
    local s=seller("Pepa Mint",300)
    s:drain()
    inject(s,"Q:8:20034","Pepa Bunny-CAMWOW EU4 Realm 7 PvE","CHANNEL")
    eq(s:drain()[1].target,"Pepa Bunny-CAMWOW EU4 Realm 7 PvE","reply")
end)

for _,err in ipairs(failed) do print(err) end
print(("Directory: %d/%d cases passed, %d checks"):format(count-#failed,count,checks))
assert(#failed==0,"directory test failed")
