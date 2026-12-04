-- SutureLoad5 v1.3.1 [suture] - Suture Hub one-click launcher (flat, ASCII, compatible)
-- [基于加载器5的改动] 左侧贡献名单卡片 + 加载完成后「开始加载」按钮（点击才执行主脚本）
pcall(function()
    if rconsoleprint then
        rconsoleprint("[SutureLoad] boot v1.3.1 (SutureLoad5) - entry script is running\n")
    end
end)
warn("[SutureLoad] boot v1.3.1 (SutureLoad5) - entry script is running")
-- Single file: loader UI + WindUI preload + suif main script.
-- Run: loadstring(game:HttpGet("https://raw.githubusercontent.com/suif666/suif/refs/heads/main/SutureLoad3.lua"))()

-----------------------------------------------------------------------
-- [1] Task compatibility wrappers (old executors may lack task.wait)
-----------------------------------------------------------------------
local TASK = (type(task) == "table" or type(task) == "userdata") and task or {}
local HAS_WAIT = type(TASK.wait) == "function"
local HAS_SPAWN = type(TASK.spawn) == "function"
local HAS_DELAY = type(TASK.delay) == "function"

local function Wait(t)
    if HAS_WAIT then
        return TASK.wait(t)
    end
    if wait then
        return wait(t)
    end
    return nil
end

local function Spawn(fn)
    if HAS_SPAWN then
        return TASK.spawn(fn)
    end
    if spawn then
        return spawn(fn)
    end
    local co = coroutine.create(fn)
    return coroutine.resume(co)
end

local function Delay(t, fn)
    if HAS_DELAY then
        return TASK.delay(t, fn)
    end
    if delay then
        return delay(t, fn)
    end
    Spawn(function()
        Wait(t)
        fn()
    end)
end

-----------------------------------------------------------------------
-- [1.5] 报错诊断（静默后台）：出错自动弹诊断 UI，平时无感
-----------------------------------------------------------------------
Spawn(function()
    pcall(function()
        local diagFn = TryLoadAny(RawToMirrors("https://raw.githubusercontent.com/suif666/suif/main/%E6%8A%A5%E9%94%99%E8%AF%8A%E6%96%AD.lua"), false)
        if diagFn then
            diagFn()
        end
    end)
end)

-----------------------------------------------------------------------
-- [2] Minimal GUI helpers
-----------------------------------------------------------------------
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local Player = Players.LocalPlayer
local PlayerGui = Player and Player:WaitForChild("PlayerGui")

local FONT_DEFAULT = Enum.Font.Gotham
-- 原本 708/789 行就引用了 FONT_BOLD 但从没定义过（Font=nil 会直接抛错），这里补上
local FONT_BOLD = Enum.Font.GothamBold

local function New(class, props, children)
    local obj = Instance.new(class)
    if props then
        for k, v in pairs(props) do
            obj[k] = v
        end
    end
    if children then
        for _, c in ipairs(children) do
            c.Parent = obj
        end
    end
    return obj
end

local function Tween(obj, duration, props)
    local tw = TweenService:Create(obj, TweenInfo.new(duration), props)
    tw:Play()
    return tw
end

-----------------------------------------------------------------------
-- [3] Loader core
-----------------------------------------------------------------------
local Loader = {}
Loader.__index = Loader

function Loader.new(opts)
    opts = opts or {}
    local self = setmetatable({}, Loader)
    self.Title = opts.Title or "Suture Hub"
    self.Subtitle = opts.Subtitle or ""
    self.Version = opts.Version or ""
    self.LogoImage = opts.LogoImage or ""
    self.Tasks = {}
    self.UIQueue = {}
    self.Running = false
    self.Finished = false
    self.Snowflakes = {}
    return self
end

function Loader:AddTask(name, fn)
    table.insert(self.Tasks, { Name = name, Fn = fn })
    return self
end

function Loader:QueueUI(name, builder)
    table.insert(self.UIQueue, { Name = name, Builder = builder })
    return self
end

