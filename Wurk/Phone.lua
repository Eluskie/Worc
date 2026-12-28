local _, W = ...
local art = "Interface\\AddOns\\Wurk\\Media\\"
local font = ChatFontNormal and ChatFontNormal:GetFont() or STANDARD_TEXT_FONT
local ink,dim,red = {23/255,21/255,22/255},{62/255,56/255,54/255},{154/255,29/255,16/255}
local paper,rule,field = {1,.976,.945},{202/255,195/255,189/255},{221/255,216/255,210/255}
local green,gold={10/255,100/255,59/255},{118/255,80/255,0}
local ui = {tab="Find", offset=0, rows={}, professions={}}
W.ui = ui
local function pin(f,parent,x,y,w,h)
    f:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    f:SetSize(w,h)
    return f
end
local function move(f,x,y)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT",f:GetParent(),"TOPLEFT",x,-y)
end
local function frame(parent,x,y,w,h,kind,name)
    return pin(CreateFrame(kind or "Frame",name,parent),parent,x,y,w,h)
end
local function tint(t,c,a)
    t:SetVertexColor(c[1],c[2],c[3],a or 1)
end
local function tex(f,name,x,y,w,h,c,layer)
    local t = pin(f:CreateTexture(nil,layer or "ARTWORK"),f,x,y,w,h)
    if name then t:SetTexture(art..name) end
    if c then tint(t,c) end
    return t
end
local function bar(f,x,y,w,h,c,alpha)
    local t = tex(f,nil,x,y,w,h)
    t:SetColorTexture(c[1],c[2],c[3],alpha or 1)
    return t
end
local function color(t,c)
    t:SetTextColor(c[1],c[2],c[3])
end
local function label(f,x,y,w,h,size,c,value,justify)
    local t = pin(f:CreateFontString(nil,"OVERLAY"),f,x,y,w,h)
    t:SetFont(font,size,"")
    t:SetJustifyH(justify or "LEFT")
    t:SetJustifyV("MIDDLE")
    t:SetWordWrap(false)
    color(t,c)
    t:SetText(value or "")
    return t
end
local function button(f,x,y,w,h,fn)
    local b = frame(f,x,y,w,h,"Button")
    b:SetScript("OnClick",fn)
    b:SetScript("OnMouseDown", function(self) self:SetAlpha(.82) end)
    b:SetScript("OnMouseUp", function(self) self:SetAlpha(1) end)
    b:SetScript("OnLeave", function(self) self:SetAlpha(1) end)
    return b
end
local function hover(b)
    local t = tex(b,"Field",0,2,b:GetWidth(),b:GetHeight()-4,ink,"BACKGROUND")
    t:SetAlpha(0)
    b:HookScript("OnEnter", function() t:SetAlpha(.075) end)
    b:HookScript("OnLeave", function() t:SetAlpha(0) end)
    b:HookScript("OnHide", function() t:SetAlpha(0) end)
end
local function edit(f,x,y,w,h,limit,justify)
    local e = frame(f,x,y,w,h,"EditBox")
    e:SetAutoFocus(false)
    e:SetMaxLetters(limit)
    e:SetFont(font,16,"")
    e:SetJustifyH(justify or "LEFT")
    color(e,ink)
    e:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    return e
end
-- Use the same images as the player's bags and profession book.
local function imageID(id)
    id = W.plain(id)
    if type(id) == "number" and id > 0 and id ~= 134400 then return id end
    if type(id) == "string" and id ~= "" then return id end
end
-- Prefer the actual output item. Enchants generally have only a spell.
local trainingSpell = {
    [129]=3273, [164]=2018, [165]=2108, [171]=2259, [185]=2550,
    [186]=2575, [197]=3908, [202]=4036, [333]=7411,
}
local function spellIcon(id)
    if not id then return end
    local spell=C_Spell or {}
    local icon=imageID(W.read(spell.GetSpellTexture or GetSpellTexture,id))
    if icon then return icon end
    local info=W.read(spell.GetSpellInfo,id)
    return imageID(info and info.iconID)
end
local function itemIcon(id)
    if not id then return end
    local item=C_Item or {}
    local icon=imageID(W.read(item.GetItemIconByID or item.GetItemIcon or GetItemIcon,id))
    if icon then return icon end
    local instant=item.GetItemInfoInstant or GetItemInfoInstant
    if instant then
        local ok,_,_,_,_,fileID=pcall(instant,id)
        if ok then return imageID(fileID) end
    end
end
local function feeText(fee)
    if fee==0 then return W.price(fee) end
    local coins=C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetCoinTextureString
    -- The wire protocol stores whole silver. WoW's money API takes copper.
    local value=W.read(coins,fee*100,13)
    if type(value)=="string" and value~="" then return value end
    return W.price(fee)
end
local requested={}
local function requestData(id)
    if not id or not C_Item or not C_Item.RequestLoadItemDataByID then return end
    local now=GetTime()
    if now<(requested[id] or 0) then return end
    requested[id]=now+15
    W.read(C_Item.RequestLoadItemDataByID,id)
