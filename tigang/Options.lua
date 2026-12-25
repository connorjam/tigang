-- 提肛 / Tigang — 游戏内设置面板
-- 面板完全用原生 Frame 搭建，不依赖 Ace3 等第三方库。

local ADDON_NAME, ns = ...

local frame
local intervalEdit
local messageEdit
local previewText
local channelButton
local targetLabel
local targetEdit
local statusText
local countdownText
local statsText
local toggleButton

local BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true,
    tileSize = 16,
    edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local function ApplyBackdrop(target, alpha)
    target:SetBackdrop(BACKDROP)
    target:SetBackdropColor(0.025, 0.03, 0.045, alpha or 0.96)
    target:SetBackdropBorderColor(0.55, 0.42, 0.20, 0.95)
end

local function CreateLabel(parent, text, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    label:SetText(text)
    return label
end

local function CreateButton(parent, text, width)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 30)
    button:SetText(text)
    return button
end

local function CreateEditBox(parent, width)
    local edit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    edit:SetSize(width, 30)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(255)
    edit:SetTextInsets(8, 8, 0, 0)
    edit:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    return edit
end

local function UpdateStatus()
    if not frame or not ns.db then
        return
    end

    local db = ns.db

    if db.enabled then
        statusText:SetText("● 已开启")
        statusText:SetTextColor(0.20, 1.00, 0.55)
    else
        statusText:SetText("● 已暂停")
        statusText:SetTextColor(1.00, 0.40, 0.35)
    end

    if ns.IsPending() then
        countdownText:SetText("|cffffcc66等待补发（聊天锁定）|r")
    elseif db.enabled then
        local available = ns.CanUseChannel()
        local remaining = ns.GetRemaining()
        if not available then
            countdownText:SetText("|cffff7f50当前频道不可用|r")
        elseif remaining then
            countdownText:SetText("下次提醒 " .. ns.FormatClock(remaining))
        else
            countdownText:SetText("正在安排下次提醒")
        end
    else
        countdownText:SetText("|cff888888提醒已暂停|r")
    end

    local sessionSent, totalSent = ns.GetStats()
    local stats = string.format("本次登录 %d 次 · 累计 %d 次", sessionSent, totalSent)
    if ns.IsChatLocked() then
        stats = stats .. " · |cffff7f50聊天锁定|r"
    end
    statsText:SetText(stats)
end

local function UpdateEditText(edit, text)
    if edit and not edit:HasFocus() then
        edit:SetText(text)
    end
end

function ns.RefreshOptions()
    if not frame or not ns.db then
        return
    end

    UpdateEditText(intervalEdit, ns.GetIntervalMinutesText())
    UpdateEditText(messageEdit, ns.db.message)
    previewText:SetText("|cff888888预览：|r" .. ns.FormatMessage())

    channelButton:SetText(ns.GetChannelLabel())

    local field, value = ns.GetTargetField()
    if field then
        targetLabel:SetText(field .. "：")
        targetLabel:Show()
        if not targetEdit:HasFocus() then
            targetEdit:SetText(value)
        end
        targetEdit:Show()
    else
        targetLabel:Hide()
        targetEdit:Hide()
    end

    toggleButton:SetText(ns.db.enabled and "暂停提醒" or "开启提醒")
    UpdateStatus()
end

function ns.ApplyPosition()
    if not frame or not ns.db then
        return
    end

    local validPoints = {
        TOPLEFT = true, TOP = true, TOPRIGHT = true,
        LEFT = true, CENTER = true, RIGHT = true,
        BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
    }
    local point = ns.db.posPoint
    if not validPoints[point] then
        point = "CENTER"
    end

    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, point, ns.db.posX or 0, ns.db.posY or 0)
end

local function ApplyInterval()
    local seconds, err = ns.SetIntervalMinutes(intervalEdit:GetText(), true)
    if not seconds then
        ns.PrintError(err)
        intervalEdit:SetText(ns.GetIntervalMinutesText())
    else
        ns.RefreshOptions()
    end
end

local function ApplyMessage()
    local text, err = ns.SetMessage(messageEdit:GetText(), true)
    if not text then
        ns.PrintError(err)
        messageEdit:SetText(ns.db.message)
    else
        ns.RefreshOptions()
    end
end

local function ApplyTarget()
    local field = ns.GetTargetField()
    if not field then
        return
    end

    local text, err = ns.SetTarget(targetEdit:GetText(), true)
    if text == nil then
        ns.PrintError(err)
    else
        ns.RefreshOptions()
    end
end

