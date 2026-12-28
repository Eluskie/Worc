local _, W = ...
-- C = the person being reviewed was the crafter. B = they were the buyer.
-- A remote message can update only its sender's opinion in the peer cache.
-- It cannot mint a local receipt, publish on our behalf, or complete an order.
local store, shareUntil
local pending, recent = {}, {}
local interest, nextAsk, nextReply = nil, 0, 0
local lifetime = 90 * 86400
local function now()
    return W.read(GetServerTime) or W.read(time) or math.floor(GetTime())
end
local function slot(key,role) return role..":"..key end
local function roleOK(role) return role=="B" or role=="C" end
local function valid(key)
    return type(key)=="string" and #key>0 and #key<=96 and not key:find("[:|%c]") and W.key(key)==key
end
local function alive(t,stamp)
    return type(stamp)=="number" and stamp>t-lifetime and stamp<=t+60
end
local function expire()
    local t, count, oldest, group, who = now(),0
    for id,rows in pairs(store.peers) do
        for k,r in pairs(rows) do
            if not alive(t,r.at) or k==W.me then
                rows[k]=nil
            else
                count=count+1
                if not oldest or r.at<oldest then oldest,group,who=r.at,id,k end
            end
        end
        if not next(rows) then store.peers[id]=nil end
    end
    if count>512 then
        store.peers[group][who]=nil
        if not next(store.peers[group]) then store.peers[group]=nil end
    end
end
local function updateSharing()
    shareUntil=0
    for _,r in pairs(store.mine) do
        if r.public and r.mark then shareUntil=math.max(shareUntil,r.at+lifetime) end
    end
end
function W.initReviews()
    W.db.reviews=W.db.reviews or {mine={},peers={},blocks={}}
    store=W.db.reviews
    pending,recent,interest={},{},nil
    nextAsk,nextReply=0,0
    expire()
    updateSharing()
end
function W.sharingReviews()
    return shareUntil>now()
end
function W.blocked(key)
    return store.blocks[key]~=nil
end
function W.setBlock(key,name,on)
    if not valid(key) or W.key(name)~=key or key==W.me then return end
    store.blocks[key]=on and name or nil
    if on and W.order and W.order.key==key then W.endJob("Blocked",true) end
    if W.draw then W.draw() end
end
function W.roleOf(o) return o.seller and "B" or "C" end
function W.roleLabel(role) return role=="C" and "Crafter" or "Client" end
function W.markLabel(role,mark)
    if mark==1 then return "As agreed" end
    if mark==2 then return role=="C" and "Craft not delivered" or "Payment missing" end
    if mark==3 then return "Terms changed" end
    return "Leave a review"
end
function W.isShared(r)
    return r.public and r.mark and alive(now(),r.at)
end
function W.canShare(r)
    return alive(now(),r.last)
end
function W.unrated()
    for _,r in pairs(store.mine) do
        if r.pending and not (W.order and W.order.review==r) then return true end
    end
    return false