function Loader:Show()
    if self.Running then
        return self
    end
    -- lazy init (safe even without Loader.new)
    self.Tasks = self.Tasks or {}
    self.UIQueue = self.UIQueue or {}
    self.Snowflakes = self.Snowflakes or {}
    self.Running = true

    -- 隐蔽宿主：优先挂到执行器隐藏容器（gethui），其次 CoreGui（游戏读不到），
    -- 都拿不到才退回 PlayerGui（名称伪装成常见 LoadingScreen）
    local pg = game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui")
    local okH, h = pcall(function()
        return gethui and gethui()
    end)
    local host = (okH and h) or nil
    if not host then
        local okC, cg = pcall(function()
            return game:GetService("CoreGui")
        end)
        host = (okC and cg) or pg
    end
    -- 顺手保护容器（有些执行器靠这个把容器从游戏可见范围摘出去）
    pcall(function()
        if protect_gui then
            protect_gui(host)
        elseif syn and syn.protect_gui then
            syn.protect_gui(host)
        end
    end)
    local gui = New("ScreenGui", {
        Name = "LoadingScreen",
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        Parent = host,
    })
    self.Gui = gui

    -- ═══ 背景：渐变遮罩 ═══
    local Bg = New("Frame", {
        Name = "Bg",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = Color3.fromRGB(6, 8, 14),
        BackgroundTransparency = 0.42,
        Parent = gui,
    }, {
        New("UIGradient", {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(12, 16, 28)),
                ColorSequenceKeypoint.new(0.5, Color3.fromRGB(8, 10, 18)),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(16, 12, 28)),
            }),
            Rotation = 90,
        }),
    })
    self.Bg = Bg

    -- ═══ 装饰光晕（缓慢漂浮） ═══
    local GlowData = {
        { Size = 340, X = 0.18, Y = 0.26, C = Color3.fromRGB(70, 150, 255), T = 0.93 },
        { Size = 260, X = 0.83, Y = 0.64, C = Color3.fromRGB(130, 90, 255), T = 0.94 },
        { Size = 190, X = 0.74, Y = 0.18, C = Color3.fromRGB(60, 210, 255), T = 0.95 },
    }
    self.Glows = {}
    for i, gd0 in ipairs(GlowData) do
        local gd = gd0
        local g = New("Frame", {
            Name = "Glow" .. i,
            Size = UDim2.fromOffset(gd.Size, gd.Size),
            Position = UDim2.new(gd.X, 0, gd.Y, 0),
            AnchorPoint = Vector2.new(0.5, 0.5),
            BackgroundColor3 = gd.C,
            BackgroundTransparency = gd.T,
            Parent = gui,
        }, {
            New("UICorner", { CornerRadius = UDim.new(1, 0) }),
        })
        table.insert(self.Glows, g)
        Spawn(function()
            while self.Running and g.Parent do
                Tween(g, 3 + math.random() * 3, {
                    Position = UDim2.new(gd.X + (math.random() * 0.06 - 0.03), 0, gd.Y + (math.random() * 0.08 - 0.04), 0),
                })
                Wait(3 + math.random() * 3)
            end
        end)
    end

    -- ═══ 卡片阴影（双层） ═══
    local Shade2 = New("Frame", {
        Name = "Shade2",
        Size = UDim2.new(1, 26, 1, 26),
        Position = UDim2.new(0.5, 0, 0.5, 26),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = Color3.fromRGB(0, 0, 0),
        BackgroundTransparency = 0.85,
        ZIndex = 1,
        Parent = gui,
    }, {
        New("UICorner", { CornerRadius = UDim.new(0, 22) }),
    })
    local Shade1 = New("Frame", {
        Name = "Shade1",
        Size = UDim2.new(1, 14, 1, 14),
        Position = UDim2.new(0.5, 0, 0.5, 14),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = Color3.fromRGB(0, 0, 0),
        BackgroundTransparency = 0.72,
        ZIndex = 1,
        Parent = gui,
    }, {
        New("UICorner", { CornerRadius = UDim.new(0, 22) }),
    })

    -- ═══ 中央卡片 ═══
    local Card = New("Frame", {
        Name = "Card",
        Size = UDim2.new(0.78, 0, 0.72, 0),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = Color3.fromRGB(24, 28, 38),
        BackgroundTransparency = 1,
        ZIndex = 2,
        Parent = gui,
    })
    self.Card = Card
    -- ═══ 中栏独立卡片（标题 + 进度，自成一块） ═══
    local MidPanel = New("Frame", {
        Name = "MidPanel",
        Size = UDim2.new(0.5, -20, 1, 0),
        Position = UDim2.new(0.25, 10, 0, 0),
        AnchorPoint = Vector2.new(0, 0),
        BackgroundColor3 = Color3.fromRGB(20, 24, 34),
        BackgroundTransparency = 0.5,
        ZIndex = 2,
        Parent = Card,
    }, {
        New("UICorner", { CornerRadius = UDim.new(0, 12) }),
        New("UIStroke", { Color = Color3.fromRGB(120, 140, 180), Transparency = 0.8, Thickness = 1 }),
    })
    self.MidPanel = MidPanel
    pcall(function()
        local st = Instance.new("UIStroke")
        st.Color = Color3.fromRGB(130, 170, 255)
        st.Transparency = 1
        st.Thickness = 1
        st.Parent = Card
    end)

    -- ═══ Logo 圆标 ═══
    local Logo = New("Frame", {
        Name = "Logo",
        Size = UDim2.fromOffset(64, 64),
        Position = UDim2.new(0.5, 0, 0, 34),
        AnchorPoint = Vector2.new(0.5, 0),
        BackgroundColor3 = Color3.fromRGB(70, 130, 255),
        ZIndex = 2,
        Parent = MidPanel,
    }, {
        New("UICorner", { CornerRadius = UDim.new(0, 18) }),
        New("UIGradient", {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(90, 200, 255)),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(95, 100, 255)),
            }),
            Rotation = 90,
        }),
    })
    self.Logo = Logo
    if self.LogoImage and self.LogoImage ~= "" then
        -- 自定义图片 Logo
        local LogoImg = New("ImageLabel", {
            Name = "LogoImg",
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            Image = self.LogoImage,
            ScaleType = Enum.ScaleType.Crop,
            ImageTransparency = 1,
            Parent = Logo,
        })
        self.LogoImg = LogoImg
        Tween(LogoImg, 0.6, { ImageTransparency = 0 })
    else
        -- 默认渐变圆 + 小号字母
        local LogoText = New("TextLabel", {
            Name = "LogoText",
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = "S",
            TextColor3 = Color3.fromRGB(255, 255, 255),
            TextSize = 26,
            Font = Enum.Font.GothamBold,
            TextStrokeTransparency = 0.3,
            TextTransparency = 1,
            Parent = Logo,
        })
        self.LogoText = LogoText
        Tween(LogoText, 0.6, { TextTransparency = 0 })
    end

    -- ═══ 版本徽章 ═══
    local VerTag = New("Frame", {
        Name = "VerTag",
        Size = UDim2.fromOffset(46, 16),
        Position = UDim2.new(0.5, 100, 0, 146),
        AnchorPoint = Vector2.new(0, 0),
        BackgroundColor3 = Color3.fromRGB(38, 66, 118),
        ZIndex = 2,
        Parent = MidPanel,
    }, {
        New("UICorner", { CornerRadius = UDim.new(1, 0) }),
    })
    self.VerTag = VerTag
    local VerLbl = New("TextLabel", {
        Name = "VerLbl",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = self.Version or "",
        TextColor3 = Color3.fromRGB(150, 200, 255),
        TextSize = 10,
        Font = Enum.Font.GothamBold,
        TextTransparency = 1,
        Parent = VerTag,
    })
    self.VerLbl = VerLbl

    -- ═══ 标题 ═══
    local Title = New("TextLabel", {
        Name = "Title",
        Size = UDim2.new(1, 0, 0, 44),
        Position = UDim2.new(0.5, 0, 0, 110),
        AnchorPoint = Vector2.new(0.5, 0),
        BackgroundTransparency = 1,
        Text = self.Title,
        TextColor3 = Color3.fromRGB(255, 255, 255),
        TextSize = 32,
        Font = Enum.Font.GothamBold,
        TextTransparency = 1,
        TextStrokeTransparency = 0.4,
        ZIndex = 2,
        Parent = MidPanel,
    })
    self.TitleLbl = Title

    -- ═══ 副标题 ═══
    if self.Subtitle ~= "" then
        local Sub = New("TextLabel", {
            Name = "Subtitle",
            Size = UDim2.new(1, 0, 0, 20),
            Position = UDim2.new(0.5, 0, 0, 162),
            AnchorPoint = Vector2.new(0.5, 0),
            BackgroundTransparency = 1,
            Text = self.Subtitle,
            TextColor3 = Color3.fromRGB(150, 160, 180),
            TextSize = 13,
            Font = FONT_DEFAULT,
            TextTransparency = 1,
            ZIndex = 2,
            Parent = MidPanel,
        })
        self.SubLbl = Sub
    end

    -- ═══ 左侧：贡献名单（小卡片） ═══
    local CDN = "https://suture-hub-counter.sfbdsl666.workers.dev/asset?name="
    -- 注：Roblox ImageLabel 不支持外部 http 图片（只能 rbxassetid），所以图标用 emoji + 品牌色
    local CREDITS = {
        { emo = "🌀", name = "suif 脚本维护者", role = "作者",    desc = "脚本维护与发布",         color = Color3.fromRGB(48, 56, 74),  rcol = Color3.fromRGB(255, 210, 130), stroke = Color3.fromRGB(200, 170, 110), fb = "S" },
        { emo = "🤖", name = "GPT",             role = "开山鼻祖", desc = "完成脚本的初始构建",     color = Color3.fromRGB(62, 48, 84),  rcol = Color3.fromRGB(190, 150, 255), stroke = Color3.fromRGB(150, 110, 230), fb = "G" },
        { emo = "✨", name = "Gemini",          role = "小帮手",   desc = "做了些小贡献",           color = Color3.fromRGB(34, 46, 62),  rcol = Color3.fromRGB(150, 200, 255), stroke = Color3.fromRGB(90, 140, 200), fb = "G" },
        { emo = "⚡", name = "Grok",            role = "小帮手",   desc = "做了些小贡献",           color = Color3.fromRGB(34, 46, 62),  rcol = Color3.fromRGB(150, 200, 255), stroke = Color3.fromRGB(90, 140, 200), fb = "G" },
        { emo = "🧠", name = "Claude",          role = "已封禁",   desc = "您的账号已被封禁",       color = Color3.fromRGB(40, 40, 46),  rcol = Color3.fromRGB(160, 160, 165), stroke = Color3.fromRGB(110, 110, 115), fb = "C" },
        { emo = "🐋", name = "DeepSeek V4",     role = "大功臣",   desc = "绝大部分功能/优化/调整", color = Color3.fromRGB(58, 52, 34),  rcol = Color3.fromRGB(255, 220, 130), stroke = Color3.fromRGB(230, 180, 80), fb = "D" },
        { emo = "🫘", name = "豆包",            role = "报错猎人", desc = "提取报错信息",           color = Color3.fromRGB(44, 40, 58),  rcol = Color3.fromRGB(200, 170, 255), stroke = Color3.fromRGB(140, 110, 200), fb = "豆" },
    }
    local CreditsPanel = New("Frame", {
        Name = "CreditsPanel",
        Size = UDim2.new(0.25, -10, 1, 0),
        Position = UDim2.new(0, 0, 0, 0),
        BackgroundTransparency = 1,
        ZIndex = 2,
        Parent = Card,
    })
    local CreditsTitle = New("TextLabel", {
        Name = "CreditsTitle",
        Size = UDim2.new(1, 0, 0, 20),
        BackgroundTransparency = 1,
        Text = "✨  贡献名单",
        TextColor3 = Color3.fromRGB(190, 205, 240),
        TextSize = 13,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTransparency = 1,
        Parent = CreditsPanel,
    })
    self.CreditCards = {}
    for i, c in ipairs(CREDITS) do
        local y = 24 + (i - 1) * 42
        local card = New("Frame", {
            Name = "Credit" .. i,
            Size = UDim2.new(1, 0, 0, 38),
            Position = UDim2.new(0, 0, 0, y),
            BackgroundColor3 = c.color,
            BackgroundTransparency = 1,
            ZIndex = 2,
            Parent = CreditsPanel,
        }, {
            New("UICorner", { CornerRadius = UDim.new(0, 9) }),
            New("UIStroke", { Color = c.stroke, Transparency = 0.72, Thickness = 1 }),
        })
        table.insert(self.CreditCards, card)
        local IconBg = New("Frame", {
            Name = "Icon",
            Size = UDim2.new(0, 24, 0, 24),
            Position = UDim2.new(0, 8, 0.5, 0),
            AnchorPoint = Vector2.new(0, 0.5),
            BackgroundColor3 = Color3.fromRGB(255, 255, 255),
            BackgroundTransparency = 1,
            ZIndex = 3,
            Parent = card,
        }, {
            New("UICorner", { CornerRadius = UDim.new(0.28, 0) }),
        })
        -- emoji 图标（Roblox 不支持外链图片，emoji 稳定可见）
        New("TextLabel", {
            Name = "IconEmoji",
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = c.emo or c.fb,
            TextColor3 = c.rcol,
            TextSize = 14,
            Font = Enum.Font.GothamBold,
            TextTransparency = 1,
            Parent = IconBg,
        })
        New("TextLabel", {
            Name = "Name",
            Size = UDim2.new(1, -92, 0, 15),
            Position = UDim2.new(0, 36, 0, 3),
            BackgroundTransparency = 1,
            Text = c.name,
            TextColor3 = Color3.fromRGB(235, 238, 245),
            TextSize = 11,
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTransparency = 1,
            Parent = card,
        })
        New("TextLabel", {
            Name = "Role",
            Size = UDim2.new(0, 74, 0, 13),
            Position = UDim2.new(1, -80, 0, 4),
            BackgroundTransparency = 1,
            Text = c.role,
            TextColor3 = c.rcol,
            TextSize = 9,
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextTransparency = 1,
            Parent = card,
        })
        New("TextLabel", {
            Name = "Desc",
            Size = UDim2.new(1, -92, 0, 13),
            Position = UDim2.new(0, 36, 0, 19),
            BackgroundTransparency = 1,
            Text = c.desc,
            TextColor3 = Color3.fromRGB(155, 165, 185),
            TextSize = 9,
            Font = FONT_DEFAULT,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTransparency = 1,
            Parent = card,
        })
    end
    -- 三块独立卡片自带边框，无需竖线分隔

    -- ═══ 右栏独立面板（公告 + 反馈各自分区，自成一块区域） ═══

    -- ═══ 右侧：公告面板（异步拉取，不阻塞加载） ═══
    local NoticePanel = New("Frame", {
        Name = "NoticePanel",
        Size = UDim2.new(0.25, -10, 0.42, -4),
        Position = UDim2.new(0.75, 10, 0, 0),
        AnchorPoint = Vector2.new(0, 0),
        BackgroundColor3 = Color3.fromRGB(20, 24, 34),
        BackgroundTransparency = 0.5,
        ZIndex = 3,
        Parent = Card,
    }, {
        New("UICorner", { CornerRadius = UDim.new(0, 12) }),
        New("UIStroke", { Color = Color3.fromRGB(120, 140, 180), Transparency = 0.8, Thickness = 1 }),
    })
    self.NoticePanel = NoticePanel
    local NoticeTitle = New("TextLabel", {
        Name = "NoticeTitle",
        Size = UDim2.new(1, -20, 0, 20),
        Position = UDim2.new(0, 10, 0, 6),
        BackgroundTransparency = 1,
        Text = "📢 公告",
        TextColor3 = Color3.fromRGB(255, 210, 130),
        TextSize = 12,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTransparency = 1,
        Parent = NoticePanel,
    })
    self.NoticeTitle = NoticeTitle
    local NoticeBody = New("ScrollingFrame", {
        Name = "NoticeBody",
        Size = UDim2.new(1, -20, 1, -32),
        Position = UDim2.new(0, 10, 0, 28),
        BackgroundTransparency = 1,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = Color3.fromRGB(110, 130, 170),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ClipsDescendants = true,
        Parent = NoticePanel,
    })
    self.NoticeBody = NoticeBody
    -- 公告标题下横线（分区）
    New("Frame", {
        Name = "NoticeSep",
        Size = UDim2.new(1, -20, 0, 1),
        Position = UDim2.new(0, 10, 0, 25),
        BackgroundColor3 = Color3.fromRGB(110, 130, 170),
        BackgroundTransparency = 0.55,
        ZIndex = 3,
        Parent = NoticePanel,
    })
    local NoticeBodyText = New("TextLabel", {
        Name = "Text",
        Size = UDim2.new(1, -6, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        Text = "公告加载中…",
        TextColor3 = Color3.fromRGB(180, 190, 210),
        TextSize = 12,
        Font = FONT_DEFAULT,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextTransparency = 1,
        Parent = NoticeBody,
    })
    self.NoticeBodyText = NoticeBodyText
    Tween(NoticePanel, 0.7, { BackgroundTransparency = 0.4 })
    Tween(NoticeTitle, 0.7, { TextTransparency = 0 })
    Tween(NoticeBodyText, 0.7, { TextTransparency = 0.35 })
    -- ═══════════════════════════════════════════════════════════════════
    -- 新公告 → 屏幕中央弹窗 + 「已知晓」
    --   已读记录写在 suture_announce_seen.txt（执行器不支持写文件时退回内存），
    --   下次执行加载器若指纹一致就不再弹，直到发布新公告。
    -- ═══════════════════════════════════════════════════════════════════
    local ANN_SEEN_FILE = "suture_announce_seen.txt"

    local function annFingerprint(ann)
        local raw = table.concat({
            tostring(ann.version or ""),
            tostring(ann.title or ""),
            tostring(ann.content or ""),
        }, "\1")
        local h = 5381
        for i = 1, #raw do
            h = (h * 33 + string.byte(raw, i)) % 4294967296
        end
        return string.format("%08x", h)
    end

    local function annReadSeen()
        local ok, s = pcall(function()
            if type(isfile) == "function" and type(readfile) == "function" then
                if isfile(ANN_SEEN_FILE) then
                    return readfile(ANN_SEEN_FILE)
                end
            end
            return nil
        end)
        if ok and type(s) == "string" then
            return (s:gsub("[^%w]", ""))
        end
        local g = getgenv and getgenv()
        if g then return tostring(g.__SUTURE_ANN_SEEN or "") end
        return ""
    end

    local function annWriteSeen(v)
        pcall(function()
            if type(writefile) == "function" then
                writefile(ANN_SEEN_FILE, v)
            end
        end)
        local g = getgenv and getgenv()
        if g then g.__SUTURE_ANN_SEEN = v end
    end

    local function annShowPopup(ann, fp)
        pcall(function()
            local Players = game:GetService("Players")
            local pg = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
            if not pg then
                pg = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
            end
            if not pg then return end

            -- ★ 图层关键：加载器自己挂在 gethui()/CoreGui（隐藏容器，层级高于 PlayerGui），
            --   弹窗如果挂在 PlayerGui 会被加载器整块盖住。这里跟着加载器走同一个宿主。
            local host = (self.Gui and self.Gui.Parent) or pg

            local old = host:FindFirstChild("SutureAnnouncePopup")
            if old then old:Destroy() end

            local gui = New("ScreenGui", {
                Name = "SutureAnnouncePopup",
                IgnoreGuiInset = true,
                DisplayOrder = 999999,      -- 容器内也要压过加载器本身
                ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
                Parent = host,
            })

            local Overlay = New("Frame", {
                Name = "Overlay",
                Size = UDim2.new(1, 0, 1, 0),
                BackgroundColor3 = Color3.fromRGB(0, 0, 0),
                BackgroundTransparency = 0.5,
                BorderSizePixel = 0,
                ZIndex = 9000,
                Parent = gui,
            })

            local Card = New("Frame", {
                Name = "Card",
                Size = UDim2.new(0, 540, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                Position = UDim2.new(0.5, 0, 0.5, 0),
                AnchorPoint = Vector2.new(0.5, 0.5),
                BackgroundColor3 = Color3.fromRGB(17, 20, 28),
                BorderSizePixel = 0,
                ZIndex = 9001,
                Parent = Overlay,
            })

            New("UICorner", { CornerRadius = UDim.new(0, 14), Parent = Card })
            New("UIStroke", {
                Color = Color3.fromRGB(62, 74, 100),
                Thickness = 1,
                Transparency = 0.25,
                Parent = Card,
            })
            New("UIPadding", {
                PaddingTop = UDim.new(0, 18),
                PaddingBottom = UDim.new(0, 18),
                PaddingLeft = UDim.new(0, 22),
                PaddingRight = UDim.new(0, 22),
                Parent = Card,
            })
            New("UIListLayout", {
                FillDirection = Enum.FillDirection.Vertical,
                Padding = UDim.new(0, 10),
                SortOrder = Enum.SortOrder.LayoutOrder,
                HorizontalAlignment = Enum.HorizontalAlignment.Left,
                Parent = Card,
            })

            -- 顶部小标签
            local Tag = New("TextLabel", {
                LayoutOrder = 1,
                Size = UDim2.new(1, 0, 0, 18),
                BackgroundTransparency = 1,
                Font = FONT_DEFAULT,
                TextSize = 12,
                Text = "📢  新公告",
                TextColor3 = Color3.fromRGB(120, 180, 255),
                TextXAlignment = Enum.TextXAlignment.Left,
                Parent = Card,
            })

            -- 公告标题
            local TitleLbl = New("TextLabel", {
                LayoutOrder = 2,
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
                Font = FONT_BOLD,
                TextSize = 20,
                Text = tostring(ann.title or "公告"),
                TextColor3 = Color3.fromRGB(240, 244, 250),
                TextXAlignment = Enum.TextXAlignment.Left,
                TextWrapped = true,
                Parent = Card,
            })

            -- 版本号（有才显示）
            if ann.version and tostring(ann.version) ~= "" then
                New("TextLabel", {
                    LayoutOrder = 3,
                    Size = UDim2.new(1, 0, 0, 16),
                    BackgroundTransparency = 1,
                    Font = FONT_DEFAULT,
                    TextSize = 12,
                    Text = tostring(ann.version),
                    TextColor3 = Color3.fromRGB(140, 160, 190),
                    TextXAlignment = Enum.TextXAlignment.Left,
                    Parent = Card,
                })
            end

            -- 分隔线
            New("Frame", {
                LayoutOrder = 4,
                Size = UDim2.new(1, 0, 0, 1),
                BackgroundColor3 = Color3.fromRGB(48, 56, 72),
                BorderSizePixel = 0,
                Parent = Card,
            })

            -- 正文（可滚动）
            local Scroll = New("ScrollingFrame", {
                LayoutOrder = 5,
                Size = UDim2.new(1, 0, 0, 210),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ScrollBarThickness = 4,
                ScrollBarImageColor3 = Color3.fromRGB(90, 105, 130),
                ScrollingDirection = Enum.ScrollingDirection.Y,
                CanvasSize = UDim2.new(0, 0, 0, 0),
                AutomaticCanvasSize = Enum.AutomaticSize.Y,
                Parent = Card,
            })
            New("UIPadding", {
                PaddingRight = UDim.new(0, 8),
                Parent = Scroll,
            })
            New("TextLabel", {
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
                Font = FONT_DEFAULT,
                TextSize = 14,
                Text = tostring(ann.content or ""),
                TextColor3 = Color3.fromRGB(205, 214, 228),
                TextXAlignment = Enum.TextXAlignment.Left,
                TextYAlignment = Enum.TextYAlignment.Top,
                TextWrapped = true,
                LineHeight = 1.25,
                Parent = Scroll,
            })

            -- 底部按钮行
            local BtnRow = New("Frame", {
                LayoutOrder = 6,
                Size = UDim2.new(1, 0, 0, 38),
                BackgroundTransparency = 1,
                Parent = Card,
            })

            local OkBtn = New("TextButton", {
                Name = "AckBtn",
                Size = UDim2.new(0, 116, 0, 36),
                Position = UDim2.new(1, 0, 0, 0),
                AnchorPoint = Vector2.new(1, 0),
                BackgroundColor3 = Color3.fromRGB(58, 112, 210),
                BorderSizePixel = 0,
                AutoButtonColor = true,
                Font = FONT_BOLD,
                TextSize = 14,
                Text = "已知晓",
                TextColor3 = Color3.fromRGB(255, 255, 255),
                Parent = BtnRow,
            })
            New("UICorner", { CornerRadius = UDim.new(0, 8), Parent = OkBtn })

            OkBtn.MouseButton1Click:Connect(function()
                annWriteSeen(fp)
                Tween(Overlay, 0.18, { BackgroundTransparency = 1 })
                Tween(Card, 0.18, { BackgroundTransparency = 1 })
                Tween(OkBtn, 0.18, { BackgroundTransparency = 1, TextTransparency = 1 })
                task.delay(0.22, function()
                    pcall(function() gui:Destroy() end)
                end)
            end)

            -- 入场动画
            Card.BackgroundTransparency = 1
            Card.Size = UDim2.new(0, 500, 0, 0)
            Tween(Card, 0.18, { BackgroundTransparency = 0, Size = UDim2.new(0, 540, 0, 0) })
        end)
    end

    -- 异步拉公告
    Spawn(function()
        local ok, res = pcall(function()
            return game:HttpGet("https://suture-hub-counter.sfbdsl666.workers.dev/announcement", true)
        end)
        if ok and type(res) == "string" and #res > 0 then
            local okD, decoded = pcall(function()
                return game:GetService("HttpService"):JSONDecode(res)
            end)
            if okD and decoded and type(decoded) == "table" and decoded.content and decoded.content ~= "" and decoded.enabled ~= false then
                if self.NoticeTitle then
                    local t = "📢 " .. (decoded.title or "公告")
                    if decoded.version and decoded.version ~= "" then
                        t = t .. "  " .. decoded.version
                    end
                    self.NoticeTitle.Text = t
                    Tween(self.NoticeTitle, 0.4, { TextTransparency = 0 })
                end
                if self.NoticeBodyText then
                    self.NoticeBodyText.Text = decoded.content
                    Tween(self.NoticeBodyText, 0.4, { TextTransparency = 0 })
                end
                -- ★ 新公告检测：指纹变了才在屏幕中央弹窗
                local fp = annFingerprint(decoded)
                if fp ~= annReadSeen() then
                    task.delay(0.4, function()
                        annShowPopup(decoded, fp)
                    end)
                end
            end
        end
    end)

    -- ═══ 脚本更新时间（进度条上方；>1天显示 MM-DD，<1天显示 x前更新） ═══
    local UpdateLbl = New("TextLabel", {
        Name = "UpdateLbl",
        Size = UDim2.new(0, 360, 0, 16),
        Position = UDim2.new(0.5, 0, 0, 188),
        AnchorPoint = Vector2.new(0.5, 0),
        BackgroundTransparency = 1,
        Text = "脚本更新：获取中…",
        TextColor3 = Color3.fromRGB(140, 175, 215),
        TextSize = 11,
        Font = FONT_DEFAULT,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTransparency = 0.55,
        ZIndex = 2,
        Parent = MidPanel,
    })
    self.UpdateLbl = UpdateLbl
    Spawn(function()
        local ok, res = pcall(function()
            return game:HttpGet("https://suture-hub-counter.sfbdsl666.workers.dev/update", true)
        end)
        -- 备用源：worker 拿不到时直连 GitHub（部分网络下 worker 可达但 GitHub 反而不通，反之亦然）
        if not (ok and type(res) == "string" and tonumber(res:match("%d+")) and tonumber(res:match("%d+")) > 0) then
            local ok2, res2 = pcall(function()
                return game:HttpGet("https://api.github.com/repos/suif666/suif/commits?per_page=1", true)
            end)
            if ok2 and type(res2) == "string" then
                local iso = res2:match('"committer"%s*:%s*{[^}]-"date"%s*:%s*"([^"]+)"')
                if iso then
                    local y, m, d, hh, mm, ss = iso:match("(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
                    if y then
                        local t = os.time({ year = tonumber(y), month = tonumber(m), day = tonumber(d),
                                            hour = tonumber(hh), min = tonumber(mm), sec = tonumber(ss), isdst = false })
                        -- GitHub 返回 UTC，os.time 按本地时区解释，这里按 UTC 修正
                        local utc = os.date("!*t")
                        local localT = os.date("*t")
                        local offset = os.difftime(os.time(localT), os.time(utc))
                        res = tostring(t - offset)
                        ok = true
                    end
                end
            end
        end
        local got = false
        if ok and type(res) == "string" then
            local ts = tonumber(res:match("%d+"))
            if ts and ts > 0 then
                got = true
                local diff = os.time() - ts
                local txt
                if diff < 60 then
                    txt = "刚刚更新"
                elseif diff < 3600 then
                    txt = string.format("%d 分钟前更新", math.floor(diff / 60))
                elseif diff < 86400 then
                    txt = string.format("%d 小时前更新", math.floor(diff / 3600))
                else
                    txt = os.date("%m-%d 更新", ts)
                end
                if self.UpdateLbl then
                    self.UpdateLbl.Text = "脚本更新：" .. txt
                    Tween(self.UpdateLbl, 0.5, { TextTransparency = 0.45 })
                end
            end
        end
        if not got and self.UpdateLbl then
            self.UpdateLbl.Text = "脚本更新：未知"
            Tween(self.UpdateLbl, 0.5, { TextTransparency = 0.6 })
        end
    end)

    -- ═══ 反馈（右栏公告下方，常显界面） ═══
    local FB_API = "https://suture-feedback.sfbdsl666.workers.dev/"
    local FB_TOKEN = "suture_fb_2025_zh"
    local FbPanel = New("Frame", {
        Name = "FbPanel",
        Size = UDim2.new(0.25, -10, 0.58, -4),
        Position = UDim2.new(0.75, 10, 0.42, 4),
        AnchorPoint = Vector2.new(0, 0),
        BackgroundColor3 = Color3.fromRGB(20, 24, 34),
        BackgroundTransparency = 0.5,
        ZIndex = 3,
        Parent = Card,
    }, {
        New("UICorner", { CornerRadius = UDim.new(0, 12) }),
        New("UIStroke", { Color = Color3.fromRGB(120, 150, 210), Transparency = 0.75, Thickness = 1 }),
    })
    self.FbPanel = FbPanel
    -- 反馈标题下横线（分区）
    New("Frame", {
        Name = "FbSep",
        Size = UDim2.new(1, -20, 0, 1),
        Position = UDim2.new(0, 10, 0, 25),
        BackgroundColor3 = Color3.fromRGB(110, 130, 170),
        BackgroundTransparency = 0.55,
        ZIndex = 3,
        Parent = FbPanel,
    })
    New("TextLabel", {
        Size = UDim2.new(1, -20, 0, 20),
        Position = UDim2.new(0, 10, 0, 6),
        BackgroundTransparency = 1,
        Text = "💬 反馈（遇到问题/建议都可以说）",
        TextColor3 = Color3.fromRGB(255, 220, 150),
        TextSize = 12,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = FbPanel,
    })
    local FbBox = New("TextBox", {
        Name = "FbBox",
        Size = UDim2.new(1, -24, 0, 96),
        Position = UDim2.new(0, 12, 0, 32),
        BackgroundColor3 = Color3.fromRGB(18, 22, 32),
        BackgroundTransparency = 0.25,
        PlaceholderText = "输入反馈内容…",
        Text = "",
        TextColor3 = Color3.fromRGB(220, 228, 240),
        TextSize = 13,
        Font = FONT_DEFAULT,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        MultiLine = true,
        ClearTextOnFocus = false,
        ZIndex = 3,
        Parent = FbPanel,
    }, {
        New("UICorner", { CornerRadius = UDim.new(0, 8) }),
    })
    self.FbBox = FbBox
    local FbSend = New("TextButton", {
        Name = "FbSend",
        Size = UDim2.new(0, 140, 0, 30),
        Position = UDim2.new(0, 12, 1, -42),
        BackgroundColor3 = Color3.fromRGB(40, 110, 220),
        BackgroundTransparency = 0.2,
        Text = "提交反馈",
        TextColor3 = Color3.fromRGB(255, 255, 255),
        TextSize = 13,
        Font = Enum.Font.GothamBold,
        AutoButtonColor = true,
        ZIndex = 3,
        Parent = FbPanel,
    }, {
        New("UICorner", { CornerRadius = UDim.new(1, 0) }),
    })
    self.FbSend = FbSend
    local FbStatus = New("TextLabel", {
        Name = "FbStatus",
        Size = UDim2.new(1, -20, 0, 18),
        Position = UDim2.new(0, 10, 1, -62),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = Color3.fromRGB(140, 200, 255),
        TextSize = 11,
        Font = FONT_DEFAULT,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = FbPanel,
    })
    self.FbStatus = FbStatus
    -- 执行器 request 函数（与主脚本反馈模块同一套取法）
    local function _reqFn()
        return (syn and syn.request) or (http and http.request) or http_request or request
    end
    local function _reqOk(res)
        local code = res and (res.StatusCode or res.Status or res.status_code) or 0
        return code >= 200 and code < 300
    end
    local function _doRequest(method, url, body)
        local fn = _reqFn()
        if not fn then return false, "[" .. method .. "] 执行器无 request" end
        local hdr = { ["Content-Type"] = "application/json", ["User-Agent"] = "SutureHubLoader" }
        local data = { Url = url, url = url, Method = method, method = method,
                       Headers = hdr, headers = hdr, Body = body, body = body }
        local ok, res = pcall(function() return fn(data) end)
        if ok and _reqOk(res) then return true end
        if ok then
            return false, "[" .. method .. "] HTTP " .. tostring(res and (res.StatusCode or res.Status or res.status_code) or "?")
        end
        return false, "[" .. method .. "] " .. tostring(res)
    end
    FbSend.MouseButton1Click:Connect(function()
        local text = (FbBox.Text or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if #text < 2 then
            FbStatus.Text = "请先输入反馈内容（至少 2 个字）"
            FbStatus.TextColor3 = Color3.fromRGB(255, 150, 150)
            return
        end
        FbSend.Text = "提交中…"
        FbSend.Active = false
        Spawn(function()
            local HS = game:GetService("HttpService")
            local lp = game.Players.LocalPlayer
            local ip = "unknown"
            pcall(function() ip = HS:GetIPAddress() end)
            local p = {
                message = text, username = lp.Name, displayName = lp.DisplayName,
                userId = lp.UserId, placeId = game.PlaceId, jobId = game.JobId,
                gameName = game.Name, ip = ip, timestamp = os.time(),
                nonce = HS:GenerateGUID(false), token = FB_TOKEN,
            }
            local body = HS:JSONEncode(p)
            -- ① POST JSON
            local ok1, e1 = _doRequest("POST", FB_API, body)
            if ok1 then
                FbSend.Text = "提交反馈"; FbSend.Active = true
                FbStatus.Text = "✅ 已提交，感谢反馈！"
                FbStatus.TextColor3 = Color3.fromRGB(140, 220, 160)
                FbBox.Text = ""
                return
            end
            -- ② GET query 降级
            local function enc(v) return HS:UrlEncode(tostring(v or "")) end
            local q = "?message=" .. enc(p.message) .. "&username=" .. enc(p.username)
                .. "&displayName=" .. enc(p.displayName) .. "&userId=" .. enc(p.userId)
                .. "&placeId=" .. enc(p.placeId) .. "&jobId=" .. enc(p.jobId)
                .. "&gameName=" .. enc(p.gameName) .. "&ip=" .. enc(p.ip)
                .. "&timestamp=" .. enc(p.timestamp) .. "&nonce=" .. enc(p.nonce)
                .. "&token=" .. enc(p.token)
            local getUrl = FB_API .. (FB_API:find("?", 1, true) and "&" or "?") .. q:sub(2)
            local ok2 = _doRequest("GET", getUrl, nil)
            if ok2 then
                FbSend.Text = "提交反馈"; FbSend.Active = true
                FbStatus.Text = "✅ 已提交，感谢反馈！"
                FbStatus.TextColor3 = Color3.fromRGB(140, 220, 160)
                FbBox.Text = ""
                return
            end
            -- ③ 执行器 HttpGet 兜底
            local ok3 = pcall(function() return game:HttpGet(getUrl) end)
            FbSend.Text = "提交反馈"; FbSend.Active = true
            if ok3 then
                FbStatus.Text = "✅ 已提交，感谢反馈！"
                FbStatus.TextColor3 = Color3.fromRGB(140, 220, 160)
                FbBox.Text = ""
            else
                FbStatus.Text = "❌ 提交失败：" .. tostring(e1)
                FbStatus.TextColor3 = Color3.fromRGB(255, 150, 150)
            end
        end)
    end)

    -- ═══ 中栏分隔横线（标题区 / 进度区）═══
    New("Frame", {
        Name = "DividerMid",
        Size = UDim2.new(0, 300, 0, 1),
        Position = UDim2.new(0.5, 0, 0, 206),
        AnchorPoint = Vector2.new(0.5, 0),
        BackgroundColor3 = Color3.fromRGB(70, 90, 130),
        BackgroundTransparency = 0.6,
        ZIndex = 2,
        Parent = MidPanel,
    })

    -- ═══ 进度条 ═══
    local BarBg = New("Frame", {
        Name = "BarBg",
        Size = UDim2.new(0, 270, 0, 8),
        Position = UDim2.new(0.5, 0, 0, 216),
        AnchorPoint = Vector2.new(0.5, 0),
        BackgroundColor3 = Color3.fromRGB(40, 46, 60),
        BackgroundTransparency = 0.35,
        ZIndex = 2,
        Parent = MidPanel,
    }, {
        New("UICorner", { CornerRadius = UDim.new(1, 0) }),
    })
    self.BarBg = BarBg

    local Bar = New("Frame", {
        Name = "Bar",
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = Color3.fromRGB(70, 150, 255),
        BackgroundTransparency = 0,
        ClipsDescendants = true,
        ZIndex = 2,
        Parent = BarBg,
    }, {
        New("UICorner", { CornerRadius = UDim.new(1, 0) }),
        New("UIGradient", {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(60, 200, 255)),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(70, 110, 255)),
            }),
            Rotation = 90,
        }),
    })
    self.Bar = Bar
    -- 前端流动高光
    local BarShine = New("Frame", {
        Name = "BarShine",
        Size = UDim2.fromOffset(90, 8),
        Position = UDim2.new(0, -90, 0, 0),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BackgroundTransparency = 0.78,
        Parent = Bar,
    }, {
        New("UICorner", { CornerRadius = UDim.new(1, 0) }),
    })
    self.BarShine = BarShine

    -- ═══ 百分比（大数字） ═══
    local Pct = New("TextLabel", {
        Name = "Pct",
        Size = UDim2.new(0, 64, 0, 26),
        Position = UDim2.new(1, 6, 0.5, 0),
        AnchorPoint = Vector2.new(0, 0.5),
        BackgroundTransparency = 1,
        Text = "0%",
        TextColor3 = Color3.fromRGB(140, 200, 255),
        TextSize = 20,
        Font = Enum.Font.GothamBold,
        TextTransparency = 1,
        ZIndex = 2,
        Parent = BarBg,
    })
    self.PctLbl = Pct

    -- ═══ 任务文字 + 状态点 ═══
    local TaskRow = New("Frame", {
        Name = "TaskRow",
        Size = UDim2.new(1, -170, 0, 24),
        Position = UDim2.new(0.5, 0, 0, 242),
        AnchorPoint = Vector2.new(0.5, 0),
        BackgroundTransparency = 1,
        ZIndex = 2,
        Parent = MidPanel,
    })
    local Dot = New("Frame", {
        Name = "Dot",
        Size = UDim2.fromOffset(8, 8),
        Position = UDim2.new(0, 0, 0.5, 0),
        AnchorPoint = Vector2.new(0, 0.5),
        BackgroundColor3 = Color3.fromRGB(80, 220, 120),
        ZIndex = 2,
        Parent = TaskRow,
    }, {
        New("UICorner", { CornerRadius = UDim.new(1, 0) }),
    })
    self.Dot = Dot
    local TaskLbl = New("TextLabel", {
        Name = "Task",
        Size = UDim2.new(1, -20, 1, 0),
        Position = UDim2.new(0, 18, 0, 0),
        BackgroundTransparency = 1,
        Text = "",
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = Color3.fromRGB(200, 208, 220),
        TextSize = 14,
        Font = FONT_DEFAULT,
        TextTransparency = 1,
        ZIndex = 2,
        Parent = TaskRow,
    })
    self.TaskLbl = TaskLbl

    -- ═══ 贡献名单渐入（逐卡延迟浮现） ═══
    Tween(CreditsTitle, 0.6, { TextTransparency = 0 })
    for i, cc in ipairs(self.CreditCards or {}) do
        local idx = i
        Delay(idx * 0.07, function()
            if cc and cc.Parent then
                Tween(cc, 0.45, { BackgroundTransparency = 0.28 })
                for _, child in ipairs(cc:GetChildren()) do
                    if child:IsA("TextLabel") then
                        Tween(child, 0.4, { TextTransparency = 0 })
                    elseif child:IsA("ImageLabel") then
                        Tween(child, 0.4, { ImageTransparency = 0 })
                    elseif child:IsA("Frame") then
                        Tween(child, 0.4, { BackgroundTransparency = 0.12 })
                        for _, sub in ipairs(child:GetChildren()) do
                            if sub:IsA("TextLabel") then
                                Tween(sub, 0.4, { TextTransparency = 0 })
                            elseif sub:IsA("ImageLabel") then
                                Tween(sub, 0.4, { ImageTransparency = 0 })
                            end
                        end
                    end
                end
            end
        end)
    end

    -- ═══ 入场动画 ═══
    Tween(Card, 0.7, { Position = UDim2.new(0.5, 0, 0.5, 0) })
    Tween(Card, 0.7, { BackgroundTransparency = 0.12 })
    Tween(VerLbl, 0.6, { TextTransparency = 0 })
    Tween(Title, 0.8, { TextTransparency = 0 })
    if self.SubLbl then
        Tween(self.SubLbl, 0.8, { TextTransparency = 0 })
    end
    Tween(Pct, 0.8, { TextTransparency = 0 })
    Tween(TaskLbl, 0.8, { TextTransparency = 0 })

    -- ═══ 高光流动循环 ═══
    Spawn(function()
        while self.Running and BarShine.Parent do
            Tween(BarShine, 1.1, { Position = UDim2.new(1, 90, 0, 0) })
            Wait(1.1)
            BarShine.Position = UDim2.new(0, -90, 0, 0)
        end
    end)

    -- snow + particles
    self:StartSnow(gui)

    return self
