local _, W = ...

local map = C_Map or {}
local read = W.read
local art = "Interface\\AddOns\\Wurk\\Media\\"
local panel, selected, orderMap, localMap, compact
local WIDTH, HEIGHT = 520, 262
local INK, SOFT, AMBER, BLUE = {.12,.10,.09}, {.37,.32,.28}, {.76,.15,.09}, {.09,.34,.72}

local function anchor(region, parent, x, y, width, height)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    region:SetSize(width, height)
end

local function text(parent, x, y, width, height, size, color, value, justify)
    local region = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    local font = region:GetFont() or STANDARD_TEXT_FONT
    region:SetFont(font, size)
    region:SetTextColor(unpack(color))
    region:SetJustifyH(justify or "LEFT")
    region:SetWordWrap(false)
    region:SetText(value or "")
    anchor(region, parent, x, y, width, height)
    return region
end

local function fill(parent, layer, x, y, width, height, r, g, b, a)
    local region = parent:CreateTexture(nil, layer)
    region:SetColorTexture(r, g, b, a or 1)
    anchor(region, parent, x, y, width, height)
    return region
end

local function button(parent, x, y, width, height, label, action)
    local b = CreateFrame("Button", nil, parent)
    anchor(b, parent, x, y, width, height)
    local bg = b:CreateTexture(nil,"BACKGROUND")
    bg:SetTexture(art..(width<60 and "Circle" or "Chip"))
    bg:SetVertexColor(.94,.90,.86)
    anchor(bg,b,0,0,width,height)
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    b.label = text(b, 0, 0, width, height, 12, INK, label, "CENTER")
    b:SetScript("OnClick", action)
    return b
end

local function isPoint(p)
    return p and type(p.map) == "number" and p.map > 0
        and type(p.x) == "number" and p.x >= 0 and p.x <= 1
        and type(p.y) == "number" and p.y >= 0 and p.y <= 1
end

local function playerOn(mapID, here)
    if here.map == mapID and isPoint(here) then return here.x, here.y end
    local point = read(map.GetPlayerMapPosition, mapID, "player")
    if point and point.GetXY then
        local x, y = read(point.GetXY, point)
        if type(x) == "number" and type(y) == "number"
            and x >= 0 and x <= 1 and y >= 0 and y <= 1 and (x ~= 0 or y ~= 0) then
            return x, y
        end
    end
end

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(value, maximum))
end

local function position(view, lw, lh, p, px, py)
    local WIDTH,HEIGHT=view.width,view.height
    local fit = math.min(WIDTH / lw, HEIGHT / lh)
    local scale = fit
    local cx, cy = p.x, p.y
    if px then
        cx, cy = (p.x + px) / 2, (p.y + py) / 2
        scale = math.min(fit * 3, (WIDTH - 72) / math.max(lw * math.abs(p.x - px), 1),
            (HEIGHT - 72) / math.max(lh * math.abs(p.y - py), 1))
        scale = math.max(fit, scale)
    end
    if view == compact and not px then scale = fit * 3 end
    scale = clamp(scale * view.zoom, fit, fit * 8)
    local function origin(center, size, viewport, pan)
        if size <= viewport then return (viewport - size) / 2 end
        return clamp(viewport / 2 - center * size + pan, viewport - size, 0)
    end
    return scale, origin(cx, lw * scale, WIDTH, view.panX), origin(cy, lh * scale, HEIGHT, view.panY)
end

local function textureSize(size)
    local n = 16
    while n < size do n = n * 2 end
    return n
end

