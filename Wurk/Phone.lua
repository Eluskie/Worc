local _, W = ...
local art = "Interface\\AddOns\\Wurk\\Media\\"
local font = ChatFontNormal and ChatFontNormal:GetFont() or STANDARD_TEXT_FONT
local white, dim, violet, gold = {1,0.96471,0.92157}, {0.81961,0.74118,0.68627}, {1,0.62353,0.45882}, {1,0.67059,0.41961}
local field, dark, green = {0.27843,0.21961,0.2}, {0.15686,0.0902,0.06275}, {0.15686,0.60392,0.4}
local ui = {tab="Find", offset=0, rows={}, tiles={}, professions={}}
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
    b:SetScript("OnMouseDown", function(self) self:SetAlpha(.7) end)
    b:SetScript("OnMouseUp", function(self) self:SetAlpha(1) end)
    b:SetScript("OnLeave", function(self) self:SetAlpha(1) end)
    return b
end
local function hover(b)
    local t = tex(b,"Field",0,2,b:GetWidth(),b:GetHeight()-4,white,"BACKGROUND")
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
    color(e,white)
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
local function skillIcon(t,line,icon)
    local skill = W.skills[line]
    local id = imageID(icon) or imageID(skill and skill.icon)
        or imageID(W.read(C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillTexture,line))
    if id and t:SetTexture(id) ~= false then
        t:SetTexCoord(.065,.935,.065,.935)
    else
        t:SetTexture(art.."Skill"..line)
        t:SetTexCoord(0,1,0,1)
    end
end
local function icon(t,r)
    local item = r[3] and C_Item and (C_Item.GetItemIconByID or C_Item.GetItemIcon)
    local id = (item and imageID(W.read(item,r[3])))
        or imageID(W.read(C_Spell and C_Spell.GetSpellTexture,r.id))
    skillIcon(t,r[1],id)
end

-- Map art stays in the client. Clip every tile to the phone's header.
local function crop(t,x,y,w,h,fw,fh)
    local a,b = math.max(6,x),math.max(38,y)
    local c,d = math.min(342,x+w),math.min(153,y+h)
    t:ClearAllPoints()
    pin(t,ui.phone,a,b,c-a,d-b)
    t:SetTexCoord((a-x)/fw,(c-x)/fw,(b-y)/fh,(d-y)/fh)
    t:Show()
end
local function fileSize(n)
    local size = 16
    while size < n do size = size*2 end
    return size
end
local function clearMap()
    for _,tile in ipairs(ui.tiles) do tile:Hide() end
    ui.marker:Hide()
    ui.map = nil
end
local function drawLayer(p,layer,ids)
    local lw,lh,tw,th = layer.layerWidth,layer.layerHeight,layer.tileWidth,layer.tileHeight
    if not (lw and lh and tw and th) or math.min(lw,lh,tw,th) <= 0 then return end
    local scale = math.max(1160/lw,115/lh)
    local x0 = math.max(342-lw*scale,math.min(6,174-p.x*lw*scale))
    local y0 = math.max(153-lh*scale,math.min(38,94-p.y*lh*scale))
    local count = 0
    local function grid(files,dx,dy,w,h,level)
        local cols = math.ceil(w/tw)
        local left,top = x0+dx*scale,y0+dy*scale
        local firstCol = math.max(0,math.floor((6-left)/(tw*scale)))
        local firstRow = math.max(0,math.floor((38-top)/(th*scale)))
        local lastCol = math.min(cols,math.ceil((342-left)/(tw*scale)))-1
        local lastRow = math.min(math.ceil(h/th),math.ceil((153-top)/(th*scale)))-1
        for row = firstRow,lastRow do
            for col = firstCol,lastCol do
                local x,y = left+col*tw*scale,top+row*th*scale
                local pw,ph = math.min(tw,w-col*tw),math.min(th,h-row*th)
                if x < 342 and y < 153 and x+pw*scale > 6 and y+ph*scale > 38 then
                    local id = imageID(files[1+row*cols+col])
                    if not id then return false end
                    count = count+1
                    local tile = ui.tiles[count]
                    if not tile then
                        tile = ui.phone:CreateTexture(nil,"BORDER")
                        tile:SetVertexColor(.93,.88,.82,1)
                        ui.tiles[count] = tile
                    end
                    tile:SetDrawLayer("BORDER",level)
                    if tile:SetTexture(id,nil,nil,"TRILINEAR") == false then return false end
                    -- Exploration pieces can have smaller power-of-two edge files.
                    local fw = level == 0 and tw or fileSize(pw)
                    local fh = level == 0 and th or fileSize(ph)
                    crop(tile,x,y,pw*scale,ph*scale,fw*scale,fh*scale)
                end
            end
        end
        return true
    end
    if not grid(ids,0,0,lw,lh,0) or count == 0 then return end
    local exp = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures
    local overlays = W.read(exp,p.map)
    local ready = not exp or type(overlays) == "table"
    if type(overlays) == "table" then
        for _,v in ipairs(overlays) do
            if not v.isShownByMouseOver and v.fileDataIDs and v.offsetX and v.offsetY
                and v.textureWidth and v.textureHeight then
                if not grid(v.fileDataIDs,v.offsetX,v.offsetY,v.textureWidth,v.textureHeight,
                    v.isDrawOnTopLayer and 2 or 1) then ready = false end
            end
        end
    end
    crop(ui.marker,x0+p.x*lw*scale-16,y0+p.y*lh*scale-16,32,32,32,32)
    return true,ready
