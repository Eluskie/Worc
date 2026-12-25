-- Simulate incoming offers and native map/trade events after the phone opens.
local Client=dofile("tests/client.lua")
local cases,checks=0,0
local function eq(got,expected,label)
    checks=checks+1
    assert(got==expected,("%s: expected %s, got %s"):format(label,tostring(expected),tostring(got)))
end
local function offer(c,location)
    c:receive({sender="Iris Ash",prefix="WURK1",channel="WHISPER",target=c.name,
        text="O:"..c.ns.query.sid..":333:100:"..location})
end
local function preview()
    cases=cases+1
    local c=Client.new("Pepa Bunny"):login()
    c.env.SlashCmdList.WURK("")
    c.ns.find(20034)
    offer(c,"1453:25:67:Stormwind City:Trade District")
    local row=c.ns.ui.rows[1]
    row.meetMap:Click()
    local panel=c.env.WurkMeetMap
    eq(c.ns.order,nil,"pin booked an order")
    eq(panel:IsVisible(),true,"preview visible")
    eq(panel.title:GetText(),"Iris Ash","preview identity")
    return c,panel,row
end
do
    local c,p=preview()
    eq(p.empty:IsShown(),true,"no art")
    eq(p.waypoint:IsShown(),false,"unsupported waypoint API")
    local map=c.env.C_Map
    map.GetMapArtLayers=function()
        return {{layerWidth=1002,layerHeight=668,tileWidth=256,tileHeight=256}}
    end
    map.GetMapArtLayerTextures=function()
        local ids={}
        for i=1,12 do ids[i]=400000+i end
        return ids
    end
    c:step(2)
    eq(p.empty:IsShown(),false,"delayed map art")
    eq(p.them:IsShown() and p.you:IsShown(),true,"both markers")
    p.plus:Click()
    eq(p.zoom>1,true,"zoom")
    offer(c,"1453:101:101:Stormwind City:")
    eq(p.empty:IsShown(),true,"location no longer available")
    eq(p.them:IsShown() or p.you:IsShown(),false,"stale marker")
    c.ns.find(nil)
    eq(p:IsShown(),false,"preview after leaving the search")
end
do
    local c,p=preview()
    local map=c.env.C_Map
    local pins={}
    map.CanSetUserWaypointOnMap=function(id) return id==1453 end
    c.env.UiMapPoint={CreateFromCoordinates=function(id,x,y) return {map=id,x=x,y=y} end}
    map.SetUserWaypoint=function(point) table.insert(pins,point) end
    c:step(1.3)
    eq(p.waypoint:IsVisible(),true,"waypoint supported")
    p.waypoint:Click()
    eq(p.waypoint.label:GetText(),"Waypoint set","initial waypoint")
    eq(pins[1].x,.25,"initial x")
    offer(c,"1453:80:78:Stormwind City:Trade District")
    eq(p.waypoint.label:GetText(),"Set waypoint","same-zone movement")
    eq(#pins,1,"waypoint moved without a click")
    p.waypoint:Click()
    eq(pins[2].x,.8,"new x")
    eq(pins[2].y,.78,"new y")
    c:step(28)
    eq(p.destination:GetText(),"Crafter (last seen)","offer expiry")
end
do
    local c,p,row=preview()
    c:event("TRADE_REQUEST","Other Person")
    eq(p:IsShown(),false,"incoming request covered by preview")
    eq(row.meetMap:IsVisible(),false,"preview during native popup")
    c:event("TRADE_REQUEST_CANCEL")
    c:step(1.3)
    eq(row.meetMap:IsVisible(),true,"preview after cancellation")
    row:Click()
    c:event("PARTY_INVITE_REQUEST","Iris Ash")
    c:setGroup({"Iris Ash"})
    local open
    for _,button in ipairs(c.ns.ui.phone.children) do
        if button.label and button.label:GetText()=="Open map" then open=button end
    end
    eq(open:IsVisible(),true,"order map button")
    open:Click()
    eq(p:IsVisible(),true,"order map")
    c:openTrade("Iris Ash")
    eq(c.ns.order.trading,true,"order trade active")
    eq(p:IsShown(),false,"trade obscured by map")
    eq(open:IsVisible(),false,"order map button during trade")
    c:closeTrade(true)
    eq(c.ns.order.trades,1,"confirmed trade")
    eq(open:IsVisible(),true,"order map after trade")
end
print(("Meeting map: %d cases passed, %d checks"):format(cases,checks))