local function drawLayer(view, p, layer, ids, px, py)
    local WIDTH,HEIGHT=view.width,view.height
    local lw, lh, tw, th = layer.layerWidth, layer.layerHeight, layer.tileWidth, layer.tileHeight
    if not (lw and lh and tw and th) or math.min(lw, lh, tw, th) <= 0 then return end
    local scale, x0, y0 = position(view, lw, lh, p, px, py)
    if view.slide then
        local from=view.slide
        local t=from.progress
        x0=from.x+(x0-from.x)*t
        y0=from.y+(y0-from.y)*t
        scale=from.scale+(scale-from.scale)*t
    end
    view.originX,view.originY,view.scale=x0,y0,scale
    local count = 0
    local function grid(files, left, top, width, height, overlay)
        local cols = math.ceil(width / tw)
        local firstCol = math.max(0, math.floor(-left / (tw * scale)))
        local firstRow = math.max(0, math.floor(-top / (th * scale)))
        local lastCol = math.min(cols, math.ceil((WIDTH - left) / (tw * scale))) - 1
        local lastRow = math.min(math.ceil(height / th), math.ceil((HEIGHT - top) / (th * scale))) - 1
        for row = firstRow, lastRow do
            for col = firstCol, lastCol do
                local x, y = left + col * tw * scale, top + row * th * scale
                local w, h = math.min(tw, width - col * tw), math.min(th, height - row * th)
                local a, b = math.max(0, x), math.max(0, y)
                local c, d = math.min(WIDTH, x + w * scale), math.min(HEIGHT, y + h * scale)
                if c > a and d > b then
                    local id = W.plain(files[1 + row * cols + col])
                    if not id or id == 0 then return false end
                    local tile = view.tiles[count + 1]
                    if not tile then
                        tile = view.canvas:CreateTexture(nil, "BORDER")
                        view.tiles[count + 1] = tile
                    end
                    if tile:SetTexture(id, nil, nil, "TRILINEAR") == false then return false end
                    count = count + 1
                    tile:SetDrawLayer("BORDER", overlay or 0)
                    local fw = (overlay and textureSize(w) or tw) * scale
                    local fh = (overlay and textureSize(h) or th) * scale
                    tile:SetTexCoord((a - x) / fw, (c - x) / fw, (b - y) / fh, (d - y) / fh)
                    anchor(tile, view.canvas, a, b, c - a, d - b)
                    tile:Show()
                end
            end
        end
        return true
    end
    if not grid(ids, x0, y0, lw, lh) or count == 0 then return end
    local overlays = read(C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures, p.map)
    if type(overlays) == "table" then
        for _, piece in ipairs(overlays) do
            if not piece.isShownByMouseOver and piece.fileDataIDs and piece.offsetX and piece.offsetY
                and piece.textureWidth and piece.textureHeight then
                grid(piece.fileDataIDs, x0 + piece.offsetX * scale, y0 + piece.offsetY * scale,
                    piece.textureWidth, piece.textureHeight, piece.isDrawOnTopLayer and 2 or 1)
            end
        end
    end
    local function marker(pin, x, y)
        if not x then pin:Hide() return end
        x, y = x0 + x * lw * scale, y0 + y * lh * scale
        local visible = x >= 0 and x <= WIDTH and y >= 0 and y <= HEIGHT
        local size = pin:GetWidth()
        local top = y - size / 2
        if pin == view.them then top = y - size + 2 end
        anchor(pin, view.canvas, clamp(x - size / 2, 0, WIDTH - size),
            clamp(top, 0, HEIGHT - size), size, size)
        pin:SetShown(visible)
    end
    if view.selfOnly then
        marker(view.you, p.x, p.y)
    else
        marker(view.you, px, py)
        marker(view.them, p.x, p.y)
    end
    if view==compact then
        local function underLabel(x,y)
            return x and (x0+x*lw*scale < 174) and (y0+y*lh*scale < 59)
        end
        local labelY=(underLabel(p.x,p.y) or underLabel(px,py)) and 92 or 9
        anchor(view.badge,view.canvas,9,labelY,148,26)
        anchor(view.zone,view.canvas,18,labelY,130,26)
    end
    return true
end

local function clearCanvas(view)
    for _, tile in ipairs(view.tiles) do tile:Hide() end
    view.you:Hide()
    view.them:Hide()
end

local function canPin(p)
    return isPoint(p) and map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
        and read(map.CanSetUserWaypointOnMap, p.map) == true
end

