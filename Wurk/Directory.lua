local _, W = ...
local read, plain = W.read, W.plain
local chat, map = C_ChatInfo or {}, C_Map or {}
local prefix = "WURK1"
local channel, joined, lastJoin, idle = nil, false, -30, 0
local offers, tickets, recent = {}, {}, {}
local guildOnline, lastRosterRequest = {}, -30
local nextQuery, lastQuery, channelID = 0, -20, 0
local budget, refilled = 8, 0
local nonce = math.random(10000, 80000000)
function W.token()
    nonce = nonce % 99999998 + 1
    return tostring(nonce)
end

-- A channel number can appear before the server admits us. Re-check the join
-- on the server notice, and retry once after a short grace period if it is lost.
local net = { lastProbe=-30, lastRegister=-30, nextDirect=0, nextBeacon=0 }
local contacts, probes = {}, {}
local function register()
    net.lastRegister = GetTime()
    local a,b = read(chat.RegisterAddonMessagePrefix,prefix)
    local result = b
    if result == nil then result = a end
    local confirmed = read(chat.IsAddonMessagePrefixRegistered,prefix)
    if confirmed == nil then confirmed = result == true or result == 0 or result == 1 end
    net.registered = confirmed and type(chat.SendAddonMessage) == "function" or false
end
function W.connect()
    local faction = UnitFactionGroup("player")
    channel = faction == "Horde" and "WurkHorde" or "WurkAlliance"
    register()
end
local function locked()
    return W.combat() or read(chat.InChatMessagingLockdown)
end
local function index()
    local n = read(GetChannelName, channel)
    return type(n) == "number" and n > 0 and n or 0
end
local function groupChannel()
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
end
local function refresh()
    nextQuery = 0
    if W.online then W.notify = true end
end
local function guildmate(key)
    return IsInGuild() and guildOnline[key] == true or false
end

function W.guildRoster(request)
    local online = {}
    if IsInGuild() then
        local count = read(GetNumGuildMembers)
        if type(count) == "number" and GetGuildRosterInfo then
            for i = 1, count do
                local ok,name,_,_,_,_,_,_,_,connected,_,_,_,_,mobile = pcall(GetGuildRosterInfo,i)
                connected,mobile = plain(connected),plain(mobile)
                local key = ok and (connected == true or connected == 1) and mobile ~= true and mobile ~= 1 and W.key(name)
                if key then online[key] = true end
            end
        end
        local now = GetTime()
        if request and not locked() and now-lastRosterRequest >= 10 then
            lastRosterRequest = now
            read(C_GuildInfo and C_GuildInfo.GuildRoster or GuildRoster)
        end
    end
    local previous = guildOnline
    guildOnline = online
    for key,row in pairs(offers) do
        if (row.guildOnly or row.guild) and not online[key] then offers[key] = nil
        else row.guild = online[key] == true end
    end
    if W.query then
        for key in pairs(online) do
            if key ~= W.me and not previous[key] then
                nextQuery = math.min(nextQuery,GetTime()+0.5)
                break
            end
        end
    end
end

local function rejectChannel(why)
    net.issue,net.echo = why,nil
    -- A first attempt can race admission. An actual refusal is different.
    if GetTime()-lastJoin < 3 and (why == 7 or why == "NOT_ALLOWED_IN_CHANNEL") then
        net.retry = lastJoin+3
    else
        net.blocked = GetTime()+((why == "BANNED" or why == "WRONG_PASSWORD") and 120 or 12)
        net.retry = nil
    end
end
function W.channelNotice(event,_,_,full,_,_,_,n,base)
    local function match(s)
        s = plain(s)
        return type(s)=="string" and s:gsub("^%d+%.%s*",""):lower()==channel:lower()
    end
    if not channel or not (match(base) or match(full)) then return end
    event = plain(event)
    if event=="YOU_JOINED" or event=="YOU_CHANGED" then
        if tonumber(plain(n))==0 then return end
        net.blocked,net.retry,net.issue = nil,nil,nil
        refresh()
    elseif event=="NOT_ALLOWED_IN_CHANNEL" or event=="BANNED" or event=="WRONG_PASSWORD" then
        rejectChannel(event)
    elseif event=="YOU_LEFT" then
        channelID,net.echo,net.retry = 0,nil,nil
    end