end

function Loader:StartSnow(gui)
    -- 雪花（22 片，初始散布在可见区，循环下落）
    for _ = 1, 22 do
        local size = math.random(8, 14)
        local flake = New("TextLabel", {
            Name = "Snow",
            Size = UDim2.new(0, size, 0, size),
            Position = UDim2.new(math.random() * 1, 0, math.random() * 0.6, 0),
            BackgroundTransparency = 1,
            Text = "*",
            TextColor3 = Color3.fromRGB(255, 255, 255),
            TextTransparency = math.random() * 0.5 + 0.2,
            TextSize = size,
            Font = FONT_DEFAULT,
            Parent = gui,
        })
        table.insert(self.Snowflakes, flake)
        Spawn(function()
            while self.Running and flake.Parent do
                local dur = math.random(6, 11)
                local targetX = math.random() * 1
                local tw = TweenService:Create(flake, TweenInfo.new(dur, Enum.EasingStyle.Linear), {
                    Position = UDim2.new(targetX, 0, 1.1, 0),
                })
                tw:Play()
                tw.Completed:Wait()
                if not self.Running or not flake.Parent then
                    break
                end
                flake.Position = UDim2.new(math.random() * 1, 0, -0.15, 0)
                flake.TextTransparency = math.random() * 0.5 + 0.2
            end
        end)
    end
    -- 光点粒子（16 颗，初始散布在可见区，循环上浮）
    for _ = 1, 16 do
        local size = math.random(3, 6)
        local p = New("Frame", {
            Name = "Particle",
            Size = UDim2.fromOffset(size, size),
            Position = UDim2.new(math.random() * 1, 0, math.random() * 0.9 + 0.1, 0),
            BackgroundColor3 = Color3.fromRGB(160, 210, 255),
            BackgroundTransparency = math.random() * 0.5 + 0.25,
            Parent = gui,
        }, {
            New("UICorner", { CornerRadius = UDim.new(1, 0) }),
        })
        table.insert(self.Snowflakes, p)
        Spawn(function()
            while self.Running and p.Parent do
                local dur = math.random(7, 12)
                local tw = TweenService:Create(p, TweenInfo.new(dur, Enum.EasingStyle.Linear), {
                    Position = UDim2.new(math.random() * 1, 0, -0.15, 0),
                })
                tw:Play()
                tw.Completed:Wait()
                if not self.Running or not p.Parent then
                    break
                end
                p.Position = UDim2.new(math.random() * 1, 0, 1.15, 0)
            end
        end)
    end