local function render()
    local entry = localMap and {place=W.here()} or orderMap or selected
    if not entry then panel:Hide() return end
    if (orderMap and (orderMap ~= W.order or not W.ui.job:IsShown()))
        or (selected and (W.order or not W.query or W.query.sid ~= selected.sid or not W.ui.choose:IsShown())) then
        panel:Hide()
        return
    end
    if selected then
        for _, offer in ipairs(W.results()) do
            if offer.key == selected.key and offer.fee == selected.fee then selected, entry = offer, offer break end
        end
    end
    local p, here = entry.place, W.here()
    local role = localMap and "Your location" or entry.seller and "Customer" or "Crafter"
    local current = not selected or W.current(selected)
    panel.title:SetText(entry.name or role)
    local place = W.where(p)
    panel.location:SetText(place ~= "" and place or "Location unavailable")
    panel.destination:SetText(localMap and "" or role .. (current and "" or " (last seen)"))
    panel.coords:SetText(isPoint(p) and ("%d, %d  ·  Approximate"):format(
        math.floor(p.x * 100 + .5), math.floor(p.y * 100 + .5)) or "")
    panel.world:SetShown(p and p.map and p.map > 0 and type(OpenWorldMap) == "function")
    panel.waypoint:SetShown(not localMap and current and not not canPin(p))
    panel.world:SetEnabled(not W.combat())
    panel.waypoint:SetEnabled(not W.combat())

    local px, py
    if isPoint(p) then px, py = playerOn(p.map, here) end
    panel.player:SetText(px and "You" or (here.zone ~= "" and "You: " .. here.zone or "Your location unavailable"))
    panel.selfOnly=localMap
    local mapID, x, y = p and p.map, p and p.x, p and p.y
    if panel.lastMap ~= mapID then
        panel.zoom, panel.panX, panel.panY = 1, 0, 0
    end
    -- A waypoint belongs to the coordinates the player clicked. Moving it
    -- to a new location requires another click, even within the same zone.
    if panel.lastMap ~= mapID or panel.lastX ~= x or panel.lastY ~= y then
        panel.lastMap, panel.lastX, panel.lastY = mapID, x, y
        panel.waypoint.label:SetText("Set waypoint")
    end
    local data = {n = 9, mapID, x, y, px, py, panel.zoom, panel.panX, panel.panY,
        mapID and mapID > 0 and read(map.GetMapArtID, mapID)}
    local unchanged = panel.data ~= nil and GetTime() < (panel.retry or 0)
    for i = 1, data.n do
        if not unchanged or data[i] ~= panel.data[i] then unchanged = false break end
    end
    if unchanged then return end
    panel.data = data
    clearCanvas(panel)
    local shown
    local layers = isPoint(p) and read(map.GetMapArtLayers, p.map)
    if type(layers) == "table" then
        -- Client layers are ordered by detail. Use the best usable layer first.
        for i = #layers, 1, -1 do
            local ids = read(map.GetMapArtLayerTextures, p.map, i)
            if type(ids) == "table" and drawLayer(panel, p, layers[i], ids, px, py) then
                shown = true
                break
            end
            clearCanvas(panel)
        end
    end
    panel.empty:SetText(isPoint(p) and "Map art unavailable here" or "Precise location unavailable")
    panel.empty:SetShown(not shown)
    panel.minus:SetEnabled(shown == true and panel.zoom > .34)
    panel.plus:SetEnabled(shown == true and panel.zoom < 2.7)
    panel.retry = GetTime() + (shown and 4 or 1)
end

local function zoom(delta)
    if panel.empty:IsShown() then return end
    panel.zoom = clamp(panel.zoom * (delta > 0 and 1.4 or 1 / 1.4), .34, 2.7)
    render()
end

local function resetView()
    panel.zoom, panel.panX, panel.panY, panel.data = 1, 0, 0, nil
end

function W.openMeetMap()
    if W.tradeOccupied() then return end
    local entry = W.ui.destination
    local isOrder = entry and entry == W.order
    localMap = not entry
    if entry and not isOrder and not W.current(entry) then W.draw() return end
    selected, orderMap = not isOrder and entry or nil, isOrder and entry or nil
    resetView()
    panel.waypoint.label:SetText("Set waypoint")
    panel:Show()
    local phone=W.ui.phone
    local left=phone:GetLeft()
    local scale=phone:GetScale()
    local width=panel:GetWidth()*panel:GetScale()*scale+22
    local dockLeft=left and left*scale>=width
    local dockRight=left and UIParent:GetWidth()-(left+phone:GetWidth())*scale>=width
    W.motion(panel,0,1,.20,"out",function(progress)
        panel:SetAlpha(progress)
        panel:ClearAllPoints()
        local gap=2+10*progress
        if dockLeft then
            panel:SetPoint("RIGHT",phone,"LEFT",-gap,0)
        elseif dockRight then
            panel:SetPoint("LEFT",phone,"RIGHT",gap,0)
        else
            panel:SetPoint("CENTER",UIParent,"CENTER",0,-10*(1-progress))
        end
    end)
    render()
end

