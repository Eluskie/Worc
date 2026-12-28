local _, W = ...
local T = C_TradeSkillUI or {}
local lower = strlower or string.lower
local function plain(x)
    if issecretvalue and issecretvalue(x) then return nil end
    return x
end
W.plain = plain

-- Optional APIs can be unavailable while a profession loads or the client is locked.
function W.read(fn, ...)
    if not fn then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    return plain(a), plain(b)
end
local read = W.read
function W.combat()
    return (InCombatLockdown and InCombatLockdown()) or read(UnitAffectingCombat,"player") == true
end

-- Forever may attach a server node to a full name. The last name is significant.
function W.name(s)
    s = plain(s)
    if type(s) ~= "string" or #s > 96 or s:find("[|%c]") then return end
    s = s:match("^%s*(.-)%s*$")
    local head, tail = s:match("^(.+)%-([^%-]+)$")
    if tail and (tail:find("%d") or lower(tail):match("^camwow") or
        tail == read(GetNormalizedRealmName) or tail == read(GetRealmName)) then s = head end
    if not s:find(" ") then s = s:gsub("^(.+)%-([^%-]+)$", "%1 %2") end
    if s ~= "" and s ~= UNKNOWNOBJECT and s ~= UNKNOWN then return s end
end

function W.unit(unit)
    local first, last = read(UnitName, unit)
    if first and last and last ~= "" and not first:find(" ") then first = first .. " " .. last end
    return W.name(first or read(GetUnitName, unit, true))
end

function W.key(name)
    local full = W.name(name)
    return full and lower(full)
end

function W.member(key)
    if not key then return end
    local raid = IsInRaid()
    for i = 1, (raid and GetNumGroupMembers() or 4) do
        local u = (raid and "raid" or "party") .. i
        if W.key(W.unit(u)) == key then return u end
    end
end

-- Store a fee as whole silver. Input is gold with up to two fractional digits.
function W.fee(text)
    local a, b = text:match("^(%d*)[.,](%d?%d?)$")
    if not a then a, b = text:match("^(%d+)$"), "" end
    if not a or (a == "" and b == "") then return end
    local n = (tonumber(a) or 0) * 100 + tonumber((b .. "00"):sub(1,2))
    if n <= 9999999 then return n end
end
function W.gold(n)
    return (("%d.%02d"):format(math.floor(n / 100), n % 100):gsub("0+$",""):gsub("%.$",""))
end
function W.price(n)
    if n == 0 then return "Free" end
    local g, s = math.floor(n / 100), n % 100
    return (g > 0 and g .. "g" or "") .. (g > 0 and s > 0 and " " or "") .. (s > 0 and s .. "s" or "")
end

function W.init()
    if type(WurkDB) ~= "table" then WurkDB = {} end
    local db = WurkDB
    if type(db.fee) ~= "number" or db.fee < 0 or db.fee > 9999999 then db.fee = 0 end
    db.skills = db.skills or {}
    db.recent = db.recent or {}
    W.db, W.me = db, W.key(W.unit("player"))
    W.initReviews()
    W.online = false
    W.skills = {}
    W.refreshSkills()
end

-- Secondary professions leave holes in GetProfessions' return list.
function W.refreshSkills()
    local skills = {}
    if GetProfessions and GetProfessionInfo then
        local slots = { GetProfessions() }
        for i = 1, 7 do
            if slots[i] and slots[i] > 0 then
                local name, icon, rank, _, _, _, line = GetProfessionInfo(slots[i])
                if W.lines[line] and name and rank and rank > 0 then
                    skills[line] = {line = line, name = name, icon = icon, rank = rank}
                end
            end
        end
    end
    for line, label in pairs(W.lines) do
        if not skills[line] then
            local info = read(T.GetProfessionInfoBySkillLineID, line)
            if info and (info.skillLevel or 0) > 0 then
                skills[line] = {line = line, name = info.professionName or label,
                    icon = read(T.GetTradeSkillTexture, line), rank = info.skillLevel}
            end
        end
    end
    W.skills = skills
end

function W.knows(id)
    local recipe = W.recipes[id]
    if not recipe or not W.skills[recipe[1]] then return false end
    local cache = W.db.skills[recipe[1]]
    return cache and cache[id] == true
end
function W.count(line)
    local count = 0
    for id in pairs(W.db.skills[line] or {}) do
        if W.knows(id) then count = count + 1 end
    end
    return count
end
function W.canWork()
    for line in pairs(W.skills) do if W.count(line) > 0 then return true end end
    return false
end

