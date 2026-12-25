-- Lua 5.3 smoke-test client. Each client owns a separate global namespace and clock.
-- No routing or implicit offers: route packets with recipient:receive(packet).
local Client = {}
Client.__index = Client
local unpack = table.unpack
local function noop() end
local function yes() return true end
local function no() return false end
local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local function split(sep, s, limit)
    local result, i = {}, 1
    while not limit or #result + 1 < limit do
        local a, b = s:find(sep,i,true)
        if not a then break end
        result[#result+1] = s:sub(i,a-1)
        i = b+1
    end
    result[#result+1] = s:sub(i)
    return unpack(result)
end
local function wipe(t) for k in pairs(t) do t[k]=nil end return t end
local function vector(x,y)
    return {x=x, y=y, GetXY=function(v) return v.x, v.y end}
end

local Widget = {}
Widget.__index = Widget
local function widget(c, kind, name, parent, template, layer)
    if name and parent and parent.name then name = name:gsub("%$parent",parent.name) end
    local region = kind=="Texture" or kind=="FontString" or kind=="MaskTexture" or kind=="Line"
    local w = setmetatable({
        client=c, kind=kind, name=name, parent=parent, template=template, layer=layer,
        scripts={}, events={}, points={}, children={}, regions={}, shown=true, enabled=true,
        text="", width=0, height=0, alpha=1, scale=1, value=0, level=parent and parent.level+1 or 1,
    }, Widget)
    if name then c.env[name]=w end
    if parent then table.insert(region and parent.regions or parent.children,w) end
    table.insert(region and c.regions or c.frames,w)
    return w
end
function Widget:GetObjectType() return self.kind end
function Widget:IsObjectType(kind) return self.kind==kind end
function Widget:GetName() return self.name end
function Widget:SetParent(p) self.parent=p end
function Widget:GetParent() return self.parent end
function Widget:GetChildren() return unpack(self.children) end
function Widget:GetNumChildren() return #self.children end
function Widget:GetRegions() return unpack(self.regions) end
function Widget:GetNumRegions() return #self.regions end
function Widget:CreateTexture(name,layer,template) return widget(self.client,"Texture",name,self,template,layer) end
function Widget:CreateMaskTexture(name,layer,template) return widget(self.client,"MaskTexture",name,self,template,layer) end
function Widget:CreateFontString(name,layer,template) return widget(self.client,"FontString",name,self,template,layer) end
function Widget:CreateLine(name,layer,template) return widget(self.client,"Line",name,self,template,layer) end
function Widget:RegisterEvent(e) self.events[e]=true return true end
Widget.RegisterUnitEvent=Widget.RegisterEvent
function Widget:UnregisterEvent(e) self.events[e]=nil end
function Widget:UnregisterAllEvents() wipe(self.events) end
function Widget:IsEventRegistered(e) return self.events[e] or false end
function Widget:SetScript(key,fn) self.scripts[key]=fn end
function Widget:GetScript(key) return self.scripts[key] end
function Widget:HookScript(key,fn)
    local old=self.scripts[key]
    self.scripts[key]=function(...) if old then old(...) end fn(...) end
end
function Widget:RunScript(key,...)
    local fn=self.scripts[key]
    if fn then return fn(self,...) end
end
function Widget:Click(button,down)
    if self.enabled then self:RunScript("OnClick",button or "LeftButton",down or false) end
end
function Widget:Show()
    if not self.shown then self.shown=true self:RunScript("OnShow") end
end
function Widget:Hide()
    if self.shown then
        self.shown=false
        if self.client.focus==self then self:ClearFocus() end
        self:RunScript("OnHide")
    end
end
function Widget:SetShown(v) if v then self:Show() else self:Hide() end end
function Widget:IsShown() return self.shown end
function Widget:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Widget:SetEnabled(v) self.enabled=not not v end
function Widget:Enable() self.enabled=true end
function Widget:Disable() self.enabled=false end
function Widget:IsEnabled() return self.enabled end
function Widget:GetID() return self.id or 0 end
function Widget:SetID(id) self.id=id end
function Widget:SetSize(w,h)
    local changed=w~=self.width or h~=self.height
    self.width,self.height=w,h
    if changed then self:RunScript("OnSizeChanged",w,h) end
end
function Widget:SetWidth(w) self:SetSize(w,self.height) end
function Widget:SetHeight(h) self:SetSize(self.width,h) end
function Widget:GetSize() return self.width,self.height end
function Widget:GetWidth() return self.width end
function Widget:GetHeight() return self.height end
function Widget:SetPoint(p,...)
    for i,point in ipairs(self.points) do
        if point[1]==p then self.points[i]=table.pack(p,...) return end
    end
    self.points[#self.points+1]=table.pack(p,...)
end
function Widget:ClearAllPoints() wipe(self.points) end
function Widget:GetPoint(i)
    local t=self.points[i or 1]
    if t then return unpack(t,1,t.n) end
end
function Widget:GetNumPoints() return #self.points end
function Widget:SetAllPoints(other)
    other=other or self.parent
    self:SetPoint("TOPLEFT",other,"TOPLEFT",0,0)
    self:SetPoint("BOTTOMRIGHT",other,"BOTTOMRIGHT",0,0)
    if type(other)=="table" then self:SetSize(other:GetSize()) end
end
function Widget:GetCenter() return self.cx or 960,self.cy or 540 end
function Widget:GetLeft() return select(1,self:GetCenter())-self.width/2 end
function Widget:GetRight() return self:GetLeft()+self.width end
function Widget:GetBottom() return select(2,self:GetCenter())-self.height/2 end
function Widget:GetTop() return self:GetBottom()+self.height end
function Widget:SetFrameLevel(n) self.level=n end
function Widget:GetFrameLevel() return self.level end
function Widget:SetFrameStrata(s) self.strata=s end
function Widget:GetFrameStrata() return self.strata or "MEDIUM" end
function Widget:SetAlpha(a) self.alpha=a end
function Widget:GetAlpha() return self.alpha end
function Widget:SetScale(s) self.scale=s end
function Widget:GetScale() return self.scale end
function Widget:GetEffectiveScale() return self.scale*(self.parent and self.parent:GetEffectiveScale() or 1) end
function Widget:SetTexture(t) self.texture=t return true end
function Widget:GetTexture() return self.texture end
function Widget:SetColorTexture(...) self.color={...} end
function Widget:SetVertexColor(...) self.vertexColor={...} end
function Widget:SetTextColor(...) self.textColor={...} end
function Widget:SetFont(file,size,flags) self.font={file,size,flags} return true end
function Widget:GetFont() return unpack(self.font or {"Fonts/FRIZQT__.TTF",12,""}) end
function Widget:GetFontString()
    if not self.label then self.label=self:CreateFontString(nil,"ARTWORK") self.label.text=self.text end
    return self.label
end
function Widget:SetFontString(w) self.label=w end
function Widget:GetStringWidth() return #self.text * select(2,self:GetFont()) * .5 end
function Widget:GetStringHeight() return (select(2,self:GetFont())) end
function Widget:GetText() return self.text end
function Widget:SetText(s,user)
    s=s and tostring(s) or ""
    if s==self.text then return end
    self.text=s
    if self.label then self.label.text=s end
    if self.kind=="EditBox" then self:RunScript("OnTextChanged",user==true) end
end
function Widget:Input(s) self:SetFocus() self:SetText(s,true) end
function Widget:SetFormattedText(fmt,...) self:SetText(string.format(fmt,...)) end
function Widget:GetNumber() return tonumber(self.text) or 0 end
function Widget:SetNumber(n) self:SetText(n) end
function Widget:SetFocus()
    if self.client.focus==self then return end
    if self.client.focus then self.client.focus:ClearFocus() end
    self.client.focus=self
    self:RunScript("OnEditFocusGained")
end
function Widget:HasFocus() return self.client.focus==self end
function Widget:ClearFocus()
    if self:HasFocus() then self.client.focus=nil self:RunScript("OnEditFocusLost") end
end
function Widget:SetChecked(v) self.checked=not not v end
function Widget:GetChecked() return self.checked or false end
function Widget:SetValue(v)
    if self.value~=v then self.value=v self:RunScript("OnValueChanged",v) end
end
function Widget:GetValue() return self.value end
function Widget:SetScrollChild(w) self.scrollChild=w end
function Widget:GetScrollChild() return self.scrollChild end
function Widget:SetVerticalScroll(v) self.scroll=v end
function Widget:GetVerticalScroll() return self.scroll or 0 end
function Widget:GetVerticalScrollRange() return math.max(0,(self.scrollChild and self.scrollChild.height or 0)-self.height) end
function Widget:IsMouseOver() return self.hover or false end
for method in ([[
    SetTexCoord SetAtlas SetBlendMode SetRotation SetSnapToPixelGrid SetTexelSnappingBias
    SetDrawLayer SetDesaturated SetGradient SetGradientAlpha SetMask AddMaskTexture SetThickness
    SetStartPoint SetEndPoint SetDesaturation SetHorizTile SetVertTile SetBackdrop SetBackdropColor
    SetBackdropBorderColor SetJustifyH SetJustifyV SetWordWrap SetNonSpaceWrap SetMaxLines SetSpacing
    SetShadowColor SetShadowOffset SetFontObject SetNormalFontObject SetHighlightFontObject
    SetDisabledFontObject SetNormalTexture SetPushedTexture SetHighlightTexture SetDisabledTexture
    SetPushedTextOffset SetClampedToScreen SetClampRectInsets SetIgnoreParentScale SetMovable
    SetResizable SetUserPlaced StartMoving StopMovingOrSizing Raise SetToplevel EnableMouse
    EnableMouseWheel SetMouseClickEnabled SetMouseMotionEnabled RegisterForClicks RegisterForDrag
    SetHitRectInsets SetPassThroughButtons SetPropagateKeyboardInput EnableKeyboard SetAutoFocus
    SetMultiLine SetNumeric SetMaxLetters SetMaxBytes SetTextInsets SetCursorPosition HighlightText
    SetBlinkSpeed SetMinMaxValues SetValueStep SetObeyStepOnDrag SetOrientation SetOwner AddLine
    AddDoubleLine ClearLines SetSpellByID SetHyperlink SetTooltipMoney SetAttribute
]]):gmatch("%S+") do Widget[method]=noop end

function Client:event(name,...)
    for i=1,#self.frames do
        local frame=self.frames[i]
        if frame.events[name] then frame:RunScript("OnEvent",name,...) end
    end
end
function Client:login()
    self:event("ADDON_LOADED",self.addon)
    self.loggedIn=true
    self:event("PLAYER_LOGIN")
    self:event("PLAYER_ENTERING_WORLD",true,false)
    return self
end
function Client:receive(p)
    local localID,channelName=0,""
    if p.channel=="CHANNEL" then localID,channelName=self.channelID or 0,self.channelName or "" end
    self:event("CHAT_MSG_ADDON",p.prefix,p.text,p.channel,p.sender,p.target,0,localID,channelName,0)
end
function Client:setGroup(group)
    self.group=group or {}
    self:event("GROUP_ROSTER_UPDATE")
end
function Client:openTrade(name)
    self.tradePartner=name
    self:event("TRADE_SHOW")
end
function Client:closeTrade(success)
    self:event("TRADE_CLOSED")
    self.tradePartner=nil
    self:event("UI_INFO_MESSAGE",success and 231 or 230,success and self.env.ERR_TRADE_COMPLETE or self.env.ERR_TRADE_CANCELLED)
end
function Client:drain()
    local messages=self.sent
    self.sent={}
    return messages
end
local function schedule(c,delay,fn,repeats,method)
    local handle={due=c.now+delay,delay=delay,fn=fn,repeats=repeats or 1,method=method}
    function handle:Cancel() self.cancelled=true end
    function handle:IsCancelled() return not not self.cancelled end
    c.timers[#c.timers+1]=handle
    return handle
end
function Client:step(seconds)
    local finish=self.now+(seconds or .05)
    repeat
        local nextTime=math.min(finish,self.now+.05)
        for _,t in ipairs(self.timers) do
            if not t.cancelled and t.due>self.now and t.due<nextTime then nextTime=t.due end
        end
        local elapsed=nextTime-self.now
        self.now=nextTime
        local pending=self.timers
        self.timers={}
        for _,timer in ipairs(pending) do
            if not timer.cancelled and timer.due<=self.now+1e-8 then
                if timer.method then timer.fn(timer) else timer.fn() end
                timer.repeats=timer.repeats-1
                timer.due=self.now+timer.delay
            end
            if not timer.cancelled and timer.repeats>0 then table.insert(self.timers,timer) end
        end
        for i=1,#self.frames do
            local frame=self.frames[i]
            if frame.scripts.OnUpdate and frame:IsVisible() then frame:RunScript("OnUpdate",elapsed) end
        end
    until self.now>=finish-1e-8
    self.now=finish
    return self
end
local mapNames={
    [1453]="Stormwind City",[1454]="Orgrimmar",[1455]="Ironforge",[1456]="Thunder Bluff",
    [1457]="Darnassus",[1458]="Undercity",[1429]="Elwynn Forest",[1415]="Eastern Kingdoms",
    [1414]="Kalimdor",[1426]="Dun Morogh",[1436]="Westfall",[1411]="Durotar",
}
local kali={[1414]=true,[1411]=true,[1454]=true,[1456]=true,[1457]=true}
local professions={[333]="Enchanting",[164]="Blacksmithing",[171]="Alchemy",[197]="Tailoring",
    [165]="Leatherworking",[202]="Engineering",[185]="Cooking",[186]="Mining",[129]="First Aid"}
local function setup(c)
    local e=c.env
    e._G=e
    for _,k in ipairs({"assert","error","getmetatable","ipairs","next","pairs","pcall","rawequal",
            "rawget","rawset","select","setmetatable","tonumber","tostring","type","xpcall","bit32","utf8"}) do e[k]=_G[k] end
    e.math,e.table,e.string={},{},{}
    for k,v in pairs(math) do e.math[k]=v end
    for k,v in pairs(string) do e.string[k]=v end
    for k,v in pairs(table) do e.table[k]=v end
    e.strsplit,e.string.split,e.strtrim,e.string.trim=split,split,trim,trim
    e.strlower,e.strupper,e.strlen,e.strfind,e.strsub,e.format=string.lower,string.upper,string.len,string.find,string.sub,string.format
    e.max,e.min,e.abs,e.floor,e.ceil,e.sqrt=math.max,math.min,math.abs,math.floor,math.ceil,math.sqrt
    e.tinsert,e.tremove,e.sort,e.wipe,e.table.wipe,e.unpack=table.insert,table.remove,table.sort,wipe,wipe,unpack
    e.GetTime=function() return c.now end
    e.GetTimePreciseSec=e.GetTime
    e.GetServerTime=function() return 1800000000+math.floor(c.now) end
    e.time,e.date=e.GetServerTime,os.date
    e.GetBuildInfo=function() return "1.60.1","71619","Dec 22 2026",16001 end
    e.GetLocale=function() return c.locale or "enUS" end
    e.WOW_PROJECT_CAMELOT,e.WOW_PROJECT_ID=18,18
    e.STANDARD_TEXT_FONT="Fonts/FRIZQT__.TTF"
    e.SlashCmdList,e.UISpecialFrames={},{}
    e.print=function(...)
        local parts={}
        for i=1,select("#",...) do parts[i]=tostring(select(i,...)) end
        c.prints[#c.prints+1]=table.concat(parts," ")
    end
    e.DEFAULT_CHAT_FRAME={AddMessage=function(_,msg) c.prints[#c.prints+1]=msg end}
    e.CreateFrame=function(kind,name,parent,template) return widget(c,kind,name,parent,template) end
    e.UIParent=e.CreateFrame("Frame","UIParent")
    e.UIParent:SetSize(1920,1080)
    e.Minimap=e.CreateFrame("Frame","Minimap",e.UIParent)
    e.Minimap:SetSize(150,150)
    e.GameTooltip=e.CreateFrame("GameTooltip","GameTooltip",e.UIParent)
    function e.GameTooltip:IsOwned(owner) return self.owner == owner end
    function e.GameTooltip:SetOwner(owner) self.owner = owner end
    e.GameTooltip:Hide()
    for _,font in ipairs({"GameFontNormal","GameFontNormalSmall","GameFontHighlight","GameFontHighlightSmall",
        "GameFontNormalLarge","GameFontHighlightLarge","ChatFontNormal","NumberFontNormal","GameFontWhite"}) do
        e[font]=widget(c,"FontString",font)
    end
    e.CreateColor=function(r,g,b,a) return {r=r,g=g,b=b,a=a or 1} end
    e.GetCursorPosition=function() return 960,540 end
    e.GetScreenWidth=function() return 1920 end
    e.GetScreenHeight=function() return 1080 end
    e.GetCurrentKeyBoardFocus=function() return c.focus end
    e.GetMinimapShape=function() return "ROUND" end
    e.PlaySound,e.StaticPopup_Hide=noop,function(dialog) c.hiddenPopup=dialog end
    e.C_Timer={
        After=function(delay,fn) schedule(c,delay,fn) end,
        NewTimer=function(delay,fn) return schedule(c,delay,fn,1,true) end,
        NewTicker=function(delay,fn,n) return schedule(c,delay,fn,n or math.huge,true) end,
    }
    e.IsLoggedIn=function() return c.loggedIn end
    e.C_AddOns={IsAddOnLoaded=function(addon) return addon==c.addon end,
        GetAddOnMetadata=function(addon,key) if addon==c.addon and key=="Version" then return "1.0.0" end end}
    e.issecretvalue=function(v) return v~=nil and v==c.secret end
    e.hasanysecretvalues=function(...)
        for i=1,select("#",...) do if e.issecretvalue(select(i,...)) then return true end end return false
    end
    e.canaccessvalue=function(v) return not e.issecretvalue(v) end
    e.IsInInstance=function() return c.instance or false,c.instance and "party" or "none" end
    e.InCombatLockdown=function() return c.combat end
    e.UnitAffectingCombat=e.InCombatLockdown
    e.IsShiftKeyDown,e.IsControlKeyDown,e.IsAltKeyDown=no,no,no
    e.GetRealmName,e.GetNormalizedRealmName=function() return "" end,function() return "" end
    e.RegionalUniqueNamesEnabled=yes
    e.UnitFactionGroup=function() return c.faction,c.faction end
    e.UnitClass=function() return "Paladin","PALADIN",2 end
    e.UnitIsDeadOrGhost=function() return c.dead or false end
    e.UnitIsAFK=function() return c.afk or false end
    e.GetUnitName=function(unit)
        if not unit then return end
        unit=unit:lower()
        if unit=="player" then return c.name end
        if unit=="npc" then return c.tradePartner end
        if unit=="target" then return c.target end
        local i=tonumber(unit:match("^party(%d+)$") or unit:match("^raid(%d+)$"))
        return i and c.group[i]
    end
    e.UnitName=function(unit)
        local name=e.GetUnitName(unit)
        if name then local first,last=name:match("^(%S+)%s+(.+)$") return first or name,last end
    end
    e.UnitFullName,e.UnitNameUnmodified=e.UnitName,e.UnitName
    e.UnitExists=function(unit) return e.GetUnitName(unit)~=nil end
    e.UnitIsPlayer,e.UnitIsConnected=e.UnitExists,e.UnitExists
    e.UnitIsUnit=function(a,b) return e.UnitExists(a) and e.GetUnitName(a)==e.GetUnitName(b) end
    e.UnitGUID=function(unit) local n=e.GetUnitName(unit) if n then return "Player-1-"..n:gsub(" ","") end end
    e.CheckInteractDistance=function(unit,dist) return not c.combat and dist==2 and c.inRange and e.UnitExists(unit) end
    e.IsInGroup=function() return #c.group>0 end
    e.IsInRaid=function() return c.raid or false end
    e.IsInGuild=function() return c.guild end
    e.UnitIsGroupLeader=function(unit) return unit=="player" and c.leader~=false end
    e.UnitIsGroupAssistant=no
    e.GetNumGroupMembers=function() return #c.group==0 and 0 or #c.group+1 end
    e.GetNumSubgroupMembers=function() return #c.group end
    e.C_PartyInfo={
        CanInvite=function() return #c.group<4 and (#c.group==0 or c.leader~=false) end,
        IsPartyFull=function() return #c.group>=4 end,
        InviteUnit=function(name) c.invites[#c.invites+1]=name end,
        LeaveParty=function() c:setGroup({}) end,
    }
    e.AcceptGroup=function() c.accepts=c.accepts+1 end
    e.InitiateTrade=function(unit) c.trades[#c.trades+1]=unit end
    e.BeginTrade=function() c.begins=c.begins+1 end
    e.AcceptTrade=function() error("AcceptTrade requires hardware input") end
    e.GetMoney=function() return c.money or 1000000 end
    e.GetPlayerTradeMoney=function() return c.playerMoney or 0 end
    e.GetTargetTradeMoney=function() return c.targetMoney or 0 end
    e.ERR_TRADE_COMPLETE,e.ERR_TRADE_CANCELLED="Trade complete.","Trade canceled."
    e.GetChannelName=function(name)
        if c.channelName and (name==c.channelID or name==c.channelName) then return c.channelID,c.channelName,0 end
        return 0
    end
    e.GetChannelList=function()
        if c.channelName then return 1,"General",false,2,"Trade",false,3,"LocalDefense",false,c.channelID,c.channelName,false end
        return 1,"General",false,2,"Trade",false,3,"LocalDefense",false
    end
    e.JoinTemporaryChannel=function(name)
        if c.noChannel then return false end
        c.channelName,c.channelID=name,c.channelID or 4
        return true
    end
    e.LeaveChannelByName=function(name) if name==c.channelName then c.channelName=nil end end
    e.Enum={
        RegisterAddonMessagePrefixResult={Success=0,DuplicatePrefix=1,InvalidPrefix=2,MaxPrefixes=3},
        SendAddonMessageResult={Success=0,InvalidPrefix=1,InvalidMessage=2,AddonMessageThrottle=3,
            InvalidChatType=4,NotInGroup=5,TargetRequired=6,InvalidChannel=7,ChannelThrottle=8,
            GeneralError=9,NotInGuild=10,AddOnMessageLockdown=11,TargetOffline=12},
        UIMapType={Continent=2,Zone=3,Dungeon=4},
    }
    e.C_ChatInfo={
        RegisterAddonMessagePrefix=function(p)
            if #p==0 or #p>16 then return 2 end
            if c.prefixes[p] then return 1 end
            c.prefixes[p]=true return 0
        end,
        IsAddonMessagePrefixRegistered=function(p) return c.prefixes[p] or false end,
        InChatMessagingLockdown=function() return c.lockdown end,
        SendAddonMessage=function(p,text,channel,target)
            if c.lockdown then return 11 end
            if #p>16 then return 1 end
            if #text>255 then return 2 end
            if channel=="CHANNEL" and (not c.channelName or tonumber(target)~=c.channelID) then return 7 end
            if channel=="GUILD" and not c.guild then return 10 end
            if (channel=="PARTY" or channel=="RAID") and #c.group==0 then return 5 end
            if channel=="WHISPER" and (not target or target=="") then return 6 end
            local msg={prefix=p,text=text,channel=channel,target=target,sender=c.name,channelName=c.channelName,time=c.now}
            if c.sendResult and c.sendResult~=0 then return c.sendResult end
            c.sent[#c.sent+1]=msg
            if c.onSend then c.onSend(msg) end
            return 0
        end,
    }
    e.CreateVector2D=vector
    e.C_Map={
        GetBestMapForUnit=function() return c.map end,
        GetPlayerMapPosition=function(id)
            if not c.instance and id==c.map and c.x and c.y then return vector(c.x,c.y) end
        end,
        GetWorldPosFromMapPos=function(id,pos)
            if id and pos then return kali[id] and 1 or 0,vector((id-1453)*2000+pos.x*1000,pos.y*1000) end
        end,
        GetMapWorldSize=function() return 1000,1000 end,
        GetMapInfo=function(id)
            if id then return {name=mapNames[id] or ("Map "..id), mapID=id,mapType=3,parentMapID=kali[id] and 1414 or 1415} end
        end,
    }
    e.GetZoneText=function() return c.zone or mapNames[c.map] or "Unknown" end
    e.GetRealZoneText=e.GetZoneText
    e.GetSubZoneText=function() return c.subzone or "" end
    e.GetMinimapZoneText=e.GetZoneText
    e.GetProfessions=function() if c.profession then return 1 end end
    e.GetProfessionInfo=function(i)
        if i==1 and c.profession then return professions[c.profession] or "Profession",135913,300,300,0,0,c.profession,0 end
    end
    local function recipe(id)
        local entry=c.recipes[id]
        if not entry then return nil end
        if entry==true then entry={} elseif type(entry)=="string" then entry={name=entry} end
        local info={recipeID=id,learned=true,icon=135913}
        for k,v in pairs(entry) do info[k]=v end
        return info
    end
    e.C_TradeSkillUI={
        GetBaseProfessionInfo=function()
            if c.profession then return {professionID=c.profession,professionName=professions[c.profession],skillLevel=300,maxSkillLevel=300} end
        end,
        GetTradeSkillTexture=function(line) if professions[line] then return 135913 end end,
        GetTradeSkillDisplayName=function(line) return professions[line] end,
        GetRecipeInfo=recipe,
        GetFilteredRecipeIDs=function()
            if c.filtered then return c.filtered end
            local t={}
            for id in pairs(c.recipes) do if recipe(id).learned then t[#t+1]=id end end
            table.sort(t) return t
        end,
        IsTradeSkillReady=function() return not c.changing end,
        IsDataSourceChanging=function() return c.changing or false end,
        IsTradeSkillLinked=function() return c.linked or false end,
        IsTradeSkillGuild=no, IsTradeSkillGuildMember=no, IsNPCCrafting=no,
        OpenRecipe=function(id) c.openedRecipe=id end,
    }
    local function spellName(id) return (recipe(id) or {}).name or (id==20034 and "Enchant Weapon - Crusader" or nil) end
    e.C_Spell={
        GetSpellName=spellName,
        GetSpellTexture=function(id) if spellName(id) then return 135913 end end,
        GetSpellInfo=function(id) if spellName(id) then return {name=spellName(id),iconID=135913,spellID=id} end end,
    }
    e.C_SpellBook={IsSpellKnown=function(id) return (recipe(id) or {}).learned or false end}
end

function Client.new(name,options)
    local c=setmetatable({
        addon="Wurk",name=name or "Pepa Bunny",env={},ns={},frames={},regions={},timers={},now=100,
        sent={},prefixes={},invites={},accepts=0,trades={},begins=0,prints={},group={},guild=false,
        combat=false,lockdown=false,inRange=false,map=1453,x=.5,y=.5,faction="Alliance",recipes={},secret={},
    }, Client)
    for k,v in pairs(options or {}) do c[k]=v end
    if not c.profession and next(c.recipes) then c.profession=333 end
    setup(c)
    if c.setup then c.setup(c) end
    local dir=c.dir or c.addon
    for line in io.lines(dir.."/"..c.addon..".toc") do
        local path=trim(line:gsub("\\","/"))
        if path:match("%.lua$") and not path:match("^#") then
            local fn=assert(loadfile(dir.."/"..path,"t",c.env))
            fn(c.addon,c.ns)
        end
    end
    return c
end
return Client