local function buildPanel(phone)
    panel = CreateFrame("Frame", "WurkMeetMap", phone)
    panel.width,panel.height = WIDTH,HEIGHT
    panel:SetSize(552, 399)
    panel:SetScale(math.min(1,(UIParent:GetWidth()-16)/552,(UIParent:GetHeight()-16)/399)/phone:GetScale())
    panel:SetPoint("CENTER", UIParent, "CENTER")
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetFrameLevel(phone:GetFrameLevel() + 30)
    panel:EnableMouse(true)
    panel:SetClampedToScreen(true)
    panel:Hide()
    table.insert(UISpecialFrames, "WurkMeetMap")
    local bg=panel:CreateTexture(nil,"BACKGROUND")
    bg:SetTexture(art.."MapPanel")
    anchor(bg,panel,0,0,552,399)
    panel.title = text(panel, 16, 11, 460, 28, 19, INK)
    panel.location = text(panel, 16, 39, 505, 22, 13, SOFT)
    button(panel, 472, 13, 64, 30, "Close", function() panel:Hide() end)
    panel:SetScript("OnHide", function()
        selected, orderMap, localMap = nil, nil, nil
        panel.canvas:SetScript("OnUpdate", nil)
    end)
    panel.canvas = CreateFrame("Frame", nil, panel)
    anchor(panel.canvas, panel, 16, 69, WIDTH, HEIGHT)
    fill(panel.canvas, "BACKGROUND", 0, 0, WIDTH, HEIGHT, .07, .054, .05, 1)
    panel.canvas:EnableMouseWheel(true)
    panel.canvas:SetScript("OnMouseWheel", function(_, delta) zoom(delta) end)
    panel.canvas:EnableMouse(true)
    panel.canvas:RegisterForDrag("LeftButton")
    panel.canvas:SetScript("OnDragStart", function(self)
        if panel.empty:IsShown() then return end
        local previousX, previousY = GetCursorPosition()
        self:SetScript("OnUpdate", function(canvas)
            local x, y = GetCursorPosition()
            local scale = canvas:GetEffectiveScale()
            panel.panX = clamp(panel.panX + (x - previousX) / scale, -WIDTH * 8, WIDTH * 8)
            panel.panY = clamp(panel.panY + (previousY - y) / scale, -HEIGHT * 8, HEIGHT * 8)
            previousX, previousY = x, y
            render()
        end)
    end)
    panel.canvas:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    panel.tiles = {}
    panel.empty = text(panel.canvas, 0, 100, WIDTH, 50, 15, SOFT, nil, "CENTER")
    local function pin(size, color, layer)
        local t = panel.canvas:CreateTexture(nil, "ARTWORK", nil, layer)
        t:SetTexture(art .. "Circle")
        t:SetVertexColor(unpack(color))
        t:SetSize(size, size)
        return t
    end
    -- Draw the larger player marker underneath so both colors show if the pins overlap.
    panel.you = pin(24,{1,1,1},1)
    panel.you:SetTexture(art.."Here")
    panel.them = pin(28,{1,1,1},2)
    panel.them:SetTexture(art.."Destination")
    panel.minus = button(panel, 451, 77, 34, 28, "-", function() zoom(-1) end)
    panel.plus = button(panel, 491, 77, 34, 28, "+", function() zoom(1) end)
    panel.plus:SetFrameLevel(panel.canvas:GetFrameLevel()+2)
    panel.minus:SetFrameLevel(panel.canvas:GetFrameLevel()+2)
    panel.destination = text(panel, 16, 334, 185, 26, 12, AMBER)
    panel.player = text(panel, 203, 334, 183, 26, 12, BLUE)
    panel.coords = text(panel, 376, 334, 160, 26, 12, SOFT, nil, "RIGHT")
    panel.world = button(panel, 16, 361, 114, 28, "World map", function()
        local p = localMap and W.here() or (orderMap or selected).place
        if not W.combat() and p and p.map > 0 then
            local ok = pcall(OpenWorldMap, p.map)
            if ok then panel:Hide() else panel.title:SetText("World map unavailable") end
        end
    end)
    panel.waypoint = button(panel, 138, 361, 114, 28, "Set waypoint", function()
        local p = localMap and W.here() or (orderMap or selected).place
        if W.combat() or not canPin(p) or (selected and not W.current(selected)) then return end
        local point = read(UiMapPoint.CreateFromCoordinates, p.map, p.x, p.y)
        if not point then return end
        local ok, result = pcall(map.SetUserWaypoint, point)
        if ok and result ~= false then
            panel.waypoint.label:SetText("Waypoint set")
        else
            panel.waypoint.label:SetText("Pin unavailable")
        end
    end)
    button(panel, 428, 361, 108, 28, "Reset view", function() resetView() render() end)