end
local function hideTip(owner)
    if GameTooltip and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end
local function showTip(owner)
    local tip=GameTooltip
    local id=owner.itemID or owner.spellID
    if not tip or not id then return end
    tip:SetOwner(owner,"ANCHOR_LEFT")
    local display=owner.itemID and tip.SetItemByID or (not owner.itemID and tip.SetSpellByID)
    local shown=display and pcall(display,tip,id)
    if not shown and tip.SetHyperlink then
        shown=pcall(tip.SetHyperlink,tip,(owner.itemID and "item:" or "spell:")..id)
    end
    if shown then tip:Show() else hideTip(owner) end
end
local function bindTip(owner)
    owner:EnableMouse(true)
    owner:HookScript("OnEnter",showTip)
    owner:HookScript("OnLeave",hideTip)
    owner:HookScript("OnHide",hideTip)
end
local function setTip(owner,itemID,spellID)
    if owner.itemID==itemID and owner.spellID==spellID then return end
    owner.itemID,owner.spellID=itemID,spellID
    if GameTooltip and GameTooltip:IsOwned(owner) then
        hideTip(owner)
        if owner:IsShown() then showTip(owner) end
    end
end
local function skillIcon(t,line,icon)
    local skill = W.skills[line]
    local id = imageID(icon) or imageID(skill and skill.icon)
        or imageID(W.read(C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillTexture,line))
        or spellIcon(trainingSpell[line])
    if id and t:SetTexture(id) ~= false then
        t:SetTexCoord(.065,.935,.065,.935)
    else
        t:SetTexture(art.."Skill"..line)
        t:SetTexCoord(0,1,0,1)
    end
end
local function icon(t,r)
    local id = itemIcon(r[3])
    if r[3] and not id then requestData(r[3]) end
    if not id then id=spellIcon(r.id) end
    if not id then
        local recipe=W.read(C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo,r.id)
        id=imageID(recipe and (recipe.icon or recipe.iconID))
    end
    skillIcon(t,r[1],id)
end


local function page(f)
    return frame(f,0,214,360,374)
end
local function reveal(p,offset)
    W.motion(p,0,1,.20,"sheet",function(t)
        move(p,0,214+offset*(1-t))
        p:SetAlpha(.35+.65*t)
    end)
end
local function primary(p,y,fn)
    local b = button(p,24,y,312,46,fn)
    local body = CreateFrame("Frame",nil,b)
    body:SetPoint("CENTER",b,"CENTER",0,0)
    body:SetSize(312,46)
    b.bg=tex(body,"Action",0,0,312,46,red,"BACKGROUND")
    b.text=label(body,6,0,300,46,16,paper,"","CENTER")
    local function scale(v) body:SetScale(v) end
    local function up() W.motion(body,body:GetScale(),1,.15,"out",scale) end
    b:HookScript("OnMouseDown",function()
        if not W.reduced() then W.motion(body,body:GetScale(),.975,.10,"out",scale) end
    end)
    b:HookScript("OnMouseUp",up)
    b:HookScript("OnLeave",up)
    b:HookScript("OnHide",up)
    return b
end
local function tab(f,x,value,asset)
    local b=button(f,x,589,104,53,function()
        ui.search:ClearFocus()
        ui.fee:ClearFocus()
        if value=="Reviews" then W.showHistory(false) return end
        ui.reviewPage=nil
        ui.showWork=value=="Work"
        ui.tab=value
        if ui.showWork then W.refreshSkills() end
        W.draw()
    end)
    b.icon=tex(b,asset,41,5,22,22)
    if value=="Reviews" then tex(b,"Selected",42,6,20,20,paper,"OVERLAY") end
    b.text=label(b,0,28,104,20,13,dim,value,"CENTER")
    b.active=bar(b,36,-2,32,2,red)
    b.active:Hide()
    return b
end
local function shell()
    local f=CreateFrame("Frame","WurkPhone",UIParent)
    ui.phone=f
    f:Hide()
    f:SetSize(360,664)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetScale(math.min(1,(UIParent:GetHeight()-20)/664,(UIParent:GetWidth()-20)/360))
    local top=math.max(0,UIParent:GetHeight()*.45/f:GetScale()-332)
    f:SetPoint("CENTER",UIParent,"CENTER",W.db.px or UIParent:GetWidth()*.166/f:GetScale(),W.db.py or top)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",function(self) self:StartMoving() end)
    f:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing()
        local x,y=self:GetCenter()
        local cx,cy=UIParent:GetCenter()
        W.db.px,W.db.py=x-cx/self:GetScale(),y-cy/self:GetScale()
    end)
    table.insert(UISpecialFrames,"WurkPhone")
    tex(f,"Mobile",0,0,360,664,nil,"BACKGROUND")
    tex(f,"Wordmark",26,45,128,30,paper)
    W.bindClerk(tex(f,nil,176,19,103,69))
    ui.clock=label(f,31,13,91,20,12,paper)
    local close=button(f,309,14,39,39,function() f:Hide() end)
    tex(close,"Close",10,10,19,19,paper)
    ui.minimize=button(f,276,14,33,39,function()
        if W.order then
            f:Hide()
            local ticket=ui.ticket
            ticket:Show()
            W.draw()
            W.motion(ticket,0,1,.20,"out",function(t)
                ticket:SetAlpha(t)
                ticket:ClearAllPoints()
                ticket:SetPoint("TOP",UIParent,"TOP",0,-36+10*(1-t))
            end)
        end
    end)
    bar(ui.minimize,10,21,14,2,paper)
    bar(f,25,587,310,1,rule)
    ui.findTab=tab(f,24,"Find","Lens")
    ui.workTab=tab(f,128,"Work","Hammer")
    ui.reviewsTab=tab(f,232,"Reviews","Circle")
    ui.dot=tex(ui.workTab,"Circle",68,6,7,7,green)
    ui.unrated=tex(ui.reviewsTab,"Circle",68,6,7,7,red)
    f:SetScript("OnShow", function()
        W.visible=true
        ui.ticket:Hide()
        W.index(true)
        W.network()
        W.draw()
    end)
    f:SetScript("OnHide", function()
        W.visible=false
        ui.search:ClearFocus()
        ui.fee:ClearFocus()
        W.finishMotion()
    end)
    return f
