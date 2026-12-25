local _, W = ...

local map = C_Map or {}
local read = W.read
local art = "Interface\\AddOns\\Wurk\\Media\\"
local panel, header, selected, orderMap
local WIDTH, HEIGHT = 520, 262
local INK, SOFT, AMBER, BLUE = {1,.96,.91}, {.78,.72,.68}, {1,.66,.42}, {.48,.84,1}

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
    fill(b, "BACKGROUND", 0, 0, width, height, .23, .17, .15, .96)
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

local function position(lw, lh, p, px, py)
    local fit = math.min(WIDTH / lw, HEIGHT / lh)
    local scale = fit
    local cx, cy = p.x, p.y
    if px then
        cx, cy = (p.x + px) / 2, (p.y + py) / 2
        scale = math.min(fit * 3, (WIDTH - 72) / math.max(lw * math.abs(p.x - px), 1),
            (HEIGHT - 72) / math.max(lh * math.abs(p.y - py), 1))
        scale = math.max(fit, scale)
    end
    scale = clamp(scale * panel.zoom, fit, fit * 8)
    local function origin(center, size, viewport, pan)
        if size <= viewport then return (viewport - size) / 2 end
        return clamp(viewport / 2 - center * size + pan, viewport - size, 0)
    end
    return scale, origin(cx, lw * scale, WIDTH, panel.panX), origin(cy, lh * scale, HEIGHT, panel.panY)
end

local function textureSize(size)
    local n = 16
    while n < size do n = n * 2 end
    return n
end

local function drawLayer(p, layer, ids, px, py)
    local lw, lh, tw, th = layer.layerWidth, layer.layerHeight, layer.tileWidth, layer.tileHeight
    if not (lw and lh and tw and th) or math.min(lw, lh, tw, th) <= 0 then return end
    local scale, x0, y0 = position(lw, lh, p, px, py)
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
                    local tile = panel.tiles[count + 1]
                    if not tile then
                        tile = panel.canvas:CreateTexture(nil, "BORDER")
                        panel.tiles[count + 1] = tile
                    end
                    if tile:SetTexture(id, nil, nil, "TRILINEAR") == false then return false end
                    count = count + 1
                    tile:SetDrawLayer("BORDER", overlay or 0)
                    local fw = (overlay and textureSize(w) or tw) * scale
                    local fh = (overlay and textureSize(h) or th) * scale
                    tile:SetTexCoord((a - x) / fw, (c - x) / fw, (b - y) / fh, (d - y) / fh)
                    anchor(tile, panel.canvas, a, b, c - a, d - b)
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
        anchor(pin, panel.canvas, clamp(x - size / 2, 0, WIDTH - size),
            clamp(y - size / 2, 0, HEIGHT - size), size, size)
        pin:SetShown(visible)
    end
    marker(panel.you, px, py)
    marker(panel.them, p.x, p.y)
    return true
end

local function clearCanvas()
    for _, tile in ipairs(panel.tiles) do tile:Hide() end
    panel.you:Hide()
    panel.them:Hide()
end

local function canPin(p)
    return isPoint(p) and map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
        and read(map.CanSetUserWaypointOnMap, p.map) == true
end

local function render()
    local entry = orderMap or selected
    if not entry then panel:Hide() return end
    if (orderMap and (orderMap ~= W.order or not W.ui.job:IsShown()))
        or (selected and (W.order or not W.query or W.query.sid ~= selected.sid or not W.ui.find:IsShown())) then
        panel:Hide()
        return
    end
    if selected then
        for _, offer in ipairs(W.results()) do
            if offer.key == selected.key then selected, entry = offer, offer break end
        end
    end
    local p, here = entry.place, W.here()
    local role = entry.seller and "Customer" or "Crafter"
    local current = not selected or W.current(selected)
    panel.title:SetText(entry.name or role)
    local place = W.where(p)
    panel.location:SetText(place ~= "" and place or "Location unavailable")
    panel.destination:SetText(role .. (current and "" or " (last seen)"))
    panel.coords:SetText(isPoint(p) and ("%d, %d  ·  Approximate"):format(
        math.floor(p.x * 100 + .5), math.floor(p.y * 100 + .5)) or "")
    panel.world:SetShown(p and p.map and p.map > 0 and type(OpenWorldMap) == "function")
    panel.waypoint:SetShown(not not canPin(p))
    panel.world:SetEnabled(not W.combat())
    panel.waypoint:SetEnabled(not W.combat())

    local px, py
    if isPoint(p) then px, py = playerOn(p.map, here) end
    panel.player:SetText(px and "You" or (here.zone ~= "" and "You: " .. here.zone or "Your location unavailable"))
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
    clearCanvas()
    local shown
    local layers = isPoint(p) and read(map.GetMapArtLayers, p.map)
    if type(layers) == "table" then
        -- Client layers are ordered by detail. Use the best usable layer first.
        for i = #layers, 1, -1 do
            local ids = read(map.GetMapArtLayerTextures, p.map, i)
            if type(ids) == "table" and drawLayer(p, layers[i], ids, px, py) then
                shown = true
                break
            end
            clearCanvas()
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