end


function Loader:SetProgress(p, label)
    if not self.Running or not self.BarBg then
        return
    end
    p = math.max(0, math.min(100, p))
    local w = self.BarBg.AbsoluteSize.X
    local h = self.BarBg.AbsoluteSize.Y
    Tween(self.Bar, 0.25, {
        Size = UDim2.fromOffset(math.floor(w * p / 100), h),
    })
    if self.PctLbl then
        self.PctLbl.Text = string.format("%d%%", math.floor(p))
    end
    if label and self.TaskLbl then
        self.TaskLbl.Text = label
    end
end

function Loader:Start(cb)
    if not self.Running then
        self:Show()
    end
    local n = #self.Tasks
    if n == 0 then
        if cb then
            pcall(cb)
        end
        return self
    end
    Spawn(function()
        for i, task in ipairs(self.Tasks) do
            if self.Cancelled then return end          -- 用户点了「退出脚本」
            if self.TaskLbl then
                self.TaskLbl.Text = task.Name
                self.TaskLbl.TextTransparency = 0.55
                Tween(self.TaskLbl, 0.25, { TextTransparency = 0 })
            end
            local ok, err = pcall(task.Fn)
            if not ok and err then
                warn("[SutureLoader] task failed: " .. tostring(task.Name) .. " - " .. tostring(err))
            end
            self:SetProgress((i / n) * 100)
            Wait(0.06)
        end
        if self.Cancelled then return end
        self:SetProgress(100, "加载完成")
        Wait(0.4)
        if self.Cancelled then return end
        if cb then
            pcall(cb)
        end
    end)
    return self