local function CreateOptionsFrame()
    if frame or not ns.db then
        return
    end

    frame = CreateFrame("Frame", "TigangOptionsFrame", UIParent, "BackdropTemplate")
    frame:SetSize(540, 470)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    ApplyBackdrop(frame, 0.97)
    ns.ApplyPosition()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "TigangOptionsFrame")
    end

    frame:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint(1)
        if point then
            ns.SetPosition(point, x, y)
        end
    end)

    local closeButton = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    closeButton:SetPoint("TOPRIGHT", -4, -4)

    local title = CreateLabel(frame, "提肛", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 24, -18)
    title:SetTextColor(1.00, 0.82, 0.35)

    local subtitle = CreateLabel(frame, "Tigang · 定时提肛提醒 · " .. ns.GetClientSummary(), "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", 25, -43)
    subtitle:SetTextColor(0.65, 0.65, 0.65)

    local statusPanel = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    statusPanel:SetPoint("TOPLEFT", 22, -66)
    statusPanel:SetPoint("TOPRIGHT", -22, -66)
    statusPanel:SetHeight(62)
    ApplyBackdrop(statusPanel, 0.35)
    statusPanel:SetBackdropBorderColor(0.55, 0.42, 0.20, 0.35)

    statusText = CreateLabel(statusPanel, "● 已开启", "GameFontNormal")
    statusText:SetPoint("TOPLEFT", 16, -13)
    statusText:SetTextColor(0.20, 1.00, 0.55)

    countdownText = CreateLabel(statusPanel, "下次提醒 30:00", "GameFontHighlightSmall")
    countdownText:SetPoint("TOPRIGHT", -16, -16)
    countdownText:SetTextColor(0.92, 0.85, 0.65)

    statsText = CreateLabel(statusPanel, "本次登录 0 次 · 累计 0 次", "GameFontHighlightSmall")
    statsText:SetPoint("BOTTOMLEFT", 16, 12)
    statsText:SetTextColor(0.62, 0.62, 0.62)

    local intervalTitle = CreateLabel(frame, "提醒间隔", "GameFontNormal")
    intervalTitle:SetPoint("TOPLEFT", 24, -144)
    intervalTitle:SetTextColor(1.00, 0.82, 0.35)

    local intervalRow = CreateFrame("Frame", nil, frame)
    intervalRow:SetPoint("TOPLEFT", 24, -164)
    intervalRow:SetSize(260, 30)

    local minusButton = CreateButton(intervalRow, "-", 30)
    minusButton:SetPoint("LEFT", 0, 0)
    minusButton:SetScript("OnClick", function()
        local current = ns.GetIntervalMinutes()
        local step = current >= 10 and 1 or 0.5
        local seconds, err = ns.SetIntervalMinutes(math.max(0.1, current - step), true)
        if not seconds then
            ns.PrintError(err)
        end
        ns.RefreshOptions()
    end)

    intervalEdit = CreateEditBox(intervalRow, 84)
    intervalEdit:SetPoint("LEFT", minusButton, "RIGHT", 6, 0)
    intervalEdit:SetScript("OnEnterPressed", function(self)
        ApplyInterval()
        self:ClearFocus()
    end)
    intervalEdit:SetScript("OnEditFocusLost", function()
        ApplyInterval()
    end)

    local minutesLabel = CreateLabel(intervalRow, "分钟", "GameFontHighlightSmall")
    minutesLabel:SetPoint("LEFT", intervalEdit, "RIGHT", 6, 0)
    minutesLabel:SetTextColor(0.80, 0.80, 0.80)

    local plusButton = CreateButton(intervalRow, "+", 30)
    plusButton:SetPoint("LEFT", minutesLabel, "RIGHT", 8, 0)
    plusButton:SetScript("OnClick", function()
        local current = ns.GetIntervalMinutes()
        local step = current >= 10 and 1 or 0.5
        local seconds, err = ns.SetIntervalMinutes(math.min(1440, current + step), true)
        if not seconds then
            ns.PrintError(err)
        end
        ns.RefreshOptions()
    end)

    local intervalHint = CreateLabel(frame, "默认 30 分钟；范围 0.1–1440 分钟。", "GameFontHighlightSmall")
    intervalHint:SetPoint("TOPLEFT", 24, -199)
    intervalHint:SetTextColor(0.62, 0.62, 0.62)

    local messageTitle = CreateLabel(frame, "提醒内容", "GameFontNormal")
    messageTitle:SetPoint("TOPLEFT", 24, -222)
    messageTitle:SetTextColor(1.00, 0.82, 0.35)

    messageEdit = CreateEditBox(frame, 496)
    messageEdit:SetPoint("TOPLEFT", 24, -242)
    messageEdit:SetScript("OnEnterPressed", function(self)
        ApplyMessage()
        self:ClearFocus()
    end)
    messageEdit:SetScript("OnEditFocusLost", function()
        ApplyMessage()
    end)

    local messageHint = CreateLabel(frame, "支持占位符：{minutes}、{seconds}、{interval}。", "GameFontHighlightSmall")
    messageHint:SetPoint("TOPLEFT", 24, -276)
    messageHint:SetTextColor(0.62, 0.62, 0.62)

    previewText = CreateLabel(frame, "预览：", "GameFontHighlightSmall")
    previewText:SetPoint("TOPLEFT", 24, -293)
    previewText:SetPoint("TOPRIGHT", -24, -293)
    previewText:SetJustifyH("LEFT")
    previewText:SetWordWrap(true)
    previewText:SetTextColor(0.85, 0.85, 0.85)

    local channelTitle = CreateLabel(frame, "发送频道", "GameFontNormal")
    channelTitle:SetPoint("TOPLEFT", 24, -320)
    channelTitle:SetTextColor(1.00, 0.82, 0.35)

    local channelRow = CreateFrame("Frame", nil, frame)
    channelRow:SetPoint("TOPLEFT", 24, -340)
    channelRow:SetSize(496, 30)

    channelButton = CreateButton(channelRow, "小队", 190)
    channelButton:SetPoint("LEFT", 0, 0)
    channelButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    channelButton:SetScript("OnClick", function(_, button)
        ns.CycleChannel(button == "RightButton" and -1 or 1)
        ns.RefreshOptions()
    end)

    targetLabel = CreateLabel(channelRow, "频道名：", "GameFontHighlightSmall")
    targetLabel:SetPoint("LEFT", channelButton, "RIGHT", 12, 0)
    targetLabel:SetTextColor(0.80, 0.80, 0.80)

    targetEdit = CreateEditBox(channelRow, 170)
    targetEdit:SetPoint("LEFT", targetLabel, "RIGHT", 4, 0)
    targetEdit:SetMaxLetters(80)
    targetEdit:SetScript("OnEnterPressed", function(self)
        ApplyTarget()
        self:ClearFocus()
    end)
    targetEdit:SetScript("OnEditFocusLost", function()
        ApplyTarget()
    end)

    local channelHint = CreateLabel(frame, "左键/右键切换频道。小队频道默认可用；说、大喊和自定义频道在户外自动发送可能被系统拦截。", "GameFontHighlightSmall")
    channelHint:SetPoint("TOPLEFT", 24, -374)
    channelHint:SetPoint("TOPRIGHT", -24, -374)
    channelHint:SetJustifyH("LEFT")
    channelHint:SetWordWrap(true)
    channelHint:SetTextColor(0.62, 0.62, 0.62)

    local testButton = CreateButton(frame, "立即测试", 110)
    testButton:SetPoint("TOPLEFT", 24, -410)
    testButton:SetScript("OnClick", function()
        ns.SendTest()
        ns.RefreshOptions()
    end)

    toggleButton = CreateButton(frame, "暂停提醒", 110)
    toggleButton:SetPoint("LEFT", testButton, "RIGHT", 8, 0)
    toggleButton:SetScript("OnClick", function()
        ns.ToggleEnabled()
        ns.RefreshOptions()
    end)

    local defaultsButton = CreateButton(frame, "恢复默认", 100)
    defaultsButton:SetPoint("LEFT", toggleButton, "RIGHT", 8, 0)
    defaultsButton:SetScript("OnClick", function()
        ns.ResetDefaults()
        ns.RefreshOptions()
    end)

    local closeButton2 = CreateButton(frame, "关闭", 80)
    closeButton2:SetPoint("LEFT", defaultsButton, "RIGHT", 8, 0)
    closeButton2:SetScript("OnClick", function()
        frame:Hide()
    end)

    local footer = CreateLabel(frame, "/tigang 打开或关闭面板 · /tigang help 查看全部命令", "GameFontHighlightSmall")
    footer:SetPoint("BOTTOMLEFT", 24, 14)
    footer:SetTextColor(0.55, 0.55, 0.55)

    frame.updateAccum = 0
    frame:SetScript("OnUpdate", function(self, elapsed)
        self.updateAccum = self.updateAccum + (tonumber(elapsed) or 0)
        if self.updateAccum >= 0.5 then
            self.updateAccum = 0
            UpdateStatus()
        end
    end)
    frame:SetScript("OnShow", function()
        ns.RefreshOptions()
    end)

    frame:Hide()
    ns.RefreshOptions()
end

function ns.ToggleOptions()
    if not ns.db then
        ns.PrintError("插件尚未加载完成，请稍后再试。")
        return
    end

    CreateOptionsFrame()
    if not frame then
        return
    end

    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
        ns.RefreshOptions()
    end
end

function ns.OpenOptions()
    if not ns.db then
        ns.PrintError("插件尚未加载完成，请稍后再试。")
        return
    end

    CreateOptionsFrame()
    if frame then
        frame:Show()
        ns.RefreshOptions()
    end
end
