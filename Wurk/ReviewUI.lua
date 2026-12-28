local _, W = ...

function W.buildReviewViews(f,h)
    local ui=W.ui
    local button,label,tex,bar=h.button,h.label,h.tex,h.bar
    local ink,dim,red,green=h.ink,h.dim,h.red,h.green
    local history,editor,profile=h.page(f),h.page(f),h.page(f)
    ui.history,ui.editor,ui.profile=history,editor,profile
    local function day(t)
        return t and date("%d %b",t) or ""
    end
    local function paged(p,rows)
        p.offset=0
        p:EnableMouseWheel(true)
        p:SetScript("OnMouseWheel",function(_,d)
            p.offset=h.scroll(p.offset,d,p.total or 0,rows)
            W.draw()
        end)
    end
    local function back(p,fn)
        p.back=button(p,12,5,39,50,fn)
        tex(p.back,"Back",7,13,24,24,red)
    end
    local function link(p,x,y,w,text,fn)
        local b=button(p,x,y,w,40,fn)
        b.text=label(b,0,0,w,40,14,red,text,"CENTER")
        return b
    end
    local function confirmBlock(b,r)
        if not r then return end
        local blocked=W.blocked(r.key)
        if not blocked and (not b.untilAt or b.untilAt<GetTime()) then
            b.untilAt=GetTime()+4
            W.draw()
            return
        end
        b.untilAt=nil
        ui.reviewPage=nil
        W.setBlock(r.key,r.name,not blocked)
        W.showHistory(not blocked)
        W.message(blocked and "Unblocked" or "Blocked in Worc")
    end
    local function blockText(b,r)
        if W.blocked(r.key) then return "Unblock" end
        if b.untilAt and b.untilAt>=GetTime() then
            return W.order and W.order.key==r.key and "End & block?" or "Confirm block"
        end
        return "Block"
    end
    local function editReview(r)
        ui.reviewPage=editor
        editor.entry=r
        editor.mark=not r.pending and r.mark or nil
        editor.share=not r.pending and W.isShared(r) or false
        editor.block.untilAt=nil
    end
    function W.showHistory(blocks)
        ui.reviewPage=history
        history.blocks,history.offset=blocks,0
        W.draw()
    end
    function W.showProfile(o)
        if not o or W.blocked(o.key) or (o~=W.order and not W.current(o)) then return end
        ui.subject=o
        profile.offset,profile.block.untilAt=0,nil
        ui.reviewPage=profile
        W.draw()
    end
    function W.beginOrderUI()
        ui.reviewPage,ui.subject=nil,nil
        ui.notice:Hide()
    end
    function W.finishOrderUI(o)
        ui.reviewPage,ui.subject=nil,nil
        ui.notice:Hide()
        if o.review and not W.blocked(o.key) then editReview(o.review) end
    end
    -- History doubles as an inbox. A pending review survives a UI reload.
    history.title=label(history,24,12,191,35,21,ink)
    history.toggle=link(history,226,11,110,"Blocked",function() W.showHistory(not history.blocks) end)
    history.note=label(history,24,49,312,24,13,dim)
    bar(history,24,80,312,1,h.rule)
    history.empty=label(history,24,162,312,29,16,ink,"","CENTER")
    history.hint=label(history,24,193,312,28,13,dim,"","CENTER")
    history.rows={}
    paged(history,5)
    for i=1,5 do
        local b=button(history,21,83+(i-1)*52,318,52,function(self)
            local r=self.entry
            if not r or self.down~=r.key then return end
            if history.blocks then
                W.setBlock(r.key,r.name,false)
                W.message("Unblocked")
            elseif W.order and W.order.review==r then
                ui.reviewPage,ui.showWork=nil,false
                W.draw()
            else
                editReview(r)
                W.draw()
            end
        end)
        b:HookScript("OnMouseDown",function(self) self.down=self.entry and self.entry.key end)
        h.hover(b)
        b.icon=tex(b,nil,3,10,32,32)
        b.name=label(b,46,3,173,23,15,ink)
        b.detail=label(b,46,25,261,21,12,dim)
        b.state=label(b,217,3,96,23,12,red,"","RIGHT")
        history.rows[i]=b
    end
    history.pager=link(history,80,338,200,"",function()
        history.offset=history.offset+5
        if history.offset>=history.total then history.offset=0 end
        W.draw()
    end)
    local function drawHistory()
        local p=history
        local list=W.history(p.blocks)
        p.total=#list
        if p.offset>=#list then p.offset=0 end
        p.title:SetText(p.blocks and "Blocked players" or "Your reviews")
        p.toggle.text:SetText(p.blocks and "Reviews" or "Blocked")
        p.note:SetText(p.blocks and "Hidden from your Worc listings and requests." or "Your trade history on this character")
        p.empty:SetText(#list==0 and (p.blocks and "No blocked players" or "No trades yet") or "")
        p.hint:SetText(#list==0 and not p.blocks and "Review a player after a trade in Worc." or "")
        p.pager:SetShown(#list>5)
        p.pager.text:SetText((p.offset+1).."-"..math.min(p.offset+5,#list).." of "..#list.."    >")
        for i,b in ipairs(p.rows) do
            local r=list[i+p.offset]
            b.entry=r
            b:SetShown(r~=nil)
            if r then
                b.name:SetText(r.name)
                if p.blocks then
                    b.icon:SetTexture("Interface\\AddOns\\Wurk\\Media\\Close")
                    b.icon:SetTexCoord(0,1,0,1)
                    h.tint(b.icon,dim)
                    b.detail:SetText("Blocked in Worc")
                    b.state:SetText("Unblock")
                else
                    local recipe=W.recipes[r.recipe]
                    h.tint(b.icon,{1,1,1})
                    if recipe then h.icon(b.icon,recipe) end
                    b.detail:SetText(W.roleLabel(r.role).."  /  "..(recipe and recipe.title or r.recipe).."  /  "..day(r.last))
                    b.state:SetText((W.order and W.order.review==r) and "In progress" or r.pending and "Review" or
                        W.isShared(r) and "Shared" or "Private")
                end
            end
        end
    end

    -- Explicit choice every time. The first handoff may only be materials.
    back(editor,function() W.showHistory(false) end)
    editor.title=label(editor,56,6,171,29,18,ink)
    editor.sub=label(editor,56,35,280,22,12,dim)
    editor.block=link(editor,228,2,111,"Block",function(b) confirmBlock(b,editor.entry) end)
    bar(editor,24,63,312,1,h.rule)
    editor.question=label(editor,24,69,312,27,15,ink)
    editor.choices={}
    for i=1,3 do
        local b=button(editor,21,98+(i-1)*37,318,37,function(self)
            editor.mark=self.mark
            W.draw()
        end)
        b.mark=i
        b.bg=tex(b,"Choice",0,0,318,37,{1,.894,.847},"BACKGROUND")
        b.text=label(b,12,0,260,37,15,ink)
        b.radio=tex(b,"Radio",286,9,18,18,dim)
        b.tick=tex(b,"Selected",286,9,18,18,{1,1,1},"OVERLAY")
        h.hover(b)
        editor.choices[i]=b
    end
    editor.toggle=button(editor,24,213,312,38,function()
        editor.share=not editor.share
        W.draw()
    end)
    label(editor.toggle,0,0,259,38,14,ink,"Share my name and review")
    editor.switch=tex(editor.toggle,"Switch",264,5,48,28,h.field)
    editor.knob=tex(editor.toggle,"Circle",267,7,24,24,{1,1,1},"OVERLAY")
    editor.note=label(editor,24,248,312,21,12,dim)
    editor.save=h.primary(editor,275,function()
        if not W.saveReview(editor.entry,editor.mark,editor.share) then return end
        local shared=W.isShared(editor.entry)
        W.showHistory(false)
        W.message(shared and "Saved for sharing" or "Saved privately")
        W.react("saved")
    end)
    editor.skip=link(editor,76,326,208,"Later",function()
        ui.reviewPage=nil
        W.draw()
    end)
    local function drawEditor()
        local p=editor
        local r=p.entry
        local recipe=W.recipes[r.recipe]
        p.title:SetText(r.name)
        p.sub:SetText(day(r.last).."  /  "..W.price(r.fee).."  /  "..(recipe and recipe.title or r.recipe))
        p.block.text:SetText(blockText(p.block,r))
        p.question:SetText(r.role=="C" and "How did the crafter do?" or "How did the client do?")
        for i,b in ipairs(p.choices) do
            local chosen=p.mark==i
            b.bg:SetShown(chosen)
            b.tick:SetShown(chosen)
            b.radio:SetTexture("Interface\\AddOns\\Wurk\\Media\\"..(chosen and "Circle" or "Radio"))
            h.tint(b.radio,chosen and red or dim)
            b.text:SetText(W.markLabel(r.role,i))
        end
        local canShare=W.canShare(r)
        if not canShare then p.share=false end
        p.toggle:SetEnabled(canShare)
        p.toggle:SetAlpha(canShare and 1 or .5)
        h.tint(p.switch,p.share and green or h.field)
        p.knob:ClearAllPoints()
        p.knob:SetPoint("TOPLEFT",p.toggle,"TOPLEFT",p.share and 285 or 267,-7)
        p.note:SetText(not canShare and "Private only after 90 days." or
            p.share and "Worc players can see it for 90 days from trade." or
            r.public and "Earlier copies may remain for up to 90 days." or "Only visible to you on this character.")
        p.save.text:SetText(p.share and "Save & share" or "Save privately")
        p.save:SetEnabled(p.mark~=nil)
        p.save:SetAlpha(p.mark and 1 or .5)
        p.skip.text:SetText(r.pending and "Later" or "Cancel")
    end

    -- Ratings are opinions. Never infer safety from a positive or empty score.
    back(profile,function() ui.reviewPage=nil W.draw() end)
    profile.title=label(profile,56,6,171,29,18,ink)
    profile.role=label(profile,56,35,277,22,13,dim)
    profile.block=link(profile,228,2,111,"Block",function(b) confirmBlock(b,ui.subject) end)
    bar(profile,24,63,312,1,h.rule)
    profile.summary=label(profile,24,70,312,28,16,ink)
    profile.note=label(profile,24,99,312,22,12,dim,"Reviews are unverified and may be incomplete.")
    profile.rows={}
    paged(profile,4)
    for i=1,4 do
        local row=button(profile,24,125+(i-1)*39,312,39,function() end)
        row.name=label(row,0,0,150,22,14,ink)
        row.date=label(row,0,20,150,17,11,dim)
        row.reason=label(row,151,0,161,37,13,dim,"","RIGHT")
        bar(row,0,38,312,1,h.rule)
        profile.rows[i]=row
    end
    profile.hint=label(profile,24,154,312,58,14,dim,"","CENTER")
    profile.more=link(profile,82,278,196,"",function()
        profile.offset=profile.offset+4
        if profile.offset>=profile.total then profile.offset=0 end
        W.draw()
    end)
    profile.done=h.primary(profile,317,function()
        local o=ui.subject
        if o==W.order or W.current(o) then
            W.acknowledge(o)
        else
            -- A fresh reply may have renewed the same offer during reading.
            for _,v in ipairs(W.results()) do
                if o.key==v.key and o.fee==v.fee and o.sid==v.sid and o.tag==v.tag then W.acknowledge(v) end
            end
        end
        ui.reviewPage=nil
        W.draw()
    end)
    local function drawProfile()
        local p,o=profile,ui.subject
        local role=W.roleOf(o)
        local good,bad,rows=W.feedback(o.key,role,true)
        p.title:SetText(o.name)
        p.role:SetText(W.roleLabel(role).." reviews")
        p.block.text:SetText(blockText(p.block,o))
        p.summary:SetText(#rows==0 and "No reviews available" or good.." as agreed   /   "..bad..(bad==1 and " issue" or " issues"))
        p.total=#rows
        if p.offset>=#rows then p.offset=0 end
        for i,b in ipairs(p.rows) do
            local r=rows[i+p.offset]
            b:SetShown(r~=nil)
            if r then
                b.name:SetText(r.name)
                b.date:SetText(day(r.at))
                b.reason:SetText(W.markLabel(role,r.mark))
                h.color(b.reason,r.mark==1 and green or red)
            end
        end
        p.hint:SetText(#rows==0 and "Confirm the fee and materials\nbefore trading." or "")
        p.hint:SetWordWrap(true)
        p.more:SetShown(#rows>4)
        p.more.text:SetText((p.offset+1).."-"..math.min(p.offset+4,#rows).." of "..#rows.."    >")
        p.done.text:SetText(W.flagged(o) and "I understand the risk" or "Back")
    end
    function W.drawReviews()
        local active=ui.reviewPage
        history:SetShown(active==history)
        editor:SetShown(active==editor)
        profile:SetShown(active==profile)
        ui.unrated:SetShown(W.unrated())
        if active==history then drawHistory()
        elseif active==editor then drawEditor()
        elseif active==profile then drawProfile() end
    end
end