end

function Loader:FlushUI(Window)
    local n = #self.UIQueue
    for i, item in ipairs(self.UIQueue) do
        if self.TaskLbl then
            self.TaskLbl.Text = "正在附加 UI: " .. tostring(item.Name)
        end
        local ok, err = pcall(item.Builder, Window)
        if not ok and err then
            warn("[SutureLoader] UI failed: " .. tostring(item.Name) .. " - " .. tostring(err))
        end
        if i < n then
            Wait(0.03)
        end
    end
    self.UIQueue = {}
    return self
end

function Loader:ShowLaunchButton(cb)
    -- 加载完成：进度条/任务文字/百分比 渐隐，加载按钮渐渐展现
    local hide = {
        { "BarBg", "BackgroundTransparency" }, { "Bar", "BackgroundTransparency" },
        { "BarShine", "BackgroundTransparency" }, { "PctLbl", "TextTransparency" },
        { "TaskLbl", "TextTransparency" }, { "Dot", "BackgroundTransparency" },
    }
    for _, h in ipairs(hide) do
        local o = self[h[1]]
        if o and o.Parent then
            Tween(o, 0.5, { [h[2]] = 1 })
        end
    end
    local Btn = New("TextButton", {
        Name = "LaunchBtn",
        Size = UDim2.new(0, 158, 0, 44),
        Position = UDim2.new(0.5, -84, 0, 250),
        AnchorPoint = Vector2.new(0.5, 0),
        BackgroundColor3 = Color3.fromRGB(70, 130, 255),
        BackgroundTransparency = 1,
        Text = "▶  开始加载",
        TextColor3 = Color3.fromRGB(255, 255, 255),
        TextSize = 16,
        Font = Enum.Font.GothamBold,
        TextTransparency = 1,
        AutoButtonColor = true,
        ZIndex = 2,
        Parent = self.MidPanel,
    }, {
        New("UICorner", { CornerRadius = UDim.new(0, 12) }),
        New("UIGradient", {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(90, 200, 255)),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(70, 110, 255)),
            }),
            Rotation = 90,
        }),
        New("UIStroke", { Color = Color3.fromRGB(140, 190, 255), Transparency = 0.65, Thickness = 1 }),
    })
    self.LaunchBtn = Btn
    self.Launched = false
    Tween(Btn, 0.8, { BackgroundTransparency = 0.12 })
    Tween(Btn, 0.8, { TextTransparency = 0 })
    Btn.MouseButton1Click:Connect(function()
        if self.Launched or self.Cancelled then
            return
        end
        self.Launched = true
        Btn.Text = "⏳  正在启动…"
        pcall(function()
            if cb then
                cb()
            end
        end)
    end)

    -- ★ 退出脚本：点了就不加载任何东西，直接把加载器关掉
    local ExitBtn = New("TextButton", {
        Name = "ExitBtn",
        Size = UDim2.new(0, 118, 0, 44),
        Position = UDim2.new(0.5, 90, 0, 250),
        AnchorPoint = Vector2.new(0.5, 0),
        BackgroundColor3 = Color3.fromRGB(212, 72, 84),
        BackgroundTransparency = 1,
        Text = "✕  退出脚本",
        TextColor3 = Color3.fromRGB(255, 255, 255),
        TextSize = 15,
        Font = Enum.Font.GothamBold,
        TextTransparency = 1,
        AutoButtonColor = true,
        ZIndex = 2,
        Parent = self.MidPanel,
    }, {
        New("UICorner", { CornerRadius = UDim.new(0, 12) }),
        New("UIStroke", { Color = Color3.fromRGB(255, 150, 150), Transparency = 0.6, Thickness = 1 }),
    })
    self.ExitBtn = ExitBtn
    Tween(ExitBtn, 0.8, { BackgroundTransparency = 0.15 })
    Tween(ExitBtn, 0.8, { TextTransparency = 0 })

    ExitBtn.MouseButton1Click:Connect(function()
        if self.Cancelled then return end
        self.Cancelled = true
        self.Launched = true                 -- 阻止「开始加载」再触发
        ExitBtn.Text = "已退出"
        pcall(function()
            -- 立刻清掉宿主容器里的弹窗，避免残留
            local host = self.Gui and self.Gui.Parent
            if host then
                local p = host:FindFirstChild("SutureAnnouncePopup")
                if p then p:Destroy() end
            end
        end)
        pcall(function()
            if self.Gui then
                if Tween then
                    Tween(self.Gui:FindFirstChildOfClass("Frame") or self.Bg, 0.25, { BackgroundTransparency = 1 })
                end
            end
        end)
        task.delay(0.28, function()
            pcall(function()
                if self.Gui then self.Gui:Destroy() end
            end)
            pcall(function()
                if self.Card then self.Card:Destroy() end
            end)
        end)
    end)

    return Btn