end
local function drawMap(p)
    ui.clock:SetText(date("%H:%M"))
    ui.zone:SetText(p.zone ~= "" and p.zone or p.sub)
    if not p.x or not p.y or not p.map or p.map <= 0 or not C_Map then clearMap() return end
    local artID = W.read(C_Map.GetMapArtID,p.map)
    if ui.map == p.map and ui.artID == artID and ui.x == p.x and ui.y == p.y
        and GetTime() < ui.refreshMap then return end
    clearMap()
    local layers = W.read(C_Map.GetMapArtLayers,p.map)
    if type(layers) ~= "table" then return end
    for i,layer in ipairs(layers) do
        local ids = W.read(C_Map.GetMapArtLayerTextures,p.map,i)
        if type(ids) == "table" then
            local shown,ready = drawLayer(p,layer,ids)
            if shown then
                -- A late map load must be retried even when the player stands still.
                if ready then
                    ui.map,ui.artID,ui.x,ui.y = p.map,artID,p.x,p.y
                    ui.refreshMap = GetTime()+10
                end
                return
            end
            clearMap()
        end
    end
end

local function setTab(tab)
    ui.showWork = tab == "Work"
    ui.search:ClearFocus()
    ui.fee:ClearFocus()
    ui.offset,ui.tab = 0,tab
    if W.query and not W.order then W.find(nil) end
    if tab == "Work" then W.refreshSkills() end
    W.draw()
end
local function tab(f,x,title,asset)
    local b = button(f,x,542,152,50,function() setTab(title) end)
    b.icon = tex(b,asset,65,4,22,22)
    b.text = label(b,0,27,152,18,12,dim,title,"CENTER")
    return b
