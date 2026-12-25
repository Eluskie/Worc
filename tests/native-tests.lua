-- Run from the project root using texlua tests/native-tests.lua.
local Client=dofile("tests/client.lua")
local cases, checks, failures = 0,0,{}
local function check(ok,msg)
    checks=checks+1
    assert(ok,msg)
end
local function equal(a,b,msg)
    check(a==b,("%s: expected %s, got %s"):format(msg,tostring(b),tostring(a)))
end
local function test(name,fn)
    cases=cases+1
    local ok,err=xpcall(fn,debug.traceback)
    if not ok then failures[#failures+1]=name.."\n"..err end
end

local function native(c)
    local e=c.env
    local create=e.CreateFrame
    e.CreateFrame=function(...)
        local f=create(...)
        local texture=f.CreateTexture
        f.CreateTexture=function(self,...)
            local t=texture(self,...)
            t.SetTexCoord=function(obj,...) obj.uv={...} end
            return t
        end
        return f
    end
    c.layers={{layerWidth=1002,layerHeight=668,tileWidth=256,tileHeight=256,minScale=1,maxScale=2,additionalZoomSteps=0}}
    c.tiles={}
    for i=1,12 do c.tiles[i]=400000+i end
    c.askedLayers,c.askedTiles=0,0
    e.C_Map.GetMapArtLayers=function(mapID)
        c.askedLayers=c.askedLayers+1
        if mapID==c.map then return c.layers end
    end
    e.C_Map.GetMapArtLayerTextures=function(mapID,layerIndex)
        c.askedTiles=c.askedTiles+1
        if mapID==c.map and layerIndex==1 then return c.tiles end
    end
    e.C_MapExplorationInfo={GetExploredMapTextures=function(id)
        if id==c.map then return c.explored end
    end}
end
local function phone(customize)
    local c=Client.new("Pepa Bunny",{setup=function(inst)
        native(inst)
        if customize then customize(inst,inst.env) end
    end}):login()
    c.ui=c.ns.ui
    c.env.SlashCmdList.WURK()
    return c
end

-- Textures are clipped using phone-relative screen coordinates and normalized source UVs.
local L,T,R,B,eps=6,38,342,153,1e-5
local function visible(c,base)
    local result={}
    for _,v in ipairs(c.regions) do
        local id=v:GetTexture()
        if type(id)=="number" and id>base and id<base+100 and v:IsVisible() then
            local anchor,parent,rel,x,y=v:GetPoint()
            check(anchor=="TOPLEFT" and parent==c.ui.phone and rel=="TOPLEFT","unexpected tile origin")
            local r={id=id,left=x,top=-y,right=x+v:GetWidth(),bottom=-y+v:GetHeight(),uv=v.uv}
            check(r.left>=L-eps and r.right<=R+eps and r.top>=T-eps and r.bottom<=B+eps,"texture leaked outside map")
            check(r.right>r.left and r.bottom>r.top,"zero-sized texture")
            local a,b,d,e=table.unpack(v.uv or {0,1,0,1})
            check(a>=-eps and b<=1+eps and a<b and d>=-eps and e<=1+eps and d<e,"bad UVs")
            if base==400000 then
                local idx=id-base-1
                check((idx%4+b)*256<=1002+eps and (math.floor(idx/4)+e)*256<=668+eps,
                    "padded part of an edge tile visible")
            end
            result[#result+1]=r
        end
    end
    return result
end
local function covered(c)
    local tiles=visible(c,400000)
    check(#tiles>0,"no native map tiles")
    local xx={L,R}
    for _,r in ipairs(tiles) do
        xx[#xx+1]=r.left
        xx[#xx+1]=r.right
    end
    table.sort(xx)
    table.sort(tiles,function(a,b) return a.top<b.top end)
    for i=2,#xx do
        if xx[i]-xx[i-1]>eps then
            local x=(xx[i]+xx[i-1])/2
            local bottom=T
            for _,r in ipairs(tiles) do
                if r.left<=x and r.right>=x then
                    check(r.top<=bottom+eps,"vertical gap in native map")
                    bottom=math.max(bottom,r.bottom)
                end
            end
            check(bottom>=B-eps,"incomplete native map coverage")
        end
    end
    check(c.ui.marker:IsVisible(),"native artwork has no player marker")
end
local function fallback(c)
    equal(#visible(c,400000),0,"stale base tiles")
    equal(#visible(c,500000),0,"stale overlay tiles")
    check(not c.ui.marker:IsVisible(),"marker on missing artwork")
end

test("late layers and texture IDs recover without player movement",function()
    local layers,tiles
    local c=phone(function(v) layers,tiles=v.layers,v.tiles v.layers,v.tiles=nil,nil end)
    fallback(c)
    c.layers=layers
    c:step(4)
    check(c.askedLayers>1 and c.askedTiles>0,"layer info not retried")
    fallback(c)
    c.tiles=tiles
    c:step(4)
    check(c.askedTiles>1,"art texture IDs not retried")
    covered(c)
end)
test("corners and seams",function()
    local c=phone()
    covered(c)
    -- (0,0) is a client sentinel, use a near-zero valid position at the upper left.
    for _,p in ipairs({{.001,.001},{1,0},{0,1},{1,1},{.01,.50},{.80,.999},{512/1002,256/668}}) do
        c.x,c.y=p[1],p[2]
        c.ns.draw()
        covered(c)
    end
end)
test("zone change, missing art, absent position, invalid coordinates",function()
    local c=phone()
    covered(c)
    c.map,c.tiles=1455,{}
    c.ns.draw()
    fallback(c)
    local d=phone()
    d.instance=true
    d.ns.draw()
    fallback(d)
    d.instance=false
    d.x,d.y=0,0
    d.ns.draw()
    fallback(d)
    d.x=1.5
    d.ns.draw()
    fallback(d)
end)
test("missing and zero map sizes",function()
    for _,layers in ipairs({{},{{tileWidth=256,tileHeight=256}},{{tileWidth=0,tileHeight=256,layerWidth=0,layerHeight=0}}}) do
        fallback(phone(function(c) c.layers=layers end))
    end
end)
test("absent or inaccessible map APIs",function()
    fallback(phone(function(_,e) e.C_Map=nil e.C_MapExplorationInfo=nil end))
    fallback(phone(function(_,e) e.C_Map.GetMapArtLayers=nil end))
    fallback(phone(function(_,e) e.C_Map.GetMapArtLayerTextures=function() error("unavailable") end end))
    covered(phone(function(_,e) e.C_MapExplorationInfo=nil end))
end)
test("explored overlay clips to viewport and stale tiles disappear",function()
    local c=phone(function(v)
        v.explored={
            {textureWidth=256,textureHeight=256,offsetX=360,offsetY=205,fileDataIDs={500001},
                isShownByMouseOver=false,isDrawOnTopLayer=false},
            {textureWidth=64,textureHeight=64,offsetX=0,offsetY=0,fileDataIDs={500002},
                isShownByMouseOver=false,isDrawOnTopLayer=false},
        }
    end)
    covered(c)
    local overlay=visible(c,500000)
    equal(#overlay,1,"only the center overlay should intersect")
    equal(overlay[1].id,500001,"wrong overlay")
    local uv=overlay[1].uv
    check(uv and uv[3]>0 and uv[4]<1,"overlay must crop vertical UVs")
    c.x,c.y=.99,.99
    c.ns.draw()
    equal(#visible(c,500000),0,"offscreen overlay should be hidden")
    covered(c)
end)

local function iconTest(spec)
    local c=phone(function(_,e)
        e.C_Item=spec.item and {
            GetItemIconByID=function(id) if id==14046 then return spec.item end end,
            GetItemInfoInstant=function(id) if id==14046 then return id,"Bag","Bag","",spec.item,1,0 end end,
        } or nil
        e.C_Spell=spec.spell and {
            GetSpellTexture=function(id) if id==18405 or id==20034 then return spec.spell end end,
            GetSpellInfo=function(id) if id==18405 or id==20034 then return {iconID=spec.spell,spellID=id} end end,
        } or nil
        if spec.skill then
            e.C_TradeSkillUI.GetTradeSkillTexture=function(line)
                if line==197 or line==333 then return spec.skill end
            end
        else
            e.C_TradeSkillUI=nil
        end
    end)
    local recipe=spec.enchant and "Crusader" or "Runecloth Bag"
    c.ui.search:Input(recipe)
    local row=c.ui.rows[1]
    equal(row.value.id,spec.enchant and 20034 or 18405,"search result")
    equal(row.icon:GetTexture(),spec.expected,"search icon")
    row:Click()
    equal(c.ui.recipeIcon:GetTexture(),spec.expected,"results icon")
    local sid=c.ns.query.sid
    c:receive({prefix="WURK1",sender="Pepa Mint",channel="WHISPER",text="O:"..sid..":44:25:1453:55:33:City:"})
    row:Click()
    check(c.ui.job:IsVisible(),"order not open")
    equal(c.ui.job.icon:GetTexture(),spec.expected,"order icon")
end
test("crafted item icon has priority",function()
    iconTest{item=123456,spell=234567,skill=345678,expected=123456}
end)
test("recipe spell without an item",function()
    iconTest{enchant=true,item=123456,spell=234567,skill=345678,expected=234567}
end)
test("missing item API falls back to spell",function()
    iconTest{spell=234567,skill=345678,expected=234567}
end)
test("missing item and spell APIs fall back to profession",function()
    iconTest{skill=345678,expected=345678}
end)
test("bundled icon fallback without live icon APIs",function()
    iconTest{expected="Interface\\AddOns\\Wurk\\Media\\Skill197"}
end)
for _,msg in ipairs(failures) do print(msg) end
print(("Native map and icon tests: %d/%d cases passed, %d checks"):format(cases-#failures,cases,checks))
assert(#failures==0,"native map/icon tests failed")