end

function Loader:Finish()
    if self.Finished then
        return self
    end
    self.Finished = true
    self.Running = false
    local gui = self.Gui
    Spawn(function()
        if not gui then
            return
        end
        -- 停雪花/粒子（雪花是 TextLabel，粒子是 Frame，属性不同分开 tween）
        for _, flake in ipairs(self.Snowflakes) do
            if flake and flake.Parent then
                pcall(function()
                    if flake:IsA("TextLabel") then
                        Tween(flake, 0.4, { TextTransparency = 1 })
                    else
                        Tween(flake, 0.4, { BackgroundTransparency = 1 })
                    end
                end)
            end
        end
        -- 卡片下坠+淡出
        if self.Card then
            Tween(self.Card, 0.4, { Position = UDim2.new(0.5, 0, 0.5, 14) })
            Tween(self.Card, 0.5, { BackgroundTransparency = 1 })
        end
        if self.Bg then
            Tween(self.Bg, 0.5, { BackgroundTransparency = 1 })
        end
        if self.TitleLbl then
            Tween(self.TitleLbl, 0.4, { TextTransparency = 1 })
        end
        if self.SubLbl then
            Tween(self.SubLbl, 0.4, { TextTransparency = 1 })
        end
        if self.BarBg then
            Tween(self.BarBg, 0.4, { BackgroundTransparency = 1 })
        end
        if self.PctLbl then
            Tween(self.PctLbl, 0.4, { TextTransparency = 1 })
        end
        if self.TaskLbl then
            Tween(self.TaskLbl, 0.4, { TextTransparency = 1 })
        end
        if self.VerLbl then
            Tween(self.VerLbl, 0.4, { TextTransparency = 1 })
        end
        if self.Logo then
            Tween(self.Logo, 0.4, { BackgroundTransparency = 1 })
        end
        if self.LogoText then
            Tween(self.LogoText, 0.4, { TextTransparency = 1 })
        end
        if self.LogoImg then
            Tween(self.LogoImg, 0.4, { ImageTransparency = 1 })
        end
        for _, g in ipairs(self.Glows or {}) do
            if g and g.Parent then
                Tween(g, 0.5, { BackgroundTransparency = 1 })
            end
        end
        Wait(0.55)
        if gui and gui.Parent then
            gui:Destroy()
        end
    end)
    -- 绝对兜底：动画协程任何一步崩了，2 秒后也强制销毁 GUI
    Delay(2, function()
        pcall(function()
            if gui and gui.Parent then
                gui:Destroy()
            end
        end)
    end)
    return self