end
local function shell()
    local f = CreateFrame("Frame","WurkPhone",UIParent)
    ui.phone = f
    f:Hide()
    f:SetSize(348,610)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetScale(math.min(1,(UIParent:GetHeight()-18)/610))
    f:SetPoint("CENTER",UIParent,"CENTER",W.db.px or 0,W.db.py or 0)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",function(self) self:StartMoving() end)
    f:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing()
        local x,y = self:GetCenter()
        local cx,cy = UIParent:GetCenter()
        W.db.px,W.db.py = x-cx/self:GetScale(), y-cy/self:GetScale()
    end)
    table.insert(UISpecialFrames,"WurkPhone")
    tex(f,"Shell",0,0,348,610,nil,"BACKGROUND")
    tex(f,"Lip",6,141,336,24)
    ui.clock = label(f,28,10,78,23,13,white,"","CENTER")
    tex(f,"Pill",20,48,164,26,white)
    tex(f,"Circle",30,57,8,8,{0.84314,0.31373,0.09412},"OVERLAY")
    ui.zone = label(f,44,48,132,26,12,dark)
    ui.marker = tex(f,"Marker",158,78,32,32)
    local close = button(f,290,43,38,38,function() f:Hide() end)
    tex(close,"Circle",3,3,32,32,dark):SetAlpha(.8)
    tex(close,"Close",8,8,22,22,white,"OVERLAY")
    ui.findTab = tab(f,22,"Find","Lens")
    ui.workTab = tab(f,174,"Work","Hammer")
    ui.dot = tex(ui.workTab,"Circle",90,5,7,7,green)
    f:SetScript("OnShow", function()
        W.visible = true
        W.index()
        W.network()
        W.draw()
    end)
    f:SetScript("OnHide", function()
        W.visible = false
        ui.search:ClearFocus()
        ui.fee:ClearFocus()
    end)
    return f
end

local function choose(b)
    ui.search:ClearFocus()
    local value = b.value
    if not value then return end
    if W.query then
        if b.down and (b.down.key ~= value.key or b.down.fee ~= value.fee) then return end
        W.request(value)
    else
        ui.offset = 0
        W.find(value.id)
    end
end
local function makeFind(f)
    local page = frame(f,0,0,348,540)
    ui.find = page
    local box = frame(page,22,169,304,44)
    ui.searchBar = box
    tex(box,"Field",0,0,304,44,field,"BACKGROUND")
    tex(box,"Lens",13,12,20,20,white)
    ui.placeholder = label(box,43,0,216,44,15,white,"Find a recipe")
    local e = edit(box,43,0,218,44,55)
    ui.search = e
    ui.clear = button(box,264,2,40,40,function() e:SetText("") e:SetFocus() end)
    tex(ui.clear,"Close",10,10,20,20,dim)
    e:SetScript("OnTextChanged",function(self)
        ui.list,ui.offset = nil,0
        W.draw()
    end)
    e:SetScript("OnEnterPressed",function(self)
        self:ClearFocus()
        if ui.list and ui.list[1] then ui.offset=0 W.find(ui.list[1].id) end
    end)
    local back = button(page,22,166,304,50,function()
        ui.offset = 0
        W.find(nil)
    end)
    ui.back = back
    tex(back,"Back",0,13,24,24,violet)
    ui.recipeIcon = tex(back,nil,33,8,34,34)
    ui.recipeName = label(back,78,3,226,24,16,white)
    ui.recipeLine = label(back,78,26,226,20,12,dim)
    ui.empty = label(page,22,326,304,50,14,dim,"","CENTER")
    for i = 1,6 do
        local row = button(page,22,219+(i-1)*53,304,53,choose)
        row:HookScript("OnMouseDown",function(self) self.down = self.value end)
        hover(row)
        row.icon = tex(row,nil,4,10,33,33)
        row.blob = tex(row,"Circle",4,10,33,33,field,"BACKGROUND")
        row.pin = tex(row,"Pin",11,16,19,21,violet)
        row.nameText = label(row,48,6,225,22,15,white)
        row.detail = label(row,48,27,228,20,12,dim)
        row.fee = label(row,204,6,99,22,15,gold,"","RIGHT")
        row.arrow = tex(row,"Next",282,17,19,19,dim)
        if i < 6 then bar(row,48,52,256,1,white,.1) end
        ui.rows[i] = row
    end
    ui.thumb = bar(page,333,227,2,40,dim,.7)
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel",function(_,d)
        ui.offset = math.max(0,ui.offset-d)
        W.draw()
    end)