end
local function send(kind,target,msg,urgent)
    local now = GetTime()
    if locked() or not net.registered or #msg>240 or now < (net.pause or 0) then return false end
    if kind=="CHANNEL" and (net.blocked or now < (net.slow or 0)) then return false end
    budget,refilled = math.min(8,budget+1.5*(now-refilled)),now
    if budget < (urgent and 1 or 3) then return false end
    budget = budget-1
    local ok,a,b = pcall(chat.SendAddonMessage,prefix,msg,kind,target)
    a,b = plain(a),plain(b)
    local result = b
    if result==nil then result=a end
    local sent = ok and result~=false and (type(result)~="number" or result==0)
    if not sent then
        net.error = type(result)=="number" and result or "failed"
        if result==1 then net.registered=false end
        if result==3 or result==11 then net.pause=now+2 end
        if kind=="CHANNEL" then
            net.issue=net.error
            if result==7 then rejectChannel(result) end
            if result==8 then net.slow=now+4 end
        end
    elseif kind=="CHANNEL" then net.issue=nil end
    return sent
end
function W.whisper(player,msg,urgent)
    if send("WHISPER",player,msg,urgent) then return true end
    local fallback = W.name(player)
    return fallback and fallback~=player and send("WHISPER",fallback,msg,urgent) or false
end
local function publish(msg)
    local id = index()
    local guildOK = IsInGuild() and send("GUILD",nil,msg,msg=="X")
    local channelOK = id>0 and send("CHANNEL",id,msg,msg=="X")
    local group = groupChannel()
    local groupOK = group and send(group,nil,msg,msg=="X")
    return channelOK or guildOK or groupOK or false, guildOK or groupOK or false
end
-- Use the same delivery budget as discovery. Leave enough for booking and trade.
function W.askPeers(msg)
    if not channel or not net.registered or locked() then return false end
    local id=index()
    if id>0 and send("CHANNEL",id,msg) then return true end
    if IsInGuild() and send("GUILD",nil,msg) then return true end
    local group=groupChannel()
    return group and send(group,nil,msg) or false
end
-- Addresses come only from the event sender or an explicitly addressed check.
-- Remember these in RAM. A name or an announcement never creates a listing.
local function remember(sender,key,explicit)
    local now = GetTime()
    local v = contacts[key] or {}
    v.sender,v.at = sender,now
    if explicit then v.explicit=now+600 end
    contacts[key]=v
    local count,oldest = 0,nil
    for k,item in pairs(contacts) do
        count=count+1
        if k~=key and (not oldest or (item.explicit or item.at)<(contacts[oldest].explicit or contacts[oldest].at)) then oldest=k end
    end
    if count>16 then contacts[oldest]=nil end
end
local function probeContact(now)
    local q = W.query
    if now < net.nextDirect then return end
    local pick,rank
    for key,v in pairs(contacts) do
        local row = offers[key]
        local due = v.sid~=q.sid or now-(v.asked or 0)>=12
        if due and (not row or now-row.at>=12) then
            local score = ((v.explicit or 0)>now and 0 or 1e9) + (v.asked or 0)
            if not rank or score<rank then rank,pick=score,v end
        end
    end
    if not pick then return end
    net.nextDirect=now+1
    pick.sid,pick.asked=q.sid,now
    if W.whisper(pick.sender,"F:"..q.sid..":"..q.id) then
        q.directAt=now
    end
end


local function label(s)
    if type(s) ~= "string" or s:find("[|%c]") then return "" end
    return (s:gsub(":", " "))
end
function W.here()
    local id = read(map.GetBestMapForUnit, "player") or 0
    local vec = id > 0 and read(map.GetPlayerMapPosition, id, "player")
    local x, y
    if vec and vec.GetXY then x,y = read(vec.GetXY,vec) end
    if not x or not y or x < 0 or y < 0 or x > 1 or y > 1 or (x == 0 and y == 0) then x,y = nil,nil end
    local zone = label(read(GetRealZoneText) or read(GetZoneText))
    local sub = label(read(GetSubZoneText))
    if zone == "" then zone = label(read(GetZoneText)) end
    if sub == zone then sub = "" end
    return {map=id, x=x, y=y, zone=zone, sub=sub}