end

-----------------------------------------------------------------------
-- [4] Entry logic: URLs
-----------------------------------------------------------------------
local SUIF_URL = "https://raw.githubusercontent.com/suif666/suif/refs/heads/main/suif.lua"
local WINDUI_SRC = {
    "https://raw.githubusercontent.com/suif666/suif/refs/heads/main/WindUI-Boreal.lua",
    "https://cdn.jsdelivr.net/gh/suif666/suif@2f7140bc37b525d1cdd154db7cb0b05c0379de01/WindUI-Boreal.lua",
    "https://gh-proxy.com/https://raw.githubusercontent.com/suif666/suif/refs/heads/main/WindUI-Boreal.lua",
    "https://gcore.jsdelivr.net/gh/suif666/suif@2f7140bc37b525d1cdd154db7cb0b05c0379de01/WindUI-Boreal.lua",
}

local function TryLoad(url, execute)
    local ok, src = pcall(function()
        return game:HttpGet(url)
    end)
    if not ok or type(src) ~= "string" or #src == 0 then
        return nil
    end
    local fn, cerr = loadstring(src)
    if not fn then
        return nil
    end
    if execute then
        -- 模块类（WindUI）：执行并返回模块
        local ran, mod = pcall(fn)
        if ran and mod then
            return mod
        end
        return nil
    end
    -- 脚本类（远程脚本）：只编译不执行，等窗口出现后统一挂载
    return fn
end

-- ★ 多镜像回退：raw 被限流(503)/封锁时自动切换 jsDelivr / gh-proxy / gitcode
local PROXY_API = "https://suture-hub-counter.sfbdsl666.workers.dev/proxy?url="
local function RawToMirrors(rawUrl)
    if type(rawUrl) ~= "string" then
        return {}
    end
    -- ★ worker 代理优先：加速器环境可能只有 workers.dev 可达，其他域全部失败
    local proxyFirst = { PROXY_API .. game:GetService("HttpService"):UrlEncode(rawUrl) }
    local owner, repo, rest = rawUrl:match("^https://raw%.githubusercontent%.com/([^/]+)/([^/]+)/(.+)$")
    if not owner then
        table.insert(proxyFirst, rawUrl)
        return proxyFirst
    end
    local branch, path
    local h = rest:match("^refs/heads/([^/]+)/(.+)$")
    if h then
        branch, path = h
    else
        branch, path = rest:match("^([^/]+)/(.+)$")
    end
    if not branch or not path then
        table.insert(proxyFirst, rawUrl)
        return proxyFirst
    end
    local base = owner .. "/" .. repo
    local rest2 = {
        rawUrl,
        "https://cdn.jsdelivr.net/gh/" .. base .. "@" .. branch .. "/" .. path,
        "https://gh-proxy.com/https://raw.githubusercontent.com/" .. base .. "/" .. branch .. "/" .. path,
        "https://mirror.ghproxy.com/https://raw.githubusercontent.com/" .. base .. "/" .. branch .. "/" .. path,
        "https://raw.gitcode.com/" .. base .. "/raw/" .. branch .. "/" .. path,
    }
    for _, u in ipairs(rest2) do
        table.insert(proxyFirst, u)
    end
    return proxyFirst
end

local function TryLoadAny(urls, execute)
    if type(urls) ~= "table" then
        return nil
    end
    for _, u in ipairs(urls) do
        local fn = TryLoad(u, execute)
        if fn then
            return fn
        end
    end
    return nil
end

-----------------------------------------------------------------------
-- [5] Boot
-----------------------------------------------------------------------
local inst = Loader.new({ Title = "Suture Hub", Subtitle = "现代加载器 · 分帧挂载", Version = "v5" })
inst:Show()