end

local function scroll(list,delta,count,visible)
    return math.max(0,math.min(count-visible,list-delta))
end
local function makeFind(f)
    local p=page(f)
    ui.find=p
    local box=frame(p,24,13,312,40)
    tex(box,"Action",0,0,312,40,field,"BACKGROUND")
    tex(box,"Lens",12,11,18,18,dim)
    ui.placeholder=label(box,40,0,216,40,15,dim,"Find a recipe")
    local e=edit(box,40,0,235,40,55)
    ui.search=e
    ui.clear=button(box,273,0,39,40,function() e:SetText("") e:SetFocus() end)
    tex(ui.clear,"Close",11,12,16,16,dim)
    e:SetScript("OnTextChanged",function()
        ui.list,ui.offset=nil,0
        W.draw()
    end)
    e:SetScript("OnEnterPressed",function()
        e:ClearFocus()
        if ui.list and ui.list[1] then W.find(ui.list[1].id) end
    end)
    ui.empty=label(p,22,164,316,35,15,dim,"","CENTER")
    for i=1,6 do
        local row=button(p,22,59+(i-1)*51,316,51,function(self)
            e:ClearFocus()
            if self.value then W.find(self.value.id) end
        end)
        hover(row)
        bindTip(row)
        row.icon=tex(row,nil,3,9,33,33)
        row.nameText=label(row,48,4,238,23,16,ink)
        row.detail=label(row,48,26,238,18,13,dim)
        tex(row,"Next",294,16,17,17,dim)
        if i<6 then bar(row,48,50,266,1,rule) end
        ui.rows[i]=row
    end
    ui.thumb=bar(p,342,64,3,40,dim,.78)
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel",function(_,d)
        ui.offset=scroll(ui.offset,d,#ui.list,6)
        W.draw()
    end)
