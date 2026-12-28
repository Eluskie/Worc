local c=dofile("tests/client.lua").new("Test Mage"):login()
c.env.SlashCmdList.WURK("")
local ui=c.ns.ui
assert(ui.find:IsVisible() and ui.findTab.active:IsVisible())
assert(ui.rows[1].detail.font[2]==13 and ui.findTab.text.font[2]==13)
for _,tab in ipairs({ui.workTab,ui.reviewsTab,ui.findTab}) do
    tab:Click()
    for _,other in ipairs({ui.findTab,ui.workTab,ui.reviewsTab}) do
        assert(other.active:IsVisible()==(other==tab))
    end
end