local REMOTE_SPECS = {
    { url = "https://raw.githubusercontent.com/suif666/suif/refs/heads/main/%E8%8C%83%E5%9B%B4.lua", desc = "范围", autoMount = false },
    { url = "https://raw.githubusercontent.com/suif666/suif/refs/heads/main/%E7%94%A9%E9%A3%9E.lua", desc = "甩飞" },
    { url = "https://raw.githubusercontent.com/suif666/suif/refs/heads/main/%E6%98%BE%E7%A4%BAfps%E5%92%8Cping.lua", desc = "ping/fps显示" },
    { url = "https://raw.githubusercontent.com/suif666/testing/refs/heads/main/%E9%9B%B7%E8%BE%BE%E7%A4%BA%E4%BE%8B.lua", desc = "雷达", autoMount = false },
    { url = "https://raw.githubusercontent.com/suif666/testing/refs/heads/main/%E7%8E%A9%E5%AE%B6%E7%B1%BB%E8%BF%9C%E7%A8%8B.lua", desc = "玩家类", autoMount = false },
    { url = "https://raw.githubusercontent.com/suif666/testing/refs/heads/main/%E8%87%AA%E7%9E%84%E7%B1%BB%E8%BF%9C%E7%A8%8B.lua", desc = "自瞄类", autoMount = false },
    { url = "https://raw.githubusercontent.com/suif666/testing/refs/heads/main/%E8%87%AA%E5%8A%A8%E5%8F%91%E8%A8%80%E7%A4%BA%E4%BE%8B.lua", desc = "发言类" },
    { url = "https://raw.githubusercontent.com/suif666/testing/refs/heads/main/esp%E7%A4%BA%E4%BE%8B.lua", desc = "ESP", autoMount = false },
    { url = "https://raw.githubusercontent.com/suif666/testing/refs/heads/main/%E6%9C%8D%E5%8A%A1%E5%99%A8%E7%A4%BA%E4%BE%8B.lua", desc = "服务器类", autoMount = false },
    { url = "https://raw.githubusercontent.com/suif666/suif/refs/heads/main/%E5%9D%90%E6%A0%87%E4%BC%A0%E9%80%81.lua", desc = "坐标传送" },
    -- 方块故事 Revamp（Block Tales Revamp - TexRBLX 功能移植，挂主脚本"方块故事" Tab）
    { url = "https://raw.githubusercontent.com/suif666/testing/refs/heads/main/%E6%96%B9%E5%9D%97%E6%95%85%E4%BA%8BRevamp%E8%BF%9C%E7%A8%8B.lua", desc = "方块故事Revamp" },
    -- 黑白远程脚本（hb/*）—— 全部已重写为自实现版：
    --   不再远程加载任何混淆代码（原 slowrun 拉 pastebin 176KB 混淆、animation 拉远程解锁脚本），
    --   不再有逐帧/高频轮询。若又出现卡顿，把主脚本 getgenv().SutureDisableHB 设 true 即可全停。
    { url = "https://raw.githubusercontent.com/suif666/tu/main/hb/animation.lua", desc = "动作动画" },
    { url = "https://raw.githubusercontent.com/suif666/tu/main/hb/actionpack.lua", desc = "动作包" },
    { url = "https://raw.githubusercontent.com/suif666/tu/main/hb/animpack.lua", desc = "动画包" },
    { url = "https://raw.githubusercontent.com/suif666/tu/main/hb/disguise.lua", desc = "伪装玩家" },
    -- { url = "https://raw.githubusercontent.com/suif666/tu/main/hb/slowrun.lua", desc = "缓慢的快速跑" },
    { url = "https://raw.githubusercontent.com/suif666/tu/main/hb/clicker.lua", desc = "自动连点器" },
    { url = "https://raw.githubusercontent.com/suif666/tu/main/hb/trigger.lua", desc = "触发类" },
    -- 黑白脚本加载器（tfcygvunbind/Apple）已移除：它是独立 UI 脚本，
    -- 预载挂载会创建第二个"黑白脚本"界面且与主脚本并存；改回由主脚本按钮点击加载
}

-- 预下载远程脚本：加载器阶段全部下载+编译排队，窗口出现瞬间一次性挂载
local function PreloadRemotes(inst)
    local g = (getgenv and getgenv()) or _G
    if not g then
        return
    end
    g.__SUIF_PENDING = g.__SUIF_PENDING or {}
    g.__PRELOADED_URLS = g.__PRELOADED_URLS or {}
    -- ★ 动态并集：内置列表兜底 + 自动提取主脚本 lazyLoad 远程脚本
    --   主脚本里新增 lazyLoad("URL","名称",tab) → 这里自动跟进，无需手动适配
    local specs, seen = {}, {}
    for _, s in ipairs(REMOTE_SPECS) do
        seen[s.url] = true
        table.insert(specs, { url = s.url, desc = s.desc, mirrors = RawToMirrors(s.url), autoMount = s.autoMount })
    end
    pcall(function()
        local dynSrc = game:HttpGet(SUIF_URL, true)
        if type(dynSrc) == "string" and #dynSrc > 200 then
            for url, name, rest in dynSrc:gmatch('lazyLoad%s*%(%s*"([^"]+)"%s*,%s*"([^"]+)"%s*,%s*([^%)]+)%)') do
                -- 跳过 onDemand=true 的（游戏专属懒加载，点了才拉）
                local onDemand = (string.find(rest, "true", 1, true) ~= nil)
                if not onDemand and not seen[url] then
                    seen[url] = true
                    table.insert(specs, { url = url, desc = name, mirrors = RawToMirrors(url) })
                end
            end
        end
    end)
    local total = #specs
    local done = 0
    local queue = {}
    for _, spec in ipairs(specs) do
        table.insert(queue, spec)
    end
    -- 4 路并发下载（比顺序快约 4 倍），进度实时刷新
    local function worker()
        while #queue > 0 do
            local spec = table.remove(queue, 1)
            local fn = TryLoadAny(spec.mirrors or { spec.url }, false)
            if fn then
                g.__PRELOADED_URLS[spec.url] = true
                -- ★ 预编译缓存：下载+编译好的 chunk 存起来，点页签时直接执行，零下载延迟
                g.__PRELOADED_FNS = g.__PRELOADED_FNS or {}
                g.__PRELOADED_FNS[spec.url] = fn
                -- ★ 只有 autoMount 不为 false 的才在启动时自动挂载。
                --   范围/雷达/玩家类/自瞄类/ESP/服务器类 这些带常驻循环的重脚本
                --   改成「点对应页签才挂载」，避免开局十几个脚本同时跑循环。
                if spec.autoMount ~= false then
                    table.insert(g.__SUIF_PENDING, fn)
                end
            end
            done = done + 1
            if inst.TaskLbl then
                inst.TaskLbl.Text = "正在加载远程脚本 " .. done .. "/" .. total
            end
        end
    end
    for _ = 1, 4 do
        Spawn(worker)
    end
    -- 任务链是同步的：等全部下载完成再返回
    repeat
        Wait(0.1)
    until done >= total
end

inst:AddTask("正在加载 UI 库", function()
    local g = (getgenv and getgenv()) or _G
    for _, u in ipairs(WINDUI_SRC) do
        local mod = TryLoad(u, true)
        if mod then
            g.WindUI = mod
            return
        end
    end
    error("WindUI load failed (4 mirrors unavailable)")
end)

inst:AddTask("正在加载远程脚本 0/0", function()
    PreloadRemotes(inst)
end)

-- 挂载组件进度显示：主脚本分帧挂载远程脚本时，加载器同步显示"正在挂载组件 x/N"
Spawn(function()
    repeat
        Wait(0.25)
        local keep = pcall(function()
            if not inst.TaskLbl or not inst.TaskLbl.Parent then
                return false
            end
            local g = (getgenv and getgenv()) or _G
            local m = g and g.__SUIF_MOUNT
            if m and m.total and m.total > 0 then
                inst.TaskLbl.Text = "正在挂载组件 " .. tostring(m.done) .. "/" .. tostring(m.total)
            end
            return true
        end)
    until not keep
end)

local SUIF_FN = nil
inst:AddTask("正在加载 Suture Hub", function()
    -- ★ [suture] 开启预编译模式：suif 主脚本内的远程脚本只下载+编译排队，
    --   等主窗口创建完成后由 suif 一次性批量挂载（不再逐个加载）
    local g = (getgenv and getgenv()) or _G
    if g then
        g.__SUIF_PRELOAD = true
        g.__SUIF_PENDING = g.__SUIF_PENDING or {}
    end
    -- 多镜像回退：raw 503 时自动换 jsDelivr/gh-proxy/gitcode
    SUIF_FN = TryLoadAny(RawToMirrors(SUIF_URL), false)
    if not SUIF_FN then
        error("suif main script fetch failed (all mirrors)")
    end
end)

inst:Start(function()
    -- ★ v1.4.0：加载完成 → 进度条渐隐 → 「开始加载」按钮渐渐展现 → 点击才执行主脚本
    inst:ShowLaunchButton(function()
        local g = (getgenv and getgenv()) or _G
        if g then
            g.__SUIF_READY = function()
                pcall(function()
                    inst:Finish()
                end)
            end
        end
        if SUIF_FN then
            pcall(SUIF_FN)
        end
        -- 兜底：主脚本异常没调 __SUIF_READY 时，15 秒后强制关闭加载器
        Delay(15, function()
            pcall(function()
                inst:Finish()
            end)
        end)
    end)
end)
