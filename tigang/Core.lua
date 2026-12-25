-- 提肛 / Tigang
-- 适用客户端：WoW 正式服（_retail_）与魔兽世界：无限（WoW Forever）
--
-- 这个插件只做一件小事：按设定间隔，把一句提醒发到选定频道。
-- 默认值：每 30 分钟，在小队频道发送“你已经半个小时没有提肛了”。

local ADDON_NAME, ns = ...

local ADDON_VERSION = "1.1.0"
ns.addonName = ADDON_NAME
ns.version = ADDON_VERSION

local function GetClientInfo()
    if type(GetBuildInfo) == "function" then
        local _, _, _, interfaceVersion = GetBuildInfo()
        if interfaceVersion then
            local name = interfaceVersion < 90000 and "魔兽世界：无限" or "WoW 正式服"
            return name, interfaceVersion
        end
    end
    return "WoW", nil
end

local CLIENT_NAME, CLIENT_INTERFACE = GetClientInfo()

function ns.GetClientSummary()
    if CLIENT_INTERFACE then
        return CLIENT_NAME .. " · Interface " .. tostring(CLIENT_INTERFACE)
    end
    return CLIENT_NAME
end

local MIN_INTERVAL = 6          -- 6 秒
local MAX_INTERVAL = 24 * 3600  -- 24 小时
local MAX_MESSAGE_BYTES = 255   -- 客户端聊天消息上限

local DEFAULT_MESSAGE = "你已经半个小时没有提肛了"

local DEFAULTS = {
    enabled = true,
    interval = 30 * 60,
    message = DEFAULT_MESSAGE,
    messageFollowsInterval = true,
    channel = "PARTY",
    customChannel = "",
    whisperTarget = "",
    posPoint = "CENTER",
    posX = 0,
    posY = 0,
    totalSent = 0,
}

local CHANNELS = {
    { key = "PARTY",         label = "小队",       token = "PARTY",         aliases = { "party", "小队", "队伍" } },
    { key = "RAID",          label = "团队",       token = "RAID",          aliases = { "raid", "团队" } },
    { key = "INSTANCE_CHAT", label = "副本",       token = "INSTANCE_CHAT", aliases = { "instance", "instance_chat", "副本", "副本队伍" } },
    { key = "GUILD",         label = "公会",       token = "GUILD",         aliases = { "guild", "公会" } },
    { key = "OFFICER",       label = "官员",       token = "OFFICER",       aliases = { "officer", "官员" } },
    { key = "SAY",           label = "说",         token = "SAY",           aliases = { "say", "说" } },
    { key = "YELL",          label = "大喊",       token = "YELL",          aliases = { "yell", "大喊", "喊话" } },
    { key = "CHANNEL",       label = "自定义频道", token = "CHANNEL",       aliases = { "channel", "custom", "频道", "自定义频道" } },
    { key = "WHISPER",       label = "密语",       token = "WHISPER",       aliases = { "whisper", "tell", "密语", "私聊" } },
}

local CHANNEL_BY_KEY = {}
local CHANNEL_BY_ALIAS = {}

for index, info in ipairs(CHANNELS) do
    info.order = index
    CHANNEL_BY_KEY[info.key] = info
    for _, alias in ipairs(info.aliases) do
        CHANNEL_BY_ALIAS[alias:lower()] = info.key
    end
end

local db
local state = {
    nextAt = nil,
    lastSentAt = nil,
    sessionSent = 0,
    pending = nil,
    blockedWarned = false,
    unavailableWarned = false,
    tickAccum = 0,
}

local function Trim(text)
    if type(text) ~= "string" then
        return ""
    end
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function TrimDecimal(number)
    local text = string.format("%.2f", number)
    text = text:gsub("0+$", "")
    text = text:gsub("%.$", "")
    return text
end

local function DurationForMessage(seconds)
    if seconds == 1800 then
        return "半个小时"
    end

    if seconds == 5400 then
        return "一个半小时"
    end

    if seconds % 3600 == 0 then
        local hours = seconds / 3600
        if hours == 1 then
            return "一个小时"
        end
        return hours .. "个小时"
    end

    if seconds >= 3600 then
        local hours = math.floor(seconds / 3600)
        local minutes = math.floor((seconds % 3600) / 60 + 0.5)
        local hourText = hours == 1 and "一个小时" or (hours .. "个小时")
        if minutes == 0 then
            return hourText
        end
        return hourText .. "零" .. minutes .. "分钟"
    end

    if seconds < 60 then
        return seconds .. "秒"
    end

    return TrimDecimal(seconds / 60) .. "分钟"