end
local function drawFind()
    local q = W.query
    ui.searchBar:SetShown(not q)
    ui.back:SetShown(q ~= nil)
    local list
    if q then
        local r = W.recipes[q.id]
        icon(ui.recipeIcon,r)
        ui.recipeName:SetText(r.title)
        ui.recipeLine:SetText(r.detail)
        list = W.results()
    else
        local text = ui.search:GetText()
        ui.placeholder:SetShown(text == "")
        ui.clear:SetShown(text ~= "")
        if not ui.list then ui.list = W.search(text) end
        list = ui.list
    end
    ui.empty:SetText(#list == 0 and (q and W.status() or "No recipes") or "")
    ui.offset = math.min(ui.offset, math.max(0,#list-6))
    ui.thumb:SetShown(#list>6)
    if #list>6 then
        local h = math.max(19,302*6/#list)
        ui.thumb:SetHeight(h)
        move(ui.thumb,333,227+(302-h)*ui.offset/(#list-6))
    end
    for i,b in ipairs(ui.rows) do
        local value = list[i+ui.offset]
        b.value = value
        b:SetShown(value ~= nil)
        if value then
            b.icon:SetShown(not q)
            b.arrow:SetShown(not q)
            b.pin:SetShown(q ~= nil)
            b.blob:SetShown(q ~= nil)
            b.nameText:SetText(q and value.name or value.title)
            b.detail:SetText(q and W.where(value.place) or value.detail)
            b.fee:SetText(q and W.price(value.fee) or "")
            b.nameText:SetWidth(q and math.min(226,245-b.fee:GetStringWidth()) or 224)
            b.detail:SetWidth(q and 255 or 228)
            if not q then icon(b.icon,value) end
        end
    end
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
    local p = frame(f,0,0,348,540)
    ui.work = p
    local sw = button(p,22,168,304,46,function()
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
    label(sw,0,0,230,46,19,white,"Available")
    sw.bg = tex(sw,"Switch",256,9,48,28,field)
    sw.knob = tex(sw,"Circle",259,12,22,22,white,"OVERLAY")
    tex(p,"Field",22,226,304,44,field,"BACKGROUND")
    label(p,36,226,139,44,15,white,"Service fee")
    ui.fee = edit(p,174,226,118,44,8,"RIGHT")
    label(p,296,226,22,44,16,gold,"g")
    ui.fee:SetText(W.gold(W.db.fee))
    ui.fee:SetScript("OnEditFocusGained",function(self) self:HighlightText() end)
    ui.fee:SetScript("OnEditFocusLost",function(self) self:HighlightText(0,0) saveFee() end)
    ui.fee:SetScript("OnEscapePressed",function(self) self:SetText(W.gold(W.db.fee)) self:ClearFocus() end)
    ui.profTitle = label(p,22,284,304,26,13,dim,"Professions")
    for i=1,5 do
        local b = button(p,22,312+(i-1)*45,304,45,function(self)
            ui.fee:ClearFocus()
            openSkill(self.line)
        end)
        hover(b)
        b.icon = tex(b,nil,2,8,29,29)
        b.title = label(b,42,0,161,45,14,white)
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
    ui.toggle:SetAlpha((W.canWork() or W.online) and 1 or .6)
    tint(ui.toggle.bg, W.online and (W.workSignal() and green or gold) or field)
    move(ui.toggle.knob,W.online and 275 or 259,12)
    for i,b in ipairs(ui.professions) do
        local s = entries[i]
        b:SetShown(s~=nil)
        b.line = s and s.line
        if s then
            local n = W.count(s.line)
            skillIcon(b.icon,s.line,s.icon)
            b.title:SetText(s.name)
            b.count:SetText(n>0 and (n..(n==1 and " recipe" or " recipes")) or "Scan")
            color(b.count,n>0 and dim or violet)
        end
    end
end

local function makeJob(f)
    local p = frame(f,0,0,348,540)
    ui.job = p
    p.icon = tex(p,nil,151,180,46,46)
    p.title = label(p,22,233,304,30,19,white,"","CENTER")
    p.detail = label(p,22,262,304,21,13,dim,"","CENTER")
    bar(p,22,301,304,1,white,.16)
    p.player = label(p,22,313,196,26,16,white)
    p.price = label(p,210,313,116,26,16,gold,"","RIGHT")
    p.place = label(p,22,338,304,24,13,dim)
    p.location = label(p,22,360,304,21,13,dim)
    p.status = label(p,22,393,304,30,14,violet,"","CENTER")
    p.primary = button(p,22,432,304,44,function()
        if W.order and not W.order.joined then W.invite() else W.trade() end
    end)
    p.bg = tex(p.primary,"Field",0,0,304,44,gold,"BACKGROUND")
    p.action = label(p.primary,0,0,304,44,16,dark,"","CENTER")
    p.recipe = button(p,22,483,125,44,W.openRecipe)
    hover(p.recipe)
    label(p.recipe,0,0,125,44,14,violet,"Recipe","CENTER")
    p.finish = button(p,22,483,304,44,function()
        if not W.order then return end
        local done = W.order.trades > 0
        W.endJob(done and "Done" or "Cancelled",true,done)
    end)
    p.exit = label(p.finish,0,0,304,44,14,dim,"","CENTER")
end
local function drawJob(o)
    local p, r = ui.job,W.recipes[o.id]
    icon(p.icon,r)
    p.title:SetText(r.title)
    p.detail:SetText(r.detail)
    p.player:SetText(o.name)
    p.price:SetText(W.price(o.fee))
    p.place:SetText(W.where(o.place))
    local place = o.place
    p.location:SetText(place and place.x and ("%d, %d"):format(math.floor(place.x*100+.5),math.floor(place.y*100+.5)) or "")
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
    p.status:SetText(state or "")
    p.primary:SetShown(action ~= nil)
    p.action:SetText(action or "")
    p.primary:SetEnabled(enabled == true)
    p.primary:SetAlpha(enabled and 1 or .5)
    p.recipe:SetShown(o.seller)
    local w = o.seller and 168 or 304
    p.finish:SetWidth(w)
    p.exit:SetWidth(w)
    move(p.finish,326-w,483)
    local leave = o.wasSolo and o.joined and GetNumGroupMembers() == 2 and W.member(o.key) and not W.combat()
    p.exit:SetText(o.trades > 0 and (leave and "Done & leave" or "Done") or "Cancel")
end
function W.draw()
    if not W.visible or not ui.phone then return end
    local o = W.order
    local job = o and not ui.showWork
    local work = (o and ui.showWork) or (not o and ui.tab == "Work")
    drawMap(job and o.place or W.here())
    ui.find:SetShown(not work and not job)
    ui.work:SetShown(work == true)
    ui.job:SetShown(not not job)
    ui.findTab.text:SetText(o and "Order" or "Find")
    tint(ui.findTab.icon,work and dim or violet)
    color(ui.findTab.text,work and dim or violet)
    tint(ui.workTab.icon,work and violet or dim)
    color(ui.workTab.text,work and violet or dim)
    ui.dot:SetShown(W.online)
    if W.online then tint(ui.dot,W.workSignal() and green or gold) end
    if job then drawJob(o) elseif work then drawWork() else drawFind() end
    if W.drawMeetMap then W.drawMeetMap() end
end

function W.message(text)
    if not W.visible then return end
    ui.notice.text:SetText(text)
    ui.notice:Show()
    ui.notice.seq = (ui.notice.seq or 0)+1
    local version = ui.notice.seq
    C_Timer.After(2.4,function() if ui.notice.seq == version then ui.notice:Hide() end end)
end
function W.open()
    ui.showWork = false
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
    b:SetScript("OnClick",toggle)
end
function W.build()
    local f = shell()
    makeFind(f)
    makeWork(f)
    makeJob(f)
    ui.notice = frame(f,22,487,304,42)
    ui.notice:SetFrameLevel(f:GetFrameLevel()+8)
    tex(ui.notice,"Field",0,0,304,42,dark)
    ui.notice.text = label(ui.notice,0,0,304,42,14,white,"","CENTER")
    ui.notice:Hide()
    minimap()
    if W.buildMeetMap then W.buildMeetMap() end
    SLASH_WURK1 = "/worc"
    SLASH_WURK2 = "/wurk"
    SlashCmdList.WURK = function(input)
        local cmd,arg = (input or ""):match("^%s*(%S+)%s*(.-)%s*$")
        if cmd and cmd:lower()=="test" then W.test(arg) else toggle() end
    end
end