end

-- Map coordinates sent to an interested buyer are rounded to the nearest percent.
function W.position()
    local p = W.here()
    local function grid(n) return n and math.floor(n * 100 + 0.5) or 101 end
    return table.concat({p.map, grid(p.x), grid(p.y), p.zone, p.sub}, ":")
end

local function number(s, max)
    if not s or #s > 8 or not s:match("^%d+$") then return end
    local n = tonumber(s)
    if n <= max then return n end
end
W.number = number
function W.parsePlace(t, offset)
    local id, x, y = number(t[offset],100000),number(t[offset+1],101),number(t[offset+2],101)
    local zone, sub = t[offset+3],t[offset+4]
    if not id or not x or not y or not zone or not sub or #zone > 88 or #sub > 88 then return end
    local info = id > 0 and read(map.GetMapInfo, id)
    if info and plain(info.name) then zone = info.name end
    local p = {map=id,zone=zone,sub=sub}
    if x < 101 and y < 101 then p.x,p.y = x/100,y/100 end
    return p
end
function W.where(p)
    if not p then return "" end
    if p.sub ~= "" and p.zone ~= "" and p.sub ~= p.zone then return p.zone .. " · " .. p.sub end
    return p.zone ~= "" and p.zone or p.sub
end

local function world(p)
    if p.world or not p.x or not CreateVector2D or p.map <= 0 then return end
    local cont, v = read(map.GetWorldPosFromMapPos, p.map, CreateVector2D(p.x,p.y))
    if cont and v and v.GetXY then
        local x,y = read(v.GetXY,v)
        if x and y then p.world,p.wx,p.wy = cont,x,y end
    end
end
local function distance(here,p)
    local same = (here.map > 0 and here.map == p.map) or (here.zone ~= "" and here.zone == p.zone)
    if same and here.map == p.map and here.x and p.x then
        return 0, (here.x-p.x)^2 + ((here.y-p.y)*2/3)^2
    end
    if same then return 0, here.sub ~= "" and here.sub == p.sub and 0 or 10 end
    world(here)
    world(p)
    if here.world and here.world == p.world then
        return 1, (here.wx-p.wx)^2 + (here.wy-p.wy)^2
    end
    return 2,0