local function show(entry, isOrder)
    if not entry or W.tradeOccupied() then return end
    selected, orderMap = not isOrder and entry or nil, isOrder and entry or nil
    resetView()
    panel.waypoint.label:SetText("Set waypoint")
    panel:Show()
    render()
end

local function buildPanel(phone)
    panel = CreateFrame("Frame", "WurkMeetMap", phone)
    panel:SetSize(552, 399)
    panel:SetPoint("CENTER", UIParent, "CENTER")
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetFrameLevel(phone:GetFrameLevel() + 30)
    panel:EnableMouse(true)
    panel:SetClampedToScreen(true)
    panel:Hide()
    table.insert(UISpecialFrames, "WurkMeetMap")
    fill(panel, "BACKGROUND", 0, 0, 552, 399, .11, .073, .06, 1)
    fill(panel, "BORDER", 0, 0, 552, 2, unpack(AMBER))
    panel.title = text(panel, 16, 11, 460, 28, 19, INK)
    panel.location = text(panel, 16, 39, 505, 22, 13, SOFT)
    button(panel, 492, 13, 44, 30, "Close", function() panel:Hide() end)
    panel:SetScript("OnHide", function()
        selected, orderMap = nil, nil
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
    panel.you = pin(22, BLUE, 1)
    panel.them = pin(14, AMBER, 2)
    panel.minus = button(panel, 451, 77, 34, 28, "-", function() zoom(-1) end)
    panel.plus = button(panel, 491, 77, 34, 28, "+", function() zoom(1) end)
    panel.destination = text(panel, 16, 334, 185, 26, 12, AMBER)
    panel.player = text(panel, 203, 334, 183, 26, 12, BLUE)
    panel.coords = text(panel, 376, 334, 160, 26, 12, SOFT, nil, "RIGHT")
    panel.world = button(panel, 16, 361, 114, 28, "World map", function()
        local p = (orderMap or selected).place
        if not W.combat() and p and p.map > 0 then
            local ok = pcall(OpenWorldMap, p.map)
            if ok then panel:Hide() else panel.title:SetText("World map unavailable") end
        end
    end)
    panel.waypoint = button(panel, 138, 361, 114, 28, "Set waypoint", function()
        local p = (orderMap or selected).place
        if W.combat() or not canPin(p) then return end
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
    if not (ui.phone and ui.rows and ui.find and ui.job) then return end
    buildPanel(ui.phone)
    header = button(ui.phone, 239, 112, 88, 30, "Open map", function()
        show(W.order, true)
    end)
    header:SetFrameLevel(ui.phone:GetFrameLevel() + 12)
    header:Hide()
    for _, row in ipairs(ui.rows) do
        local preview = CreateFrame("Button", nil, row)
        anchor(preview, row, 0, 4, 45, 45)
        preview:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        preview:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Preview crafter location")
            GameTooltip:AddLine("Opens the map before you request a craft.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        preview:SetScript("OnLeave", function() GameTooltip:Hide() end)
        preview:SetScript("OnHide", function()
            if GameTooltip:IsOwned(preview) then GameTooltip:Hide() end
        end)
        preview:SetScript("OnClick", function()
            GameTooltip:Hide()
            if row.value and W.current(row.value) then
                show(row.value, false)
            end
        end)
        preview:Hide()
        row.meetMap = preview
    end
end

function W.drawMeetMap()
    if not panel then return end
    local ui = W.ui
    local available = not W.tradeOccupied()
    if not available then panel:Hide() end
    header:SetShown(available and W.order ~= nil and ui.job:IsShown())
    for _, row in ipairs(ui.rows) do
        row.meetMap:SetShown(available and W.query ~= nil and W.order == nil and row.value ~= nil)
    end
    if panel:IsShown() then render() end
end
