local Client = dofile("tests/client.lua")
local recipe = 20034
local buyerName, crafterName = "Buyer Doe", "Guild Smith"
local publicName, activeName = "Public Smith", "Active Smith"

local function setup(client)
    client.env.GuildRoster = function() end
    client.env.C_GuildInfo = {GuildRoster = client.env.GuildRoster}
    client.env.GetNumGuildMembers = function()
        local online = 0
        for _, member in ipairs(client.roster) do
            if member.online then online = online + 1 end
        end
        return #client.roster, online, online
    end
    client.env.GetGuildRosterInfo = function(index)
        local member = client.roster[index]
        if member then
            return member.name, "Member", 1, 60, "Paladin", "Stormwind City", "", "", member.online, nil, nil, nil, nil, member.mobile
        end
    end
end

local function member(name, online)
    return {name = name, online = online}
end

local function makeClient(name, roster, knows)
    local client = Client.new(name, {
        guild = roster ~= nil, roster = roster or {}, setup = setup,
        recipes = knows and {[recipe] = true} or {},
    })
    client.env.WurkDB = {skills = knows and {[333] = {[recipe] = true}} or {}}
    return client:login()
end

local buyer = makeClient(buyerName, {
    member(buyerName, true), member(crafterName, true), member(activeName, true),
})
local guild = makeClient(crafterName, {
    member(crafterName, true), member(buyerName, true),
}, true)
local public = makeClient(publicName, nil, true)
local active = makeClient(activeName, {
    member(activeName, true), member(buyerName, true),
}, true)

