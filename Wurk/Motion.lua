local _, W = ...
-- Sample the timing curves once. One driver handles only active transitions.
local function bezier(x1,y1,x2,y2)
    local function at(a,b,t)
        local u=1-t
        return 3*u*u*t*a+3*u*t*t*b+t*t*t
    end
    local samples = {[0]=0,[100]=1}
    for i=1,99 do
        local low,high=0,1
        for pass=1,12 do
            local t=(low+high)*.5
            if at(x1,x2,t)<i/100 then low=t else high=t end
        end
        samples[i]=at(y1,y2,(low+high)*.5)
    end
    return samples
end
local curves = {
    linear=setmetatable({},{__index=function(_,n) return n/100 end}),
    out=bezier(.23,1,.32,1),
    move=bezier(.77,0,.175,1),
    sheet=bezier(.32,.72,0,1)
}
local driver = CreateFrame("Frame")
local active = {}
driver:Hide()

function W.reduced()
    return W.db.reduceMotion or W.read(C_CVar and C_CVar.GetCVarBool,"reducedMotion") == true
end
function W.motion(key,start,finish,duration,curve,apply)
    local prior = active[key]
    if prior and prior.finish == finish and prior.apply == apply then return end
    if prior then start=prior.value end
    active[key]=nil
    if W.reduced() or start==finish or duration<=0 then
        apply(finish)
        return
    end
    active[key]={start=start,finish=finish,value=start,elapsed=0,
        duration=duration,curve=curves[curve],apply=apply}
    apply(start)
    driver:Show()
end
function W.finishMotion()
    for key,v in pairs(active) do
        active[key]=nil
        v.apply(v.finish)
    end
    driver:Hide()
end
function W.cancelMotion(key)
    active[key]=nil
end
driver:SetScript("OnUpdate",function(self,dt)
    for key,v in pairs(active) do
        v.elapsed=v.elapsed+dt
        local t=math.min(100,v.elapsed/v.duration*100)
        local i=math.floor(t)
        local progress=v.curve[i]
        if i<100 then progress=progress+(v.curve[i+1]-progress)*(t-i) end
        v.value=v.start+(v.finish-v.start)*progress
        if t==100 then active[key]=nil end
        v.apply(v.value)
    end
    if not next(active) then self:Hide() end
end)
