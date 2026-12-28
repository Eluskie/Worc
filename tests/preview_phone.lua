local c=dofile("tests/client.lua").new("Test Mage",{setup=function(client)
    local mt=getmetatable(client.env.UIParent)
    function mt:SetJustifyH(val) self.align=val end
end}):login()
c.env.SlashCmdList.WURK("")
local ui=c.ns.ui
assert(ui.find:IsVisible() and ui.findTab.active:IsVisible())
assert(ui.rows[1].detail.font[2]==13 and ui.findTab.text.font[2]==13)
local function write(...)
    local row={...}
    for i,v in ipairs(row) do row[i]=tostring(v) end
    print(table.concat(row,"\t"))
end
write("recipes",1,0,"Frame","",0,0,0,360,450,"",1,1,1,1,0,"")
local function coords(t)
    if t==ui.phone then return 0,-214 end
    local _,relative,_,x,y=t:GetPoint()
    local px,py=coords(relative or t.parent)
    return px+(x or 0),py-(y or 0)
end
for n,t in ipairs(c.regions) do
    local p=t.parent
    while p and p~=ui.phone do p=p.parent end
    if p and t:IsVisible() and t.alpha>0 and t:GetPoint() and t.width>0 then
        local x,y=coords(t)
        if y>=0 or (t.texture or ""):find("Mobile") then
            local color=t.textColor or t.color or t.vertexColor or {}
            local val=t.color and "solid" or t.texture or t.text
            if type(val)=="number" then
                for _,b in ipairs(ui.rows) do
                    if b.icon==t and b.value then val="Skill"..b.value[1] end
                end
            end
            write("recipes",n+1,1,t.kind,t.layer or "",0,x,y,t.width,t.height,val or "",
                color[1] or 1,color[2] or 1,color[3] or 1,(color[4] or 1)*t.alpha,
                t.font and t.font[2] or 0,t.align or "LEFT")
        end
    end
end
for _,tab in ipairs({ui.workTab,ui.reviewsTab,ui.findTab}) do
    tab:Click()
    for _,other in ipairs({ui.findTab,ui.workTab,ui.reviewsTab}) do
        assert(other.active:IsVisible()==(other==tab))
    end
end

local function L(c)
    local function channel(x)
        if x<=.04045 then return x/12.92 end
        return ((x+.055)/1.055)^2.4
    end
    return .2126*channel(c[1])+.7152*channel(c[2])+.0722*channel(c[3])
end
local function contrast(label,bg)
    local ratio=(L(bg)+.05)/(L(label.textColor)+.05)
    assert(ratio>=4.5, label.text.." has low contrast")
    io.stderr:write(("%s contrast %.2f:1\n"):format(label.text,ratio))
end
local paper={1,.976,.945}
contrast(ui.placeholder,ui.placeholder.parent.regions[1].vertexColor)
contrast(ui.rows[1].detail,paper)
contrast(ui.rows[1].nameText,paper)
contrast(ui.findTab.text,paper)
contrast(ui.workTab.text,paper)
ui.search:SetText("Mooncloth Bag")
assert(not ui.placeholder:IsShown() and ui.rows[1].value.title=="Mooncloth Bag")
ui.search:SetText("")
assert(ui.placeholder:IsShown())