end

local function DefaultMessageForInterval(seconds)
    return "你已经" .. DurationForMessage(seconds) .. "没有提肛了"
end

local function Utf8Truncate(text, maxBytes)
    if type(text) ~= "string" or #text <= maxBytes then
        return text or ""
    end

    local cut = maxBytes
    while cut > 0 do
        local nextByte = text:byte(cut + 1)
        if not nextByte or nextByte < 0x80 or nextByte >= 0xC0 then
            break
        end
        cut = cut - 1
    end

    return text:sub(1, cut)
end

local function ChatPrefix(color)
    return "|c" .. color .. "[提肛]|r "
end

local function Print(message)
    local line = ChatPrefix("ff33ff99") .. tostring(message)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(line)
    else
        print(line)
    end
end

local function PrintError(message)
    local line = ChatPrefix("ffff7f50") .. tostring(message)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(line)
    else
        print(line)
    end
end

ns.Print = Print
ns.PrintError = PrintError

function ns.FormatDuration(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))

    if seconds < 60 then
        return string.format("%d 秒", seconds)
    end

    if seconds % 3600 == 0 then
        return string.format("%d 小时", seconds / 3600)
    end

    if seconds >= 3600 then
        local hours = math.floor(seconds / 3600)
        local minutes = math.floor((seconds % 3600) / 60 + 0.5)
        if minutes == 0 then
            return string.format("%d 小时", hours)
        end
        return string.format("%d 小时 %d 分钟", hours, minutes)
    end

    return TrimDecimal(seconds / 60) .. " 分钟"
end

