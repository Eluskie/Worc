local Client=dofile("tests/client.lua")
local s=Client.new("Pepa Bunny",{profession=333,recipes={[20034]=true},filtered={}}):login()
s.env.WurkButton:Click()
s.ui=s.ns.ui
s:event("TRADE_SKILL_SHOW")
s:step(1)
assert(s.ns.knows(20034))
s:event("TRADE_SKILL_CLOSE")
s.profession=nil
s:event("SKILL_LINES_CHANGED") s:step(2)
s.profession=333
s:event("SKILL_LINES_CHANGED") s:step(2)
assert(not s.ns.knows(20034))
s.env.C_TradeSkillUI.GetFilteredRecipeIDs=nil
s:event("TRADE_SKILL_SHOW")
s:step(.5)
assert(s.ns.knows(20034))
local m=s.env.C_Map
m.GetMapArtLayers=function(map) return {{layerWidth=1002,layerHeight=668,tileWidth=256,tileHeight=256}} end
m.GetMapArtLayerTextures=function(map,idx) return {1,2,3,4,5,6,7,8,9,10,11,12} end
for i=1,20 do
    s.x,s.y=.05*i,.05*i
    s.ns.draw()
    assert(s.ui.tiles[1]:IsVisible() and s.ui.marker:IsVisible())
    for _,v in ipairs(s.ui.tiles) do
        if v:IsVisible() then
            local _,_,_,x,y=v:GetPoint()
            assert(x>=6 and -y>=38 and x+v.width<=342.0001 and -y+v.height<=153.0001)
        end
    end
end
s.x=nil
s.ns.draw()
assert(not s.ui.streets and not s.ui.marker:IsVisible() and not s.ui.tiles[1]:IsVisible())
s.ns.find(20034)
s:drain()
s:step(3.1)
assert(#s:drain()>=1)
print("Filtered book, unlearn/relearn, missing list API, 20 map positions, fallback, cold join retry passed")
