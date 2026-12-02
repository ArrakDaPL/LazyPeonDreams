local _, addon = ...
local progression = addon.progression
local config = addon.config

local panel = CreateFrame("Frame", "LazyPeonDreamsPanel", UIParent, "BackdropTemplate")
panel:SetSize(510, 495)
panel:SetPoint("CENTER")
panel:SetFrameStrata("DIALOG")
panel:EnableMouse(true)
panel:SetMovable(true)
panel:SetClampedToScreen(true)
panel:RegisterForDrag("LeftButton")
panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
panel:SetScript("OnHide", function(self) self:StopMovingOrSizing() end)
panel:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 14,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
panel:SetBackdropColor(0.06, 0.06, 0.06, 0.97)
panel:Hide()

local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", -3, -3)
close:SetScript("OnClick", function() panel:Hide() end)

local function label(parent, template, x, y)
    local text = parent:CreateFontString(nil, "OVERLAY", template)
    text:SetPoint("TOPLEFT", x, -y)
    return text
end

label(panel, "GameFontNormalLarge", 18, 16):SetText("Lazy Peon Dreams")
local powerText = label(panel, "GameFontHighlightLarge", 18, 44)
local pages = {}
local selected = config.tracks[1]
for index, definition in ipairs(config.tracks) do
    local tab = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    tab:SetSize(116, 24)
    tab:SetPoint("TOPLEFT", 18 + (index - 1) * 119, -72)
    tab:SetText(definition.name)

    local page = CreateFrame("Frame", nil, panel)
    page:SetPoint("TOPLEFT", 18, -110)
    page:SetSize(275, 155)
    page:Hide()

    local bar = CreateFrame("StatusBar", nil, page)
    bar:SetPoint("TOPLEFT", 0, -20)
    bar:SetSize(260, 12)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(0.30, 0.62, 0.32)
    local background = bar:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.2, 0.2, 0.2, 1)
    local entry = {
        tab = tab,
        frame = page,
        title = label(page, "GameFontNormal", 0, 0),
        bar = bar,
        growth = label(page, "GameFontHighlight", 0, 42),
        total = label(page, "GameFontHighlight", 0, 85),
        stats = {},
    }
    pages[definition.id] = entry
    label(page, "GameFontNormal", 0, 65):SetText("Activity time")
    for row, stat in ipairs(definition.stats) do
        entry.stats[stat.id] = label(page, "GameFontHighlightSmall", 0, 85 + row * 18)
    end
    tab:SetScript("OnClick", function()
        pages[selected.id].frame:Hide()
        pages[selected.id].tab:UnlockHighlight()
        selected = definition
        entry.frame:Show()
        tab:LockHighlight()
        addon.refreshPanel(LazyPeonDreamsDB)
    end)
end
pages[selected.id].frame:Show()
pages[selected.id].tab:LockHighlight()

local lastText = label(panel, "GameFontHighlight", 18, 277)
local nextText = label(panel, "GameFontHighlight", 18, 298)
local dreamArt = panel:CreateTexture(nil, "ARTWORK")
dreamArt:SetSize(486, 162)
dreamArt:SetPoint("BOTTOM", panel, "BOTTOM", 0, 12)
-- The 3:1 artwork occupies the first 768 pixels of a 1024-wide WoW texture.
dreamArt:SetTexCoord(0, 0.75, 0, 1)
dreamArt:Hide()
addon.createWorkerPreview(panel, function(worker)
    if not worker then
        dreamArt:Hide()
        return
    end
    dreamArt:SetTexture("Interface\\AddOns\\LazyPeonDreams\\Media\\" .. worker.dreamArt .. ".tga")
    dreamArt:Show()
end)
local formatNumber = addon.formatNumber
local formatDuration = addon.formatDuration

function addon.refreshPanel(state)
    if not panel:IsShown() or not state then return end
    powerText:SetFormattedText("Power  %s", formatNumber(progression.power(state), "%.4f"))
    local track = state.tracks[selected.id]
    local page = pages[selected.id]
    local cost = progression.levelCost(track.level)
    page.title:SetFormattedText("Level %s  |  %s / %s XP",
        formatNumber(track.level, "%.0f"), formatNumber(track.xp, "%.2f"), formatNumber(cost, "%.2f"))
    page.bar:SetMinMaxValues(0, cost)
    page.bar:SetValue(track.xp)
    page.growth:SetFormattedText("Multiplier  %sx   (+%s / sec)",
        formatNumber(track.multiplier, "%.5f"), formatNumber(progression.growthRate(track.level), "%.5f"))
    page.total:SetFormattedText("Time credited for XP  %s", formatDuration(track.activitySeconds))
    for _, stat in ipairs(selected.stats) do
        page.stats[stat.id]:SetFormattedText("%s  %s", stat.name, formatDuration(state.stats[stat.id]))
    end
    local last, nextMilestone
    for _, milestone in ipairs(config.milestones) do
        if state.cleared[milestone.id] then
            last = milestone
        elseif not nextMilestone then
            nextMilestone = milestone
        end
    end
    lastText:SetFormattedText("Last victory: %s", last and last.name or "None")
    if nextMilestone then
        nextText:SetFormattedText("Next: %s at %s Power", nextMilestone.name,
            formatNumber(nextMilestone.threshold, "%.0f"))
    else
        nextText:SetText("All current dreams cleared.")
    end
end

SLASH_LAZYPEONDREAMS1 = "/lpd"
SlashCmdList.LAZYPEONDREAMS = function()
    if panel:IsShown() then
        panel:Hide()
    elseif LazyPeonDreamsDB then
        panel:Show()
        addon.refreshPanel(LazyPeonDreamsDB)
    end
end