function ns.FormatClock(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    local hours = math.floor(seconds / 3600)
    local minutes = math.floor((seconds % 3600) / 60)
    local remaining = seconds % 60

    if hours > 0 then
        return string.format("%d:%02d:%02d", hours, minutes, remaining)
    end
    return string.format("%02d:%02d", minutes, remaining)
end

function ns.FormatMessage(text)
    local message = text or (db and db.message) or DEFAULTS.message
    local interval = (db and db.interval) or DEFAULTS.interval

    message = message:gsub("{minutes}", TrimDecimal(interval / 60))
    message = message:gsub("{seconds}", tostring(interval))
    message = message:gsub("{interval}", ns.FormatDuration(interval))
    return message
end

function ns.GetSessionSent()
    return state.sessionSent
end

function ns.GetTotalSent()
    return db and db.totalSent or 0
end

function ns.IsChatLocked()
    if C_ChatInfo and type(C_ChatInfo.InChatMessagingLockdown) == "function" then
        local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
        return ok and locked == true
    end
    return false
end

function ns.AreOutgoingChatMessagesRestricted()
    if C_ChatInfo and type(C_ChatInfo.AreOutgoingAddonChatMessagesRestricted) == "function" then
        local ok, restricted = pcall(C_ChatInfo.AreOutgoingAddonChatMessagesRestricted)
        return ok and restricted == true
    end
    return false
end

local function GetSendFunction()
    if C_ChatInfo and type(C_ChatInfo.SendChatMessage) == "function" then
        return C_ChatInfo.SendChatMessage
    end
    if type(SendChatMessage) == "function" then
        return SendChatMessage
    end
    return nil
end

function ns.GetChannelInfo()
    local key = db and db.channel or DEFAULTS.channel
    return CHANNEL_BY_KEY[key] or CHANNELS[1]
end

function ns.GetChannelLabel()
    if not db then
        return CHANNELS[1].label
    end

    local info = ns.GetChannelInfo()
    if info.key == "CHANNEL" then
        local name = Trim(db.customChannel)
        if name ~= "" then
            return info.label .. "：" .. name
        end
    elseif info.key == "WHISPER" then
        local target = Trim(db.whisperTarget)
        if target ~= "" then
            return info.label .. "：" .. target
        end
    end

    return info.label
end

function ns.GetChannelTarget()
    local info = ns.GetChannelInfo()

    if info.key == "CHANNEL" then
        local name = Trim(db.customChannel)
        if name == "" then
            return nil, nil, nil, "还没有设置自定义频道名"
        end

        local channelId = GetChannelName and GetChannelName(name) or 0
        if not channelId or channelId == 0 then
            return nil, nil, nil, "你当前不在频道“" .. name .. "”中"
        end

        return "CHANNEL", channelId, "频道 " .. name
    end

    if info.key == "WHISPER" then
        local target = Trim(db.whisperTarget)
        if target == "" then
            return nil, nil, nil, "还没有设置密语目标"
        end
        return "WHISPER", target, "密语 " .. target
    end

    return info.token, nil, info.label
end

function ns.CheckChannelAvailable()
    if not db then
        return false, "插件尚未初始化"
    end

    local info = ns.GetChannelInfo()

    if info.key == "PARTY" then
        if not IsInGroup() then
            return false, "当前不在小队中"
        end
        if IsInRaid() then
            return false, "当前在团队中，请把频道切换为团队"
        end
    elseif info.key == "RAID" then
        if not IsInRaid() then
            return false, "当前不在团队中"
        end
    elseif info.key == "INSTANCE_CHAT" then
        local inInstance, instanceType = IsInInstance()
        if not inInstance or instanceType == "none" then
            return false, "当前不在副本中"
        end
        if not IsInGroup() then
            return false, "当前不在队伍中"
        end
    elseif info.key == "GUILD" or info.key == "OFFICER" then
        if not IsInGuild() then
            return false, "当前没有公会"
        end
    end

    local token, target, label, reason = ns.GetChannelTarget()
    if not token then
        return false, reason
    end

    return true, nil, token, target, label
end

function ns.CanUseChannel()
    local ok, reason = ns.CheckChannelAvailable()
    return ok, reason
end

function ns.GetCurrentMessage()
    return Utf8Truncate(ns.FormatMessage(), MAX_MESSAGE_BYTES)
end

function ns.SendNow(reason, isTest, silent)
    if not db then
        return false, "插件尚未初始化"
    end

    if not db.enabled and not isTest then
        return false, "提醒已暂停"
    end

    local available, reasonText, token, target, label = ns.CheckChannelAvailable()
    if not available then
        if isTest and not silent then
            PrintError("无法发送：" .. tostring(reasonText))
        elseif not isTest and not state.unavailableWarned then
            state.unavailableWarned = true
            PrintError("提醒未发送：" .. tostring(reasonText) .. "。可用 /tigang channel 切换频道。")
        end
        return false, reasonText
    end

    if ns.IsChatLocked() then
        state.pending = {
            test = not not isTest,
            reason = reason or "timer",
        }
        if isTest and not silent then
            PrintError("当前处于聊天锁定状态（副本战斗、首领战或 PvP 等），消息已排队，解除后会自动补发。")
        end
        if ns.RefreshOptions then
            ns.RefreshOptions()
        end
        return false, "locked"
    end

    local message = ns.GetCurrentMessage()
    if message == "" then
        return false, "提醒内容为空"
    end

    local send = GetSendFunction()
    if not send then
        if isTest and not silent then
            PrintError("当前客户端没有可用的聊天发送接口。")
        end
        return false, "no send function"
    end

    local ok, err = pcall(send, message, token, nil, target)
    if not ok then
        PrintError("发送失败：" .. tostring(err))
        return false, tostring(err)
    end

    state.lastSentAt = GetTime()
    state.sessionSent = state.sessionSent + 1
    state.unavailableWarned = false
    db.totalSent = (db.totalSent or 0) + 1

    if isTest and not silent then
        Print("已发送测试消息到" .. label .. "：" .. message)
    end

    if ns.RefreshOptions then
        ns.RefreshOptions()
    end
    return true, label
end

function ns.SendTest()
    return ns.SendNow("manual", true, false)
end

local function TryFlushPending()
    if not state.pending or not db then
        return
    end

    if ns.IsChatLocked() then
        return
    end

    local pending = state.pending
    state.pending = nil

    if not db.enabled and not pending.test then
        return
    end

    local ok = ns.SendNow(pending.reason or "timer", pending.test, true)
    if ok then
        if pending.test then
            Print("聊天限制已解除，测试消息已补发。")
        else
            Print("聊天限制已解除，提肛提醒已补发。")
        end
    end

    if ns.RefreshOptions then
        ns.RefreshOptions()
    end
end

function ns.RestartTimer()
    state.nextAt = nil
    if db and db.enabled then
        state.nextAt = GetTime() + db.interval
    end

    if ns.RefreshOptions then
        ns.RefreshOptions()
    end
end

function ns.SetEnabled(enabled, silent)
    if not db then
        return
    end

    db.enabled = not not enabled
    if db.enabled then
        ns.RestartTimer()
        if not silent then
            Print("提醒已开启，下次提醒在 " .. ns.FormatDuration(db.interval) .. " 后。")
        end
    else
        state.nextAt = nil
        state.pending = nil
        if ns.RefreshOptions then
            ns.RefreshOptions()
        end
        if not silent then
            Print("提醒已暂停。")
        end
    end
end

function ns.ToggleEnabled()
    ns.SetEnabled(not (db and db.enabled), false)
end

function ns.GetRemaining()
    if not db or not db.enabled or not state.nextAt then
        return nil
    end
    return math.max(0, state.nextAt - GetTime())
end

function ns.GetLastSentAt()
    return state.lastSentAt
end

function ns.IsPending()
    return state.pending ~= nil
end

function ns.GetIntervalMinutes()
    return db and db.interval / 60 or DEFAULTS.interval / 60
end

function ns.GetIntervalMinutesText()
    return TrimDecimal(ns.GetIntervalMinutes())
end

function ns.SetIntervalMinutes(minutes, silent)
    if not db then
        return nil, "插件尚未初始化"
    end

    local number = tonumber(minutes)
    if not number then
        return nil, "请输入数字（分钟，可带小数）"
    end

    local seconds = math.floor(number * 60 + 0.5)
    if seconds < MIN_INTERVAL or seconds > MAX_INTERVAL then
        return nil, "间隔范围是 " .. ns.FormatDuration(MIN_INTERVAL) .. " 到 " .. ns.FormatDuration(MAX_INTERVAL)
    end

    db.interval = seconds
    if db.messageFollowsInterval then
        db.message = DefaultMessageForInterval(seconds)
    end
    ns.RestartTimer()

    if not silent then
        Print("提醒间隔已设为 " .. ns.FormatDuration(seconds) .. "。")
        if db.messageFollowsInterval then
            Print("默认提醒文案已同步为：" .. db.message)
        end
    end
    return seconds
end

function ns.SetMessage(message, silent)
    if not db then
        return nil, "插件尚未初始化"
    end

    local text = Trim(message)
    if text == "" then
        return nil, "提醒内容不能为空"
    end

    local truncated = Utf8Truncate(text, MAX_MESSAGE_BYTES)
    db.message = truncated
    db.messageFollowsInterval = false

    if not silent then
        Print("提醒内容已更新：" .. truncated)
    end

    if ns.RefreshOptions then
        ns.RefreshOptions()
    end
    return truncated
end

function ns.SetChannel(key, target, silent)
    if not db then
        return nil, "插件尚未初始化"
    end

    local info = CHANNEL_BY_KEY[key]
    if not info then
        return nil, "未知频道"
    end

    if info.key == "CHANNEL" and target ~= nil then
        local name = Trim(target)
        if name:sub(1, 1) == "#" then
            name = name:sub(2)
        end
        db.customChannel = name
    elseif info.key == "WHISPER" and target ~= nil then
        db.whisperTarget = Trim(target)
    end

    db.channel = info.key

    if not silent then
        Print("发送频道已设为 " .. ns.GetChannelLabel() .. "。")
        if info.key == "CHANNEL" and Trim(db.customChannel) == "" then
            Print("请继续用 /tigang target 频道名 设置频道名。")
        elseif info.key == "WHISPER" and Trim(db.whisperTarget) == "" then
            Print("请继续用 /tigang target 玩家名 设置密语目标。")
        end
    end

    if ns.RefreshOptions then
        ns.RefreshOptions()
    end
    return info.key
end

function ns.CycleChannel(step)
    if not db then
        return
    end

    local current = ns.GetChannelInfo().order or 1
    local nextIndex = ((current - 1 + (step or 1)) % #CHANNELS) + 1
    local info = CHANNELS[nextIndex]

    ns.SetChannel(info.key, nil, true)

    if info.key == "CHANNEL" and Trim(db.customChannel) == "" then
        Print("已切到自定义频道模式，请用 /tigang target 频道名 设置频道名。")
    elseif info.key == "WHISPER" and Trim(db.whisperTarget) == "" then
        Print("已切到密语模式，请用 /tigang target 玩家名 设置密语目标。")
    end
end

function ns.GetTargetField()
    if not db then
        return nil
    end

    if db.channel == "CHANNEL" then
        return "频道名", db.customChannel or ""
    end
    if db.channel == "WHISPER" then
        return "玩家名", db.whisperTarget or ""
    end
    return nil
end

function ns.SetTarget(target, silent)
    if not db then
        return nil, "插件尚未初始化"
    end

    local text = Trim(target)
    if db.channel == "CHANNEL" then
        if text:sub(1, 1) == "#" then
            text = text:sub(2)
        end
        db.customChannel = text
        if not silent then
            if text == "" then
                Print("自定义频道名已清空。")
            else
                Print("自定义频道已设为 “" .. text .. "”。")
            end
        end
    elseif db.channel == "WHISPER" then
        db.whisperTarget = text
        if not silent then
            if text == "" then
                Print("密语目标已清空。")
            else
                Print("密语目标已设为 “" .. text .. "”。")
            end
        end
    else
        return nil, "当前频道不需要频道名或密语目标"
    end

    if ns.RefreshOptions then
        ns.RefreshOptions()
    end
    return text
end

function ns.SetPosition(point, x, y)
    if not db then
        return
    end
    db.posPoint = point or "CENTER"
    db.posX = tonumber(x) or 0
    db.posY = tonumber(y) or 0
end

function ns.ResetDefaults()
    if not db then
        return
    end

    local totalSent = db.totalSent or 0
    for key, value in pairs(DEFAULTS) do
        db[key] = value
    end
    db.totalSent = totalSent

    ns.RestartTimer()
    if ns.ApplyPosition then
        ns.ApplyPosition()
    end
    if ns.RefreshOptions then
        ns.RefreshOptions()
    end
    Print("设置已恢复默认：每 30 分钟在小队频道发送“你已经半个小时没有提肛了”。")
end

local function InitializeDB()
    if type(TigangDB) ~= "table" then
        TigangDB = {}
    end
    db = TigangDB
    ns.db = db

    local originalMessage = db.message
    local hadFollowFlag = type(db.messageFollowsInterval) == "boolean"

    for key, value in pairs(DEFAULTS) do
        if db[key] == nil then
            db[key] = value
        end
    end

    if type(db.enabled) ~= "boolean" then
        db.enabled = DEFAULTS.enabled
    end

    local interval = tonumber(db.interval)
    if not interval then
        interval = DEFAULTS.interval
    end
    interval = math.floor(interval + 0.5)
    if interval < MIN_INTERVAL then
        interval = MIN_INTERVAL
    elseif interval > MAX_INTERVAL then
        interval = MAX_INTERVAL
    end
    db.interval = interval

    if type(db.message) ~= "string" or Trim(db.message) == "" then
        db.message = DEFAULTS.message
    end
    db.message = Utf8Truncate(db.message, MAX_MESSAGE_BYTES)

    if not hadFollowFlag then
        db.messageFollowsInterval = originalMessage == nil or originalMessage == DEFAULT_MESSAGE
    end
    if type(db.messageFollowsInterval) ~= "boolean" then
        db.messageFollowsInterval = true
    end
    if db.messageFollowsInterval then
        db.message = DefaultMessageForInterval(db.interval)
    end

    if type(db.channel) ~= "string" or not CHANNEL_BY_KEY[db.channel] then
        db.channel = DEFAULTS.channel
    end

    if type(db.customChannel) ~= "string" then
        db.customChannel = DEFAULTS.customChannel
    end
    if type(db.whisperTarget) ~= "string" then
        db.whisperTarget = DEFAULTS.whisperTarget
    end
    if type(db.posPoint) ~= "string" then
        db.posPoint = DEFAULTS.posPoint
    end
    if type(db.posX) ~= "number" then
        db.posX = DEFAULTS.posX
    end
    if type(db.posY) ~= "number" then
        db.posY = DEFAULTS.posY
    end
    if type(db.totalSent) ~= "number" or db.totalSent < 0 then
        db.totalSent = 0
    end
end

function ns.GetStats()
    return state.sessionSent, (db and db.totalSent or 0)
end

local function ShowStatus()
    if not db then
        PrintError("插件尚未初始化。")
        return
    end

    Print("状态：" .. (db.enabled and "已开启" or "已暂停"))
    Print("间隔：" .. ns.FormatDuration(db.interval))
    Print("内容：" .. db.message)
    Print("频道：" .. ns.GetChannelLabel())

    if db.enabled then
        local remaining = ns.GetRemaining()
        if remaining then
            Print("下次提醒：" .. ns.FormatClock(remaining) .. " 后")
        else
            Print("下次提醒：正在安排")
        end
    end

    local sessionSent, totalSent = ns.GetStats()
    Print("本次登录已提醒 " .. sessionSent .. " 次，累计 " .. totalSent .. " 次。")

    if ns.IsChatLocked() then
        PrintError("当前聊天处于锁定状态，到点的提醒会排队，解除后自动补发。")
    elseif db.enabled then
        local available, reason = ns.CheckChannelAvailable()
        if not available then
            PrintError("当前频道不可用：" .. tostring(reason))
        end
    end
end

local function ShowHelp()
    Print("命令列表：")
    Print("  /tigang — 打开设置面板")
    Print("  /tigang on|off — 开启或暂停提醒")
    Print("  /tigang interval 30 — 设置间隔（分钟，可带小数）")
    Print("  /tigang msg 内容 — 设置提醒内容")
    Print("  /tigang channel party — 设置发送频道")
    Print("  /tigang target 名称 — 设置自定义频道名或密语玩家名")
    Print("  /tigang now — 立即发送一条测试消息")
    Print("  /tigang reset — 重置倒计时")
    Print("  /tigang status — 查看当前状态")
    Print("  /tigang defaults — 恢复默认设置")
    Print("频道：party/小队、raid/团队、instance/副本、guild/公会、officer/官员、say/说、yell/大喊、channel/自定义、whisper/密语。")
    Print("内容支持占位符：{minutes}、{seconds}、{interval}。")
end

local function MatchChannel(token)
    if not token or token == "" then
        return nil
    end

    local key = CHANNEL_BY_ALIAS[token:lower()]
    if key then
        return key
    end

    key = token:upper()
    if CHANNEL_BY_KEY[key] then
        return key
    end

    return nil
end

local function HandleSlash(input)
    local raw = input or ""
    local command, rest = raw:match("^%s*(%S*)%s*(.-)%s*$")
    command = (command or ""):lower()

    if command == "" then
        if ns.ToggleOptions then
            ns.ToggleOptions()
        else
            ShowHelp()
        end
        return
    end

    if command == "help" or command == "?" or command == "帮助" then
        ShowHelp()
        return
    end

    if command == "status" or command == "状态" then
        ShowStatus()
        return
    end

    if command == "on" or command == "开启" then
        ns.SetEnabled(true, false)
        return
    end

    if command == "off" or command == "关闭" or command == "暂停" then
        ns.SetEnabled(false, false)
        return
    end

    if command == "toggle" then
        ns.ToggleEnabled()
        return
    end

    if command == "interval" or command == "间隔" then
        if rest == "" then
            Print("当前间隔：" .. ns.FormatDuration(db.interval) .. "（" .. ns.GetIntervalMinutesText() .. " 分钟）")
            return
        end
        local seconds, err = ns.SetIntervalMinutes(rest, false)
        if not seconds then
            PrintError(err)
        end
        return
    end

    if command == "msg" or command == "message" or command == "消息" then
        if rest == "" then
            Print("当前内容：" .. db.message)
            return
        end
        local text, err = ns.SetMessage(rest, false)
        if not text then
            PrintError(err)
        end
        return
    end

    if command == "channel" or command == "频道" then
        if rest == "" then
            Print("当前频道：" .. ns.GetChannelLabel())
            Print("可选频道：party/小队、raid/团队、instance/副本、guild/公会、officer/官员、say/说、yell/大喊、channel/自定义、whisper/密语。")
            return
        end

        local name, extra = rest:match("^(%S*)%s*(.-)$")
        if name and name:sub(1, 1) == "#" then
            ns.SetChannel("CHANNEL", name:sub(2), false)
            return
        end

        local key = MatchChannel(name)
        if not key then
            PrintError("未知频道：" .. tostring(name))
            Print("可用：party、raid、instance、guild、officer、say、yell、channel、whisper。")
            return
        end

        ns.SetChannel(key, extra ~= "" and extra or nil, false)
        return
    end

    if command == "target" or command == "目标" then
        if rest == "" then
            local field, value = ns.GetTargetField()
            if field then
                Print("当前" .. field .. "：" .. (value ~= "" and value or "（未设置）"))
            else
                Print("当前频道不需要频道名或密语目标。")
            end
            return
        end

        local text, err = ns.SetTarget(rest, false)
        if not text then
            PrintError(err)
        end
        return
    end

    if command == "now" or command == "test" or command == "现在" or command == "测试" then
        ns.SendTest()
        return
    end

    if command == "reset" or command == "重置" then
        ns.RestartTimer()
        Print("倒计时已重置，下次提醒在 " .. ns.FormatDuration(db.interval) .. " 后。")
        return
    end

    if command == "defaults" or command == "default" or command == "默认" then
        ns.ResetDefaults()
        return
    end

    if command == "version" or command == "版本" then
        Print("版本 " .. ADDON_VERSION .. "（" .. ns.GetClientSummary() .. "）")
        return
    end

    PrintError("未知命令：" .. command)
    ShowHelp()
end

SLASH_TIGANG1 = "/tigang"
SLASH_TIGANG2 = "/tg"
SLASH_TIGANG3 = "/提肛"
SlashCmdList["TIGANG"] = HandleSlash

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("ADDON_ACTION_BLOCKED")
eventFrame:RegisterEvent("ADDON_ACTION_FORBIDDEN")
pcall(eventFrame.RegisterEvent, eventFrame, "ADDON_RESTRICTION_STATE_CHANGED")

eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            InitializeDB()
        end
        return
    end

    if event == "PLAYER_LOGIN" then
        if not db then
            InitializeDB()
        end
        if db then
            ns.RestartTimer()
            Print("已加载。输入 /tigang 打开设置，默认每 30 分钟在小队频道提醒。")
        end
        return
    end

    if event == "PLAYER_ENTERING_WORLD" then
        -- 兼容通过 LoadAddOn 在登录后加载插件的情况；正常登录时不会重置已有倒计时。
        if db and db.enabled and not state.nextAt then
            ns.RestartTimer()
        end
        return
    end

    if event == "ADDON_RESTRICTION_STATE_CHANGED" or event == "PLAYER_REGEN_ENABLED" then
        TryFlushPending()
        return
    end

    if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if arg1 == ADDON_NAME and not state.blockedWarned then
            state.blockedWarned = true
            PrintError("客户端拦截了自动发送。请改用小队或团队频道，并避免在副本战斗或 PvP 中发送。")
        end
    end
end)

-- 用轻量的 OnUpdate 做倒计时；按 GetTime() 判断，不会因为在加载界面停留而漂移。
local ticker = CreateFrame("Frame")
ticker:SetScript("OnUpdate", function(_, elapsed)
    if not db then
        return
    end

    state.tickAccum = state.tickAccum + (tonumber(elapsed) or 0)
    if state.tickAccum < 0.25 then
        return
    end
    state.tickAccum = 0

    if db.enabled and state.nextAt and GetTime() >= state.nextAt then
        ns.SendNow("timer", false, true)
        if db and db.enabled then
            ns.RestartTimer()
        end
    end

    if state.pending then
        TryFlushPending()
    end
end)

-- 小地图插件抽屉（Addon Compartment）
function Tigang_OnCompartmentClick()
    if ns.ToggleOptions then
        ns.ToggleOptions()
    else
        Print("插件仍在加载，请稍后再试。")
    end
end

function Tigang_OnCompartmentEnter(_, owner)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(owner or UIParent, "ANCHOR_LEFT")
    GameTooltip:AddLine("提肛")
    GameTooltip:AddLine("定时提醒你不要忘记提肛", 1, 1, 1, true)
    GameTooltip:AddLine("点击打开设置", 0.65, 0.85, 1)
    GameTooltip:Show()
end

function Tigang_OnCompartmentLeave()
    if GameTooltip then
        GameTooltip:Hide()
    end
end

ns.DEFAULTS = DEFAULTS
ns.CHANNELS = CHANNELS