local function packets(client, opcode, channel)
    local matches = {}
    for _, packet in ipairs(client:drain()) do
        if packet.text:match("^" .. opcode .. ":") and (not channel or packet.channel == channel) then
            matches[#matches + 1] = packet
        end
    end
    return matches
end

local function deliver(recipient, sender, via, text)
    recipient:receive({prefix = "WURK1", sender = sender, channel = via, text = text})
end

assert(guild.ns.knows(recipe) and not guild.ns.online, "guild crafter starts with availability off")
buyer.ns.open()
buyer.ns.find(recipe)
local sid = buyer.ns.query.sid
local find = packets(buyer, "Q", "GUILD")
assert(#find == 1 and find[1].text == "Q:" .. sid .. ":" .. recipe, "search broadcasts its query to guild")
local query = find[1]

for _, via in ipairs({"CHANNEL", "PARTY", "RAID", "WHISPER"}) do
    deliver(guild, buyerName, via, via == "WHISPER" and ("F:" .. sid .. ":" .. recipe) or query.text)
end
deliver(guild, buyerName, "GUILD", "Q:" .. sid .. ":13689")
deliver(guild, publicName, "CHANNEL", query.text)
assert(#packets(guild, "GK") == 0, "public queries and unknown recipes get no private match")

local key = guild.ns.key(buyerName)
guild.ns.setBlock(key, buyerName, true)
guild:receive(query)
assert(#packets(guild, "GK") == 0, "blocked guild buyer receives no reply")
guild.ns.setBlock(key, buyerName, false)

guild:receive(query)
local replies = packets(guild, "GK")
assert(#replies == 1, "verified guild buyer receives one availability-off reply")
local reply = replies[1]
assert(reply.channel == "WHISPER" and reply.target == buyerName, "guild reply is private to the buyer")
assert(reply.text == ("GK:%s:%d"):format(sid, recipe), "guild reply contains only search and recipe IDs")

deliver(buyer, publicName, "WHISPER", reply.text)
deliver(buyer, crafterName, "GUILD", reply.text)
deliver(buyer, crafterName, "WHISPER", "GK:" .. sid .. ":13689")
assert(#buyer.ns.results() == 0, "unsolicited, non-whisper, or mismatched guild replies are ignored")

local crafterKey = buyer.ns.key(crafterName)
buyer.ns.setBlock(crafterKey, crafterName, true)
buyer:receive(reply)
assert(#buyer.ns.results() == 0, "blocked guild crafter is hidden")
buyer.ns.setBlock(crafterKey, crafterName, false)
buyer:receive(reply)
buyer:receive(reply)
local rows = buyer.ns.results()
assert(#rows == 1, "duplicate guild replies share a row")
local ask = rows[1]
assert(ask.key == crafterKey and ask.guild and ask.guildOnly, "guild discovery marks an ask-only row")
assert(ask.place == nil and ask.fee == nil and ask.tag == nil, "ask row has no location, price, or booking tag")
assert(buyer.ns.current(ask), "ask row is current for the live search")

local whisper = buyer.ns.ui.choose.primary
local box = {text=""}
function box:SetAttribute(k,v) self[k]=v end
function box:SetText(v) self.text=v end
function box:GetText() return self.text end
buyer.env.ChatFrame_OpenChat = function() buyer.activeBox=box end
buyer.env.ChatEdit_GetActiveWindow = function() return buyer.activeBox end
assert(whisper.text:GetText():match("^Whisper"), "action identifies the whisper")
assert(whisper and whisper:IsEnabled(), "the ask row offers a Whisper action")
buyer:drain()
whisper:Click()
assert(box.chatType=="WHISPER" and box.tellTarget==crafterName and box.text:find("Crusader"), "draft targets the full crafter name and recipe")
assert(not buyer.ns.order and #packets(buyer, "B") == 0, "the Whisper button does not book")
box.text="Unsaved draft"
whisper:Click()
assert(box.text=="Unsaved draft", "existing chat draft is preserved")
buyer.activeBox=nil
local modern = {text=""}
function modern:GetText() return self.text end
function modern:SetText(text) self.text=text end
function modern:SetChatType(kind) self.kind=kind end
function modern:SetTellTarget(target) self.target=target end
buyer.env.ChatFrameUtil = {
    OpenChat=function() buyer.activeBox=modern end,
    GetActiveWindow=function() return buyer.activeBox end,
}
whisper:Click()
assert(modern.kind=="WHISPER" and modern.target==crafterName and modern.text:find("Crusader"), "modern whisper draft")
buyer.ns.request(ask)
assert(not buyer.ns.order and #packets(buyer, "B") == 0, "direct booking rejects an ask row")
deliver(guild, buyerName, "WHISPER", "B:" .. sid .. ":123:" .. recipe .. ":0")
assert(not guild.ns.order, "ask replies never authorize a booking")

public.ns.availability(true)
public:drain()
deliver(public, buyerName, "CHANNEL", query.text)
local publicOffers = packets(public, "O", "WHISPER")
assert(#publicOffers == 1, "available public crafter sends a regular offer")
buyer:receive(publicOffers[1])
rows = buyer.ns.results()
assert(#rows == 2 and rows[1].key == crafterKey and not rows[2].guild, "guild ask precedes a regular public offer")

active.map = 1454
active.ns.feeChanged(700)
active.ns.availability(true)
active:drain()
active:receive(query)
local activeOffers = packets(active, "O", "WHISPER")
assert(#activeOffers == 1, "available guild crafter sends a regular offer")
buyer:receive(activeOffers[1])
rows = buyer.ns.results()
assert(#rows == 3 and rows[3].key == buyer.ns.key(publicName), "both kinds of guild row precede the closer public offer")
local activeRow
for _, row in ipairs(rows) do
    if row.key == buyer.ns.key(activeName) then activeRow = row end
end
assert(activeRow and activeRow.guild and not activeRow.guildOnly and activeRow.place and activeRow.fee == 700 and activeRow.tag,
    "regular guild offers retain their booking details")

local ui = buyer.ns.ui
assert(ui.choose.selected==activeRow and ui.choose.rows[1].guild:IsShown(), "new guild offers take priority")
ui.choose.rows[3]:Click()
buyer:receive(reply)
assert(ui.choose.selected.key==buyer.ns.key(publicName), "manual selection survives new replies")
ui.choose.rows[2]:Click()
assert(ui.destination==nil and ui.choose.rows[2].price:GetText()=="", "no map destination or price for a whisper")
buyer.roster[2].mobile = true
buyer:event("GUILD_ROSTER_UPDATE")
buyer:receive(reply)
assert(#buyer.ns.results()==2, "mobile-only members do not appear")
buyer.roster[2].mobile = false
buyer:event("GUILD_ROSTER_UPDATE")
buyer:receive(reply)
assert(#buyer.ns.results()==3, "in-game guildmate can reappear")
buyer.roster[2].online = false
buyer:event("GUILD_ROSTER_UPDATE")
rows = buyer.ns.results()
assert(#rows == 2 and not buyer.ns.current(ask), "roster logout removes the ask row")
buyer:receive(reply)
assert(#buyer.ns.results() == 2, "an offline guild crafter cannot re-add an ask row")

active.ns.availability(false)
for _,message in ipairs(active:drain()) do
    if message.channel=="GUILD" and message.text=="X" then buyer:receive(message) end
end
active:step(1)
active:receive(query)
local changed=packets(active,"GK","WHISPER")
assert(#changed==1,"switching off still answers guild searches")
buyer:receive(changed[1])
rows=buyer.ns.results()
assert(#rows==2 and rows[1].guildOnly and rows[1].fee==nil, "withdrawn quote becomes a whisper without duplicates")

buyer.roster[2].online = true
buyer:event("GUILD_ROSTER_UPDATE")
buyer.ns.find(recipe)
assert(buyer.ns.query.sid ~= sid, "restarting a search gets a fresh ID")
buyer:receive(reply)
assert(#buyer.ns.results() == 0, "previous searches cannot repopulate current results")
deliver(buyer, crafterName, "WHISPER", ("GK:%s:%d"):format(buyer.ns.query.sid, recipe))
assert(#buyer.ns.results() == 1, "fresh guild reply is accepted after roster login")
buyer:step(27)
assert(#buyer.ns.results() == 0, "guild ask expires without another reply")

local query2 = "Q:" .. buyer.ns.query.sid .. ":" .. recipe
public:step(27)
deliver(public,buyerName,"CHANNEL",query2)
buyer:receive(assert(packets(public,"O","WHISPER")[1]))
assert(ui.choose.selected and not ui.choose.selected.guild, "public result works on its own")
guild:step(27)
deliver(guild,buyerName,"GUILD",query2)
buyer:receive(assert(packets(guild,"GK","WHISPER")[1]))
assert(ui.choose.selected.guildOnly, "late guild response takes priority over a public default")
buyer.guild=false
buyer:event("PLAYER_GUILD_UPDATE","player")
assert(#buyer.ns.results()==1 and not buyer.ns.results()[1].guild, "leaving guild clears guild-only results")
buyer.ns.request(buyer.ns.results()[1])
assert(buyer.ns.order and #packets(buyer,"B","WHISPER")==1, "public booking is still available")
print("guild discovery smoke tests passed")
