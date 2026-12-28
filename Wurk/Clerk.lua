local _, W = ...
-- Seven columns, two rows per gesture. Each pose has a transparent gutter.
local starts={duty=0,search=14,caution=28,near=42,saved=56}
local durations={duty=.72,search=.92,caution=.84,near=.78,saved=.76}
local actor,lastFrame,available,previousQuery,warning
local function pose(n)
    if n==lastFrame then return end
    lastFrame=n
    local x,y=(n%7)*144+2, math.floor(n/7)*100+3
    actor:SetTexCoord(x/1024,(x+140)/1024,y/1024,(y+94)/1024)
end
function W.bindClerk(t)
    actor=t
    local ok=t:SetTexture("Interface\\AddOns\\Wurk\\Media\\Orc",nil,nil,"TRILINEAR")
    if ok==false then
        t:SetTexture("Interface\\AddOns\\Wurk\\Media\\Clerk")
        actor=nil
        return
    end
    available=W.online
    pose(0)
end
function W.react(cue)
    if not actor or not starts[cue] then return end
    W.cancelMotion(actor)
    if not W.visible or W.reduced() or W.combat() then pose(0) return end
    local start=starts[cue]
    W.motion(actor,0,1,durations[cue],"linear",function(t)
        if t>=1 or W.reduced() then pose(0) return end
        pose(start+math.floor(t*13+.5))
    end)
end
function W.clerkState(active,subject)
    local ui=W.ui
    local flagged=subject and W.flagged(subject) and subject.key or nil
    local o=W.order
    local cue
    if flagged and warning~=flagged then
        cue="caution"
    elseif o and o.joined and o.near and not o.arrivalSeen and active==ui.job then
        o.arrivalSeen=true
        if not flagged and not o.trading and o.trades==0 then cue="near" end
    elseif active==ui.work and W.online and not available then
        cue="duty"
    elseif active==ui.choose and W.query~=previousQuery and not flagged then
        cue="search"
    end
    warning,available,previousQuery=flagged,W.online,W.query
    if cue then W.react(cue) end
end
