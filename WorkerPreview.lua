local _, addon = ...

local workers = {
    Horde = {
        name = "Lazy Peon", creatureID = 10556, voiceFile = 558147,
        dreamArt = "SleepingHorde",
    },
    Alliance = {
        name = "Northshire Peasant", creatureID = 11260, voiceFile = 558127,
        dreamArt = "SleepingAlliance",
    },
}
local standAnimation = 0
local punchAnimation = 16 -- AttackUnarmed
local punchDuration = 0.9

function addon.createWorkerPreview(parent, onWorkerChanged)
    local model = CreateFrame("PlayerModel", nil, parent)
    model:SetPoint("TOPRIGHT", -18, -105)
    model:SetSize(185, 160)
    model:SetKeepModelOnHide(true)
    model:EnableMouse(false)

    local click = CreateFrame("Button", nil, parent)
    click:SetAllPoints(model)
    click:SetFrameLevel(model:GetFrameLevel() + 1)
    click:RegisterForClicks("LeftButtonUp")

    local name = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    name:SetPoint("TOP", model, "BOTTOM", 0, -3)

    local worker, punchTimer
    local function resetPunch()
        if punchTimer then
            punchTimer:Cancel()
            punchTimer = nil
            model:SetAnimation(standAnimation)
        end
    end

    local function refresh()
        local faction = UnitFactionGroup("player")
        if not workers[faction] then
            resetPunch()
            model:ClearModel()
            worker = nil
            onWorkerChanged(nil)
            name:SetText("Worker unavailable")
            return
        end
        local nextWorker = workers[faction]
        if worker == nextWorker then return end
        resetPunch()
        worker = nextWorker
        onWorkerChanged(worker)
        model:SetCreature(worker.creatureID)
        name:SetText(worker.name)
    end

    click:SetScript("OnClick", function()
        if not worker or punchTimer then return end
        if model:HasAnimation(punchAnimation) then
            model:SetAnimation(punchAnimation)
        end
        PlaySoundFile(worker.voiceFile, "SFX")
        punchTimer = C_Timer.NewTimer(punchDuration, function()
            punchTimer = nil
            model:SetAnimation(standAnimation)
        end)
    end)
    parent:HookScript("OnShow", refresh)
    parent:HookScript("OnHide", resetPunch)
end