end
local function drawFind()
    local text=ui.search:GetText()
    ui.placeholder:SetShown(text=="")
    ui.clear:SetShown(text~="")
    if not ui.list then ui.list=W.search(text) end
    local list=ui.list
    ui.empty:SetText(#list==0 and "No matching recipes" or "")
    ui.offset=scroll(ui.offset,0,#list,6)
    ui.thumb:SetShown(#list>6)
    if #list>6 then
        local h=math.max(19,296*6/#list)
        ui.thumb:SetHeight(h)
        move(ui.thumb,342,64+(296-h)*ui.offset/(#list-6))
    end
    for i,b in ipairs(ui.rows) do
        local value=list[i+ui.offset]
        b.value=value
        b:SetShown(value~=nil)
        if value then
            b.nameText:SetText(value.title)
            b.detail:SetText(value.detail)
            setTip(b,value[3],value.id)
            icon(b.icon,value)
        end
    end
end

local function recipeHeader(p,back)
    local left=24
    if back then
        local btn=button(p,12,7,38,53,back)
        tex(btn,"Back",7,14,24,24,red)
        left=54
    end
    p.icon=tex(p,nil,left,14,40,40)
    p.tip=frame(p,left,14,40,40)
    bindTip(p.tip)
    p.title=label(p,left+53,9,281-left,26,20,ink)
    p.detail=label(p,left+53,35,281-left,21,13,dim)
    bar(p,24,66,312,1,rule)
end
local function drawRecipe(p,id)
    local recipe=W.recipes[id]
    setTip(p.tip,recipe[3],recipe.id)
    icon(p.icon,recipe)
    p.title:SetText(recipe.title)
    p.detail:SetText(recipe.detail)
end
-- Some clients only expose schematics for professions the player has opened.
local function materials(id)
    local schematic=W.read(C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic,id,false)
    local items={}
    for _,slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
        if slot.required~=false and (slot.quantityRequired or 0)>0 then
            local reagent=slot.reagents and slot.reagents[1]
            if reagent and reagent.itemID and #slot.reagents==1 then
                items[#items+1]={id=reagent.itemID,quantity=slot.quantityRequired}
            else
                items[#items+1]={name="See recipe for options",quantity=slot.quantityRequired}
            end
        end
    end
    if #items==0 and id==20034 then
        return {{id=12811,name="Righteous Orb",quantity=2},{id=14344,name="Large Brilliant Shard",quantity=4}}
    end
    return items
end
local function makeMaterials(p)
    local m=frame(p,24,72,312,80)
    p.mats=m
    m.rows={}
    label(m,0,0,91,23,14,ink,"Materials")
    m.legend=label(m,202,0,110,23,12,dim,"Bags / Need","RIGHT")
    m.pager=button(m,95,0,88,24,function()
        m.offset=m.offset+2
        if m.offset>=#m.items then m.offset=0 end
        W.draw()
    end)
    m.page=label(m.pager,0,0,88,23,12,red,"","CENTER")
    m.empty=label(m,0,24,312,36,13,dim,"Check materials with the crafter")
    for i=1,2 do
        local row=frame(m,0,24+(i-1)*26,312,26)
        bindTip(row)
        row.icon=tex(row,nil,0,3,20,20)
        row.title=label(row,29,0,198,26,13,dim)
        row.qty=label(row,230,0,82,26,14,ink,"","RIGHT")
        m.rows[i]=row
    end
    m:EnableMouseWheel(true)
    m:SetScript("OnMouseWheel",function(_,d)
        m.offset=scroll(m.offset,d*2,math.ceil(#m.items/2)*2,2)
        W.draw()
    end)
    bar(p,24,154,312,1,rule)
end
local function drawMaterials(p,id)
    local m=p.mats
    if m.id~=id then m.id,m.offset,m.items=id,0,nil end
    if not m.items or #m.items==0 then m.items=materials(id) end
    local n=#m.items
    m.pager:SetShown(n>2)
    m.page:SetText(("%d / %d   >"):format(m.offset/2+1,math.ceil(n/2)))
    m.empty:SetShown(n==0)
    local showCounts=false
    for i,row in ipairs(m.rows) do
        local mat=m.items[m.offset+i]
        row:SetShown(mat~=nil)
        if mat then
            local item=C_Item or {}
            local name=mat.id and W.read(item.GetItemNameByID or item.GetItemInfo or GetItemInfo,mat.id)
            local pic=itemIcon(mat.id)
            if not name or not pic then requestData(mat.id) end
            setTip(row,mat.id,nil)
            row.icon:SetTexture(pic or 134400)
            row.icon:SetTexCoord(.065,.935,.065,.935)
            row.title:SetText(name or mat.name or ("Item "..mat.id))
            local bags=mat.id and W.read(item.GetItemCount or GetItemCount,mat.id,false)
            if type(bags)=="number" then
                showCounts=true
                row.qty:SetText(bags.." / "..mat.quantity)
                color(row.qty,bags>=mat.quantity and green or red)
            else
                row.qty:SetText("× "..mat.quantity)
                color(row.qty,ink)
            end
        end
    end
    m.legend:SetShown(showCounts)
end
local function sameOffer(a,b)
    return a.key==b.key and a.fee==b.fee and a.sid==b.sid and a.guildOnly==b.guildOnly
end
local function selectOffer(row)
    local offer=row.value
    if not offer or not W.current(offer) then return end
    if row.down and not sameOffer(row.down,offer) then return end
    local p=ui.choose
    p.manual,p.key,p.fee,p.guildOnly=true,offer.key,offer.fee,offer.guildOnly
    W.draw()
end
local function whisperCrafter(offer)
    local target=offer.sender
    local recipe=W.query and W.recipes[W.query.id]
    local chat=ChatFrameUtil or {}
    local open=chat.OpenChat or ChatFrame_OpenChat
    local active=chat.GetActiveWindow or ChatEdit_GetActiveWindow
    if not recipe or not open or not active or W.key(target)~=offer.key then
        W.message("Could not open a whisper")
        return
    end
    local box=W.read(active)
    if box and box:GetText()~="" then
        W.message("Finish your chat message first")
        return
    end
    W.read(open,"")
    box=W.read(active)
    if not box then W.message("Could not open a whisper") return end
    if box:GetText()~="" then W.message("Finish your chat message first") return end
    -- Forever names may contain spaces. Set the recipient separately from the text.
    if box.SetChatType and box.SetTellTarget then
        box:SetChatType("WHISPER")
        box:SetTellTarget(target)
    else
        box:SetAttribute("chatType","WHISPER")
        box:SetAttribute("tellTarget",target)
    end
    if box.UpdateHeader then box:UpdateHeader()
    elseif ChatEdit_UpdateHeader then ChatEdit_UpdateHeader(box) end
    local title=recipe.title:gsub("[%c|]"," ")
    box:SetText("Hi! Could you craft "..title.." for me?")
end
local function request(b)
    local offer=ui.choose.selected
    if not offer or not W.current(offer) or W.combat() then W.draw() return end
    if b.down and not sameOffer(b.down,offer) then
        W.message("Check the updated offer")
        return
    end
    b.down=nil
    if offer.guildOnly then whisperCrafter(offer)
    elseif W.flagged(offer) then W.showProfile(offer)
    else W.request(offer) end
end
local function makeChoose(f)
    local p=page(f)
    ui.choose=p
    recipeHeader(p,function() W.find(nil) end)
    makeMaterials(p)
    p.label=label(p,24,161,160,24,14,ink,"Choose a crafter")
    p.count=label(p,181,161,68,24,12,dim,"","RIGHT")
    p.reviews=button(p,251,156,85,32,function()
        if p.selected then W.showProfile(p.selected) end
    end)
    label(p.reviews,0,0,85,32,14,red,"Reviews >","RIGHT")
    p.empty=label(p,24,218,312,44,14,dim,"","CENTER")
    p.rows={}
    for i=1,3 do
        local b=button(p,20,189+(i-1)*43,320,43,selectOffer)
        b:HookScript("OnMouseDown",function(self) self.down=self.value end)
        b.bg=tex(b,"Choice",0,1,320,41,{1,.894,.847},"BACKGROUND")
        hover(b)
        b.radio=tex(b,"Radio",7,12,18,18,dim)
        b.tick=tex(b,"Selected",7,12,18,18,paper,"OVERLAY")
        b.nameText=label(b,35,2,187,21,15,ink)
        b.guild=label(b,35,21,33,19,12,green,"Guild")
        b.detail=label(b,35,21,180,19,12,dim)
        b.feedback=label(b,216,21,92,19,12,dim,"","RIGHT")
        b.price=label(b,224,1,84,20,15,ink,"","RIGHT")
        p.rows[i]=b
    end
    p.primary=primary(p,318,request)
    p.primary:HookScript("OnMouseDown",function(b) b.down=p.selected end)
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel",function(_,d)
        p.offset=scroll(p.offset,d,p.total,3)
        W.draw()
    end)
end

local function drawChoose(q)
    local p=ui.choose
    if p.query~=q then
        p.query,p.offset,p.manual,p.key,p.fee,p.guildOnly=q,0,false,nil,nil,nil
    end
    drawRecipe(p,q.id)
    drawMaterials(p,q.id)
    local offers=W.results()
    local selected
    -- Promote a late guild match unless the player already picked a row.
    -- A new quote for the same crafter still needs an explicit selection.
    local first=offers[1]
    if first and not p.manual and (not p.key or first.key~=p.key or first.guildOnly~=p.guildOnly) then
        p.key,p.fee,p.guildOnly=first.key,first.fee,first.guildOnly
    end
    if p.key then
        for _,offer in ipairs(offers) do
            if offer.key==p.key and offer.fee==p.fee and offer.guildOnly==p.guildOnly then
                selected=offer
                break
            end
        end
    end
    p.total,p.selected=#offers,selected
    p.reviews:SetShown(selected~=nil)
    p.offset=scroll(p.offset,0,#offers,3)
    p.count:SetText(#offers>3 and ("%d–%d of %d"):format(p.offset+1,p.offset+3,#offers) or "")
    p.empty:SetText(#offers==0 and W.status() or "")
    p.label:SetText(p.key and not selected and "Offer changed" or "Choose a crafter")
    for i,b in ipairs(p.rows) do
        local offer=offers[p.offset+i]
        b.value=offer
        b:SetShown(offer~=nil)
        if offer then
            local chosen=offer==selected
            b.bg:SetShown(chosen)
            b.tick:SetShown(chosen)
            b.radio:SetTexture(art..(chosen and "Circle" or "Radio"))
            tint(b.radio,chosen and red or dim)
            b.nameText:SetText(offer.name)
            b.guild:SetShown(offer.guild==true)
            move(b.detail,offer.guild and 73 or 35,21)
            b.detail:SetWidth(offer.guild and 142 or 180)
            b.detail:SetText(offer.guildOnly and "Knows this recipe" or W.where(offer.place))
            local score,issue=W.feedbackLabel(offer.key,"C")
            b.feedback:SetText(score)
            color(b.feedback,issue and red or dim)
            b.price:SetText(offer.guildOnly and "" or feeText(offer.fee))
            if b.price:GetStringWidth()>84 then b.price:SetText(W.price(offer.fee)) end
            b.nameText:SetWidth(math.min(191,269-b.price:GetStringWidth()))
        end
    end
    local allowed=selected~=nil and not W.combat()
    p.primary:SetEnabled(allowed)
    p.primary:SetAlpha(allowed and 1 or .54)
    local action="Select a crafter"
    if W.combat() then action="Paused in combat"
    elseif selected then
        if selected.guildOnly then action="Whisper · "..selected.name
        elseif W.flagged(selected) then action="Review concerns first"
        else action="Request · "..selected.name.." · "..W.price(selected.fee) end
    end
    p.primary.text:SetText(action)
    return selected
end

local function saveFee()
    local value = W.fee(ui.fee:GetText())
    if not value then
        ui.fee:SetText(W.gold(W.db.fee))
        W.message("Invalid fee")
        return false
    end
    W.feeChanged(value)
    ui.fee:SetText(W.gold(value))
    return true
end
local function openSkill(line)
    if W.combat() or not line then return end
    if C_TradeSkillUI and C_TradeSkillUI.OpenTradeSkill then
        pcall(C_TradeSkillUI.OpenTradeSkill,line)
    end
end
local function makeWork(f)
    local p = page(f)
    ui.work = p
    local sw = button(p,24,10,312,46,function()
        local ok = saveFee()
        ui.fee:ClearFocus()
        if not ok then return end
        if not W.online and not W.canWork() then
            if ui.professions[1].line then openSkill(ui.professions[1].line) end
            return
        end
        W.availability(not W.online)
    end)
    ui.toggle = sw
    label(sw,0,0,244,25,17,ink,"Available for orders")
    ui.guildHint=label(sw,0,25,260,20,12,dim)
    sw.bg = tex(sw,"Switch",264,9,48,28,field)
    sw.knob = tex(sw,"Circle",267,12,22,22,paper,"OVERLAY")
    tex(p,"Field",24,65,312,44,field,"BACKGROUND")
    label(p,38,65,139,44,15,ink,"Service fee")
    ui.fee = edit(p,182,65,118,44,8,"RIGHT")
    label(p,306,65,22,44,16,gold,"g")
    ui.fee:SetText(W.gold(W.db.fee))
    ui.fee:SetScript("OnEditFocusGained",function(self) self:HighlightText() end)
    ui.fee:SetScript("OnEditFocusLost",function(self) self:HighlightText(0,0) saveFee() end)
    ui.fee:SetScript("OnEscapePressed",function(self) self:SetText(W.gold(W.db.fee)) self:ClearFocus() end)
    ui.profTitle = label(p,24,123,312,26,13,dim,"Professions")
    for i=1,5 do
        local b = button(p,24,148+(i-1)*44,312,45,function(self)
            ui.fee:ClearFocus()
            openSkill(self.line)
        end)
        hover(b)
        b.icon = tex(b,nil,2,8,29,29)
        b.title = label(b,42,0,161,45,14,ink)
        b.count = label(b,201,0,80,45,13,dim,"","RIGHT")
        tex(b,"Next",285,14,17,17,dim)
        ui.professions[i] = b
    end
end
local function drawWork()
    local entries = {}
    for _,s in pairs(W.skills) do entries[#entries+1] = s end
    table.sort(entries,function(a,b)
        local x,y = a.line==129 or a.line==185, b.line==129 or b.line==185
        if x ~= y then return y end
        return a.name < b.name
    end)
    ui.profTitle:SetText(#entries>0 and "Professions" or "No professions")
    ui.guildHint:SetText(IsInGuild() and "Guildmates can still find your recipes" or "Accept requests from other players")
    ui.toggle:SetAlpha((W.canWork() or W.online) and 1 or .6)
    tint(ui.toggle.bg, W.online and (W.workSignal() and green or gold) or field)
    local shift=W.online and 283 or 267
    if ui.toggle.knobX~=shift then
        local knob=ui.toggle.knob
        if ui.toggle.knobX then
            W.motion(knob,ui.toggle.knobX,shift,.15,"out",function(x) move(knob,x,12) end)
        else move(knob,shift,12) end
        ui.toggle.knobX=shift
    end
    for i,b in ipairs(ui.professions) do
        local s = entries[i]
        b:SetShown(s~=nil)
        b.line = s and s.line
        if s then
            local n = W.count(s.line)
            skillIcon(b.icon,s.line,s.icon)
            b.title:SetText(s.name)
            b.count:SetText(n>0 and (n..(n==1 and " recipe" or " recipes")) or "Scan")
            color(b.count,n>0 and dim or red)
        end
    end
end


local function makeJob(f)
    local p=page(f)
    ui.job=p
    recipeHeader(p)
    makeMaterials(p)
    p.player=label(p,24,164,203,26,17,ink)
    p.price=label(p,230,164,106,26,16,ink,"","RIGHT")
    p.place=label(p,24,190,312,21,14,dim)
    p.location=label(p,24,212,145,20,13,dim)
    p.reviews=button(p,168,207,168,30,function()
        if W.order then W.showProfile(W.order) end
    end)
    p.feedback=label(p.reviews,0,0,168,30,13,red,"","RIGHT")
    p.status=label(p,24,238,312,30,16,red,"","CENTER")
    p.primary=primary(p,277,function(b)
        if not W.order or b.order~=W.order or b.label~=p.action:GetText() then return end
        if p.mapAction then W.openMeetMap()
        elseif W.flagged(W.order) then W.showProfile(W.order)
        elseif not W.order.joined then W.invite()
        else W.trade() end
    end)
    p.action=p.primary.text
    p.primary:HookScript("OnMouseDown",function(b)
        b.order,b.label=W.order,p.action:GetText()
    end)
    p.recipe=button(p,24,325,125,44,W.openRecipe)
    hover(p.recipe)
    label(p.recipe,0,0,125,44,14,red,"Recipe","CENTER")
    p.finish=button(p,24,325,312,44,function()
        if not W.order then return end
        local done=W.order.trades>0
        W.endJob(done and "Done" or "Cancelled",true,done)
    end)
    p.exit=label(p.finish,0,0,312,44,14,dim,"","CENTER")
end
local function makeTicket()
    local t=button(UIParent,0,0,208,54,W.open)
    t:ClearAllPoints()
    t:SetPoint("TOP",UIParent,"TOP",0,-36)
    t:SetFrameStrata("DIALOG")
    t:SetClampedToScreen(true)
    tex(t,"Ticket",0,0,208,54,ink,"BACKGROUND")
    t.icon=tex(t,nil,9,15,24,24)
    t.nameText=label(t,42,4,144,23,14,paper)
    t.status=label(t,42,25,144,22,12,{1,.8,.68})
    tex(t,"Next",182,19,16,16,paper)
    t:Hide()
    ui.ticket=t
end
local function orderStatus(o)
    if W.combat() then return "Paused in combat" end
    if o.trading then return "Trading" end
    if o.lost then return "Reconnecting..." end
    if not o.joined then
        if o.seller then return "Customer requested" end
        return o.received and "Waiting for invite" or "Request sent"
    end
    if o.trades>0 then return "Trade recorded" end
    return o.near==true and "In trade range" or "Meet "..o.name
end

local function drawJob(o)
    local p = ui.job
    drawRecipe(p,o.id)
    drawMaterials(p,o.id)
    p.player:SetText(o.name)
    p.price:SetText(feeText(o.fee))
    if p.price:GetStringWidth()>106 then p.price:SetText(W.price(o.fee)) end
    p.place:SetText(W.where(o.place))
    local score,issue=W.feedbackLabel(o.key,W.roleOf(o))
    p.feedback:SetText(score.."  >")
    color(p.feedback,issue and red or dim)
    local place = o.place
    p.location:SetText(place and place.x and ("Approx. %d, %d"):format(math.floor(place.x*100+.5),math.floor(place.y*100+.5)) or "")
    local action, state, enabled
    if W.combat() then state = "Paused"
    elseif o.trading then state = "Trading"
    elseif not o.joined then
        if o.seller then
            if GetTime()-o.lastInvite > 3 then action,enabled = "Invite",true else state = "Inviting..." end
        else state = o.received and "Waiting for invite" or "Requesting..." end
    else
        local phase = W.tradeState(o)
        if phase=="Reset trade" then
            action,enabled = phase,true
        elseif phase and phase~="Cooling" then
            state = phase
        else
            enabled = o.near == true and not o.lost and not phase
            if o.lost then state = "Reconnecting..."
            elseif o.near~=true then state = "Out of range"
            elseif o.requested and o.requested>GetTime() then state = "Trade requested" end
            action = o.trades > 0 and "Trade again" or "Trade"
        end
    end
    p.mapAction = not W.combat() and not W.tradeOccupied() and
        (state=="Out of range" or (not action and not o.joined))
    if p.mapAction then action,enabled="Open map",true end
    local status=state or orderStatus(o)
    if state=="Out of range" then status=orderStatus(o) end
    if W.flagged(o) and not W.combat() and not W.tradeOccupied() then
        p.mapAction=false
        status="A player reported an issue"
        action,enabled="Review concerns first",true
    end
    p.status:SetText(status)
    if p.previous~=status then
        W.motion(p.status,.3,1,.16,"out",function(v) p.status:SetAlpha(v) end)
        p.previous=status
    end
    p.primary:SetShown(action ~= nil)
    p.action:SetText(action or "")
    p.primary:SetEnabled(enabled == true)
    p.primary:SetAlpha(enabled and 1 or .5)
    p.recipe:SetShown(o.seller)
    local w = o.seller and 168 or 312
    p.finish:SetWidth(w)
    p.exit:SetWidth(w)
    move(p.finish,336-w,325)
    local leave = o.wasSolo and o.joined and GetNumGroupMembers() == 2 and W.member(o.key) and not W.combat()
    p.exit:SetText(o.trades > 0 and (leave and "Done & leave" or "Done") or "Cancel")
end

function W.draw()
    if not ui.phone or not ui.ticket then return end
    local o=W.order
    if not o then ui.ticket:Hide()
    elseif ui.ticket:IsShown() then
        icon(ui.ticket.icon,W.recipes[o.id])
        ui.ticket.nameText:SetText(o.name.." · "..W.price(o.fee))
        ui.ticket.status:SetText(orderStatus(o))
    end
    if not W.visible then return end
    local work=(o and ui.showWork) or (not o and ui.tab=="Work")
    local active=ui.reviewPage or (work and ui.work or o and ui.job or W.query and ui.choose or ui.find)
    ui.clock:SetText(date("%H:%M"))
    ui.minimize:SetShown(o~=nil)
    ui.find:SetShown(active==ui.find)
    ui.choose:SetShown(active==ui.choose)
    ui.job:SetShown(active==ui.job)
    ui.work:SetShown(active==ui.work)
    ui.findTab.text:SetText(o and "Order" or "Find")
    local fc=(work or ui.reviewPage) and dim or red
    local wc=work and not ui.reviewPage and red or dim
    local rc=ui.reviewPage and red or dim
    tint(ui.findTab.icon,fc)
    color(ui.findTab.text,fc)
    tint(ui.workTab.icon,wc)
    color(ui.workTab.text,wc)
    tint(ui.reviewsTab.icon,rc)
    color(ui.reviewsTab.text,rc)
    ui.findTab.active:SetShown(not work and not ui.reviewPage)
    ui.workTab.active:SetShown(work and not ui.reviewPage)
    ui.reviewsTab.active:SetShown(ui.reviewPage~=nil)
    ui.dot:SetShown(W.online)
    if W.online then tint(ui.dot,W.workSignal() and green or gold) end
    local destination
    W.drawReviews()
    if ui.reviewPage then destination=o or (active==ui.profile and ui.subject or nil)
    elseif active==ui.job then drawJob(o) destination=o
    elseif active==ui.work then drawWork()
    elseif active==ui.choose then destination=drawChoose(W.query)
    else drawFind() end
    W.watchFeedback(o or destination)
    if destination and destination.guildOnly then destination=nil end
    if W.drawMeetMap then W.drawMeetMap(destination) end
    W.clerkState(active,destination)
    if ui.active~=active then ui.notice:Hide() end
    if ui.active and ui.active~=active and not ui.instant then
        reveal(active,active==ui.find and -9 or 12)
    end
    ui.active=active
end

function W.message(text)
    if not W.order and ui.ticket then ui.ticket:Hide() end
    if not W.visible then return end
    ui.notice.text:SetText(text)
    ui.notice:Show()
    ui.notice.seq = (ui.notice.seq or 0)+1
    local version = ui.notice.seq
    C_Timer.After(2.4,function() if ui.notice.seq == version then ui.notice:Hide() end end)
end
function W.open()
    ui.showWork = false
    if W.order then ui.tab="Find" end
    if W.order then ui.search:ClearFocus() ui.fee:ClearFocus() end
    if ui.phone:IsShown() then W.draw() else ui.phone:Show() end
end
local function toggle()
    if ui.phone:IsShown() then ui.phone:Hide() else W.open() end
end

local function minimap()
    if not Minimap then return end
    local b = CreateFrame("Button","WurkButton",Minimap)
    b:SetSize(33,33)
    b:SetFrameLevel(Minimap:GetFrameLevel()+10)
    local mark = tex(b,"Mark",0,0,33,33)
    local function layout()
        local a = W.db.angle or math.rad(205)
        local r = Minimap:GetWidth()*.5+4
        b:ClearAllPoints()
        b:SetPoint("CENTER",Minimap,"CENTER",r*math.cos(a),r*math.sin(a))
    end
    layout()
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart",function(self)
        self:SetScript("OnUpdate",function()
            local x,y = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            local cx,cy = Minimap:GetCenter()
            W.db.angle = math.atan2(y/s-cy,x/s-cx)
            layout()
        end)
    end)
    b:SetScript("OnDragStop",function(self) self:SetScript("OnUpdate",nil) end)
    b:SetScript("OnEnter",function() mark:SetAlpha(.8) end)
    b:SetScript("OnLeave",function() mark:SetAlpha(1) end)
    b:SetScript("OnClick",function()
        local opening=not ui.phone:IsShown()
        toggle()
        if opening then
            W.motion(ui.phone,.25,1,.18,"out",function(v) ui.phone:SetAlpha(v) end)
        end
    end)
end
function W.build()
    local f = shell()
    makeFind(f)
    makeChoose(f)
    makeWork(f)
    makeJob(f)
    W.buildReviewViews(f,{page=page,button=button,label=label,tex=tex,bar=bar,hover=hover,
        primary=primary,icon=icon,field=field,red=red,ink=ink,dim=dim,rule=rule,green=green,
        color=color,scroll=scroll,tint=tint})
    makeTicket()
    ui.notice = frame(f,24,485,312,42)
    ui.notice:SetFrameLevel(f:GetFrameLevel()+8)
    tex(ui.notice,"Field",0,0,312,42,ink)
    ui.notice.text = label(ui.notice,0,0,312,42,14,paper,"","CENTER")
    ui.notice:Hide()
    minimap()
    if W.buildMeetMap then W.buildMeetMap() end
    SLASH_WURK1 = "/worc"
    SLASH_WURK2 = "/wurk"
    SlashCmdList.WURK = function(input)
        local cmd,arg = (input or ""):match("^%s*(%S+)%s*(.-)%s*$")
        cmd=(cmd or ""):lower()
        if cmd=="reviews" then W.open() W.showHistory(false)
        elseif cmd=="test" then W.test(arg)
        elseif cmd=="motion" then
            if arg=="off" or arg=="on" then
                W.db.reduceMotion=arg=="off"
                W.finishMotion()
            end
            print("Worc motion "..(W.reduced() and "reduced" or "on").."  (/worc motion on|off)")
        else
            ui.instant=true
            toggle()
            ui.instant=nil
        end
    end
end
