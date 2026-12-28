-- Run from the repository root with Lua 5.1 or 5.3.
-- Pass --dump to capture the visible expanded panel in panel-local pixels.
unpack = unpack or table.unpack

local now, cursorX, cursorY = 10, 0, 0
local objects, checks = {}, 0
local region = {}
region.__index = region

local function new(kind, name, parent, layer, sublayer)
    local object = setmetatable({
        kind = kind, parent = parent, layer = layer, sublayer = sublayer,
        id = #objects + 1, children = {}, points = {}, shown = true, enabled = true,
        frameWidth = 0, frameHeight = 0, frameScale = 1, alpha = 1, scripts = {},
    }, region)
    objects[object.id] = object
    if parent then parent.children[#parent.children + 1] = object end
    if name then _G[name] = object end
    return object
end

CreateFrame = new
function region:CreateTexture(_, layer, _, sublayer) return new("Texture", nil, self, layer, sublayer) end
function region:CreateFontString(_, layer) return new("FontString", nil, self, layer) end
function region:ClearAllPoints() self.points = {} end
function region:SetPoint(point, relative, relativePoint, x, y)
    if type(relative) == "number" then
        x, y, relative, relativePoint = relative, relativePoint, self.parent, point
    end
    self.points[#self.points + 1] = {point, relative or self.parent, relativePoint or point, x or 0, y or 0}
end
function region:SetAllPoints(relative)
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", relative, "TOPLEFT")
    self:SetPoint("BOTTOMRIGHT", relative, "BOTTOMRIGHT")
end
function region:SetSize(w, h) self.frameWidth, self.frameHeight = w, h end
function region:SetWidth(w) self.frameWidth = w end
function region:SetHeight(h) self.frameHeight = h end
function region:GetWidth() return self.frameWidth end
function region:GetHeight() return self.frameHeight end
function region:SetScale(scale) self.frameScale = scale end
function region:GetScale() return self.frameScale end
function region:GetEffectiveScale() return self.frameScale * (self.parent and self.parent:GetEffectiveScale() or 1) end
function region:SetFrameLevel(level) self.level = level end
function region:GetFrameLevel() return self.level or (self.parent and self.parent:GetFrameLevel() + 1 or 1) end
function region:SetScript(event, callback) self.scripts[event] = callback end
function region:GetScript(event) return self.scripts[event] end
function region:fire(event, ...)
    local callback = self.scripts[event]
    if callback then return callback(self, ...) end
end
function region:SetShown(shown)
    local changed = self.shown ~= not not shown
    self.shown = not not shown
    if changed then self:fire(self.shown and "OnShow" or "OnHide") end
end
function region:IsShown() return self.shown end
function region:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function region:Show() self:SetShown(true) end
function region:Hide() self:SetShown(false) end
function region:SetEnabled(enabled)
    local changed = self.enabled ~= not not enabled
    self.enabled = not not enabled
    if changed then self:fire(self.enabled and "OnEnable" or "OnDisable") end
end
function region:IsEnabled() return self.enabled end
function region:Enable() self:SetEnabled(true) end
function region:Disable() self:SetEnabled(false) end
function region:Click()
    if self:IsVisible() and self:IsEnabled() then self:fire("OnClick", "LeftButton") end
end
function region:SetTexture(value) self.value = value return true end
function region:SetAtlas(value) self.value = value return true end
function region:SetColorTexture(...) self.color, self.value = {...}, "solid" end
function region:SetVertexColor(...) self.color = {...} end
function region:SetTextColor(...) self.color = {...} end
function region:SetDrawLayer(layer, sublayer) self.layer, self.sublayer = layer, sublayer end
function region:SetText(value) self.value = value end
function region:GetText() return self.value end
function region:SetFormattedText(format, ...) self:SetText(format:format(...)) end
function region:GetFont() return "mock-font", self.fontSize or 12, "" end
function region:SetFont(_, size) self.fontSize = size return true end
function region:SetJustifyH(justify) self.justify = justify end
function region:GetStringWidth() return #(self.value or "") * (self.fontSize or 12) * 0.53 end
function region:GetStringHeight() return self.fontSize or 12 end
function region:SetAlpha(alpha) self.alpha = alpha end
function region:GetAlpha() return self.alpha end
function region:SetDesaturated(desaturated) self.desaturated = desaturated end
for _, method in ipairs({
    "SetFrameStrata", "SetClampedToScreen", "EnableMouse", "EnableMouseWheel", "EnableMouseMotion",
    "RegisterForDrag", "RegisterForClicks", "SetHighlightTexture", "SetTexCoord", "SetWordWrap",
    "SetMaxLines", "SetNonSpaceWrap", "SetJustifyV", "SetClipsChildren", "SetBlendMode",
}) do region[method] = function() end end

local function factors(point)
    local x = point:find("LEFT", 1, true) and 0 or point:find("RIGHT", 1, true) and 1 or .5
    local y = point:find("TOP", 1, true) and 0 or point:find("BOTTOM", 1, true) and 1 or .5
    return x, y
end

local function rect(object, root)
    local w, h = object.frameWidth, object.frameHeight
    if object == root or not object.points[1] then return 0, 0, w, h end
    local function resolve(anchor)
        local ox, oy, rw, rh = rect(anchor[2] or root, root)
        local fx, fy = factors(anchor[1])
        local rx, ry = factors(anchor[3])
        return ox + rx * rw + anchor[4], oy + ry * rh - anchor[5], fx, fy
    end
    local x, y, fx, fy = resolve(object.points[1])
    if object.points[2] then
        local x2, y2, fx2, fy2 = resolve(object.points[2])
        if fx ~= fx2 then w = (x2 - x) / (fx2 - fx) end
        if fy ~= fy2 then h = (y2 - y) / (fy2 - fy) end
    end
    return x - fx * w, y - fy * h, w, h
end

function region:GetLeft() return (rect(self, UIParent)) end
function region:GetRight()
    local x, _, w = rect(self, UIParent)
    return x + w
end
function region:GetTop()
    local _, y = rect(self, UIParent)
    return UIParent:GetHeight() - y
end
function region:GetBottom()
    local _, y, _, h = rect(self, UIParent)
    return UIParent:GetHeight() - y - h
end
function region:GetCenter()
    local x, y, w, h = rect(self, UIParent)
    return x + w / 2, UIParent:GetHeight() - y - h / 2
end

UIParent = CreateFrame("Frame", "UIParent")
UIParent:SetSize(1680, 1000)
UISpecialFrames = {}
GetTime = function() return now end
GetCursorPosition = function() return cursorX, cursorY end
STANDARD_TEXT_FONT = "mock-font"

local phone = CreateFrame("Frame", nil, UIParent)
phone:SetSize(360, 680)
phone:SetPoint("CENTER", UIParent, "CENTER")
local choose, job = CreateFrame("Frame", nil, phone), CreateFrame("Frame", nil, phone)
job:Hide()
local here = {map = 84, x = .65, y = .68, zone = "Stormwind City", sub = "Trade District"}
local places = {
    friendly = {map = 84, x = .64, y = .43, zone = "Stormwind City", sub = "The Canals"},
    other = {map = 85, x = .335, y = .445, zone = "Orgrimmar", sub = "Valley of Strength"},
}
local combat, trading, fresh, artAvailable = false, false, true, true
local offers, saved, opened = {}, {}, {}
local W = {
    ui = {phone = phone, choose = choose, job = job}, query = {sid = "query"},
    read = function(f, ...) if f then return f(...) end end,
    plain = function(value) return value end,
    here = function() return here end,
    where = function(p) return p and (p.zone .. (p.sub and " · " .. p.sub or "")) or "" end,
    combat = function() return combat end,
    tradeOccupied = function() return trading end,
    current = function() return fresh end,
    results = function() return offers end,
    motion = function(_, _, goal, _, _, apply) apply(goal) end,
    cancelMotion = function() end,
    reduced = function() return true end,
    draw = function() end,
}
C_Map = {
    GetMapArtID = function(id) return artAvailable and id or 0 end,
    GetMapArtLayers = function()
        if artAvailable then
            return {{layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256}}
        end
    end,
    GetMapArtLayerTextures = function()
        return {410001, 410002, 410003, 410004, 410005, 410006,
            410007, 410008, 410009, 410010, 410011, 410012}
    end,
    CanSetUserWaypointOnMap = function() return true end,
    SetUserWaypoint = function(point) saved[#saved + 1] = point end,
}
UiMapPoint = {CreateFromCoordinates = function(id, x, y) return {map = id, x = x, y = y} end}
OpenWorldMap = function(id) opened[#opened + 1] = id end

assert(loadfile("Wurk/MeetMap.lua"))("Wurk", W)
W.buildMeetMap()
local panel = assert(WurkMeetMap)
local function check(value, label)
    checks = checks + 1
    assert(value, label)
end

local function emit(state)
    if not arg or arg[1] ~= "--dump" then return end
    local function dump(object)
        if not object:IsVisible() then return end
        local x, y, w, h = rect(object, panel)
        local r, g, b, a = unpack(object.color or {})
        local row = {state, object.id, object == panel and 0 or object.parent.id, object.kind,
            object.layer or "", object.sublayer or 0, x, y, w, h, object.value or "",
            r or 1, g or 1, b or 1, (a or 1) * object.alpha, object.fontSize or "", object.justify or ""}
        for i, value in ipairs(row) do row[i] = tostring(value):gsub("[\t\r\n]", " ") end
        print(table.concat(row, "\t"))
        for _, child in ipairs(object.children) do dump(child) end
    end
    dump(panel)
end

local function tiles()
    local count = 0
    for _, tile in ipairs(panel.tiles) do
        if tile:IsVisible() then
            local x, y, w, h = rect(tile, panel.canvas)
            check(x >= -.01 and y >= -.01 and x + w <= panel.canvas:GetWidth() + .01
                and y + h <= panel.canvas:GetHeight() + .01, "tile escaped the canvas")
            check(w > 0 and h > 0, "visible tile has no area")
            count = count + 1
        end
    end
    return count
end

local function inactive(widget)
    return not widget:IsVisible() or not widget:IsEnabled()
end

local function show(entry)
    W.drawMeetMap(entry)
    W.ui.mapButton:Click()
    check(panel:IsVisible(), "map button did not open the expanded map")
end

local function at(x, y)
    return {map = here.map, x = x, y = y, zone = here.zone, sub = "The Canals"}
end

local function offer(place)
    return {sid = W.query.sid, key = "iris", fee = 100, place = place, name = "Iris Ash"}
end

show(nil)
check(panel.title:GetText():find("Trade District", 1, true), "local map title omits the current area")
check(panel.location:GetText():find("Stormwind City", 1, true), "local map omits the zone")
check(panel.you:IsVisible() and not panel.them:IsVisible(), "local map should show only the player pin")
check(inactive(panel.waypoint), "local map offers to set a destination waypoint")
check(tiles() > 0 and not panel.empty:IsVisible(), "local map art did not render")
emit("local")
local scale = panel.scale
check(scale >= panel.canvas:GetWidth()/1002 and scale < 2*panel.canvas:GetHeight()/668,
    "initial city view should show context and fill the canvas")
check(panel.coords:GetText() == "65.0, 68.0", "local coordinates are not shown to a tenth")
for i = 1, 10 do panel.minus:Click() end
check(inactive(panel.minus) and not inactive(panel.plus), "zoom out did not stop at map fit")
for i = 1, 12 do panel.plus:Click() end
check(inactive(panel.plus) and not inactive(panel.minus), "zoom in did not stop at the detail limit")
panel.reset:Click()
panel.plus:Click()
check(panel.scale > scale, "zoom in failed to increase map scale")
check(tiles() > 0, "zoom clipped the whole map")
panel.canvas:fire("OnDragStart")
cursorX, cursorY = cursorX + 21, cursorY + 13
panel.canvas:fire("OnUpdate", .1)
panel.canvas:fire("OnDragStop")
check(panel.panX ~= 0 or panel.panY ~= 0, "drag did not pan")
panel.reset:Click()
check(math.abs(panel.scale - scale) < .001 and panel.panX == 0 and panel.panY == 0, "reset did not restore the map")
panel.canvas:fire("OnMouseWheel", 1)
check(panel.scale > scale, "mouse wheel did not zoom")
panel.minus:Click()
check(math.abs(panel.scale - scale) < .001, "zoom out did not reverse one zoom step")
panel.close:Click()
check(not panel:IsVisible(), "close button did not close the map")

local selected = offer(places.friendly)
offers = {selected}
show(selected)
check(W.order == nil, "preview booked an order")
check(panel.title:GetText():find(selected.name, 1, true), "preview omits the selected crafter")
check(panel.you:IsVisible() and panel.them:IsVisible(), "same-zone preview should show both pins")
check(panel.waypoint:IsVisible() and panel.waypoint:IsEnabled(), "available waypoint is missing")
check(tiles() > 0, "selected map art did not render")
emit("selected")
local readyLabel = panel.waypoint.label:GetText()
panel.waypoint:Click()
check(#saved == 1 and saved[1].map == 84 and saved[1].x == selected.place.x
    and saved[1].y == selected.place.y, "waypoint used the wrong coordinates")
check(panel.waypoint.label:GetText() ~= readyLabel, "waypoint button did not acknowledge the click")

local colocated = offer(at(here.x, here.y))
offers = {colocated}
W.drawMeetMap(colocated)
check(#saved == 1, "same-zone movement changed the waypoint without a click")
check(panel.waypoint.label:GetText() == readyLabel, "same-zone movement did not reset the waypoint action")
check(panel.you:IsVisible() and panel.them:IsVisible(), "overlap hid a pin")
local ux, uy, uw, uh = rect(panel.you, panel.canvas)
local tx, ty, tw, th = rect(panel.them, panel.canvas)
check(ux < tx + tw and tx < ux + uw and uy < ty + th and ty < uy + uh, "colocated pins do not overlap")
check(uy ~= ty or ux ~= tx or uw ~= tw or uh ~= th
    or panel.you.sublayer ~= panel.them.sublayer, "overlap gives both pins identical placement and depth")
emit("colocated")
panel.waypoint:Click()
check(#saved == 2 and saved[2].x == here.x and saved[2].y == here.y, "waypoint used stale coordinates")

fresh, offers, now = false, {}, now + 30
W.drawMeetMap(colocated)
check(panel:IsVisible() and panel.them:IsVisible(), "last seen location disappeared after expiry")
check(inactive(panel.waypoint), "stale offer can still set a waypoint")
panel.waypoint:fire("OnClick")
check(#saved == 2, "stale offer bypassed the waypoint guard")
emit("stale")
W.query = nil
W.drawMeetMap(nil)
check(not panel:IsVisible(), "preview survived leaving the search")

job:Show()
local order = {name = "Milo Flint", seller = true, place = places.other}
W.order = order
show(order)
check(panel.title:GetText():find(order.name, 1, true), "order map omits the customer's name")
check(panel.them:IsVisible() and not panel.you:IsVisible(), "different zone draws a false player position")
check(panel.waypoint:IsVisible() and panel.waypoint:IsEnabled(), "order waypoint depends on offer freshness")
emit("order")
panel.world:Click()
check(#opened == 1 and opened[1] == order.place.map and not panel:IsVisible(), "world map opened the wrong zone")

artAvailable, now = false, now + 5
show(order)
check(panel.empty:IsVisible() and tiles() == 0, "missing art left stale tiles or no fallback")
check(not panel.them:IsVisible() and not panel.you:IsVisible(), "missing art left stale pins")
check(inactive(panel.plus) and inactive(panel.minus), "zoom is active without art")
emit("no-art")
artAvailable, now = true, now + 2
W.drawMeetMap(order)
check(not panel.empty:IsVisible() and tiles() > 0, "map art did not recover")

combat = true
W.drawMeetMap(order)
check(inactive(panel.world) and inactive(panel.waypoint), "combat left native map actions active")
panel.world:fire("OnClick")
panel.waypoint:fire("OnClick")
check(#opened == 1 and #saved == 2, "combat bypassed a native map action guard")
emit("combat")
combat, trading = false, true
W.drawMeetMap(order)
check(not panel:IsVisible() and inactive(W.ui.mapButton), "trade does not dismiss and disable the map")
W.openMeetMap()
check(not panel:IsVisible(), "expanded map opened during trade")
trading = false
show(order)
check(panel.world:IsEnabled() and panel.waypoint:IsEnabled(), "map actions did not recover after trade")
W.order = nil
W.drawMeetMap(nil)
check(not panel:IsVisible(), "expanded map remained open after the order ended")
if not arg or arg[1] ~= "--dump" then print(("Expanded meeting map: %d checks passed"):format(checks)) end