-- Never import a linked book, an NPC, or another player's guild profession.
function W.scan()
    if not W.book or W.combat() or not T.GetRecipeInfo then return end
    if read(T.IsTradeSkillLinked) or read(IsTradeSkillLinked) or read(T.IsTradeSkillGuild) or
        read(T.IsTradeSkillGuildMember) or read(T.IsNPCCrafting) or read(T.IsDataSourceChanging) or
        read(T.IsTradeSkillReady) == false then return end
    local base = read(T.GetBaseProfessionInfo)
    if not base or not W.lines[base.professionID] or (base.skillLevel or 0) <= 0 then return end
    local line = base.professionID
    local ids = read(T.GetAllRecipeIDs)
    if not ids or #ids == 0 then ids = read(T.GetFilteredRecipeIDs) end
    if type(ids) ~= "table" then ids = {} end
    local cache = W.db.skills[line] or {}
    local seen, matched = {}, 0
    local function inspect(id)
        if seen[id] then return end
        seen[id] = true
        local r = W.recipes[id]
        if not r or r[1] ~= line then return end
        local info = read(T.GetRecipeInfo, id)
        if not info or (info.recipeID and info.recipeID ~= id) then return end
        if info.learned == true and not (info.isDummyRecipe or info.isGatheringRecipe or
            info.isSalvageRecipe or info.isRecraft) then
            cache[id] = true
            matched = matched + 1
        elseif info.learned == false then cache[id] = nil end
    end
    for _, id in ipairs(ids) do inspect(id) end
    -- Fill gaps left by search and category filters without changing the open book.
    for id, r in pairs(W.recipes) do if r[1] == line then inspect(id) end end
    W.db.skills[line] = cache
    if W.catalog then W.index(true) end
    W.skills[line] = {line = line, name = base.professionName or W.lines[line],
        icon = read(T.GetTradeSkillTexture, line), rank = base.skillLevel}
    if W.online and not W.canWork() then W.availability(false) end
    W.draw()
    return matched > 0
end

function W.scheduleScan()
    W.revision = (W.revision or 0) + 1
    local version = W.revision
    local function run(retry)
        if W.book and W.revision == version and not W.scan() and retry then
            C_Timer.After(0.85, function() run(false) end)
        end
    end
    C_Timer.After(0.35, function() run(true) end)
end

local function norm(s)
    return (lower(s):gsub("[%p%s]+", " "):match("^%s*(.-)%s*$"))
end
-- A small set of Forever recipes ships with IDs only. Retry just those
-- entries after the client's spell cache or profession book becomes ready.
local pendingNames = {}
function W.index(retry)
    local first = W.catalog == nil
    if not first and (not retry or not next(pendingNames)) then return end
    W.catalog = W.catalog or {}
    local before = #W.catalog
    local english = GetLocale():sub(1,2) == "en"
    local spell = C_Spell or {}
    if first then
        for line in pairs(W.lines) do
            W.lines[line] = read(T.GetTradeSkillDisplayName, line) or W.lines[line]
        end
    end
    for id, r in pairs(first and W.recipes or pendingNames) do
        local name = (not english or not r[2]) and read(spell.GetSpellName, id) or r[2]
        if not name or name == "" then
            local info = read(spell.GetSpellInfo,id)
            name = info and plain(info.name) or read(GetSpellInfo,id)
            if not name or name == "" then
                local recipe = read(T.GetRecipeInfo,id)
                if recipe and (not recipe.recipeID or recipe.recipeID == id) then
                    name = plain(recipe.name)
                end
            end
        end
        if type(name) == "string" and name ~= "" then
            pendingNames[id] = nil
            r.id, r.name, r.line = id, name, W.lines[r[1]]
            r.title, r.detail = name, r.line
            if r[1] == 333 then
                local slot, effect = name:match("^(.-) %- (.+)$")
                if effect then r.title, r.detail = effect, slot end
            end
            r.titleKey, r.altKey = norm(r.title), norm((r[2] or ""):match(" %- (.+)$") or r[2] or "")
            r.text = norm(name .. " " .. r.line .. " " .. (r[2] or "") .. " " .. id)
            W.catalog[#W.catalog+1] = r
        elseif first then
            pendingNames[id] = r
            read(spell.RequestLoadSpellData,id)
        end
    end
    if before == #W.catalog then return end
    if W.ui then W.ui.list = nil end
    table.sort(W.catalog, function(a,b)
        if a.titleKey == b.titleKey then return a.id < b.id end
        return a.titleKey < b.titleKey
    end)
    if first and next(pendingNames) and C_Timer and C_Timer.After then
        C_Timer.After(1.25, function()
            W.index(true)
            if W.visible then W.draw() end
        end)
    end
end
function W.recent(id)
    local list = W.db.recent
    for i = #list,1,-1 do if list[i] == id then table.remove(list,i) end end
    table.insert(list,1,id)
    list[7] = nil
end
function W.search(text)
    W.index()
    local q, list, seen = norm(text), {}, {}
    local function push(r)
        if r and r.id and not seen[r.id] then
            list[#list+1], seen[r.id] = r, true
        end
    end
    if q == "" then
        for _,id in ipairs(W.db.recent) do push(W.recipes[id]) end
        for _,id in ipairs({20034,13890,13898,17187,18445,16729}) do push(W.recipes[id]) end
        for _,r in ipairs(W.catalog) do push(r) end
        return list
    end
    local prefix, rest, tokens = {}, {}, {}
    for s in q:gmatch("%S+") do tokens[#tokens+1] = s end
    for _,r in ipairs(W.catalog) do
        if r.titleKey == q or r.altKey == q or tostring(r.id) == q then push(r)
        elseif r.titleKey:find(q,1,true) == 1 or r.altKey:find(q,1,true) == 1 then
            prefix[#prefix+1] = r
        else
            local ok = true
            for _,word in ipairs(tokens) do
                if not r.text:find(word,1,true) then ok = false break end
            end
            if ok then rest[#rest+1] = r end
        end
    end
    for _,r in ipairs(prefix) do push(r) end
    for _,r in ipairs(rest) do push(r) end
    return list
end