end


function W.buildMeetMap()
    local ui = W.ui
    buildPanel(ui.phone)
    local canvas = CreateFrame("Button",nil,ui.phone)
    anchor(canvas,ui.phone,8,88,344,126)
    canvas:SetScript("OnClick",W.openMeetMap)
    compact = {width=344,height=126,zoom=1,panX=0,panY=0,tiles={},canvas=canvas}
    local function pin(asset,size,layer)
        local t=canvas:CreateTexture(nil,"ARTWORK",nil,layer)
        t:SetTexture(art..asset)
        t:SetSize(size,size)
        t:Hide()
        return t
    end
    compact.you=pin("Here",24,1)
    compact.them=pin("Destination",28,2)
    compact.empty=text(canvas,12,42,320,46,13,{1,.94,.87},"","CENTER")
    local badge=canvas:CreateTexture(nil,"ARTWORK")
    compact.badge=badge
    badge:SetTexture(art.."Chip")
    badge:SetVertexColor(.11,.08,.07,.87)
    anchor(badge,canvas,9,9,148,26)
    compact.zone=text(canvas,18,9,130,26,12,{1,1,1},"","CENTER")
    local bg=canvas:CreateTexture(nil,"ARTWORK")
    bg:SetTexture(art.."Circle")
    bg:SetVertexColor(.11,.08,.07,.88)
    anchor(bg,canvas,303,8,32,32)
    local expand=canvas:CreateTexture(nil,"OVERLAY")
    expand:SetTexture(art.."Expand")
    anchor(expand,canvas,310,15,18,18)
    ui.mapButton=canvas
end

function W.drawMeetMap(entry)
    local view=compact
    if not view then return end
    local here=W.here()
    local p=entry and entry.place or here
    local remote=entry ~= nil
    local available=not W.tradeOccupied()
    W.ui.destination=entry
    view.canvas:SetEnabled(available)
    if panel:IsShown() then
        if not available or (localMap and remote) or (orderMap and orderMap~=entry) then
            panel:Hide()
        else
            if selected and entry and selected.sid==entry.sid and selected.key~=entry.key then
                selected=entry
                resetView()
            end
            render()
        end
    end
    local zone=p and p.zone
    view.zone:SetText(zone and zone~="" and zone or "Location unknown")
    view.selfOnly=not remote
    local px,py
    if remote and isPoint(p) then px,py=playerOn(p.map,here) end
    local id,x,y=p and p.map,p and p.x,p and p.y
    local artID=isPoint(p) and read(map.GetMapArtID,id)
    local key=entry and entry.key
    local pan=key and key~=view.key and id==view.id and view.scale and not view.empty:IsShown()
    if key~=view.key then
        view.key=key
        if key then
            W.motion(view.them,.2,1,.16,"out",function(v) view.them:SetAlpha(v) end)
        end
    end
    if view.remote==remote and view.id==id and view.x==x and view.y==y and view.px==px
        and view.py==py and view.artID==artID and GetTime()<(view.retry or 0) then return end
    W.cancelMotion(view)
    view.slide=nil
    local startX,startY,startScale=view.originX,view.originY,view.scale
    view.id,view.x,view.y,view.px,view.py,view.remote,view.artID=id,x,y,px,py,remote,artID
    clearCanvas(view)
    local layers=isPoint(p) and read(map.GetMapArtLayers,id)
    local shown
    if type(layers)=="table" then
        for i=#layers,1,-1 do
            local ids=read(map.GetMapArtLayerTextures,id,i)
            local layer=layers[i]
            if type(ids)=="table" and drawLayer(view,p,layer,ids,px,py) then
                shown=true
                -- Move the map and both pins in the same coordinate system.
                -- Only deliberate changes of crafter pan. Position updates stay live.
                if pan and not W.reduced() then
                    view.slide={x=startX,y=startY,scale=startScale}
                    W.motion(view,0,1,.22,"move",function(progress)
                        view.slide.progress=progress
                        clearCanvas(view)
                        drawLayer(view,p,layer,ids,px,py)
                        if progress==1 then view.slide=nil end
                    end)
                end
                break
            end
            clearCanvas(view)
        end
    end
    view.retry=GetTime()+(shown and 4 or 1)
    view.empty:SetShown(not shown)
    if not shown then
        view.empty:SetText(isPoint(p) and ("Approx. %d, %d"):format(p.x*100+.5,p.y*100+.5)
            or "Precise location unavailable")
    end
end