end
function W.history(blocks)
    local rows={}
    if blocks then
        for key,name in pairs(store.blocks) do rows[#rows+1]={key=key,name=name} end
    else
        for _,r in pairs(store.mine) do rows[#rows+1]=r end
    end
    table.sort(rows,function(a,b)
        if (a.last or 0)~=(b.last or 0) then return a.last>b.last end
        if a.name~=b.name then return a.name<b.name end
        return (a.role or "")<(b.role or "")
    end)
    return rows
end
-- Called only by the locally matched ERR_TRADE_COMPLETE branch. Save at
-- handoff, even if the other party logs out before delivering the result.
function W.recordTrade(o)
    if o~=W.order or not o.counted or o.trades<1 or o.review or not o.joined
        or not valid(o.key) or W.key(o.name)~=o.key or o.key==W.me then return end
    local role=W.roleOf(o)
    local id=slot(o.key,role)
    local r=store.mine[id] or {key=o.key,role=role,jobs=0}
    r.name,r.recipe,r.fee,r.last=o.name,o.id,o.fee,now()
    r.jobs,r.pending=r.jobs+1,true
    store.mine[id],o.review=r,r
end
function W.saveReview(r,mark,public)
    if not r or not r.role or store.mine[slot(r.key,r.role)]~=r or r.key==W.me
        or (W.order and W.order.review==r) or (mark~=1 and mark~=2 and mark~=3) then return false end
    if public and not W.canShare(r) then return false end
    if r.mark==mark and r.public==public and not r.pending then return true end
    local t=now()
    if r.public and not public then r.withdrawn=t end
    r.mark,r.public,r.pending=mark,public==true,false
    -- Editing a review cannot renew the underlying trade date.
    r.at=r.last
    updateSharing()
    return true
end
function W.feedback(key,role,details)
    local good,issues,rows=0,0,details and {} or nil
    local id,t=slot(key,role),now()
    local function add(name,r)
        if r.mark==1 then good=good+1 else issues=issues+1 end
        if rows then rows[#rows+1]={name=name,mark=r.mark,at=r.at} end
    end
    local mine=store.mine[id]
    if mine and mine.mark then add("You",mine) end
    for author,r in pairs(store.peers[id] or {}) do
        if author~=W.me and not W.blocked(author) and alive(t,r.at) then add(r.name,r) end
    end
    if rows then
        table.sort(rows,function(a,b)
            if (a.mark==1)~=(b.mark==1) then return b.mark==1 end
            if a.at~=b.at then return a.at>b.at end
            return a.name<b.name
        end)
    end
    return good,issues,rows
end
function W.feedbackLabel(key,role)
    local good,bad=W.feedback(key,role)
    if bad>0 then return bad..(bad==1 and " issue" or " issues").." in "..(good+bad),true end
    if good>0 then return good.." as agreed",false end
    return "No reviews",false
end
function W.flagged(o)
    local _,issues=W.feedback(o.key,W.roleOf(o))
    return issues>(o.seenIssues or 0)
end
function W.acknowledge(o)
    local _,issues=W.feedback(o.key,W.roleOf(o))
    o.seenIssues=issues
end
function W.watchFeedback(o)
    if not o or not o.key or W.blocked(o.key) then interest=nil return end
    local role=W.roleOf(o)
    local id=slot(o.key,role)
    if interest and interest.id==id then return end
    interest={id=id,key=o.key,role=role}
end
function W.reviewTick()
    local t=GetTime()
    for id,p in pairs(pending) do if p.untilAt<t then pending[id]=nil end end
    for id,at in pairs(recent) do if t-at>=30 then recent[id]=nil end end
    local q=interest
    if not q or not (W.visible or W.order) or t<nextAsk or recent[q.id] or
        W.blocked(q.key) or not valid(q.key) or q.key==W.me then return end
    local token=W.token()
    nextAsk=t+2
    pending[token]={key=q.key,role=q.role,untilAt=t+8,heard={}}
    if W.askPeers("RQ:"..token..":"..q.role..":"..q.key) then
        recent[q.id]=t
    else pending[token]=nil end
end
-- No forwarded votes, star totals or reviewer names in the payload. On a
-- lookup the original reviewer may reply privately from their own client.
function W.reviewMessage(sender,author,via,t)
    if not valid(author) or author==W.me or W.blocked(author) or not W.number(t[2],99999999)
        or not roleOK(t[3]) or not valid(t[4]) then return end
    local role,key=t[3],t[4]
    if key==W.me or author==key then return end
    local id=slot(key,role)
    if t[1]=="RQ" then
        if #t~=4 or (via~="CHANNEL" and via~="GUILD" and via~="PARTY" and via~="RAID")
            or GetTime()<nextReply then return end
        local r=store.mine[id]
        if not r then return end
        local mark,at
        if W.isShared(r) then mark,at=r.mark,r.at
        elseif alive(now(),r.withdrawn) then mark,at=0,r.withdrawn end
        if mark then
            nextReply=GetTime()+1.5
            W.whisper(sender,table.concat({"RV",t[2],role,key,mark,at},":"))
        end
        return
    end
    local q=pending[t[2]]
    if via~="WHISPER" or #t~=6 or not q or W.blocked(key) or q.untilAt<GetTime() or q.key~=key or q.role~=role
        or not t[5]:match("^[0-3]$") or not t[6]:match("^%d+$") or #t[6]>10 then return end
    local mark,at=tonumber(t[5]),tonumber(t[6])
    if not alive(now(),at) or q.heard[author] then return end
    q.heard[author]=true
    local bucket=store.peers[id] or {}
    local previous=bucket[author]
    if previous and previous.at>at then return end
    if mark==0 then
        bucket[author]=nil
    else
        bucket[author]={name=W.name(sender),mark=mark,at=at}
    end
    store.peers[id]=next(bucket) and bucket or nil
    expire()
    if W.visible then W.draw() end
end