end
function W.results()
    local list, here = {}, W.here()
    for _,v in pairs(offers) do
        if W.current(v) then
            v.guild = guildmate(v.key)
            if v.place then v.bucket,v.dist = distance(here,v.place) end
            list[#list+1] = v
        end
    end
    table.sort(list,function(a,b)
        if a.guild ~= b.guild then return a.guild end
        if a.guildOnly or b.guildOnly then
            if a.guildOnly ~= b.guildOnly then return not a.guildOnly end
            return a.key < b.key
        end
        if a.bucket ~= b.bucket then return a.bucket < b.bucket end
        if a.dist ~= b.dist then return a.dist < b.dist end
        if a.bucket == 2 and a.place.zone ~= b.place.zone then return a.place.zone < b.place.zone end
        if a.fee ~= b.fee then return a.fee < b.fee end
        return a.key < b.key
    end)
    return list
end
function W.current(v)
    return W.query and not W.blocked(v.key) and offers[v.key] == v and v.sid == W.query.sid and
        GetTime()-v.at < 26 and (not v.guildOnly or guildmate(v.key))
end
function W.find(id)
    offers = {}
    W.query = nil
    if id then
        W.recent(id)
        W.query = {id=id, sid=W.token(), start=GetTime()}
        nextQuery = 0
        W.guildRoster(true)
        W.network()
    end
    W.draw()
end
function W.status()
    if locked() then return "Paused" end
    if not net.registered then return "Messaging unavailable" end
    local q,now = W.query,GetTime()
    if now-q.start<3 then return "Searching..." end
    local public = q.sent and (q.alternate or (index()>0 and not net.blocked and not net.issue))
    if not public and now-(q.directAt or -100)<15 then return "No replies yet" end
    if not public then return "Channel unavailable" end
    return "No replies yet"
end
function W.withdraw()
    net.echo,net.lastQuote,net.groupEcho=nil,nil,nil
    local prior = tickets
    tickets = {}
    publish("X")
    -- A buyer reached only by whisper may never see the shared withdrawal.
    for _,q in pairs(prior) do
        if q.direct and GetTime()-q.at<26 then W.whisper(q.direct,"Y:"..q.sid..":"..q.tag,true) end
    end
end

function W.availability(on)
    if on and not W.canWork() then return end
    if W.online ~= on then
        W.online = on
        if not on then W.withdraw() else W.notify = true end
    end
    W.network()
    W.draw()
end
function W.feeChanged(fee)
    if W.db.fee == fee then return end
    W.db.fee = fee
    if W.online and not W.order then W.withdraw() W.notify = true end
end
local function available(key)
    if W.blocked(key) then return false end
    if not W.online or W.order or locked() or read(UnitIsAFK, "player") or read(UnitIsDeadOrGhost,"player") then return false end
    if W.member(key) then return true end
    if not IsInGroup() then return true end
    return not IsInRaid() and GetNumGroupMembers() < 5 and UnitIsGroupLeader("player")
end

local function checkChannel(now)
    local id=index()
    if net.blocked and now>=net.blocked then
        net.blocked=nil
        if joined and id>0 and LeaveChannelByName then
            pcall(LeaveChannelByName,channel)
            joined,channelID,id = false,0,index()
        end
        refresh()
    end
    if id==0 and not net.blocked and now-lastJoin>=12 then
        lastJoin=now
        local join=JoinTemporaryChannel or JoinChannelByName
        if join then
            net.retry,net.echo=now+3,nil
            local ok,result=pcall(join,channel)
            joined=ok and plain(result)~=false
            id=index()
        end
    end
    if id>0 and id~=channelID then refresh() end
    channelID=id
    if net.retry and now>=net.retry then
        net.retry=nil
        if id>0 then refresh() end
    end
end
function W.network()
    local now=GetTime()
    if not channel or locked() then return end
    for k,t in pairs(tickets) do if now-t.at>=35 then tickets[k]=nil end end
    for k,t in pairs(recent) do if now-t>6 then recent[k]=nil end end
    for k,t in pairs(probes) do if now-t>6 then probes[k]=nil end end
    for k,v in pairs(offers) do if now-v.at>=26 then offers[k]=nil end end
    for k,v in pairs(contacts) do if now-v.at>150 and (v.explicit or 0)<now then contacts[k]=nil end end
    local active=W.online or W.visible or W.order or net.probe or W.sharingReviews()
    -- An idle guild crafter still needs the add-on prefix to receive searches.
    if not net.registered and (active or IsInGuild()) and now-net.lastRegister>=10 then register() end
    if active then
        idle=now+30
        if not net.registered then return end
        checkChannel(now)
        local q=W.query
        if q and W.visible and not W.order then
            if now>=nextQuery and now-lastQuery>0.75 then
                local first=not q.sent
                q.sent,q.alternate=publish("Q:"..q.sid..":"..q.id)
                lastQuery,nextQuery=now,now+(not q.sent and 3 or first and 2 or 12)
            end
            probeContact(now)
        end
        if W.online and not W.order and (W.notify or now>=net.nextBeacon) then
            local sent=publish(W.notify and "U" or "H")
            W.notify=nil
            net.nextBeacon=now+(sent and 45 or 6)
        end
        W.reviewTick()
    elseif joined and now>=idle then
        if index()>0 and LeaveChannelByName then pcall(LeaveChannelByName,channel) end
        channelID,joined,net.echo,net.retry=0,false,nil,nil
    end
end
-- A successful API return is not proof of delivery. Use the existing dot.
function W.workSignal()
    if not net.registered or not available("") then return false end
    local now=GetTime()
    return (now-(net.echo or -100)<60 and index()>0 and not net.blocked and not net.issue)
        or (now-(net.groupEcho or -100)<60 and (IsInGuild() or IsInGroup()))
        or now-(net.lastQuote or -100)<26
end

-- Local diagnostics are opt-in. The active search and booking remain intact.
local function report(line)
    print("|cffffab6bWorc|r  "..line)
end
function W.test(input)
    local now=GetTime()
    local name=(input or ""):match("^%s*(.-)%s*$")
    if locked() then report("Paused") return end
    if not net.registered then register() end
    if not net.registered then report("Messaging unavailable. WURK1 did not register.") return end
    if now-net.lastProbe<2 then report("Wait a moment before checking again.") return end
    if name~="" and (not W.key(name) or name:find("[:/\\]") or W.key(name)==W.me) then
        report("Use another player's full name.") return
    end
    net.lastProbe=now
    local test={id=W.token(),name=name,key=W.key(name),recipe=W.visible and W.query and not W.order and W.query.id}
    net.probe=test
    W.network()
    if name=="" then
        local n=index()
        local count=0
        for line in pairs(W.skills) do count=count+W.count(line) end
        local state=not W.online and "off" or (available("") and "available" or "busy")
        local info=("%s %s · %s · %d recipes"):format(channel,n>0 and n or "unavailable",state,count)
        if net.issue then info=info.." · channel error "..tostring(net.issue) end
        if net.peerAt then info=info.." · last peer "..math.floor(now-net.peerAt).."s ago" end
        report(info)
        local function echo()
            if net.probe~=test then return end
            local id=index()
            if id>0 and send("CHANNEL",id,"L:"..test.id,true) then test.sent=true end
        end
        echo()
        C_Timer.After(3.5,echo)
    else
        local suffix=test.recipe and (":"..test.recipe) or ""
        if not W.whisper(name,"T:"..test.id..suffix,true) then
            report("Could not send to "..name) net.probe=nil return
        end
        report("Checking "..name.."…")
    end
    C_Timer.After(6,function()
        if net.probe~=test then return end
        net.probe=nil
        if name=="" and not test.sent then report("Channel unavailable")
        elseif name=="" then report("No channel echo. Check with /worc test First Last")
        else report("No reply from "..name..". Both players need Worc.") end
    end)
end
local function handleProbe(sender,key,t)
    if (#t==2 or (#t==3 and number(t[3],99999999))) and t[1]=="T" and number(t[2],99999999) then
        if probes[key] and GetTime()-probes[key]<3 then return end
        probes[key]=GetTime()
        local state=available(key) and "1" or "0"
        if state=="1" and t[3] and not W.knows(tonumber(t[3])) then state="2" end
        W.whisper(sender,"R:"..t[2]..":"..state)
    elseif #t==3 and t[1]=="R" and (t[3]=="0" or t[3]=="1" or t[3]=="2") then
        local test=net.probe
        if not test or test.key~=key or test.id~=t[2] then return end
        net.probe=nil
        local result=t[3]=="1" and "available" or "not available"
        if t[3]=="2" then result="recipe not listed" end
        report(W.name(sender).." connected · "..result)
        remember(sender,key,true)
        contacts[key].sid=nil
        if W.query and W.visible and not W.order then probeContact(GetTime()) end
    end
end

local function removeOffer(row)
    offers[row.key] = nil
    if guildmate(row.key) then nextQuery = math.min(nextQuery,GetTime()+0.5) end
    W.draw()
end

local function reply(sender,key,t,via)
    -- The guild channel authenticates the requester, including while our own
    -- roster is still loading. Never disclose a private match to a direct probe.
    local guild = via=="GUILD" and IsInGuild()
    if (not W.online and not guild) or not number(t[2],99999999) then return end
    local id, now = number(t[3],99999999),GetTime()
    if not id or not W.knows(id) or (recent[key] and now-recent[key] < 0.6) then return end
    if not available(key) then
        if guild and W.whisper(sender,"GK:"..t[2]..":"..t[3]) then
            recent[key] = now
        end
        return
    end
    local last = tickets[key]
    local tag = last and last.id == id and last.sid == t[2] and last.tag or W.token()
    local msg = table.concat({"O",t[2],tag,W.db.fee,W.position()},":")
    if W.whisper(sender,msg) then
        recent[key],net.lastQuote=now,now
        tickets[key]={sid=t[2],tag=tag,id=id,fee=W.db.fee,at=now,
            direct=via=="WHISPER" and sender or (last and last.sid==t[2] and last.direct)}
    end
end

function W.receive(prefixIn, text, via, sender)
    if plain(prefixIn) ~= prefix or type(plain(text)) ~= "string" or not plain(via) or
        #text > 240 or text:find("[|%c]") or locked() then return end
    local key = W.key(sender)
    if not key or not W.me or not net.registered then return end
    if key==W.me then
        if (via=="GUILD" or via=="PARTY" or via=="RAID") and (text=="U" or text=="H") then
            net.groupEcho=GetTime()
        elseif via=="CHANNEL" then
            net.echo=GetTime()
            if net.probe and not net.probe.key and text=="L:"..net.probe.id then
                net.probe=nil
                report("Channel echo OK. Use /worc test First Last to check another player.")
            end
        end
        return
    end
    if W.blocked(key) then return end
    local t = {}
    for value in (text..":"):gmatch("([^:]*):") do
        if #t >= 10 then return end
        t[#t+1] = value
    end
    local op = t[1]
    if op=="RQ" or op=="RV" then
        W.reviewMessage(sender,key,via,t)
        return
    end
    if via=="CHANNEL" or via=="GUILD" or via=="PARTY" or via=="RAID" then
        if op=="Q" and #t==3 then
            net.peerAt=GetTime()
            reply(sender,key,t,via)
        elseif (op=="U" or op=="H") and #t==1 then
            net.peerAt=GetTime()
            if W.visible or W.query then remember(sender,key) end
            if op=="U" and W.query then nextQuery=math.min(nextQuery,GetTime()+0.5) end
        elseif op=="X" and #t==1 then
            if contacts[key] and not contacts[key].explicit then contacts[key]=nil end
            local row = offers[key]
            if row and not row.guildOnly then removeOffer(row) end
        end
        return
    end
    if via~="WHISPER" then return end
    if op=="T" or op=="R" then handleProbe(sender,key,t) return end
    if op=="F" and #t==3 then reply(sender,key,t,via) return end
    if op=="GK" then
        local q = W.query
        if #t ~= 3 or not q or W.order or t[2] ~= q.sid or number(t[3],99999999) ~= q.id or
            not guildmate(key) then return end
        local now, row = GetTime(),offers[key]
        net.peerAt = now
        if row and row.guildOnly then row.at = now return end
        offers[key] = {key=key, sender=sender, name=W.name(sender), at=now, sid=q.sid, id=q.id,
            guild=true, guildOnly=true}
        W.draw()
        return
    end
    if op=="Y" and #t==3 then
        local row=offers[key]
        if row and row.sid==t[2] and row.tag==t[3] then removeOffer(row) end
        return
    end
    if op == "O" and #t == 9 and W.query and t[2] == W.query.sid and not W.order then
        local fee,p = number(t[4],9999999),W.parsePlace(t,5)
        if not fee or not p or not number(t[3],99999999) then return end
        net.peerAt=GetTime()
        remember(sender,key)
        local old=offers[key]
        local seen=old and old.sid==t[2] and old.tag==t[3] and old.fee==fee and old.seenIssues or nil
        offers[key] = {key=key, sender=sender, name=W.name(sender), at=GetTime(), place=p,seenIssues=seen,
            sid=t[2],tag=t[3],fee=fee,id=W.query.id,guild=guildmate(key)}
        W.draw()
    elseif op == "B" and #t == 5 and number(t[2],99999999) and number(t[3],99999999) then
        local q = tickets[key]
        local live = W.order
        if live and live.seller and live.key == key and live.sid == t[2] and live.tag == t[3] then
            W.tell("A")
        elseif q and q.sid == t[2] and q.tag == t[3] and q.id == number(t[4],99999999) and
            q.fee == number(t[5],9999999) and q.fee == W.db.fee and GetTime()-q.at < 35 and
            W.knows(q.id) and available(key) then W.take(sender,key,q)
        else W.whisper(sender,"N:"..t[2]..":"..t[3], true) end
    elseif W.order and W.order.key == key and W.order.sid == t[2] and W.order.tag == t[3] then
        W.orderMessage(t)
    end
end
