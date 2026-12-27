local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer or Players.PlayerAdded:Wait()
local IsMobile = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

local Slide = {Version = "2.2.0", Windows = {}, IconCache = {}, IconPending = {}, IconLoading = {},
    Locales = {}, Language = "en", Localized = setmetatable({}, {__mode = "k"})}
Slide.__index = Slide
Slide.IconSources = {
    Material = "https://raw.githubusercontent.com/Skinny-yz/NullUI-Assets/main/icons/MaterialIcons.luau",
    Lucide = "https://raw.githubusercontent.com/Skinny-yz/NullUI-Assets/main/icons/LucideIcons.luau",
    Phosphor = "https://raw.githubusercontent.com/Skinny-yz/NullUI-Assets/main/icons/Phosphor.luau",
    ["Phosphor-Filled"] = "https://raw.githubusercontent.com/Skinny-yz/NullUI-Assets/main/icons/Phosphor%20Filled.luau",
    SF = "https://raw.githubusercontent.com/Skinny-yz/NullUI-Assets/main/icons/SFSymbols.luau",
}
local ICON_ATTEMPTS_PER_URL = 4
local function normalizeAsset(value)
    if value == nil then return "" end
    if type(value) == "number" then return "rbxassetid://" .. tostring(math.floor(value)) end
    value = tostring(value)
    if value:match("^%d+$") then return "rbxassetid://" .. value end
    return value
end
local function translatedValue(key, fallback)
    if type(key) ~= "string" or key == "" then return tostring(fallback or "") end
    local current = Slide.Locales[Slide.Language]
    local english = Slide.Locales.en
    local value = (current and current[key]) or (english and english[key])
    return type(value) == "string" and value or tostring(fallback or key)
end
function Slide:RegisterLocale(language, dictionary)
    assert(type(language) == "string" and type(dictionary) == "table", "RegisterLocale expects language and dictionary")
    self.Locales[language:lower()] = dictionary
    if language:lower() == self.Language then self:SetLanguage(self.Language, true) end
    return true
end
function Slide:Translate(key, ...)
    local value = translatedValue(key)
    if select("#", ...) > 0 then
        local ok, formatted = pcall(string.format, value, ...)
        if ok then return formatted end
    end
    return value
end
function Slide:Localize(instance, key, property, fallback)
    assert(typeof(instance) == "Instance", "Localize expects an Instance")
    property = property or "Text"
    self.Localized[instance] = self.Localized[instance] or {}
    self.Localized[instance][property] = {Key = key, Fallback = fallback}
    local value = translatedValue(key, fallback)
    pcall(function() instance[property] = value end)
    return instance
end
function Slide:SetLanguage(language, refresh)
    local code = type(language) == "string" and language:lower() or "en"
    if code ~= "en" and not self.Locales[code] then return false end
    if self.Language == code and not refresh then return true end
    self.Language = code
    for instance, properties in pairs(self.Localized) do
        if instance.Parent then
            for property, binding in pairs(properties) do
                pcall(function() instance[property] = translatedValue(binding.Key, binding.Fallback) end)
            end
        else
            self.Localized[instance] = nil
        end
    end
    for _, window in pairs(self.Windows) do
        if not window.Destroyed and type(window.RefreshLocale) == "function" then window:RefreshLocale() end
    end
    return true
end
local function environment()
    if type(getgenv) == "function" then
        local ok, result = pcall(getgenv)
        if ok and type(result) == "table" then return result end
    end
    return _G
end
local function executorFunction(name)
    local shared = environment()
    local found = shared[name]
    if type(found) == "function" then return found end
    return type(_G[name]) == "function" and _G[name] or nil
end
local function ensureDirectory(folder)
    local make = executorFunction("makefolder")
    if not make then return false end
    local exists = executorFunction("isfolder")
    local path = ""
    for part in tostring(folder):gmatch("[^/]+") do
        path = path == "" and part or (path .. "/" .. part)
        local found = false
        if exists then
            local ok, yes = pcall(exists, path)
            found = ok and yes == true
        end
        if not found then pcall(make, path) end
    end
    return true
end
local function encode(value)
    local kind = typeof(value)
    if kind == "Color3" then return {__type = "Color3", RGB = {value.R, value.G, value.B}} end
    if kind == "EnumItem" then return {__type = "Enum", Name = value.Name, Group = tostring(value.EnumType)} end
    if type(value) == "table" then
        local result = {}
        for key, field in pairs(value) do result[key] = encode(field) end
        return result
    end
    if type(value) == "boolean" or type(value) == "number" or type(value) == "string" then return value end
    return nil
end
local function decode(value)
    if type(value) ~= "table" then return value end
    if value.__type == "Color3" and type(value.RGB) == "table" then
        return Color3.new(tonumber(value.RGB[1]) or 0, tonumber(value.RGB[2]) or 0, tonumber(value.RGB[3]) or 0)
    end
    if value.__type == "Enum" then
        local key = tostring(value.Group):match("Enum%.(.+)")
        return key and Enum[key] and Enum[key][value.Name] or nil
    end
    local result = {}
    for key, field in pairs(value) do result[key] = decode(field) end
    return result
end
local function sanitize(value, fallback)
    local result = tostring(value or fallback or "default"):gsub("[^%w_%-]", "_")
    return result ~= "" and result or (fallback or "default")
end
function Slide:SetIconSource(source, url)
    self.IconSources[source] = url
    self.IconCache[source] = nil
end
local function jsdelivrIconFallback(url)
    if type(url) ~= "string" then return nil end
    local owner, repository, ref, path = url:match("^https://raw%.githubusercontent%.com/([^/]+)/([^/]+)/refs/heads/([^/]+)/(.+)$")
    if not owner then
        owner, repository, ref, path = url:match("^https://raw%.githubusercontent%.com/([^/]+)/([^/]+)/([^/]+)/(.+)$")
    end
    if not owner then return nil end
    return "https://cdn.jsdelivr.net/gh/" .. owner .. "/" .. repository .. "@" .. ref .. "/" .. path
end
function Slide:ResolveIconAsync(value, callback)
    if type(value) ~= "string" then callback(normalizeAsset(value)); return end
    if value:match("^%d+$") or value:find("://", 1, true) then
        callback(normalizeAsset(value)); return
    end
    local source, name = value:match("^([%a][%w%-]*):(.+)$")
    source, name = source or "Lucide", name or value
    if self.IconCache[source] ~= nil then
        local ids = self.IconCache[source]
        callback(type(ids) == "table" and ids[name] and normalizeAsset(ids[name]) or "")
        return
    end
    self.IconPending[source] = self.IconPending[source] or {}
    table.insert(self.IconPending[source], {Name = name, Callback = callback})
    if self.IconLoading[source] then return end
    self.IconLoading[source] = true
    task.spawn(function()
        local url = self.IconSources[source]
        local urls = {}
        if type(url) == "string" and url ~= "" then
            urls[#urls + 1] = url
            local fallbackUrl = jsdelivrIconFallback(url)
            if fallbackUrl and fallbackUrl ~= url then urls[#urls + 1] = fallbackUrl end
        end
        local ids
        if type(loadstring) == "function" then
            for _, iconUrl in ipairs(urls) do
                for attempt = 1, ICON_ATTEMPTS_PER_URL do
                    local ok, result = pcall(function() return loadstring(game:HttpGet(iconUrl))() end)
                    if ok and type(result) == "table" then
                        ids = result
                        break
                    end
                    if attempt < ICON_ATTEMPTS_PER_URL then task.wait(0.5 * attempt) end
                end
                if ids then break end
            end
        end
        self.IconCache[source] = ids or false
        self.IconLoading[source] = nil
        local pending = self.IconPending[source] or {}
        self.IconPending[source] = nil
        for _, entry in ipairs(pending) do
            local id = ids and ids[entry.Name]
            pcall(entry.Callback, id and normalizeAsset(id) or "")
        end
    end)
end
function Slide:GetIcon(value)
    if type(value) ~= "string" then return normalizeAsset(value) end
    if value:match("^%d+$") or value:find("://", 1, true) then return normalizeAsset(value) end
    local source, name = value:match("^([%a][%w%-]*):(.+)$")
    source, name = source or "Lucide", name or value
    local ids = self.IconCache[source]
    if ids == nil then self:ResolveIconAsync(value, function() end) end
    return type(ids) == "table" and ids[name] and normalizeAsset(ids[name]) or ""
end
function Slide:PreloadIcons(sources)
    for _, source in ipairs(sources or {"Lucide"}) do
        self:ResolveIconAsync(source .. ":__preload", function() end)
    end
end
local BASE_THEME = {
    window = Color3.fromRGB(17, 17, 19), surface = Color3.fromRGB(29, 29, 34),
    raised = Color3.fromRGB(43, 43, 49), hover = Color3.fromRGB(43, 43, 48),
    border = Color3.fromRGB(59, 59, 67), dark = Color3.fromRGB(23, 23, 27),
    text = Color3.fromRGB(240, 240, 243), muted = Color3.fromRGB(160, 160, 170),
    navigationText = Color3.fromRGB(184, 184, 194), dim = Color3.fromRGB(114, 114, 125),
    accent = Color3.fromRGB(228, 228, 233), success = Color3.fromRGB(74, 222, 160),
    warning = Color3.fromRGB(250, 196, 92), danger = Color3.fromRGB(248, 113, 128),
    corner = 10, shadow = 0.74,
}
local Window = {}
Window.__index = Window
local Tab = {}
Tab.__index = Tab
local Module = {}
Module.__index = Module
function Window:_runDestroyCallbacks()
    if self.DestroyCallbacksExecuted then return end
    self.DestroyCallbacksExecuted = true
    for _, callback in ipairs(self.DestroyCallbacks or {}) do pcall(callback) end
    table.clear(self.DestroyCallbacks or {})
    table.clear(self.LocaleCallbacks or {})
end
function Window:OnDestroy(callback)
    assert(type(callback) == "function", "OnDestroy requires a function")
    if self.Destroyed or self.DestroyCallbacksExecuted then pcall(callback) return function() end end
    if not self.DestroyCallbacks then self.DestroyCallbacks = {} end
    table.insert(self.DestroyCallbacks, callback)
    return function()
        local i = table.find(self.DestroyCallbacks, callback)
        if i then table.remove(self.DestroyCallbacks, i) end
    end
end
Window.OnStop = Window.OnDestroy
function Window:TrackConnection(connection)
    assert(self.Resources and type(self.Resources.Track) == "function", "Window runtime not initialized")
    return self.Resources:Track(connection)
end
function Window:TrackInstance(instance)
    assert(self.Resources and self.Resources.Instances, "Window runtime not initialized")
    if typeof(instance) == "Instance" then self.Resources.Instances[instance] = true end
    return instance
end
function Window:Translate(key, ...) return Slide:Translate(key, ...) end
function Window:RegisterLocale(code, dictionary) return Slide:RegisterLocale(code, dictionary) end
function Window:SetLanguage(code) return Slide:SetLanguage(code) end
function Window:Localize(instance, key, property, fallback) return Slide:Localize(instance, key, property, fallback) end
function Window:OnLocaleChanged(callback)
    self.LocaleCallbacks = self.LocaleCallbacks or {}
    table.insert(self.LocaleCallbacks, callback)
    return function()
        local i = table.find(self.LocaleCallbacks, callback)
        if i then table.remove(self.LocaleCallbacks, i) end
    end
end
function Window:RefreshLocale()
    for _, callback in ipairs(table.clone(self.LocaleCallbacks or {})) do pcall(callback, Slide.Language) end
end
function Window:SaveConfig()
    if self.Destroyed or not self.Options.AutoSave then return false end
    local write = executorFunction("writefile")
    if not write then return false end
    ensureDirectory(self.Folder .. "/Settings")
    local stored = {}
    for key, value in pairs(self.ConfigValues) do
        local flag = key:match("^interface%.slide%.(.+)$")
        if flag and self.HeldFlags and self.HeldFlags[flag] then value = false end
        if key ~= "interface.window.position" then stored[key] = encode(value) end
    end
    local ok, body = pcall(HttpService.JSONEncode, HttpService, {Version = 2, Flags = stored})
    if not ok then return false end
    local saved = pcall(write, self.ConfigPath, body)
    return saved
end
function Window:LoadConfig()
    local read = executorFunction("readfile")
    if not read then return false end
    local ok, body = pcall(read, self.ConfigPath)
    if not ok or type(body) ~= "string" then return false end
    local valid, data = pcall(HttpService.JSONDecode, HttpService, body)
    if not valid or type(data) ~= "table" then return false end
    local flags = type(data.Flags) == "table" and data.Flags or data
    local result = {}
    for key, value in pairs(flags) do
        if type(key) == "string" then
            if key ~= "interface.window.position" then result[key] = decode(value) end
        end
    end
    self.ConfigValues = result
    return true
end
function Window:_scheduleSave()
    if self.Destroyed or not self.Options.AutoSave then return end
    self.SaveGeneration += 1
    local generation = self.SaveGeneration
    task.delay(self.Options.SaveDelay, function()
        if not self.Destroyed and generation == self.SaveGeneration then self:SaveConfig() end
    end)
end
function Window:_createConfig()
    local window = self
    local config = {Pending = {}, ByFlag = {}, Subscribers = {}, VolatileOverrides = {}, SuppressSave = false}
    function config:GetStored(flag)
        return window.ConfigValues[flag]
    end
    function config:Register(flag, kind, getter, setter, validate)
        self.ByFlag[flag] = {Waiting = false, Type = kind, Get = getter, Set = setter, Validate = validate}
    end
    function config:Changed(flag)
        if self.SuppressSave or window.Destroyed then return end
        local item = self.ByFlag[flag]
        if item then
            local value = item.Get()
            local override = self.VolatileOverrides[flag]
            if override ~= nil then return end
            window.ConfigValues[flag] = value
            window:_scheduleSave()
        end
        for _, callback in ipairs(self.Subscribers[flag] or {}) do callback() end
    end
    function config:Subscribe(flag, callback)
        self.Subscribers[flag] = self.Subscribers[flag] or {}
        table.insert(self.Subscribers[flag], callback)
    end
    self.Config = config
    return config
end
local function createRuntime(window)
    local root = {Closed = false, Quiesced = false, Tasks = {}, Connections = {}, Instances = {}, Tweens = {}}
    function root:Track(connection)
        self.Connections[connection] = true
        return connection
    end
    function root:Connect(signal, callback)
        return self:Track(signal:Connect(function(...)
            if not self.Closed and not window.Destroyed then callback(...) end
        end))
    end
    function root:NewInstance(class)
        local inst = Instance.new(class)
        self.Instances[inst] = true
        return inst
    end
    function root:CreateTween(instance, info, target)
        if self.Closed then return nil end
        local ok, tween = pcall(TweenService.Create, TweenService, instance, info, target)
        if ok then
            self.Tweens[tween] = true
            return tween
        end
        local completed = Instance.new("BindableEvent")
        self.Instances[completed] = true
        local fallback = {Completed = completed.Event}
        function fallback:Play()
            for key, value in pairs(target) do instance[key] = value end
            task.defer(function() completed:Fire(Enum.PlaybackState.Completed) end)
        end
        function fallback:Cancel() completed:Fire(Enum.PlaybackState.Cancelled) end
        return fallback
    end
    function root:Destroy()
        if self.Closed then return end
        self.Closed, self.Quiesced = true, true
        for _, thread in pairs(self.Tasks) do
            if type(thread) == "thread" and coroutine.status(thread) ~= "dead" and thread ~= coroutine.running() then pcall(task.cancel, thread) end
        end
        for connection in pairs(self.Connections) do pcall(function() connection:Disconnect() end) end
        for tween in pairs(self.Tweens) do pcall(function() tween:Cancel() end) end
        for object in pairs(self.Instances) do pcall(function() object:Destroy() end) end
        table.clear(self.Connections)
        table.clear(self.Tasks)
        table.clear(self.Tweens)
        table.clear(self.Instances)
    end
    local lifecycle = {State = "Running", Editable = {Theme = window.Theme,
        Interface = {ScalePreferenceMobile = window.Options.MobileSize / 100}},
        Callbacks = {}, Registry = window.Registry, Key = window.Key}
    function lifecycle:IsCurrent()
        return self.State == "Running" and not window.Destroyed and window.Registry[window.Key] == window
    end
    function lifecycle:New(class)
        local instance = root:NewInstance(class)
        return instance
    end
    function lifecycle:OnStop(callback)
        table.insert(self.Callbacks, callback)
    end
    function lifecycle:Stop()
        if self.State ~= "Running" then return end
        self.State = "Stopping"
        for _, callback in ipairs(self.Callbacks) do pcall(callback) end
        root:Destroy()
        self.State = "Stopped"
    end
    window.RuntimeLifecycle = lifecycle
    window.Resources = root
    return lifecycle, {Root = root, disconnect = function(connection)
        if connection then connection:Disconnect(); root.Connections[connection] = nil end
    end}
end
local function initializeNativeSlideInterface(window, RuntimeLifecycle, RuntimeResourceManager, UI, InterfaceRuntimeState)
    if not RuntimeLifecycle:IsCurrent() then return end
    local native = {Config = UI.Config}
    local SlideBindings = {}
local function scheduleUI(callback, seconds, scheduler)
    local owner = RuntimeResourceManager.Root
    if not RuntimeLifecycle:IsCurrent() or not owner or owner.Closed or owner.Quiesced then return nil end
    local token = {}
    owner.Tasks[token] = true
    local thread = scheduler(seconds, function()
        local ok, failure = pcall(function()
            if RuntimeLifecycle:IsCurrent() and not owner.Closed and not owner.Quiesced then callback() end
        end)
        owner.Tasks[token] = nil
        if not ok then error(failure, 0) end
    end)
    if owner.Tasks[token] then owner.Tasks[token] = thread end
    return thread
end
local function uiSpawn(callback)
    return scheduleUI(callback, nil, function(_, run) return task.spawn(run) end)
end
local function uiDefer(callback)
    return scheduleUI(callback, nil, function(_, run) return task.defer(run) end)
end
local function uiDelay(seconds, callback)
    return scheduleUI(callback, seconds, task.delay)
end
local _SlideHelpers = {}
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local GuiService = game:GetService("GuiService")
local LocalPlayer = Players.LocalPlayer
SlideBindings.GUI_NAME = "SlideGui"
local slideMobile = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local WINDOW_WIDTH, WINDOW_HEIGHT = window.Options.Width, window.Options.Height
SlideBindings.HEADER_HEIGHT = 58
SlideBindings.SIDEBAR_WIDTH = slideMobile and 194 or 212
SlideBindings.SIDEBAR_COLLAPSED = 72
local NAV_TOP, NAV_GAP = 12, 2
SlideBindings.CONFIG_FOLDER = window.Folder
SlideBindings.SESSION_START = os.clock()
SlideBindings.HEADSHOT = "rbxthumb://type=AvatarHeadShot&id=" .. LocalPlayer.UserId .. "&w=150&h=150"
local function getGuiMousePosition()
    return UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
end
local env = (getgenv and getgenv()) or _G
if not RuntimeLifecycle:IsCurrent() then return end
if window.Options.Exclusive ~= false and type(env.SlideUnload) == "function" and env.SlideUnload ~= window.Unload then
    pcall(env.SlideUnload)
end
_SlideHelpers.rgb = function(r, g, b)
    return Color3.fromRGB(r, g, b)
end
local tokens = RuntimeLifecycle.Editable.Theme
local Theme = {
    Tint = tokens.window,
    Surface = tokens.surface,
    Raised = tokens.raised,
    Border = tokens.border,
    Text = tokens.text,
    SubText = tokens.navigationText,
    Muted = tokens.dim,
    Accent = tokens.accent,
    OnAccent = tokens.dark,
    Success = tokens.success,
    Warning = tokens.warning,
    Danger = tokens.danger,
    Corner = tokens.corner,
    Shadow = tokens.shadow,
}
local WHITE = Color3.new(1, 1, 1)
SlideBindings.BLACK = Color3.new(0, 0, 0)
SlideBindings.FONT_FAMILY = "rbxasset://fonts/families/BuilderSans.json"
local Fonts = {
    Regular = Font.new(SlideBindings.FONT_FAMILY, Enum.FontWeight.Regular),
    Medium = Font.new(SlideBindings.FONT_FAMILY, Enum.FontWeight.Medium),
    SemiBold = Font.new(SlideBindings.FONT_FAMILY, Enum.FontWeight.SemiBold),
    Bold = Font.new(SlideBindings.FONT_FAMILY, Enum.FontWeight.Bold),
}
local AUTO_X, AUTO_Y = Enum.AutomaticSize.X, Enum.AutomaticSize.Y
local LEFT, RIGHT, CENTER = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextXAlignment.Center
local VERTICAL, HORIZONTAL = Enum.FillDirection.Vertical, Enum.FillDirection.Horizontal
local QUINT, QUAD, BACK, QUART = Enum.EasingStyle.Quint, Enum.EasingStyle.Quad, Enum.EasingStyle.Back, Enum.EasingStyle.Quart
local OUT, IN = Enum.EasingDirection.Out, Enum.EasingDirection.In
local screen
_SlideHelpers.tween = function(inst, duration, goal, style, direction, delay)
    local root = RuntimeResourceManager.Root
    if RuntimeLifecycle.State ~= "Running" or not root or root.Closed or root.Quiesced or not inst or type(goal) ~= "table" then return nil end
    local seconds = math.max(tonumber(duration) or 0, 0)
    local tweenInfo = TweenInfo.new(seconds, style or QUINT, direction or OUT, 0, false, math.max(tonumber(delay) or 0, 0))
    local tween = root:CreateTween(inst, tweenInfo, goal)
    if tween then tween:Play() end
    return tween
end
_SlideHelpers.initializeStyle = function(callback)
    callback()
end
_SlideHelpers.create = function(className, props, children)
    local inst = RuntimeLifecycle:New(className)
    if slideMobile and props.TextSize and (className == "TextLabel" or className == "TextBox" or className == "TextButton") then
        props.TextSize = props.TextSize <= 17 and math.floor(props.TextSize * 1.18 + 0.5) or props.TextSize
    end
    if inst:IsA("GuiObject") then
        inst.BorderSizePixel = 0
    end
    for key, value in pairs(props) do
        if key ~= "Parent" then
            if type(value) == "string" and (key == "Color" or string.sub(key, -6) == "Color3") then
                local color = Theme[value]
                assert(color ~= nil, "Unknown theme key: " .. tostring(value))
                inst[key] = color
            else
                inst[key] = value
            end
        end
    end
    for _, child in ipairs(children or {}) do
        child.Parent = inst
    end
    if props.Parent then
        inst.Parent = props.Parent
    end
    return inst
end
_SlideHelpers.text = function(props, children)
    props.BackgroundTransparency = props.BackgroundTransparency or 1
    props.FontFace = props.FontFace or Fonts.Regular
    props.TextColor3 = props.TextColor3 or "Text"
    props.TextSize = props.TextSize or 14
    props.TextXAlignment = props.TextXAlignment or LEFT
    return _SlideHelpers.create("TextLabel", props, children)
end
_SlideHelpers.button = function(props, children)
    props.Text = props.Text or ""
    props.AutoButtonColor = false
    return _SlideHelpers.create("TextButton", props, children)
end
_SlideHelpers.corner = function(radius)
    return _SlideHelpers.create("UICorner", { CornerRadius = UDim.new(0, radius) })
end
_SlideHelpers.round = function()
    return _SlideHelpers.create("UICorner", { CornerRadius = UDim.new(1, 0) })
end
_SlideHelpers.pad = function(top, right, bottom, left)
    return _SlideHelpers.create("UIPadding", {
        PaddingTop = UDim.new(0, top),
        PaddingRight = UDim.new(0, right or top),
        PaddingBottom = UDim.new(0, bottom or top),
        PaddingLeft = UDim.new(0, left or right or top),
    })
end
_SlideHelpers.list = function(direction, padding, props)
    local p = props or {}
    p.FillDirection = direction
    p.Padding = UDim.new(0, padding)
    p.SortOrder = Enum.SortOrder.LayoutOrder
    return _SlideHelpers.create("UIListLayout", p)
end
_SlideHelpers.formatDuration = function(seconds)
    local s = math.floor(seconds)
    return string.format("%02d:%02d:%02d", math.floor(s / 3600), math.floor(s % 3600 / 60), s % 60)
end
SlideBindings.connections = {}
local function connect(signal, callback)
    local root = RuntimeResourceManager.Root
    if not RuntimeLifecycle:IsCurrent() or not root or root.Closed or root.Quiesced then return nil end
    local connection = root:Track(signal:Connect(callback))
    SlideBindings.connections[#SlideBindings.connections + 1] = connection
    return connection
end
RuntimeLifecycle:OnStop(function()
    if screen then pcall(function() screen:Destroy() end) end
end)
_SlideHelpers.lightStroke = function(parent, transparency, thickness)
    local s = _SlideHelpers.create("UIStroke", {
        Parent = parent,
        Color = WHITE,
        Transparency = transparency or 0.84,
        Thickness = thickness or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    })
    _SlideHelpers.create("UIGradient", {
        Parent = s,
        Rotation = 35,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.45, 0.7),
            NumberSequenceKeypoint.new(1, 0.4),
        }),
    })
    return s
end
_SlideHelpers.sheen = function(parent, radius, height, strength)
    return _SlideHelpers.create("Frame", {
        Parent = parent,
        ZIndex = 0,
        Size = UDim2.new(1, 0, 0, height),
        BackgroundColor3 = WHITE,
    }, {
        _SlideHelpers.corner(radius),
        _SlideHelpers.create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(strength, 1) }),
    })
end
_SlideHelpers.bottomLeftRounded = function(parent, color, transparency, radius)
    parent.ClipsDescendants = true
    return _SlideHelpers.create("Frame", {
        Parent = parent,
        ZIndex = 0,
        Position = UDim2.fromOffset(0, -radius),
        Size = UDim2.new(1, radius, 1, radius),
        BackgroundColor3 = color,
        BackgroundTransparency = transparency,
    }, { _SlideHelpers.corner(radius) })
end
_SlideHelpers.shadow = function(parent, radius)
    for _, spec in ipairs({ { 4, 0.8, 3 }, { 10, 0.88, 7 }, { 20, 0.94, 12 } }) do
        local spread, transparency, offsetY = spec[1], spec[2], spec[3]
        _SlideHelpers.create("Frame", {
            Parent = parent,
            ZIndex = 0,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, offsetY),
            Size = UDim2.new(1, spread * 2, 1, spread * 2),
            BackgroundColor3 = SlideBindings.BLACK,
            BackgroundTransparency = transparency,
        }, { _SlideHelpers.corner(radius + spread) })
    end
end
SlideBindings.noFade = setmetatable({}, { __mode = "k" })
_SlideHelpers.addFade = function(entries, inst, prop)
    local value = inst[prop]
    if value < 1 then
        table.insert(entries, { inst, prop, value })
    end
end
_SlideHelpers.collectFade = function(root)
    local entries = {}
    local function walk(parent)
        for _, inst in ipairs(parent:GetChildren()) do
            if SlideBindings.noFade[inst] then
                continue
            end
            if inst:IsA("GuiObject") then
                if inst.Visible and not (inst.ClipsDescendants and inst.AbsoluteSize.Y < 1) then
                    _SlideHelpers.addFade(entries, inst, "BackgroundTransparency")
                    if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
                        _SlideHelpers.addFade(entries, inst, "TextTransparency")
                        _SlideHelpers.addFade(entries, inst, "TextStrokeTransparency")
                    elseif inst:IsA("ImageLabel") or inst:IsA("ImageButton") or inst:IsA("ViewportFrame") then
                        _SlideHelpers.addFade(entries, inst, "ImageTransparency")
                    end
                    walk(inst)
                end
            elseif inst:IsA("UIStroke") then
                _SlideHelpers.addFade(entries, inst, "Transparency")
            end
        end
    end
    walk(root)
    return entries
end
local R1, R2 = UDim.new(0, 1), UDim.new(0, 2)
_SlideHelpers.arc = function(ring, clip, cx, cy, d, x, y, w, h)
    ring(cx - x, cy - y, d, d, nil, clip(x, y, w, h))
end
SlideBindings.ICONS = {
    home = function(ring)
        ring(4, 4, 4, 4, R2)
        ring(12, 4, 4, 4, R2)
        ring(4, 12, 4, 4, R2)
        ring(12, 12, 4, 4, R2)
    end,
    aimbot = function(ring, fill)
        ring(8, 8, 10, 10)
        fill(8, 8, 2, 2)
        fill(8, 1, 2, 4)
        fill(8, 15, 2, 4)
        fill(1, 8, 4, 2)
        fill(15, 8, 4, 2)
    end,
    trigger = function(ring, fill)
        ring(8, 8, 13, 13)
        fill(8, 8, 4, 4)
    end,
    eye = function(ring, fill, clip)
        _SlideHelpers.arc(ring, clip, 8, 13, 18, -4, -4, 24, 12)
        _SlideHelpers.arc(ring, clip, 8, 3, 18, -4, 8, 24, 12)
        fill(8, 8, 5, 5)
    end,
    world = function(ring, fill)
        ring(8, 8, 13, 13)
        fill(8, 8, 12, 2)
        ring(8, 8, 5, 13)
    end,
    bubbles = function(ring, fill)
        ring(6, 10, 9, 9)
        ring(12, 5, 5, 5)
        ring(13, 13, 4, 4)
        fill(4.5, 8, 2, 2)
    end,
    player = function(ring, _, clip)
        ring(8, 4.5, 6, 6)
        _SlideHelpers.arc(ring, clip, 8, 17, 13, -4, 0, 24, 15)
    end,
    players = function(ring, _, clip)
        ring(6.5, 5, 5.5, 5.5)
        _SlideHelpers.arc(ring, clip, 6.5, 17, 12, -4, 0, 21, 15)
        ring(12, 4, 4.5, 4.5)
        _SlideHelpers.arc(ring, clip, 12.5, 15, 9, 10.5, 0, 10, 13)
    end,
    rage = function(_, fill)
        fill(9, 4.4, 2, 9, 40, R1)
        fill(8, 8, 6, 2, 0, R1)
        fill(7, 11.6, 2, 9, 40, R1)
    end,
    settings = function(_, fill)
        fill(8, 3, 14, 2)
        fill(8, 8, 14, 2)
        fill(8, 13, 14, 2)
        fill(5, 3, 4, 4)
        fill(11, 8, 4, 4)
        fill(6, 13, 4, 4)
    end,
    gear = function(ring, fill)
        ring(8, 8, 7, 7)
        for i = 0, 7 do
            local angle = i * math.pi / 4
            fill(8 + math.cos(angle) * 6, 8 + math.sin(angle) * 6, 3, 3, math.deg(angle), R1)
        end
    end,
    silent = function(ring, fill)
        ring(8, 8, 12, 12)
        fill(8, 8, 3, 3)
        fill(12, 4, 8, 2, -45)
    end,
    hitbox = function(ring)
        ring(8, 8, 13, 13, R2)
        ring(8, 8, 5, 5, R1)
    end,
    gun = function(_, fill)
        fill(8.5, 5.5, 13, 4, 0, R1)
        fill(5, 10.5, 4, 7, 15, R1)
        fill(9.5, 8.5, 3, 2, 0, R1)
    end,
    sun = function(ring, fill)
        ring(8, 8, 6, 6)
        for i = 0, 7 do
            local angle = i * math.pi / 4
            fill(8 + math.cos(angle) * 6.5, 8 + math.sin(angle) * 6.5, 2, 2)
        end
    end,
    camera = function(ring, fill)
        ring(8, 9, 14, 10, R2)
        ring(8, 9, 5, 5)
        fill(5, 3.5, 4, 2, 0, R1)
    end,
    speed = function(_, fill)
        fill(5, 5.5, 6, 2, 45)
        fill(5, 10.5, 6, 2, -45)
        fill(10, 5.5, 6, 2, 45)
        fill(10, 10.5, 6, 2, -45)
    end,
    jump = function(_, fill)
        fill(8, 8.5, 2, 9)
        fill(5.8, 5.2, 6, 2, -45)
        fill(10.2, 5.2, 6, 2, 45)
        fill(8, 15, 10, 2)
    end,
    fly = function(_, fill)
        fill(5.8, 6.5, 6, 2, -45)
        fill(10.2, 6.5, 6, 2, 45)
        fill(5.8, 11.5, 6, 2, -45)
        fill(10.2, 11.5, 6, 2, 45)
    end,
    noclip = function(ring, fill)
        ring(8, 8, 11, 11, R2)
        fill(8, 8, 17, 2, -45)
    end,
    pin = function(ring, fill)
        ring(8, 6.5, 10, 10)
        fill(8, 6.5, 3, 3)
        fill(8, 13.5, 2, 4)
    end,
    server = function(ring, fill)
        ring(8, 4.5, 14, 6, R2)
        ring(8, 11.5, 14, 6, R2)
        fill(4.5, 4.5, 2, 2)
        fill(4.5, 11.5, 2, 2)
    end,
    smile = function(ring, fill, clip)
        ring(8, 8, 14, 14)
        fill(5.5, 6, 2, 2.5)
        fill(10.5, 6, 2, 2.5)
        _SlideHelpers.arc(ring, clip, 8, 7, 8, -4, 9, 24, 10)
    end,
    more = function(_, fill)
        fill(3, 8, 3, 3)
        fill(8, 8, 3, 3)
        fill(13, 8, 3, 3)
    end,
    spin = function(ring, fill, clip)
        _SlideHelpers.arc(ring, clip, 8, 8, 12, -4, -4, 12, 24)
        _SlideHelpers.arc(ring, clip, 8, 8, 12, 8, -4, 12, 10)
        fill(11, 3.5, 4, 2, 30)
    end,
    search = function(ring, fill)
        ring(7, 7, 8, 8)
        fill(12, 12, 6, 2, 45)
    end,
    keyboard = function(ring, fill)
        ring(8, 8, 15, 11, R2)
        fill(5, 6.5, 2, 2, 0, R1)
        fill(8, 6.5, 2, 2, 0, R1)
        fill(11, 6.5, 2, 2, 0, R1)
        fill(8, 10.5, 7, 1.5)
    end,
    chevron = function(_, fill)
        fill(6, 8, 6, 2, 45)
        fill(10, 8, 6, 2, -45)
    end,
    close = function(_, fill)
        fill(8, 8, 12, 2, 45)
        fill(8, 8, 12, 2, -45)
    end,
    minimize = function(_, fill)
        fill(8, 8, 10, 2)
    end,
    clock = function(ring, fill)
        ring(8, 8, 12, 12)
        fill(8, 6, 2, 5)
        fill(10, 8, 5, 2)
    end,
    signal = function(_, fill)
        fill(3, 12, 3, 4, 0, R1)
        fill(8, 10, 3, 8, 0, R1)
        fill(13, 8, 3, 12, 0, R1)
    end,
    activity = function(_, fill)
        fill(2, 8, 2, 6)
        fill(6, 8, 2, 12)
        fill(10, 8, 2, 8)
        fill(14, 8, 2, 4)
    end,
}
_SlideHelpers.makeIcon = function(name, parent, colorKey)
    local builder = SlideBindings.ICONS[name]
    local root = _SlideHelpers.create("Frame", { Parent = parent, Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1 })
    if not builder then
        local icon = _SlideHelpers.create("ImageLabel", {
            Parent = root, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            Image = Slide:GetIcon(name), ImageColor3 = Theme[colorKey] or colorKey or Theme.SubText,
            ScaleType = Enum.ScaleType.Fit,
        })
        Slide:ResolveIconAsync(name, function(value)
            if icon.Parent then icon.Image = value end
        end)
        return root, function(color, duration)
            _SlideHelpers.tween(icon, duration or 0, {ImageColor3 = color})
        end
    end
    local strokes, fills = {}, {}
    local function ring(x, y, w, h, radius, parent)
        local f = _SlideHelpers.create("Frame", {
            Parent = parent or root,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(x, y),
            Size = UDim2.fromOffset(w, h),
            BackgroundTransparency = 1,
        }, { _SlideHelpers.create("UICorner", { CornerRadius = radius or UDim.new(1, 0) }) })
        table.insert(strokes, _SlideHelpers.create("UIStroke", { Parent = f, Color = colorKey, Thickness = 1.5 }))
    end
    local function fill(x, y, w, h, rotation, radius, parent)
        table.insert(fills, _SlideHelpers.create("Frame", {
            Parent = parent or root,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(x, y),
            Size = UDim2.fromOffset(w, h),
            Rotation = rotation or 0,
            BackgroundColor3 = colorKey,
        }, { _SlideHelpers.create("UICorner", { CornerRadius = radius or UDim.new(1, 0) }) }))
    end
    local function clip(x, y, w, h)
        return _SlideHelpers.create("Frame", {
            Parent = root,
            Position = UDim2.fromOffset(x, y),
            Size = UDim2.fromOffset(w, h),
            BackgroundTransparency = 1,
            ClipsDescendants = true,
        })
    end
    builder(ring, fill, clip)
    local function paint(color, duration)
        for _, s in ipairs(strokes) do
            _SlideHelpers.tween(s, duration or 0, { Color = color })
        end
        for _, f in ipairs(fills) do
            _SlideHelpers.tween(f, duration or 0, { BackgroundColor3 = color })
        end
    end
    return root, paint
end
local slideMobileToggle
SlideBindings.toggleMeta = {}
SlideBindings.moduleOrder = {}
SlideBindings.bindIds = {}
SlideBindings.independentKeys = {}
SlideBindings.independentOrder = {}
SlideBindings.independentHeld = {}
SlideBindings.KeybindManager = {Capture = nil}
function SlideBindings.KeybindManager:Begin(callback)
    if self.Capture then return false end
    self.Capture = callback
    return true
end
function SlideBindings.KeybindManager:Handle(input)
    if not self.Capture then return false end
    local name = _SlideHelpers.inputName(input)
    if not name then return true end
    local capture = self.Capture
    self.Capture = nil
    capture(name)
    return true
end
function SlideBindings.KeybindManager:Cancel()
    self.Capture = nil
end
SlideBindings.slideSettingsKey = "interface.slide.flags"
SlideBindings.savedSlideFlags = native.Config:GetStored(SlideBindings.slideSettingsKey)
if type(SlideBindings.savedSlideFlags) ~= "table" then SlideBindings.savedSlideFlags = {} end
if SlideBindings.savedSlideFlags.ui_mobile_opacity == nil then
    local previous = native.Config:GetStored("interface.menu_opacity")
    if type(previous) == "number" and previous == previous and math.abs(previous) < math.huge then
        SlideBindings.savedSlideFlags.ui_mobile_opacity = math.clamp(math.floor((1 - math.clamp(previous, 0, 1)) * 100 + 0.5), 0, 100)
    end
end
SlideBindings.slidePreferences = {ui_menu_key = true, ui_navcollapsed = true, ui_watermark = true, ui_keybindlist = true, ui_notifications = true, ui_mobile_opacity = true}
local function normalizeKeybindInput(value)
    if typeof(value) == "EnumItem" then
        local mouse = value.EnumType == Enum.UserInputType and value.Name:match("^MouseButton(%d+)$")
        value = mouse and ("MB" .. mouse) or value.Name
    end
    if type(value) ~= "string" then return "None" end
    return value
end
local function isValidKeybindInput(value)
    if type(value) ~= "string" then return false end
    if value == "None" or value == "MB1" or value == "MB2" or value == "MB3" then return true end
    local ok, result = pcall(function() return Enum.KeyCode[value] end)
    return ok and result ~= nil and value ~= "Unknown"
end
local function isValidMenuKeybind(value)
    if not isValidKeybindInput(value) or value == "None" or value:match("^MB%d+$") then return false end
    return not (value:match("^Button") or value:match("^DPad") or value:match("^Thumbstick"))
end
local function areFlagValuesEqual(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for key, value in pairs(a) do if b[key] ~= value then return false end end
    for key, value in pairs(b) do if a[key] ~= value then return false end end
    return true
end
local Store = {Values = {}, Defaults = {}, Subscribers = {}, All = {}, Bindings = {}, Preferences = {}, Multi = {}}
local Flags = Store.Values
function Store:Subscribe(id, callback, renderer)
    local listeners = self.Subscribers[id]
    if not listeners then listeners = {}; self.Subscribers[id] = listeners end
    local entry = {Callback = callback, Renderer = renderer == true}
    listeners[#listeners + 1] = entry
    return function()
        local index = table.find(listeners, entry)
        if index then table.remove(listeners, index) end
    end
end
function Store:SubscribeAll(callback)
    self.All[#self.All + 1] = callback
    return function()
        local index = table.find(self.All, callback)
        if index then table.remove(self.All, index) end
    end
end
local function normalizeMulti(value)
    local result = {}
    if type(value) ~= "table" then return result end
    for key, selected in pairs(value) do
        if type(key) == "number" then
            local item = type(selected) == "table" and (selected.Value or selected.Name or selected.Label) or selected
            if item ~= nil then result[tostring(item)] = true end
        elseif selected == true then
            result[tostring(key)] = true
        elseif selected ~= false and selected ~= nil and type(selected) == "string" then
            result[selected] = true
        end
    end
    return result
end
function Store:Publish(id, value, force, info)
    if self.Multi[id] then value = normalizeMulti(value) end
    if not force and areFlagValuesEqual(self.Values[id], value) then return false end
    self.Values[id] = type(value) == "table" and table.clone(value) or value
    info = info or {Flag = id, Source = "code"}
    for _, listener in ipairs(table.clone(self.Subscribers[id] or {})) do
        if listener.Renderer or not info.Silent then
            listener.Callback(self.Values[id], listener.Renderer and info.Source == "init", info)
        end
    end
    for _, callback in ipairs(table.clone(self.All)) do callback(id, self.Values[id], info) end
    return true
end
local function loadPreference(id, default)
    local value = native.Config:GetStored("interface.slide." .. id)
    if value == nil then value = SlideBindings.savedSlideFlags[id] end
    if value == nil or type(value) ~= type(default) then return default end
    if id == "aimbot_type" then
        return (value == "Camera" or (value == "Mouse" and not slideMobile)) and value or default
    elseif id == "ui_mobile_opacity" then
        return value == value and math.abs(value) < math.huge and math.clamp(value, 0, 100) or default
    elseif id == "ui_menu_key" then
        return isValidMenuKeybind(value) and value or default
    elseif type(default) == "string" and default == "Toggle" then
        return (value == "Toggle" or value == "Hold") and value or default
    elseif type(default) == "string" and default == "None" then
        return isValidKeybindInput(value) and value or default
    end
    return value
end
_SlideHelpers.loadSlidePreference = loadPreference
function Store:Register(id, default, renderer)
    if self.Defaults[id] == nil then self.Defaults[id] = default end
    if self.Values[id] == nil then self.Values[id] = loadPreference(id, default) end
    if SlideBindings.independentKeys[id] and type(self.Values[id]) == "string" and not isValidKeybindInput(self.Values[id]) then
        self.Values[id] = default
    end
    if self.Multi[id] then self.Values[id] = normalizeMulti(self.Values[id]) end
    if not self.Preferences[id] then
        local flag = "interface.slide." .. id
        self.Preferences[id] = flag
        local function validate(value)
            if type(value) ~= type(default) then return false end
            if id == "ui_mobile_opacity" then return value == value and math.abs(value) < math.huge, math.clamp(value, 0, 100) end
            if id == "aimbot_type" then return value == "Camera" or (value == "Mouse" and not slideMobile), value end
            if id == "ui_menu_key" then return isValidMenuKeybind(value), value end
            if type(default) == "string" and default == "Toggle" then return value == "Toggle" or value == "Hold", value end
            if type(default) == "string" and default == "None" then return isValidKeybindInput(value), value end
            return true, value
        end
        native.Config:Register(flag, "SlidePreference", function() return self.Values[id] end,
            function(value) self:Publish(id, value); return true end, validate)
        native.Config.ByFlag[flag].Waiting = false
    end
    if type(renderer) == "function" then
        self:Subscribe(id, renderer, true)
        renderer(self.Values[id], true)
    end
end
function Store:Bind(id, getter, setter, flags)
    assert(not self.Bindings[id], "Duplicate flag binding " .. tostring(id))
    self.Bindings[id] = {Get = getter, Set = setter, Flags = table.clone(flags)}
    local function refresh()
        local value = getter()
        if value ~= nil then self:Publish(id, value) end
    end
    for _, flag in ipairs(flags) do
        native.Config:Subscribe(flag, refresh)
    end
    refresh()
end
function Store:Set(id, value, options)
    if type(id) ~= "string" then return false end
    if type(options) == "boolean" then options = {Silent = options} end
    options = options or {}
    if self.Multi[id] then value = normalizeMulti(value) end
    local info = {Flag = id, Source = options.Source or "code", Silent = options.Silent == true}
    if SlideBindings.bindIds[id] or SlideBindings.independentKeys[id] or id == "ui_menu_key" then
        value = normalizeKeybindInput(value)
        if not isValidKeybindInput(value) then return false end
        if id == "ui_menu_key" and not isValidMenuKeybind(value) then return false end
        if (SlideBindings.bindIds[id] or SlideBindings.independentKeys[id]) and value ~= "None" and value == self.Values.ui_menu_key then return false end
    end
    local binding = self.Bindings[id]
    if binding then
        local accepted = binding.Set(value)
        local current = binding.Get()
        if current ~= nil then self:Publish(id, current, nil, info) end
        if accepted == false then return areFlagValuesEqual(current, value) end
        return true
    end
    if areFlagValuesEqual(self.Values[id], value) then return true end
    if (SlideBindings.bindIds[id] or SlideBindings.independentKeys[id] or id == "ui_menu_key") and value ~= "None" then
        for other in pairs(SlideBindings.bindIds) do
            if other ~= id and self.Values[other] == value then self:Set(other, "None", {Source = "code"}) end
        end
        for other in pairs(SlideBindings.independentKeys) do
            if other ~= id and self.Values[other] == value then self:Set(other, "None", {Source = "code"}) end
        end
    end
    self:Publish(id, value, options.Force, info)
    local flag = self.Preferences[id]
    if flag and options.Save ~= false then native.Config:Changed(flag, false) end
    return true
end
_SlideHelpers.registerControl = function(id, default, renderer) Store:Register(id, default, renderer) end
_SlideHelpers.setFlag = function(id, value) return Store:Set(id, value, {Source = "user"}) end
SlideBindings.MOUSE_NAMES = {
    [Enum.UserInputType.MouseButton1] = "MB1",
    [Enum.UserInputType.MouseButton2] = "MB2",
    [Enum.UserInputType.MouseButton3] = "MB3",
}
_SlideHelpers.inputName = function(input)
    if input.UserInputType == Enum.UserInputType.Keyboard then
        return input.KeyCode.Name
    end
    return SlideBindings.MOUSE_NAMES[input.UserInputType]
end
screen = _SlideHelpers.create("ScreenGui", {
    Name = SlideBindings.GUI_NAME,
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 999,
})
RuntimeLifecycle.SlideScreen = screen
local Logo = {
    file = SlideBindings.CONFIG_FOLDER .. "/logo_mark.png",
    ratio = 192 / 131,
    marks = {},
    asset = window.Options.Logo and normalizeAsset(window.Options.Logo) or nil,
    data = "iVBORw0KGgoAAAANSUhEUgAAAMAAAACDCAYAAADbEBTFAAAQvUlEQVR42u2de5DkVXXHP9+enlWEDQQfvBbRmCIJhoeyIFnktdRKUGOkSgVRKxIBK/JOKSSBylIBBCFSCcFCieEVSkKEJGACYRXFLUTkEVAoQCuYBcICigWsLhF3uk/+uPfu3O3tx697+vHr7nOqplhmZ2an+/c9537Pueecr5hCMzMBFUBAXVIdt2nDQEVSXVMIeiTVGv5uK2BHYCdge2AxsCh9fXSUlj+6wD+v7Ous4XODfgbW4ndR9vdq8j29/F4q8J4U+dn9fm/y9/9l4F5JDzKEN780wM9Bb2bbAO8ADgb2A3aNwK94bJwa+xJwoqYF+GY2AxwKfBg4DNihybfVY6Qwx8dEWyV+nKMJBf9MBvzFwEeB44G9GsBej6dg/uE2+ZYC3c80qVHfzBYBxwF/CvxGwwuvONg9DwZerk5g1K+Z2buB87KIX4uAd47vlgJhBXhIEwL+qqQ5M/t14ELg2PhXcxnfc3Mjy/F+CRxcnSDwLwOuJFR0Ul2/6s/brQH8tYiLYyXdWxlnvh9pz5yZHQt8K4Lfo75bK0vgv0DSdWY2qwlIds8GVmZHmwPfrZnNRfD/h6T3mlkVqGlMwZ8i/8XAafHFzXhlx61D0vs4sBRYR+gIqI9jtEzgv8DB79Zl0vtBSS8G7If+r+qYJrwnAWcAG4BZf8ZuBXj/xyU9kDBEgSavUtb5zexQ4OvxhXnkdyvC+y+SdHoj+MfGAcysEo+x7YAH4n894XXrFPlngG9IWrEx6ZWssSloXCo+BlxD6NqsO/jdOiS9M8ATwEcihuqN4GdMQJSS3pXAiizpdXPrlPR+QNJPYgCttxtgKDvvXwGs8oqPWxe8/xhJVzXj/WPhABnvfwPwoPN+ty7Af4mkUzqBv7QO0HDZdSvw+1lS4+bWLum9gzD41JL3j0MOkMB/VgS/8363Iknvk8BRKQ/oBP5SngAN9f5vOO93K5D0pum+AyXdnU8EUmA2smy8v25mrweu9uktty6oz4kR/NWi4C8jBUr1/isJK0q83u9WJOm9XNLlRZLe0lKgrM/nM4SprjkfaHErEPm/CxyUaFAR3l86B8h4/zJgdXY6OfVxa9fe/CywVNLTadMbPW7yGnXJU8DWwP3Am536uBVIegGWS1rdTdJbxhxgJnruP0Tw1xz8bgWoz6kR/NVewT9yB8h4/6nAEV7vdyuY9H5Z0qW9JL2loUAZ718K3JUNsjvvd2sH/u8BB/Sa9JbCATLevyVwH/OrTJz6uLUD/5PAOyU91WvSWxYKlHj/FxtWmbi5NSa8GyL4/wd4Vz/BPxIHyHj/8cDRXu93a5PsijDzvRo4QNIPI3Xum6CJRsT794hcbtZ5v1uTEmfa4/or4Hzg3Bg0K/1W89EIFFpeBdwDvHXKWpxdc6Az6HMs3AacKen+XNKo3/94dQQtzpdG8E8q9bFsDTtZNPNTrnUQTlR8PWHjx2WSViXKHIfZ64P6x4fJ+48BrphA8NezKlalQzWjjCeSmuiXtdMX61eQWA+sBX4AfBP4pqQ1eaVw0AKGGpYan5ntHnn/ogmKiOkGMj+6XwQeBh4CHgPWAD8lrON7pYBonHUQnWv2tZ0+txAK1u7nqcDXWpstzT+X9EKTlngt5Ha3NA7QgvdPQr2/1uDETwC3ArcA90h6zplNd8WRUUnWVofE+/92Qnh/WrmRIv7twOWEjcPrG2eaGyKgJ8FN3k9JNqxoP/R6f/zvxyzYBhtvm8v+fHsc2dwkisUPT3bHLAMfJO//HeBeYIsxV2FMJ9f/AmdI+krOV/vRk+I2IQ6Q8f4qcDdBqG5c6/2WbRy4kTB3+uywEzU3BioYPAjeXwMujuCfG2PwJ76/UtIHIvirkuoOfrdW2Txm9qEx5/31jPMfl3F8b9hzCtSR978F+C9gqzFawNuK8x8v6e/NbFbSBoeLU6C2/f1mNgt8Bfg1xnePZwL/eQ5+d4Buef+FwL5jzPuTnM4qSWfFUu6cw8QpUJEW5yOAfxnjy66U9P4C2B14ahi9KG5jfAJE3l8zszcCX2a+ZMgY75o5X9KT2dSam58Abev9RlBpP3CM6/0J/M8Av0XoUjS/3PIToAjvPzeCf27Moz/AFZJ+nu0odfMToC3vP5zQATkJTW41YE/gUef+7gBFpIt2IEiWvn7MpYsS/fk+8DYC+q3P61+8QW4ABYt+PKdqj5Klc2Z2DUG/a9znepMD3CPJFlr6jAGiImkuPiCnUgOW0mqm/zuoeYDU3/+XBB2mSRptfLQf0T5Sp3r83HbxpFzc4iSwAp9b6DRY0YkuW2BhxAqyDCswFdfq9abmxF8AayX9NAWrXhfkVrvk/XNmdjBw9gTt8Uxv8tqFtoGEP9rbCfuOlgNvIdyKu/XfXjCzR4GbgKslPdfL5gh1yftfG3n/ThMkWZoo3BGS/q3bSJL1QO1EuAk/qsn74gl1fwNWI26fA86W9MWE1aKUqNqFdNGcmV0JLJnQfT5bdEsBMvDvBdwM7BwDw1w2Myxf+zjQm/s6QUP6MjPbXdIJsXO30JBSpYuVJqcD753AFebpTVrSSzXMzJYQBuJ3JuyxVAwsvgtoOPuEqtkO0U+Z2XnxBC8UdCoFef/+wGcnfJPbW7t9ADHCXAJsHx/ArONyZM6Qqnd/YWb7xXuqmZ4dIItw2xJanGcmtKad3oN94htW66IHas8o7FFz8JfqTuusfrRCVDLpojdO8ArzlOD/NrBb5vxF3rc/9JUnpbKZ+CyWm9mSGKTUtQNkvP9k4P1TsMI8ccajI62pFMwb3lY2uVk/BajHgsbSIjS/0ob37w1cNCUbnNPrO8bMto5q9SrgANs45kpb1NilSHCqNLnNNDNbHHn/oinpZVF09O0I6oOd5hqUbTN2K6ct6iUHSEMglxGki6ZJsrQSj8/PmNlvJkGGDg7wgOcApbXnu3KAjPd/EvjIFEqWptXfWwJXpeVXLahQutm9PhN3cCsXnX24SHCqNPD+PYG/mTLllsY3rwbsD/xdvFDZbN9nvP2dkfQwcE38Pt8cQWkGm54gaA50bEOppIdrZq8GrgVePeU97DPx9PuUmZ0ThZjVhA7V4+dOAx4h3AO4E4zeAQRcL+mVyGo6ngD5KsPfdclSYP5W8SwzuziuQqynjdf50IykF4HDY8SZjQ/B1yYykupPBXgZ+EIM7PWiTW6HAH+S7cVxm3eC08zs381sh5QYp9MgOkUlbpE4kLAZoxJPEXcERnKXc0F8HoVao1OkPzXrrnPb3AneA9xrZkdmp0EladZGJ3hJ0nHAIYQtGZXsZtIdYTgLzb4NnB9bWgq1oCte/DwC7NhmMsff4PmiwC3AOZLubhADSZSoFj93GHAy8O4mq9bd+s/7nwX2lvRMN4MxMrNdCIJui90BCvWfp1Pza4Q+qdsk/TK7SJyNM6rJEZYBnyY0zTXTF3Nb+DaPCnCopDu6HWiSmW1FmIfdyftauj4NAH4E3ADcIOmB7FRYFCeTNsT/PzB2Ka5o8XPc6HmR8RmSLkx3WXTbQhonvT5OkPFc5O9rYUfIxfDqwJ3APwE3S3o6c4bZzBGOBj5HGMCZ86LDgsF/g6QP9gJ+spvOnQlyRjv4+7ogGaVkLwGrojPcLumlhp6r7Qnqkn/gJ8GCVtk8BuxDKH3SyzIzZXOtuwKfBw4CXtMFFernao1+rOEYlqp6K0ewhlN0TUycbyIIha9PkSrKx57sJ0FPAedXwH6SftDrSpScAm3Mms1sR+YFLlQQ1GoCSA1o/8xCVc9V4OdYi9fUKQjk31fLhu23iCBfI+mFXGTPzC4FTvCToGvq8zFJ1/ZKfTaLZvnljr/HQ9tqljpQ7wL2cycoDP5LJZ20UPA3jcIuBDd4ZfQmS4b3Bb7L+GqqDbP6djfh1r1OH/SZveQ5+pMg5WCrgQP8FGjb5fkCsFTSml62wDEknWC3Lp9BpEP/6cM1bZPeSuT9a1ILSlmFst16o0WP+ancts9npaRbI++vlVkp3q03W+8O0BL8t0j6q9hzVSujTKrbwvOwbZwCbcb7ZwhqnX8UizP1fktXuQNQutWM7gDzjYcbgA9Jen5QslXuAOWpcBzuFGizkufJku7uN+93ByhPCTQN1OwP7O3zAsD8ZdfVcd//gi+7/B6gxPpWcczyO8AyvwPY+Pq/D/weod+nPkjJWj8BRgf+tIfpXAf/JpNd64AjJf3fMMTK3QFGQHtiz9UGMzsFONPBv0mL8yck/bCfl13uACWI+FG2pxKTuVkz+2vml5BVnPdTBS6SdMMgk95S5wCddrkzXnX9tFzM8odpZocD5wJv98i/Ce//NkFZs7IQ3d+xcoCsJVgx2alP6AmwLXAYcGx8yD4TvCnvf45QBXtmUPV++iSU3bcOyDQQkl9tx88vBl6VXQhZi+Eb0Xxaq+ggS7cDL1YwcCwCtibM/O4RE9xlwBsaLnlm/LJrY9n3aElrFzLZNRYO0Dh0Y2bbRHAcBOxFEDXYNhsptB4mvdpNp7VTZy/ydUWcYpZ5ydXGo55Maw2nPlSB0yV9a9D1/pFSoER1sl05+wCfAN7H5A7i17Mj3vcANU96/1nSkaMC/1AcoGHeeF/gzwnicmoClEnZSu1g75z0PgrsS9joYMNKeof6oLKRv9cA5wCnNOzLdDownbz/FeAdkh4eBe8fSg6QKc7sBvwjoeyXA9/XgEwv7/9kBP/IqM9AHSAD/3LgqzGxTbzP5119o8O1ZQD/QChQBv4VwM0ExRmveXvknyGsfzkoUaFR8f6BOUDG+fci7MncMuvxcGOqL7ueJ6wvf6pfGx0oUy9QGlkzs9cB/xrB730unvQmB/hoBP9MmW78K32u8xtBYPtNUyiz6tY66T1T0qphNrkN+wRIgx0XEvbf+7JXtwT+myR9dhAbHUqRA2RJ74dj9Hfwu6W878exyW1dWffOqk9J7x6E3ZbTrjHsNs/7a8ABku4Z9WXXQChQ5P0WRfa+StAUcI0xt1TyPCmCv1pW8PfsANlAdx24CtjVk163jP5eIenyslx2DeIESEnvSuD9zvvdsqT3QeCEOPtcm7iuxSzpfV+U/Znzpjbn/fFjPWF9+Y/KdNnVtxMgvqi5qCd2TZbtO/g9+leA4yL4q+My3lrpdmDdzLYk6OJuzabC0W7TzfsvkXT9OPD+nihQRn2uA45y3u+WYeA7hCY3ytLk1tcTIAP/px38bg1J79OEDc61UU52DewEyC67VgC3Oe93y2r964Dlku4v82VXzw6QCbjtAtwHvNZ5v4M/A/97JN05bry/EAWKSa/MbBHhpvd13tvvnD+C/yfAu8Yd/J1ygHSkXQbs4ze9THudP+V9DwEHSvreuIO/pQNkSe+JwB970jv1lEfx+V9HaHBL25vnmLT9NVnS+07gjsxRPOllKqWbKsCLwJ9J+lLjrqeJcoA41miEPZb3EfZbOu+fvohPRndvBM6Q9HjCx7iVOimyFiVbTa541C3xbQ5TxfHTs07P+y7gXEm35sxg0l54zusrkfp8HjjEef9UNK+l072SPevVhLaGGxsWGteYVJHmrN6/I+Fmb4NPdjGpz7sZnV0LfA24VtKdzRYaT6pV5xmQJYGyR4DdHCsTbT8D/pswxvp14E5J65oAvzYNEWFjDiDJzOxNwJHAdh1OACt4q9w4JtmN2ES7Hf+0EMko+vuow+tZyO9X5HdqJ+zRarRUPegmQFhG+zxBgeXHwOOSnmksfTfKOU2D/T/8WgYf9pysvwAAAABJRU5ErkJggg==",
}
function Logo.decode(data)
    local decode = (crypt and (crypt.base64decode or (crypt.base64 and crypt.base64.decode))) or base64_decode
    if decode then
        local ok, bytes = pcall(decode, data)
        if ok and type(bytes) == "string" then
            return bytes
        end
    end
    local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local lookup = {}
    for i = 1, #alphabet do
        lookup[string.byte(alphabet, i)] = i - 1
    end
    local out = {}
    for i = 1, #data, 4 do
        local a, b, c, d = string.byte(data, i, i + 3)
        local n = lookup[a] * 262144 + lookup[b] * 4096 + (lookup[c] or 0) * 64 + (lookup[d] or 0)
        local chunk = string.char(bit32.rshift(n, 16), bit32.band(bit32.rshift(n, 8), 255), bit32.band(n, 255))
        if d == 61 then
            chunk = string.sub(chunk, 1, c == 61 and 1 or 2)
        end
        table.insert(out, chunk)
    end
    return table.concat(out)
end
function Logo.mark(parent, height)
    local mark = _SlideHelpers.create("Frame", {
        Parent = parent,
        Size = UDim2.fromOffset(math.floor(height * Logo.ratio + 0.5), height),
        BackgroundTransparency = 1,
    })
    local image = _SlideHelpers.create("ImageLabel", {
        Parent = mark,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ScaleType = Enum.ScaleType.Fit,
        ImageColor3 = "Text",
        Image = Logo.asset or "",
        Visible = Logo.asset ~= nil,
    }, {
        _SlideHelpers.create("UIGradient", { Rotation = 90, Color = ColorSequence.new(WHITE, _SlideHelpers.rgb(178, 182, 192)) }),
    })
    local letter = _SlideHelpers.text({
        Parent = mark,
        Size = UDim2.fromScale(1, 1),
        Text = "S",
        FontFace = Fonts.Bold,
        TextSize = math.floor(height * 0.9),
        TextXAlignment = CENTER,
        Visible = Logo.asset == nil,
    })
    table.insert(Logo.marks, { letter, image })
    return mark
end
function Logo.load()
    local loadAsset = getcustomasset or getsynasset
    if not (loadAsset and writefile) then
        return
    end
    if Logo.asset and Logo.asset ~= "" then return end
    local ok, asset = pcall(function()
        if isfolder and makefolder and not isfolder(SlideBindings.CONFIG_FOLDER) then
            makefolder(SlideBindings.CONFIG_FOLDER)
        end
        writefile(Logo.file, Logo.decode(Logo.data))
        return loadAsset(Logo.file)
    end)
    if not ok or type(asset) ~= "string" then
        return
    end
    Logo.asset = asset
    for _, mark in ipairs(Logo.marks) do
        mark[1].Visible = false
        mark[2].Image = asset
        mark[2].Visible = true
    end
end
local Account = {
    name = LocalPlayer.DisplayName,
    handle = LocalPlayer.Name,
    avatar = SlideBindings.HEADSHOT,
    status = "online",
    watchers = {},
}
SlideBindings.STATUS_COLORS = {
    online = _SlideHelpers.rgb(35, 165, 90),
    idle = _SlideHelpers.rgb(240, 178, 50),
    dnd = _SlideHelpers.rgb(242, 63, 67),
    offline = _SlideHelpers.rgb(128, 132, 142),
}
Account.STATUSES = { "online", "idle", "dnd", "offline" }
Account.STATUS_NAMES = { online = "Online", idle = "Idle", dnd = "Do Not Disturb", offline = "Invisible" }
do
    local STATUS_FILE = SlideBindings.CONFIG_FOLDER .. "/status.txt"
    local ok, saved = pcall(function()
        return isfile and isfile(STATUS_FILE) and readfile(STATUS_FILE)
    end)
    if ok and SlideBindings.STATUS_COLORS[saved or ""] then
        Account.status = saved
    end
    function Account.setStatus(status)
        if not SlideBindings.STATUS_COLORS[status] or status == Account.status then
            return
        end
        Account.set({ status = status })
        pcall(function()
            if makefolder and isfolder and not isfolder(SlideBindings.CONFIG_FOLDER) then
                makefolder(SlideBindings.CONFIG_FOLDER)
            end
            writefile(STATUS_FILE, status)
        end)
    end
end
function Account.statusDot(avatar, size, centered)
    local dot = _SlideHelpers.create("Frame", {
        Parent = avatar,
        AnchorPoint = centered and Vector2.new(0.5, 0.5) or Vector2.new(1, 1),
        Position = centered and UDim2.fromScale(0.5, 0.5) or UDim2.new(1, 2, 1, 2),
        Size = UDim2.fromOffset(size, size),
        BackgroundColor3 = SlideBindings.STATUS_COLORS.online,
        Visible = false,
    }, { _SlideHelpers.round() })
    local ring = _SlideHelpers.create("UIStroke", { Parent = dot, Color = "Tint", Thickness = 2 })
    local cut = _SlideHelpers.create("Frame", { Parent = dot, BackgroundColor3 = "Tint", Visible = false }, { _SlideHelpers.round() })
    local function updatePointerFollowPosition()
        local alpha = avatar.ImageTransparency
        dot.BackgroundTransparency, ring.Transparency, cut.BackgroundTransparency = alpha, alpha, alpha
    end
    connect(avatar:GetPropertyChangedSignal("ImageTransparency"), updatePointerFollowPosition)
    updatePointerFollowPosition()
    return function(account)
        local status = account.status
        local color = SlideBindings.STATUS_COLORS[status or ""]
        dot.Visible = color ~= nil
        if not color then
            return
        end
        dot.BackgroundColor3 = color
        cut.Visible = status ~= "online"
        local function center(w, h)
            cut.Position = UDim2.fromOffset((size - w) / 2, (size - h) / 2)
            cut.Size = UDim2.fromOffset(w, h)
        end
        if status == "idle" then
            local moon, shift = math.floor(size * 0.75 + 0.5), math.floor(size * 0.125 + 0.5)
            cut.Position, cut.Size = UDim2.fromOffset(-shift, -shift), UDim2.fromOffset(moon, moon)
        elseif status == "dnd" then
            local bar = size % 2 == 0 and (size >= 15 and 4 or 2) or 3
            center(size - 2 * math.floor(size * 0.18 + 0.5), bar)
        else
            local hole = size - 2 * math.floor(size * 0.27 + 0.5)
            center(hole, hole)
        end
    end
end
function Account.watch(callback)
    table.insert(Account.watchers, callback)
    callback(Account)
end
function Account.set(fields)
    for key, value in pairs(fields) do
        Account[key] = value
    end
    for _, callback in ipairs(Account.watchers) do
        callback(Account)
    end
end
local TOAST_WIDTH, TOAST_HEIGHT, TOAST_LIFETIME = 320, 68, 3.4
SlideBindings.toastHolder = _SlideHelpers.create("Frame", {
    Parent = screen,
    AnchorPoint = Vector2.new(1, 1),
    Position = UDim2.new(1, -20, 1, -20),
    Size = UDim2.fromOffset(TOAST_WIDTH, 500),
    BackgroundTransparency = 1,
}, { _SlideHelpers.list(VERTICAL, 8, { VerticalAlignment = Enum.VerticalAlignment.Bottom }) })
local toastCount = 0
SlideBindings.toastPool = {}
SlideBindings.toastPool.holder = _SlideHelpers.create("Frame", { Parent = screen, Visible = false, BackgroundTransparency = 1 })
local function createToastNotification()
    local toast = {}
    toast.slot = _SlideHelpers.create("Frame", { Parent = SlideBindings.toastPool.holder, Size = UDim2.fromOffset(TOAST_WIDTH, 0), BackgroundTransparency = 1 })
    toast.card = _SlideHelpers.create("Frame", {
        Parent = toast.slot,
        Size = UDim2.fromOffset(TOAST_WIDTH, TOAST_HEIGHT),
        BackgroundColor3 = "Tint",
        BackgroundTransparency = 0.1,
    }, { _SlideHelpers.corner(14) })
    toast.scale = _SlideHelpers.create("UIScale", { Parent = toast.card })
    _SlideHelpers.lightStroke(toast.card, 0.8)
    _SlideHelpers.sheen(toast.card, 14, 34, 0.95)
    Logo.mark(toast.card, 22).Position = UDim2.fromOffset(14, 18)
    toast.pulse = _SlideHelpers.create("Frame", {
        Parent = toast.card,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(30, 29),
        BackgroundTransparency = 1,
    }, { _SlideHelpers.round() })
    toast.pulseStroke = _SlideHelpers.create("UIStroke", { Parent = toast.pulse, Thickness = 1.5 })
    toast.title = _SlideHelpers.text({ Parent = toast.card, Position = UDim2.fromOffset(58, 12), Size = UDim2.new(1, -110, 0, 18), FontFace = Fonts.SemiBold, TextTruncate = Enum.TextTruncate.AtEnd })
    toast.repeats = _SlideHelpers.text({
        Parent = toast.card,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 12),
        Size = UDim2.fromOffset(40, 18),
        FontFace = Fonts.Bold,
        TextSize = 11,
        TextColor3 = "Muted",
        TextXAlignment = RIGHT,
    })
    toast.message = _SlideHelpers.text({
        Parent = toast.card,
        Position = UDim2.fromOffset(58, 31),
        Size = UDim2.new(1, -72, 0, 17),
        TextSize = 13,
        TextColor3 = "SubText",
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local track = _SlideHelpers.create("Frame", {
        Parent = toast.card,
        Position = UDim2.new(0, 14, 1, -10),
        Size = UDim2.new(1, -28, 0, 3),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.92,
    }, { _SlideHelpers.round() })
    toast.progress = _SlideHelpers.create("Frame", { Parent = track }, { _SlideHelpers.round() })
    return toast
end
SlideBindings.MAX_TOASTS = 4
SlideBindings.activeToasts = {}
local function enforceToastLimit()
    return math.clamp(math.floor(screen.AbsoluteSize.Y * 0.5 / (TOAST_HEIGHT + 8)), 2, SlideBindings.MAX_TOASTS)
end
for _ = 1, SlideBindings.MAX_TOASTS + 3 do
    table.insert(SlideBindings.toastPool, createToastNotification())
end
local function dismissToastNotification(toast)
    if toast.dismissing then
        return
    end
    toast.dismissing = true
    local index = table.find(SlideBindings.activeToasts, toast)
    if index then
        table.remove(SlideBindings.activeToasts, index)
    end
    uiSpawn(function()
        _SlideHelpers.tween(toast.scale, 0.4, { Scale = 0.94 }, QUINT, IN)
        _SlideHelpers.tween(toast.card, 0.4, { Position = UDim2.fromOffset(TOAST_WIDTH + 30, 0) }, QUINT, IN).Completed:Wait()
        _SlideHelpers.tween(toast.slot, 0.35, { Size = UDim2.fromOffset(TOAST_WIDTH, 0) }).Completed:Wait()
        toast.slot.Parent = SlideBindings.toastPool.holder
        table.insert(SlideBindings.toastPool, toast)
    end)
end
local function showToastMessage(toast, message, color)
    toast.message.Text = message
    toast.repeats.Text = toast.count > 1 and ("x" .. toast.count) or ""
    toast.pulse.Size = UDim2.fromOffset(32, 32)
    toast.pulseStroke.Color = color
    toast.pulseStroke.Transparency = 0.2
    _SlideHelpers.tween(toast.pulse, 0.9, { Size = UDim2.fromOffset(48, 48) }, QUART, OUT, 0.1)
    _SlideHelpers.tween(toast.pulseStroke, 0.9, { Transparency = 1 }, QUART, OUT, 0.1)
    toast.progress.BackgroundColor3 = color
    toast.progress.Size = UDim2.fromScale(1, 1)
    _SlideHelpers.tween(toast.progress, TOAST_LIFETIME, { Size = UDim2.fromScale(0, 1) }, Enum.EasingStyle.Linear, OUT, 0.2)
    toast.generation = (toast.generation or 0) + 1
    local generation = toast.generation
    uiDelay(TOAST_LIFETIME + 0.2, function()
        if toast.generation == generation then
            dismissToastNotification(toast)
        end
    end)
end
local function notify(title, message, kind)
    if Flags.ui_notifications == false then
        return
    end
    local color = (kind == "success" and Theme.Success) or (kind == "warning" and Theme.Warning) or (kind == "danger" and Theme.Danger) or Theme.Accent
    for _, toast in ipairs(SlideBindings.activeToasts) do
        if toast.titleKey == title and not toast.dismissing then
            toast.count += 1
            toast.scale.Scale = 1.03
            _SlideHelpers.tween(toast.scale, 0.35, { Scale = 1 }, BACK)
            showToastMessage(toast, message, color)
            return
        end
    end
    toastCount += 1
    local toast = table.remove(SlideBindings.toastPool) or createToastNotification()
    toast.dismissing = false
    toast.titleKey = title
    toast.count = 1
    table.insert(SlideBindings.activeToasts, toast)
    while #SlideBindings.activeToasts > enforceToastLimit() do
        dismissToastNotification(SlideBindings.activeToasts[1])
    end
    toast.slot.Size = UDim2.fromOffset(TOAST_WIDTH, 0)
    toast.slot.LayoutOrder = toastCount
    toast.card.Position = UDim2.fromOffset(TOAST_WIDTH + 30, 0)
    toast.scale.Scale = 0.94
    toast.title.Text = title
    toast.slot.Parent = SlideBindings.toastHolder
    _SlideHelpers.tween(toast.slot, 0.45, { Size = UDim2.fromOffset(TOAST_WIDTH, TOAST_HEIGHT) })
    _SlideHelpers.tween(toast.card, 0.7, { Position = UDim2.fromOffset(0, 0) }, QUINT, OUT, 0.05)
    _SlideHelpers.tween(toast.scale, 0.7, { Scale = 1 }, QUINT, OUT, 0.05)
    showToastMessage(toast, message, color)
end
local function createFloatingPanel(props, radius)
    props.BackgroundColor3 = "Tint"
    props.BackgroundTransparency = 0.18
    local panel = _SlideHelpers.create("Frame", props, { _SlideHelpers.corner(radius or 10) })
    _SlideHelpers.lightStroke(panel, 0.82)
    return panel
end
local function createWatermark(options)
SlideBindings.watermark = createFloatingPanel({
    Parent = screen,
    Position = options and options.Position or UDim2.fromOffset(16, 64),
    Size = UDim2.fromOffset(0, 34),
    AutomaticSize = AUTO_X,
})
_SlideHelpers.pad(0, 14, 0, 8).Parent = SlideBindings.watermark
_SlideHelpers.list(HORIZONTAL, 10, { VerticalAlignment = Enum.VerticalAlignment.Center }).Parent = SlideBindings.watermark
Logo.mark(SlideBindings.watermark, 15).LayoutOrder = 1
local wmFps, wmPing, wmTime
do
    local wmOrder = 1
    local function createWindowMenuSeparator()
        wmOrder += 1
        _SlideHelpers.create("Frame", { Parent = SlideBindings.watermark, LayoutOrder = wmOrder, Size = UDim2.fromOffset(1, 12), BackgroundColor3 = WHITE, BackgroundTransparency = 0.88 })
    end
    local function createWindowMenuLabel(content, colorKey, font)
        wmOrder += 1
        return _SlideHelpers.text({
            Parent = SlideBindings.watermark,
            LayoutOrder = wmOrder,
            Size = UDim2.fromOffset(0, 34),
            AutomaticSize = AUTO_X,
            Text = content,
            TextColor3 = colorKey or "SubText",
            FontFace = font or Fonts.Medium,
            TextSize = 13,
        })
    end
    createWindowMenuLabel(options and options.Title or window.Options.Title, "Text", Fonts.Bold)
    createWindowMenuSeparator()
    wmFps = createWindowMenuLabel("N/A fps")
    createWindowMenuSeparator()
    wmPing = createWindowMenuLabel("N/A ms")
    createWindowMenuSeparator()
    wmTime = createWindowMenuLabel(os.date("%H:%M"))
end
    return {Frame = SlideBindings.watermark, FPS = wmFps, Ping = wmPing, Time = wmTime}
end
local watermarkView = createWatermark()
SlideBindings.heldKeys = {}
local refreshKeybindPanel
local function setHolding(id, holding)
    if not SlideBindings.toggleMeta[id] then return false end
    holding = holding == true
    if SlideBindings.heldKeys[id] == holding then return true end
    SlideBindings.heldKeys[id] = holding or nil
    local old = native.Config.SuppressSave
    native.Config.SuppressSave = true
    local applied = Store:Set(id, holding, {Source = "keybind", Save = false})
    native.Config.SuppressSave = old
    if refreshKeybindPanel then refreshKeybindPanel() end
    return applied
end
SlideBindings.keybindPanel = createFloatingPanel({
    Parent = screen,
    Position = UDim2.fromOffset(16, 112),
    Size = UDim2.fromOffset(214, 0),
    AutomaticSize = AUTO_Y,
}, 14)
do
    _SlideHelpers.sheen(SlideBindings.keybindPanel, 14, 48, 0.955)
    local keybindInner = _SlideHelpers.create("Frame", {
        Parent = SlideBindings.keybindPanel,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = AUTO_Y,
        BackgroundTransparency = 1,
    }, { _SlideHelpers.pad(12, 10, 10, 10), _SlideHelpers.list(VERTICAL, 10) })
    local keybindHeader = _SlideHelpers.create("Frame", { Parent = keybindInner, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1 })
    local keybindBadge = _SlideHelpers.create("Frame", {
        Parent = keybindHeader,
        Position = UDim2.fromOffset(2, 0),
        Size = UDim2.fromOffset(28, 28),
        BackgroundColor3 = "Accent",
        BackgroundTransparency = 0.86,
    }, { _SlideHelpers.corner(9) })
    _SlideHelpers.makeIcon("keyboard", keybindBadge, "Accent").Position = UDim2.fromOffset(6, 6)
    _SlideHelpers.text({ Parent = keybindHeader, Position = UDim2.fromOffset(40, 0), Size = UDim2.new(1, -40, 0, 15), Text = "Keybinds", FontFace = Fonts.SemiBold, TextSize = 13 })
    _SlideHelpers.text({ Parent = keybindHeader, Position = UDim2.fromOffset(40, 15), Size = UDim2.new(1, -40, 0, 13), Text = "Bound keys", TextSize = 11, TextColor3 = "Muted" })
    _SlideHelpers.create("Frame", { Parent = keybindInner, LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.92 })
    local keybindPanelBody = _SlideHelpers.create("Frame", {
        Parent = keybindInner,
        LayoutOrder = 3,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = AUTO_Y,
        BackgroundTransparency = 1,
    }, { _SlideHelpers.list(VERTICAL, 4) })
    local keybindPanelEmpty = _SlideHelpers.text({
        Parent = keybindPanelBody,
        LayoutOrder = 100000,
        Size = UDim2.new(1, 0, 0, 22),
        Text = "No keys bound",
        TextSize = 12,
        TextColor3 = "Muted",
        Visible = false,
    }, { _SlideHelpers.pad(0, 4, 0, 4) })
    local keybindPanelRows = {}
    local function getOrCreateKeybindPanelRow(id, order)
        local row = keybindPanelRows[id]
        if row then
            return row
        end
        row = {}
        row.frame = _SlideHelpers.create("Frame", {
            Parent = keybindPanelBody,
            LayoutOrder = order,
            Size = UDim2.new(1, 0, 0, 30),
            BackgroundColor3 = WHITE,
            BackgroundTransparency = 1,
            Visible = false,
        }, { _SlideHelpers.corner(8) })
        row.dot = _SlideHelpers.create("Frame", {
            Parent = row.frame,
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 9, 0.5, 0),
            Size = UDim2.fromOffset(6, 6),
        }, { _SlideHelpers.round() })
        row.name = _SlideHelpers.text({
            Parent = row.frame,
            Position = UDim2.fromOffset(22, 0),
            Size = UDim2.new(1, -110, 1, 0),
            Text = SlideBindings.toggleMeta[id].module,
            FontFace = Fonts.Medium,
            TextSize = 12,
            TextColor3 = Theme.SubText,
            TextTruncate = Enum.TextTruncate.AtEnd,
        })
        row.state = _SlideHelpers.text({ LayoutOrder = 2, Size = UDim2.fromOffset(34, 20), FontFace = Fonts.Bold, TextSize = 10, TextColor3 = Theme.Muted, TextXAlignment = RIGHT })
        row.key = _SlideHelpers.text({ Size = UDim2.fromScale(0, 1), AutomaticSize = AUTO_X, FontFace = Fonts.SemiBold, TextSize = 11, TextColor3 = "SubText" })
        _SlideHelpers.create("Frame", {
            Parent = row.frame,
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -6, 0.5, 0),
            Size = UDim2.fromOffset(0, 20),
            AutomaticSize = AUTO_X,
            BackgroundTransparency = 1,
        }, {
            _SlideHelpers.list(HORIZONTAL, 6, { VerticalAlignment = Enum.VerticalAlignment.Center }),
            _SlideHelpers.create("Frame", { LayoutOrder = 1, Size = UDim2.fromOffset(0, 20), AutomaticSize = AUTO_X, BackgroundColor3 = WHITE, BackgroundTransparency = 0.92 }, {
                _SlideHelpers.corner(6),
                _SlideHelpers.pad(0, 7, 0, 7),
                row.key,
            }),
            row.state,
        })
        keybindPanelRows[id] = row
        return row
    end
    function refreshKeybindPanel()
        local count = 0
        for index, id in ipairs(SlideBindings.moduleOrder) do
            local meta = SlideBindings.toggleMeta[id]
            local key = Flags[meta.bind]
            local row = getOrCreateKeybindPanelRow(id, index)
            local bound = key ~= nil and key ~= "None"
            row.frame.Visible = bound
            if bound then
                count += 1
                local hold = Flags[meta.bind .. "_mode"] == "Hold"
                local on = Flags[id] == true
                local active = on
                row.key.Text = key
                row.state.Text = hold and (active and "HELD" or "HOLD") or (active and "ON" or "OFF")
                row.state.TextColor3 = active and Theme.Accent or Theme.Muted
                row.dot.BackgroundColor3 = active and Theme.Accent or Theme.Muted
                row.name.TextColor3 = active and Theme.Text or Theme.SubText
                _SlideHelpers.tween(row.frame, 0.2, { BackgroundTransparency = active and 0.94 or 1 })
            end
        end
        keybindPanelEmpty.Visible = count == 0
    end
end
local holder = _SlideHelpers.create("Frame", {
    Name = "Window",
    Parent = screen,
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(WINDOW_WIDTH, WINDOW_HEIGHT),
    BackgroundTransparency = 1,
    Visible = false,
})
InterfaceRuntimeState.Screen = screen
InterfaceRuntimeState.Window = holder
SlideBindings.holderScale = _SlideHelpers.create("UIScale", { Parent = holder, Scale = 1 })
SlideBindings.MOBILE_SCALE_BOOST = 1.12
SlideBindings.MOBILE_MAX_SCALE = 1.18
SlideBindings.MOBILE_TOP_SAFE_RATIO = 0.135
SlideBindings.MOBILE_BOTTOM_SAFE_PIXELS = 24
SlideBindings.slideDefaultPosition = UDim2.fromScale(0.5, 0.5)
SlideBindings.mobileColumnLayouts = {}
local mobileLayoutUpdate
local lastMobileCompact = nil
local setSidebarCollapsed
local updateWindowOrigin
local function fitSlideToScreen()
    local viewport = screen.AbsoluteSize
    if viewport.X <= 0 or viewport.Y <= 0 then return end
    local margin = slideMobile and 14 or 20
    local safeTop = slideMobile and math.max(76, viewport.Y * SlideBindings.MOBILE_TOP_SAFE_RATIO) or margin
    local safeBottom = slideMobile and SlideBindings.MOBILE_BOTTOM_SAFE_PIXELS or margin
    local availableHeight = math.max(1, viewport.Y - safeTop - safeBottom)
    local availableWidth = math.max(1, viewport.X - margin * 2)
    local preference = (slideMobile and RuntimeLifecycle.Editable.Interface.ScalePreferenceMobile or (tonumber(UI.ScalePreference) or 1))
        * (slideMobile and SlideBindings.MOBILE_SCALE_BOOST or 1)
    if slideMobile then
        local effectiveScale = math.min(math.max(0.3, preference), SlideBindings.MOBILE_MAX_SCALE, availableWidth / 300)
        local logicalWidth = math.clamp(math.floor(availableWidth / effectiveScale + 0.5), 300, WINDOW_WIDTH)
        local logicalHeight = math.clamp(math.floor(availableHeight / effectiveScale + 0.5), 170, WINDOW_HEIGHT)
        effectiveScale = math.min(effectiveScale, availableWidth / logicalWidth, availableHeight / logicalHeight)
        SlideBindings.holderScale.Scale = effectiveScale
        holder.Size = UDim2.fromOffset(logicalWidth, holder:GetAttribute("Minimized") and SlideBindings.HEADER_HEIGHT or logicalHeight)
        SlideBindings.slideDefaultPosition = UDim2.fromScale(0.5, 0.5)
        if mobileLayoutUpdate then mobileLayoutUpdate(logicalWidth) end
        if updateWindowOrigin then updateWindowOrigin(SlideBindings.slideDefaultPosition) else holder.Position = SlideBindings.slideDefaultPosition end
    else
        local fitLimit = math.min(availableWidth / WINDOW_WIDTH, availableHeight / WINDOW_HEIGHT)
        SlideBindings.holderScale.Scale = math.max(0.2, math.min(preference, fitLimit))
        holder.Size = UDim2.fromOffset(WINDOW_WIDTH, holder:GetAttribute("Minimized") and SlideBindings.HEADER_HEIGHT or WINDOW_HEIGHT)
    end
end
UI.ApplyInterfaceScale = fitSlideToScreen
connect(screen:GetPropertyChangedSignal("AbsoluteSize"), fitSlideToScreen)
fitSlideToScreen()
_SlideHelpers.shadow(holder, 14)
local win = _SlideHelpers.create("Frame", {
    Parent = holder,
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = "Tint",
    BackgroundTransparency = 0.08,
    ClipsDescendants = true,
}, { _SlideHelpers.corner(14) })
local slideWallpaper = _SlideHelpers.create("ImageLabel", {
    Parent = win, Name = "SlideWallpaper", Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1, BorderSizePixel = 0, Image = normalizeAsset(window.Options.Background or "84010790949905"),
    ImageTransparency = window.Options.BackgroundTransparency or 0.48, ImageColor3 = WHITE, ScaleType = Enum.ScaleType.Crop, ZIndex = 1,
}, { _SlideHelpers.corner(14) })
_SlideHelpers.create("Frame", {
    Parent = win, Name = "WallpaperTint", Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = "Tint", BackgroundTransparency = 0.42, BorderSizePixel = 0, ZIndex = 1,
}, { _SlideHelpers.corner(14) })
_SlideHelpers.lightStroke(win, 0.76)
_SlideHelpers.sheen(win, 14, 170, 0.955)
SlideBindings.ripplePool = {}
local function playButtonRipple(target)
    if target.AutomaticSize ~= Enum.AutomaticSize.None or target:FindFirstChildWhichIsA("UIGridStyleLayout") then
        return
    end
    local scale = SlideBindings.holderScale.Scale
    local relative = (getGuiMousePosition() - target.AbsolutePosition) / scale
    local diameter = math.max(target.AbsoluteSize.X, target.AbsoluteSize.Y) / scale * 2.2
    local circle = table.remove(SlideBindings.ripplePool) or _SlideHelpers.create("Frame", {
        ZIndex = 0,
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = WHITE,
    }, { _SlideHelpers.round() })
    circle.Position = UDim2.fromOffset(relative.X, relative.Y)
    circle.Size = UDim2.fromOffset(0, 0)
    circle.BackgroundTransparency = 0.86
    circle.Parent = target
    local ripple = _SlideHelpers.tween(circle, 0.65, { Size = UDim2.fromOffset(diameter, diameter), BackgroundTransparency = 1 }, QUART)
    if ripple then
        connect(ripple.Completed, function()
            if RuntimeLifecycle:IsCurrent() and circle.Parent then
                circle.Parent = nil
                table.insert(SlideBindings.ripplePool, circle)
            end
        end)
    end
end
for _ = 1, 4 do
    table.insert(SlideBindings.ripplePool, _SlideHelpers.create("Frame", { ZIndex = 0, AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = WHITE }, { _SlideHelpers.round() }))
end
local header = _SlideHelpers.create("Frame", { Parent = win, Size = UDim2.new(1, 0, 0, SlideBindings.HEADER_HEIGHT), BackgroundTransparency = 1 })
local dragHandle = _SlideHelpers.button({ Parent = header, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
_SlideHelpers.create("Frame", { Parent = header, Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.93 })
Logo.mark(header, 24).Position = UDim2.fromOffset(18, 17)
local titleRow = _SlideHelpers.create("Frame", {
    Parent = header,
    Position = UDim2.fromOffset(60, 19),
    Size = UDim2.fromOffset(220, 20),
    BackgroundTransparency = 1,
}, { _SlideHelpers.list(HORIZONTAL, 8, { VerticalAlignment = Enum.VerticalAlignment.Center }) })
_SlideHelpers.text({ Parent = titleRow, LayoutOrder = 1, Size = UDim2.fromScale(0, 1), AutomaticSize = AUTO_X, Text = window.Options.Title, FontFace = Fonts.Bold, TextSize = 17 })
if type(window.Options.Subtitle) == "string" and window.Options.Subtitle ~= "" then
    _SlideHelpers.text({Parent = titleRow, LayoutOrder = 2, Size = UDim2.fromScale(0, 1), AutomaticSize = AUTO_X,
        Text = window.Options.Subtitle, TextColor3 = "SubText", TextSize = 11})
end
local rightGroup = _SlideHelpers.create("Frame", {
    Parent = header,
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -14, 0.5, 0),
    Size = UDim2.fromOffset(560, 34),
    BackgroundTransparency = 1,
}, {
    _SlideHelpers.list(HORIZONTAL, 10, {
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        VerticalAlignment = Enum.VerticalAlignment.Center,
    }),
})
local searchBox
do
    local searchFrame = _SlideHelpers.create("Frame", { Parent = rightGroup, LayoutOrder = 1, Size = UDim2.fromOffset(250, 34), BackgroundColor3 = WHITE, BackgroundTransparency = 0.95 }, { _SlideHelpers.corner(10) })
    local searchStroke = _SlideHelpers.lightStroke(searchFrame, 0.86)
    _SlideHelpers.makeIcon("search", searchFrame, "Muted").Position = UDim2.new(0, 12, 0.5, -8)
    searchBox = _SlideHelpers.create("TextBox", {
        Parent = searchFrame,
        Position = UDim2.fromOffset(36, 0),
        Size = UDim2.new(1, -46, 1, 0),
        BackgroundTransparency = 1,
        Text = "",
        PlaceholderText = "Search features...",
        PlaceholderColor3 = "Muted",
        TextColor3 = "Text",
        FontFace = Fonts.Regular,
        TextSize = 14,
        TextXAlignment = LEFT,
        ClearTextOnFocus = false,
    })
    connect(searchBox.Focused, function()
        _SlideHelpers.tween(searchStroke, 0.25, { Transparency = 0.6 })
        _SlideHelpers.tween(searchFrame, 0.25, { BackgroundTransparency = 0.92 })
    end)
    connect(searchBox.FocusLost, function()
        _SlideHelpers.tween(searchStroke, 0.25, { Transparency = 0.86 })
        _SlideHelpers.tween(searchFrame, 0.25, { BackgroundTransparency = 0.95 })
    end)
end
do
    local keyChip = _SlideHelpers.create("Frame", {
        Parent = rightGroup,
        LayoutOrder = 2,
        Size = UDim2.fromOffset(0, 32),
        AutomaticSize = AUTO_X,
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.95,
    }, { _SlideHelpers.corner(10), _SlideHelpers.pad(0, 5, 0, 12), _SlideHelpers.list(HORIZONTAL, 9, { VerticalAlignment = Enum.VerticalAlignment.Center }) })
    local keyChipStroke = _SlideHelpers.lightStroke(keyChip, 0.86)
    _SlideHelpers.text({ Parent = keyChip, LayoutOrder = 1, Size = UDim2.fromScale(0, 1), AutomaticSize = AUTO_X, Text = "Menu key", FontFace = Fonts.Medium, TextSize = 12, TextColor3 = "Muted" })
    local keyCap = _SlideHelpers.button({
        Parent = keyChip,
        LayoutOrder = 2,
        Size = UDim2.fromOffset(0, 22),
        AutomaticSize = AUTO_X,
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.9,
    }, {
        _SlideHelpers.corner(6),
        _SlideHelpers.pad(0, 9, 0, 9),
        _SlideHelpers.create("UISizeConstraint", { MinSize = Vector2.new(48, 22), MaxSize = Vector2.new(110, 22) }),
    })
    local keyCapStroke = _SlideHelpers.lightStroke(keyCap, 0.82)
    local keyCapLabel = _SlideHelpers.text({
        Parent = keyCap,
        Size = UDim2.fromScale(0, 1),
        AutomaticSize = AUTO_X,
        FontFace = Fonts.SemiBold,
        TextSize = 12,
        TextXAlignment = CENTER,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    connect(keyCap.MouseEnter, function()
        _SlideHelpers.tween(keyCap, 0.25, { BackgroundTransparency = 0.84 })
    end)
    connect(keyCap.MouseLeave, function()
        _SlideHelpers.tween(keyCap, 0.25, { BackgroundTransparency = 0.9 })
    end)
    connect(keyCap.MouseButton1Click, function()
        if SlideBindings.KeybindManager.Capture then return end
        keyCapLabel.Text = "..."
        keyCapLabel.TextColor3 = Theme.Accent
        _SlideHelpers.tween(keyChipStroke, 0.25, { Transparency = 0.55 })
        _SlideHelpers.tween(keyCapStroke, 0.25, { Transparency = 0.5 })
        SlideBindings.KeybindManager:Begin(function(name)
            keyCapLabel.TextColor3 = Theme.Text
            _SlideHelpers.tween(keyChipStroke, 0.25, { Transparency = 0.86 })
            _SlideHelpers.tween(keyCapStroke, 0.25, { Transparency = 0.82 })
            if name == "Escape" then
                name = Flags.ui_menu_key
            end
            _SlideHelpers.setFlag("ui_menu_key", name)
        end)
    end)
    _SlideHelpers.registerControl("ui_menu_key", "X", function(value)
        keyCapLabel.Text = value
    end)
end
_SlideHelpers.create("Frame", { Parent = rightGroup, LayoutOrder = 3, Size = UDim2.fromOffset(1, 20), BackgroundColor3 = WHITE, BackgroundTransparency = 0.9 })
local minimizeButton, closeButton
do
    local function createHeaderButton(order, iconName, hoverColor)
        local btn = _SlideHelpers.button({
            Parent = rightGroup,
            LayoutOrder = order,
            Size = UDim2.fromOffset(30, 30),
            BackgroundColor3 = WHITE,
            BackgroundTransparency = 1,
            ClipsDescendants = true,
        }, { _SlideHelpers.corner(8) })
        local icon, paint = _SlideHelpers.makeIcon(iconName, btn, "SubText")
        icon.Position = UDim2.new(0.5, -8, 0.5, -8)
        connect(btn.MouseEnter, function()
            _SlideHelpers.tween(btn, 0.25, { BackgroundTransparency = 0.92 })
            paint(hoverColor, 0.25)
        end)
        connect(btn.MouseLeave, function()
            _SlideHelpers.tween(btn, 0.25, { BackgroundTransparency = 1 })
            paint(Theme.SubText, 0.25)
        end)
        connect(btn.MouseButton1Down, function()
            playButtonRipple(btn)
        end)
        return btn
    end
    minimizeButton = createHeaderButton(4, "minimize", Theme.Text)
    closeButton = createHeaderButton(5, "close", Theme.Danger)
end
local sidebar = _SlideHelpers.create("Frame", {
    Parent = win,
    Position = UDim2.fromOffset(0, SlideBindings.HEADER_HEIGHT),
    Size = UDim2.new(0, SlideBindings.SIDEBAR_WIDTH, 1, -SlideBindings.HEADER_HEIGHT),
    BackgroundTransparency = 1,
})
_SlideHelpers.bottomLeftRounded(sidebar, SlideBindings.BLACK, 0.8, 14)
local sidebarFades = {}
local function createCollapsibleSection(inst, prop, keepSpace)
    table.insert(sidebarFades, { inst, prop, inst[prop], keepSpace })
    return inst
end
local sidebarDivider = _SlideHelpers.create("Frame", {
    Parent = win,
    Position = UDim2.fromOffset(SlideBindings.SIDEBAR_WIDTH, SlideBindings.HEADER_HEIGHT),
    Size = UDim2.new(0, 1, 1, -SlideBindings.HEADER_HEIGHT),
    BackgroundColor3 = WHITE,
    BackgroundTransparency = 0.93,
})
local navLayer = _SlideHelpers.create("Frame", { Parent = sidebar, Size = UDim2.new(1, 0, 1, -76), BackgroundTransparency = 1 })
local navPill = _SlideHelpers.create("Frame", {
    Parent = navLayer,
    Position = UDim2.fromOffset(12, NAV_TOP),
    Size = UDim2.new(1, -24, 0, slideMobile and 42 or 38),
    BackgroundColor3 = WHITE,
    BackgroundTransparency = 1,
}, { _SlideHelpers.corner(10) })
SlideBindings.navPillStroke = _SlideHelpers.lightStroke(navPill, 1)
local navBar = _SlideHelpers.create("Frame", {
    Parent = navPill,
    AnchorPoint = Vector2.new(0, 0.5),
    Position = UDim2.new(0, 0, 0.5, 0),
    Size = UDim2.fromOffset(3, 16),
    BackgroundColor3 = "Accent",
    BackgroundTransparency = 1,
}, { _SlideHelpers.corner(2) })
local navList = _SlideHelpers.create("ScrollingFrame", {
    Parent = sidebar,
    Size = UDim2.new(1, 0, 1, -76),
    BackgroundTransparency = 1,
    ScrollBarThickness = 0,
    CanvasSize = UDim2.new(),
    AutomaticCanvasSize = AUTO_Y,
}, { _SlideHelpers.pad(NAV_TOP, 12, 12, 12), _SlideHelpers.list(VERTICAL, NAV_GAP) })
do
    local profile = _SlideHelpers.create("Frame", { Parent = sidebar, Position = UDim2.new(0, 0, 1, -76), Size = UDim2.new(1, 0, 0, 76), BackgroundTransparency = 1 })
    _SlideHelpers.create("Frame", { Parent = profile, Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -28, 0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.93 })
    local profileAvatar = _SlideHelpers.create("ImageLabel", {
        Parent = profile,
        Position = UDim2.fromOffset(16, 20),
        Size = UDim2.fromOffset(36, 36),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.92,
        Image = SlideBindings.HEADSHOT,
    }, { _SlideHelpers.round() })
    _SlideHelpers.create("UIStroke", { Parent = profileAvatar, Color = "Accent", Thickness = 1.5, Transparency = 0.3 })
    local drawProfileStatus = Account.statusDot(profileAvatar, 12)
    local profileButton = _SlideHelpers.button({
        Parent = profile,
        ZIndex = 0,
        Position = UDim2.fromOffset(8, 10),
        Size = UDim2.new(1, -16, 1, -16),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 1,
        Text = "",
    }, { _SlideHelpers.corner(10) })
    connect(profileButton.MouseEnter, function()
        _SlideHelpers.tween(profileButton, 0.2, { BackgroundTransparency = 0.955 })
    end)
    connect(profileButton.MouseLeave, function()
        _SlideHelpers.tween(profileButton, 0.2, { BackgroundTransparency = 1 })
    end)
    Account.profileButton = profileButton
    local profileName, profileHandle
    profileName = createCollapsibleSection(_SlideHelpers.text({
        Parent = profile,
        Position = UDim2.fromOffset(62, 21),
        Size = UDim2.new(1, -78, 0, 17),
        Text = LocalPlayer.DisplayName,
        FontFace = Fonts.SemiBold,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }), "TextTransparency")
    profileHandle = createCollapsibleSection(_SlideHelpers.text({
        Parent = profile,
        Position = UDim2.fromOffset(62, 39),
        Size = UDim2.new(1, -78, 0, 15),
        Text = "@" .. LocalPlayer.Name,
        TextSize = 12,
        TextColor3 = "Muted",
        TextTruncate = Enum.TextTruncate.AtEnd,
    }), "TextTransparency")
    Account.watch(function(account)
        profileName.Text = account.name
        profileHandle.Text = "@" .. account.handle
        profileAvatar.Image = account.avatar
        drawProfileStatus(account)
    end)
end
local content = _SlideHelpers.create("Frame", {
    Parent = win,
    Position = UDim2.fromOffset(SlideBindings.SIDEBAR_WIDTH + 1, SlideBindings.HEADER_HEIGHT),
    Size = UDim2.new(1, -SlideBindings.SIDEBAR_WIDTH - 1, 1, -SlideBindings.HEADER_HEIGHT),
    BackgroundTransparency = 1,
    ClipsDescendants = true,
})
local collapseButton
local contentReflow = { generation = 0, entries = nil }
do
    collapseButton = _SlideHelpers.button({
        Parent = win,
        ZIndex = 5,
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.fromOffset(SlideBindings.SIDEBAR_WIDTH, SlideBindings.HEADER_HEIGHT + 16),
        Size = UDim2.fromOffset(22, 22),
        BackgroundColor3 = "Tint",
    }, { _SlideHelpers.round() })
    local collapseStroke = _SlideHelpers.lightStroke(collapseButton, 0.8)
    local collapseIcon, paintCollapse = _SlideHelpers.makeIcon("chevron", collapseButton, "SubText")
    collapseIcon.AnchorPoint = Vector2.new(0.5, 0.5)
    collapseIcon.Position = UDim2.fromScale(0.5, 0.5)
    collapseIcon.Rotation = 90
    _SlideHelpers.create("UIScale", { Parent = collapseIcon, Scale = 0.7 })
    connect(collapseButton.MouseEnter, function()
        _SlideHelpers.tween(collapseStroke, 0.2, { Transparency = 0.6 })
        paintCollapse(Theme.Text, 0.2)
    end)
    connect(collapseButton.MouseLeave, function()
        _SlideHelpers.tween(collapseStroke, 0.2, { Transparency = 0.8 })
        paintCollapse(Theme.SubText, 0.2)
    end)
    function contentReflow.finish()
        contentReflow.generation += 1
        if contentReflow.connection then
            RuntimeResourceManager.disconnect(contentReflow.connection)
            contentReflow.connection = nil
        end
        if contentReflow.entries then
            for _, entry in ipairs(contentReflow.entries) do
                entry[1][entry[2]] = entry[3]
            end
            contentReflow.entries = nil
        end
        if contentReflow.position then
            content.Position = contentReflow.position
            content.Size = contentReflow.size
        end
    end
    function contentReflow.play(position, size, direction)
        contentReflow.finish()
        contentReflow.position, contentReflow.size = position, size
        local generation = contentReflow.generation
        local entries = _SlideHelpers.collectFade(content)
        contentReflow.entries = entries
        local FADE_OUT, HOLD, FADE_IN, DRIFT = 0.1, 0.06, 0.32, 14
        local start, swapped = os.clock(), false
        contentReflow.connection = RuntimeResourceManager.Root:Connect(RunService.RenderStepped, function()
            if generation ~= contentReflow.generation then
                return
            end
            local t = os.clock() - start
            local alpha
            if t < FADE_OUT then
                alpha = TweenService:GetValue(t / FADE_OUT, QUAD, IN)
            else
                if not swapped then
                    swapped = true
                    content.Size = size
                end
                local k = math.clamp((t - FADE_OUT - HOLD) / FADE_IN, 0, 1)
                local eased = TweenService:GetValue(k, QUART, OUT)
                alpha = 1 - eased
                content.Position = position + UDim2.fromOffset(direction * DRIFT * (1 - eased), 0)
                if k >= 1 then
                    contentReflow.finish()
                    return
                end
            end
            for _, entry in ipairs(entries) do
                entry[1][entry[2]] = entry[3] + (1 - entry[3]) * alpha
            end
        end)
    end
    local sidebarAnimationGeneration = 0
    function setSidebarCollapsed(collapsed, instant)
        sidebarAnimationGeneration += 1
        local generation = sidebarAnimationGeneration
        local width = collapsed and SlideBindings.SIDEBAR_COLLAPSED or SlideBindings.SIDEBAR_WIDTH
        local duration = instant and 0 or 0.5
        local function createSlideTransition(inst, goal)
            _SlideHelpers.tween(inst, duration, goal, QUART, Enum.EasingDirection.InOut)
        end
        createSlideTransition(sidebar, { Size = UDim2.new(0, width, 1, -SlideBindings.HEADER_HEIGHT) })
        createSlideTransition(sidebarDivider, { Position = UDim2.fromOffset(width, SlideBindings.HEADER_HEIGHT) })
        createSlideTransition(collapseButton, { Position = UDim2.fromOffset(width, SlideBindings.HEADER_HEIGHT + 16) })
        createSlideTransition(collapseIcon, { Rotation = collapsed and -90 or 90 })
        local contentPosition = UDim2.fromOffset(width + 1, SlideBindings.HEADER_HEIGHT)
        local contentSize = UDim2.new(1, -width - 1, 1, -SlideBindings.HEADER_HEIGHT)
        if instant or not holder.Visible then
            contentReflow.finish()
            content.Position, content.Size = contentPosition, contentSize
        else
            contentReflow.play(contentPosition, contentSize, collapsed and 1 or -1)
        end
        for _, fade in ipairs(sidebarFades) do
            local inst, prop, shown = fade[1], fade[2], fade[3]
            if collapsed then
                _SlideHelpers.tween(inst, instant and 0 or 0.16, { [prop] = 1 }, QUAD)
            else
                inst.Visible = true
                _SlideHelpers.tween(inst, instant and 0 or 0.3, { [prop] = shown }, QUAD, OUT, instant and 0 or 0.24)
            end
        end
        if collapsed then
            uiDelay(instant and 0 or 0.16, function()
                if generation == sidebarAnimationGeneration and RuntimeLifecycle.State == "Running" then
                    for _, fade in ipairs(sidebarFades) do
                        if not fade[4] then
                            fade[1].Visible = false
                        end
                    end
                end
            end)
        end
    end
end
mobileLayoutUpdate = function(logicalWidth)
    if not slideMobile then return end
    local compact = logicalWidth < 750
    if compact ~= lastMobileCompact then
        lastMobileCompact = compact
        if Store.Defaults.ui_navcollapsed ~= nil then
            Store:Set("ui_navcollapsed", compact)
        elseif setSidebarCollapsed then
            setSidebarCollapsed(compact, true)
        end
    end
    for _, columns in ipairs(SlideBindings.mobileColumnLayouts) do
        if compact then
            columns.Left.Size = UDim2.new(1, 0, 0, 0)
            columns.Right.Size = UDim2.new(1, 0, 0, 0)
            columns.Right.Position = UDim2.fromOffset(0, 0)
            if not columns.Layout then
                columns.Left.LayoutOrder = 1
                columns.Right.LayoutOrder = 2
                columns.Layout = _SlideHelpers.create("UIListLayout", {
                    Parent = columns.Container,
                    FillDirection = Enum.FillDirection.Vertical,
                    Padding = UDim.new(0, 14),
                    SortOrder = Enum.SortOrder.LayoutOrder,
                })
            end
        else
            if columns.Layout then columns.Layout:Destroy(); columns.Layout = nil end
            columns.Left.Size = UDim2.new(0.5, -7, 0, 0)
            columns.Right.Size = UDim2.new(0.5, -7, 0, 0)
            columns.Right.Position = UDim2.new(0.5, 7, 0, 0)
        end
    end
    if rightGroup and rightGroup.Parent then
        for _, child in ipairs(rightGroup:GetChildren()) do
            if child:IsA("GuiObject") and (child.LayoutOrder == 1 or child.LayoutOrder == 2 or child.LayoutOrder == 3) then
                child.Visible = not compact
            end
        end
        rightGroup.Size = compact and UDim2.fromOffset(88, 34) or UDim2.fromOffset(560, 34)
    end
end
local popupLayer = _SlideHelpers.create("Frame", { Parent = holder, ZIndex = 10, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false })
SlideBindings.popupBlocker = _SlideHelpers.button({ Parent = popupLayer, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
SlideBindings.popupStash = _SlideHelpers.create("Frame", { Parent = popupLayer, BackgroundTransparency = 1, Visible = false })
local activePopup = nil
local function closePopup()
    local closing = activePopup
    activePopup = nil
    popupLayer.Visible = false
    if not closing then
        return
    end
    for _, child in ipairs(closing:GetChildren()) do
        if child:GetAttribute("Reusable") then
            child.Parent = SlideBindings.popupStash
        end
    end
    closing:Destroy()
end
UI.CloseNativePopups = closePopup
connect(SlideBindings.popupBlocker.MouseButton1Click, closePopup)
local function openPopup(anchor, width, height, build)
    closePopup()
    local scale = SlideBindings.holderScale.Scale
    local relative = (anchor.AbsolutePosition - popupLayer.AbsolutePosition) / scale
    local anchorSize = anchor.AbsoluteSize / scale
    local x = relative.X + anchorSize.X - width
    local y = relative.Y + anchorSize.Y + 6
    local windowWidth, windowHeight = holder.Size.X.Offset, holder.Size.Y.Offset
    width = math.min(width, math.max(110, windowWidth - 16))
    height = math.min(height, math.max(70, windowHeight - 16))
    if y + height > windowHeight - 8 then y = relative.Y - height - 6 end
    y = math.clamp(y, 8, math.max(8, windowHeight - height - 8))
    x = slideMobile and math.clamp(x, 8, math.max(8, windowWidth - width - 8)) or math.max(x, 8)
    local popup = _SlideHelpers.create("Frame", {
        Parent = popupLayer,
        Position = UDim2.fromOffset(x, y - 8),
        Size = UDim2.fromOffset(width, height),
        BackgroundColor3 = "Tint",
    }, { _SlideHelpers.corner(10) })
    _SlideHelpers.lightStroke(popup, 0.78)
    local popupScale = _SlideHelpers.create("UIScale", { Parent = popup, Scale = 0.94 })
    build(popup)
    activePopup = popup
    popupLayer.Visible = true
    _SlideHelpers.tween(popup, 0.35, { Position = UDim2.fromOffset(x, y) })
    _SlideHelpers.tween(popupScale, 0.35, { Scale = 1 }, BACK)
end
do
    local MENU_WIDTH, MENU_HEIGHT = 240, 265
    local STATUS_TOP, STATUS_STEP = 84, 30
    local menu = _SlideHelpers.create("Frame", { Parent = SlideBindings.popupStash, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
    menu:SetAttribute("Reusable", true)
    local function createHoverRow(item, rest)
        connect(item.MouseEnter, function()
            _SlideHelpers.tween(item, 0.2, { BackgroundTransparency = 0.94 })
        end)
        connect(item.MouseLeave, function()
            _SlideHelpers.tween(item, 0.2, { BackgroundTransparency = rest() })
        end)
    end
    local function createMenuItem(y, iconName, label, colorKey, onClick)
        local item = _SlideHelpers.button({
            Parent = menu,
            Position = UDim2.fromOffset(6, y),
            Size = UDim2.new(1, -12, 0, 32),
            BackgroundColor3 = WHITE,
            BackgroundTransparency = 1,
            Text = "",
        }, { _SlideHelpers.corner(7) })
        _SlideHelpers.makeIcon(iconName, item, colorKey).Position = UDim2.fromOffset(10, 8)
        _SlideHelpers.text({ Parent = item, Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -44, 1, 0), Text = label, FontFace = Fonts.Medium, TextSize = 13, TextColor3 = colorKey })
        createHoverRow(item, function()
            return 1
        end)
        connect(item.MouseButton1Click, function()
            item.BackgroundTransparency = 1
            closePopup()
            onClick()
        end)
    end
    local avatar = _SlideHelpers.create("ImageLabel", {
        Parent = menu,
        Position = UDim2.fromOffset(14, 14),
        Size = UDim2.fromOffset(40, 40),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.92,
    }, { _SlideHelpers.round() })
    _SlideHelpers.create("UIStroke", { Parent = avatar, Color = "Accent", Thickness = 1.5, Transparency = 0.3 })
    local drawStatus = Account.statusDot(avatar, 14)
    local name = _SlideHelpers.text({ Parent = menu, Position = UDim2.fromOffset(64, 16), Size = UDim2.new(1, -76, 0, 18), FontFace = Fonts.SemiBold, TextSize = 14, TextTruncate = Enum.TextTruncate.AtEnd })
    local handle = _SlideHelpers.text({ Parent = menu, Position = UDim2.fromOffset(64, 35), Size = UDim2.new(1, -76, 0, 15), TextSize = 12, TextColor3 = "Muted", TextTruncate = Enum.TextTruncate.AtEnd })
    _SlideHelpers.create("Frame", { Parent = menu, Position = UDim2.fromOffset(12, 64), Size = UDim2.new(1, -24, 0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.92 })
    _SlideHelpers.text({ Parent = menu, Position = UDim2.fromOffset(16, 68), Size = UDim2.new(1, -32, 0, 14), Text = "STATUS", FontFace = Fonts.Bold, TextSize = 10, TextColor3 = "Muted" })
    local statusRows = {}
    for i, status in ipairs(Account.STATUSES) do
        local row = _SlideHelpers.button({
            Parent = menu,
            Position = UDim2.fromOffset(6, STATUS_TOP + (i - 1) * STATUS_STEP),
            Size = UDim2.new(1, -12, 0, 28),
            BackgroundColor3 = WHITE,
            BackgroundTransparency = 1,
            Text = "",
        }, { _SlideHelpers.corner(7) })
        local dotSlot = _SlideHelpers.create("ImageLabel", { Parent = row, Position = UDim2.fromOffset(12, 9), Size = UDim2.fromOffset(10, 10), BackgroundTransparency = 1, Image = "" })
        Account.statusDot(dotSlot, 10, true)({ status = status })
        _SlideHelpers.text({ Parent = row, Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -60, 1, 0), Text = Account.STATUS_NAMES[status], FontFace = Fonts.Medium, TextSize = 13 })
        local check = _SlideHelpers.create("Frame", {
            Parent = row,
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -12, 0.5, 0),
            Size = UDim2.fromOffset(6, 6),
            BackgroundColor3 = "Accent",
        }, { _SlideHelpers.round() })
        statusRows[status] = { row = row, check = check }
        createHoverRow(row, function()
            return Account.status == status and 0.95 or 1
        end)
        connect(row.MouseButton1Click, function()
            Account.setStatus(status)
        end)
    end
    local LOWER = STATUS_TOP + #Account.STATUSES * STATUS_STEP + 4
    _SlideHelpers.create("Frame", { Parent = menu, Position = UDim2.fromOffset(12, LOWER), Size = UDim2.new(1, -24, 0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.92 })
    createMenuItem(LOWER + 6, "settings", "Settings", "Text", function()
        Account.openSettings()
    end)
    Account.watch(function(account)
        avatar.Image = account.avatar
        drawStatus(account)
        name.Text = account.name
        handle.Text = "@" .. account.handle
        for status, entry in pairs(statusRows) do
            local current = status == account.status
            entry.check.Visible = current
            _SlideHelpers.tween(entry.row, 0.2, { BackgroundTransparency = current and 0.95 or 1 })
        end
    end)
    connect(Account.profileButton.MouseButton1Click, function()
        openPopup(Account.profileButton, MENU_WIDTH, MENU_HEIGHT, function(popup)
            menu.Parent = popup
        end)
    end)
end
local pages = {}
local currentPage = nil
local navOrder = 0
local navY = NAV_TOP
local navIndicatorGeneration = 0
local function navigationIndicatorTarget(page)
    local y = page.navY
    local height = slideMobile and 42 or 38
    local navButton = page.nav
    local scale = math.max(SlideBindings.holderScale.Scale, 0.001)
    if navButton and navButton.Parent and navButton.AbsoluteSize.Y > 0 and navLayer.Parent then
        y = (navButton.AbsolutePosition.Y - navLayer.AbsolutePosition.Y) / scale
        height = navButton.AbsoluteSize.Y / scale
    end
    return UDim2.fromOffset(12, math.max(0, y)), height
end
local function placeNavigationIndicator(page, instant)
    if not page or not navPill.Parent then return end
    local target, height = navigationIndicatorTarget(page)
    navPill.Size = UDim2.new(1, -24, 0, height)
    if instant then
        navPill.Position = target
    else
        _SlideHelpers.tween(navPill, 0.5, { Position = target })
    end
end
local function refreshPageModuleHeights(page)
    if not page or type(page.cards) ~= "table" then return end
    for _, card in ipairs(page.cards) do
        if type(card.RefreshHeight) == "function" then
            card.RefreshHeight()
        end
    end
end
local function setActiveNavigationPage(page)
    if not page then return end
    if currentPage == page then
        page.setActive(true)
        placeNavigationIndicator(page, true)
        refreshPageModuleHeights(page)
        return
    end
    closePopup()
    local first = currentPage == nil
    if currentPage then
        currentPage.setActive(false)
        currentPage.scroll.Visible = false
        if currentPage.side then
            currentPage.side.Visible = false
        end
    end
    currentPage = page
    navIndicatorGeneration += 1
    local indicatorGeneration = navIndicatorGeneration
    page.setActive(true)
    placeNavigationIndicator(page, first)
    if first then
        navPill.BackgroundTransparency = 0.93
        SlideBindings.navPillStroke.Transparency = 0.84
        navBar.BackgroundTransparency = 0
    else
        local expansion = _SlideHelpers.tween(navBar, 0.16, { Size = UDim2.fromOffset(3, 28) }, QUAD)
        if expansion then
            connect(expansion.Completed, function(playbackState)
                if playbackState ~= Enum.PlaybackState.Completed
                    or indicatorGeneration ~= navIndicatorGeneration or RuntimeLifecycle.State ~= "Running" or not navBar.Parent then return end
                _SlideHelpers.tween(navBar, 0.4, { Size = UDim2.fromOffset(3, 16) }, BACK)
            end)
        end
    end
    page.scroll.Visible = true
    refreshPageModuleHeights(page)
    page.scroll.CanvasPosition = Vector2.zero
    page.scroll.Position = UDim2.fromOffset(0, 22)
    _SlideHelpers.tween(page.scroll, 0.6, { Position = UDim2.fromOffset(0, 0) })
    if page.side then
        page.side.Visible = true
        page.side.Position = UDim2.new(1, -page.sideWidth, 0, 22)
        _SlideHelpers.tween(page.side, 0.6, { Position = UDim2.new(1, -page.sideWidth, 0, 0) }, QUINT, OUT, 0.06)
    end
    for i, veil in ipairs(page.veils) do
        veil.BackgroundTransparency = 0.05
        _SlideHelpers.tween(veil, 0.45, { BackgroundTransparency = 1 }, QUAD, OUT, 0.04 + (i - 1) * 0.055)
    end
end
connect(navList:GetPropertyChangedSignal("CanvasPosition"), function()
    if currentPage then placeNavigationIndicator(currentPage, true) end
end)
connect(navList:GetPropertyChangedSignal("AbsolutePosition"), function()
    if currentPage then placeNavigationIndicator(currentPage, true) end
end)
connect(navList:GetPropertyChangedSignal("AbsoluteSize"), function()
    if currentPage then placeNavigationIndicator(currentPage, true) end
end)
connect(SlideBindings.holderScale:GetPropertyChangedSignal("Scale"), function()
    if currentPage then placeNavigationIndicator(currentPage, true) end
end)
local function createNavigationGroup(title)
    navOrder += 1
    navY += 30 + NAV_GAP
    createCollapsibleSection(_SlideHelpers.text({
        Parent = navList,
        LayoutOrder = navOrder,
        Size = UDim2.new(1, 0, 0, 30),
        Text = title,
        FontFace = Fonts.Bold,
        TextSize = 11,
        TextColor3 = "Muted",
        TextYAlignment = Enum.TextYAlignment.Bottom,
    }, { _SlideHelpers.pad(0, 0, 6, 12) }), "TextTransparency", true)
end
local function createDimmedOverlay(page, frame, radius)
    local veil = _SlideHelpers.create("Frame", {
        Parent = frame,
        ZIndex = 20,
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = "Tint",
        BackgroundTransparency = 1,
    }, { _SlideHelpers.corner(radius) })
    SlideBindings.noFade[veil] = true
    table.insert(page.veils, veil)
end
local function createGlassCard(page, props, radius)
    props.BackgroundColor3 = WHITE
    props.BackgroundTransparency = 0.965
    local frame = _SlideHelpers.create("Frame", props, { _SlideHelpers.corner(radius) })
    local edge = _SlideHelpers.lightStroke(frame, 0.86)
    connect(frame.MouseEnter, function()
        _SlideHelpers.tween(edge, 0.3, { Transparency = 0.72 })
        _SlideHelpers.tween(frame, 0.3, { BackgroundTransparency = 0.955 })
    end)
    connect(frame.MouseLeave, function()
        _SlideHelpers.tween(edge, 0.3, { Transparency = 0.86 })
        _SlideHelpers.tween(frame, 0.3, { BackgroundTransparency = 0.965 })
    end)
    createDimmedOverlay(page, frame, radius)
    return frame
end
local function createPage(name, iconName, crumb, description, sideWidth, keys)
    navOrder += 1
    local itemY = navY
    navY += (slideMobile and 42 or 38) + NAV_GAP
    local nav = _SlideHelpers.button({
        Parent = navList,
        LayoutOrder = navOrder,
        Size = UDim2.new(1, 0, 0, slideMobile and 42 or 38),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 1,
        ClipsDescendants = true,
    }, { _SlideHelpers.corner(10) })
    local icon, paintIcon = _SlideHelpers.makeIcon(iconName, nav, "SubText")
    icon.Position = UDim2.new(0, 16, 0.5, -8)
    local navLabel = createCollapsibleSection(_SlideHelpers.text({
        Parent = nav,
        Position = UDim2.fromOffset(44, 0),
        Size = UDim2.new(1, -52, 1, 0),
        Text = name,
        FontFace = Fonts.Medium,
        TextColor3 = Theme.SubText,
    }), "TextTransparency")
    local scroll = _SlideHelpers.create("ScrollingFrame", {
        Parent = content,
        Size = UDim2.new(1, -(sideWidth or 0), 1, 0),
        BackgroundTransparency = 1,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = WHITE,
        ScrollBarImageTransparency = 0.85,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = AUTO_Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        Visible = false,
    }, { _SlideHelpers.pad(22, sideWidth and 12 or 22, 24, 22), _SlideHelpers.list(VERTICAL, 14) })
    local side = sideWidth and _SlideHelpers.create("Frame", {
        Parent = content,
        Position = UDim2.new(1, -sideWidth, 0, 0),
        Size = UDim2.new(0, sideWidth, 1, 0),
        BackgroundTransparency = 1,
        Visible = false,
    }, { _SlideHelpers.pad(22, 22, 24, 4) })
    local head = _SlideHelpers.create("Frame", { Parent = scroll, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 58), BackgroundTransparency = 1 })
    local crumbText = _SlideHelpers.text({ Parent = head, Size = UDim2.new(1, 0, 0, 14), Text = crumb, FontFace = Fonts.Bold, TextSize = 11, TextColor3 = "Muted" })
    local pageTitle = _SlideHelpers.text({ Parent = head, Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, 26), Text = name, FontFace = Fonts.Bold, TextSize = 24 })
    local pageDescription = _SlideHelpers.text({ Parent = head, Position = UDim2.fromOffset(0, 42), Size = UDim2.new(1, 0, 0, 16), Text = description, TextSize = 13, TextColor3 = "SubText" })
    if keys then
        if keys.NameKey then Slide:Localize(navLabel, keys.NameKey, "Text", name); Slide:Localize(pageTitle, keys.NameKey, "Text", name) end
        if keys.BreadcrumbKey then Slide:Localize(crumbText, keys.BreadcrumbKey, "Text", crumb) end
        if keys.DescriptionKey then Slide:Localize(pageDescription, keys.DescriptionKey, "Text", description) end
    end
    local noResults = _SlideHelpers.text({
        Parent = scroll,
        LayoutOrder = 1000000,
        Size = UDim2.new(1, 0, 0, 40),
        Text = "No features match your search.",
        TextSize = 13,
        TextColor3 = "Muted",
        Visible = false,
    })
    local page = {
        name = name,
        nav = nav,
        scroll = scroll,
        side = side,
        sideWidth = sideWidth,
        cards = {},
        veils = {},
        noResults = noResults,
        navY = itemY,
        active = false,
        openModule = nil,
    }
    function page.setActive(active)
        page.active = active
        _SlideHelpers.tween(navLabel, 0.3, { TextColor3 = active and Theme.Text or Theme.SubText })
        paintIcon(active and Theme.Accent or Theme.SubText, 0.3)
        if active then
            _SlideHelpers.tween(nav, 0.3, { BackgroundTransparency = 1 })
        end
    end
    function page.columns()
        local cols = _SlideHelpers.create("Frame", { Parent = scroll, LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = AUTO_Y, BackgroundTransparency = 1 })
        local left = _SlideHelpers.create("Frame", { Parent = cols, Size = UDim2.new(0.5, -7, 0, 0), AutomaticSize = AUTO_Y, BackgroundTransparency = 1 }, { _SlideHelpers.list(VERTICAL, 14) })
        local right = _SlideHelpers.create("Frame", {
            Parent = cols,
            Position = UDim2.new(0.5, 7, 0, 0),
            Size = UDim2.new(0.5, -7, 0, 0),
            AutomaticSize = AUTO_Y,
            BackgroundTransparency = 1,
        }, { _SlideHelpers.list(VERTICAL, 14) })
        if slideMobile then
            SlideBindings.mobileColumnLayouts[#SlideBindings.mobileColumnLayouts + 1] = {Container = cols, Left = left, Right = right, Layout = nil}
            if mobileLayoutUpdate then mobileLayoutUpdate(holder.Size.X.Offset) end
        end
        return left, right
    end
    _SlideHelpers.initializeStyle(function()
        navLabel.TextColor3 = page.active and Theme.Text or Theme.SubText
        if page.active then
            paintIcon(Theme.Accent)
        end
    end)
    connect(nav.MouseEnter, function()
        if not page.active then
            _SlideHelpers.tween(nav, 0.25, { BackgroundTransparency = 0.97 })
            _SlideHelpers.tween(navLabel, 0.25, { TextColor3 = Theme.Text })
        end
    end)
    connect(nav.MouseLeave, function()
        if not page.active then
            _SlideHelpers.tween(nav, 0.25, { BackgroundTransparency = 1 })
            _SlideHelpers.tween(navLabel, 0.25, { TextColor3 = Theme.SubText })
        end
    end)
    connect(nav.MouseButton1Down, function()
        playButtonRipple(nav)
    end)
    connect(nav.MouseButton1Click, function()
        if page.Tab then
            window:SelectTab(page.Tab)
        else
            setActiveNavigationPage(page)
        end
    end)
    table.insert(pages, page)
    return page
end
local Card = {}
Card.__index = Card
local cardOrder = 0
local function createCard(page, parent, title, subtitle)
    cardOrder += 1
    local frame = createGlassCard(page, {
        Parent = parent,
        LayoutOrder = cardOrder,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = AUTO_Y,
    }, 12)
    local inner = _SlideHelpers.create("Frame", {
        Parent = frame,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = AUTO_Y,
        BackgroundTransparency = 1,
    }, { _SlideHelpers.list(VERTICAL, 0) })
    local head = _SlideHelpers.create("Frame", { Parent = inner, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1 })
    _SlideHelpers.text({ Parent = head, Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -32, 1, 0), Text = title, FontFace = Fonts.SemiBold, TextSize = 15 })
    if type(subtitle) == "string" and subtitle ~= "" then
        _SlideHelpers.text({
            Parent = head,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -16, 0, 0),
            Size = UDim2.new(0.6, 0, 1, 0),
            Text = subtitle,
            TextSize = 12,
            TextColor3 = "Muted",
            TextXAlignment = RIGHT,
        })
    end
    _SlideHelpers.create("Frame", { Parent = inner, LayoutOrder = 2, Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.94 })
    local body = _SlideHelpers.create("Frame", {
        Parent = inner,
        LayoutOrder = 3,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = AUTO_Y,
        BackgroundTransparency = 1,
    }, { _SlideHelpers.pad(6, 6, 8, 6), _SlideHelpers.list(VERTICAL, 2) })
    local card = setmetatable({ frame = frame, body = body, rows = {}, order = 0 }, Card)
    table.insert(page.cards, card)
    return card
end
SlideBindings.CHIP_COLORS = { BETA = Theme.Warning, NEW = Theme.Success, RISKY = Theme.Danger }
local function createStatusChip(parent, label)
    local color = SlideBindings.CHIP_COLORS[label]
    assert(color, "Unknown chip: " .. label)
    _SlideHelpers.create("Frame", {
        Parent = parent,
        LayoutOrder = 2,
        Size = UDim2.fromOffset(0, 17),
        AutomaticSize = AUTO_X,
        BackgroundColor3 = color,
        BackgroundTransparency = 0.86,
    }, {
        _SlideHelpers.corner(5),
        _SlideHelpers.pad(0, 6, 0, 6),
        _SlideHelpers.text({ Size = UDim2.fromScale(0, 1), AutomaticSize = AUTO_X, Text = label, FontFace = Fonts.Bold, TextSize = 10, TextColor3 = color }),
    })
end
local function createControlSurface(props)
    props.BackgroundColor3 = WHITE
    props.BackgroundTransparency = 0.93
    local surface = _SlideHelpers.button(props, { _SlideHelpers.corner(8) })
    local edge = _SlideHelpers.lightStroke(surface, 0.86)
    connect(surface.MouseEnter, function()
        _SlideHelpers.tween(surface, 0.2, { BackgroundTransparency = 0.89 })
    end)
    connect(surface.MouseLeave, function()
        _SlideHelpers.tween(surface, 0.2, { BackgroundTransparency = 0.93 })
    end)
    return surface, edge
end
local responsiveWideControls = {}
local function layoutWideControl(row, title, description, widget, baseHeight, rightWidth)
    if not slideMobile then return end
    local item = {Row = row, Title = title, Desc = description, Widget = widget,
        Height = baseHeight, RightWidth = rightWidth}
    responsiveWideControls[#responsiveWideControls + 1] = item
    local function layout()
        if not row.Parent or not widget.Parent then return end
        local narrow = holder.Size.X.Offset < 575
        row.Size = UDim2.new(1, 0, 0, baseHeight + (narrow and 44 or 0))
        title.Size = UDim2.new(1, narrow and -20 or -(rightWidth + 20), 0, title.Size.Y.Offset)
        if description then
            description.Size = UDim2.new(1, narrow and -20 or -(rightWidth + 20), 0,
                narrow and math.max(12, baseHeight - 29) or baseHeight - 29)
        end
        widget.Position = narrow and UDim2.new(1, -10, 1, -22) or UDim2.new(1, -10, 0.5, 0)
    end
    item.Update = layout
    layout()
    connect(holder:GetPropertyChangedSignal("Size"), layout)
end
function Card:_row(name, desc, height, rightWidth, titleTop)
    height = math.max(height or 40, desc and 54 or 42)
    if slideMobile then height += desc and 8 or 6 end
    rightWidth = rightWidth or 0
    self.order += 1
    local row = _SlideHelpers.button({
        Parent = self.body,
        LayoutOrder = self.order,
        Size = UDim2.new(1, 0, 0, height),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 1,
        ClipsDescendants = true,
    }, { _SlideHelpers.corner(8) })
    connect(row.MouseEnter, function()
        _SlideHelpers.tween(row, 0.25, { BackgroundTransparency = 0.965 })
    end)
    connect(row.MouseLeave, function()
        _SlideHelpers.tween(row, 0.25, { BackgroundTransparency = 1 })
    end)
    local titleY, titleHeight = 0, height
    if desc or titleTop then
        titleY, titleHeight = 8, 18
    end
    local titleLine = _SlideHelpers.create("Frame", {
        Parent = row,
        Position = UDim2.fromOffset(10, titleY),
        Size = UDim2.new(1, -(rightWidth + 20), 0, titleHeight),
        BackgroundTransparency = 1,
    }, { _SlideHelpers.list(HORIZONTAL, 4, { VerticalAlignment = Enum.VerticalAlignment.Center }) })
    _SlideHelpers.text({Parent = titleLine, LayoutOrder = 1, Size = UDim2.new(1, 0, 1, 0),
        Text = name, FontFace = Fonts.Medium, TextWrapped = true,
        TextTruncate = Enum.TextTruncate.AtEnd, TextYAlignment = Enum.TextYAlignment.Center})
    local descriptionLabel
    if desc then
        descriptionLabel = _SlideHelpers.text({
            Parent = row,
            Position = UDim2.fromOffset(10, 27),
            Size = UDim2.new(1, -(rightWidth + 20), 0, height - 29),
            Text = desc,
            TextSize = 11,
            TextColor3 = "SubText",
            TextWrapped = true,
            TextTruncate = Enum.TextTruncate.AtEnd,
        })
    end
    table.insert(self.rows, { frame = row, search = string.lower(name .. " " .. (desc or "")) })
    return row, titleLine, descriptionLabel
end
local function createToggleSwitch(parent, id, default)
    local trackWidth = slideMobile and 44 or 38
    local trackHeight = slideMobile and 26 or 22
    local knobSize = slideMobile and 20 or 16
    local knobOff = slideMobile and 13 or 11
    local knobOn = trackWidth - knobOff
    local track = _SlideHelpers.create("Frame", {
        Parent = parent,
        Size = UDim2.fromOffset(trackWidth, trackHeight),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.9,
    }, { _SlideHelpers.round() })
    local trackEdge = _SlideHelpers.lightStroke(track, 0.85)
    local knob = _SlideHelpers.create("Frame", {
        Parent = track,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, knobOff, 0.5, 0),
        Size = UDim2.fromOffset(knobSize, knobSize),
        BackgroundColor3 = Theme.SubText,
    }, { _SlideHelpers.round() })
    local isOn = false
    local animationGeneration = 0
    local function render(on, instant)
        isOn = on
        animationGeneration += 1
        local generation = animationGeneration
        local goalTrack = { BackgroundColor3 = on and Theme.Accent or WHITE, BackgroundTransparency = on and 0 or 0.9 }
        local goalKnob = { Position = UDim2.new(0, on and knobOn or knobOff, 0.5, 0), BackgroundColor3 = on and Theme.OnAccent or Theme.SubText }
        if instant then
            for k, v in pairs(goalTrack) do
                track[k] = v
            end
            for k, v in pairs(goalKnob) do
                knob[k] = v
            end
            trackEdge.Transparency = on and 1 or 0.85
            knob.Size = UDim2.fromOffset(knobSize, knobSize)
            return
        end
        _SlideHelpers.tween(track, 0.35, goalTrack)
        _SlideHelpers.tween(trackEdge, 0.35, { Transparency = on and 1 or 0.85 })
        _SlideHelpers.tween(knob, 0.45, goalKnob)
        local pulse = _SlideHelpers.tween(knob, 0.14, { Size = UDim2.fromOffset(knobSize + 8, knobSize) }, QUAD)
        if pulse then
            connect(pulse.Completed, function(playbackState)
                if playbackState ~= Enum.PlaybackState.Completed
                    or generation ~= animationGeneration or RuntimeLifecycle.State ~= "Running" or not knob.Parent then return end
                _SlideHelpers.tween(knob, 0.35, { Size = UDim2.fromOffset(knobSize, knobSize) }, BACK)
            end)
        else
            knob.Size = UDim2.fromOffset(knobSize, knobSize)
        end
    end
    _SlideHelpers.registerControl(id, default == true, render)
    _SlideHelpers.initializeStyle(function()
        render(isOn, true)
    end)
    return track
end
local function toggleConfiguredFlag(id, label)
    local value = Flags[id] ~= true
    local accepted = _SlideHelpers.setFlag(id, value)
    if accepted == false or Flags[id] ~= value then
        notify(label, "Unavailable", "danger")
        return false
    end
    if window.Options.ToggleNotifications then notify(label, value and "Enabled" or "Disabled", value and "success" or nil) end
    return true
end
function Card:toggle(o)
    local compact = o.compact == true
    local row, titleLine
    if compact then
        row, titleLine = self:_row(o.name, o.desc, slideMobile and 64 or 58, 0, true)
    else
        row, titleLine = self:_row(o.name, o.desc, o.desc and 50 or 38, slideMobile and 52 or 46)
    end
    if o.chip then
        createStatusChip(titleLine, o.chip)
    end
    local track = createToggleSwitch(row, o.id, o.default)
    if compact then
        track.AnchorPoint = Vector2.new(1, 1)
        track.Position = UDim2.new(1, -10, 1, -7)
    else
        track.AnchorPoint = Vector2.new(1, 0.5)
        track.Position = UDim2.new(1, -10, 0.5, 0)
    end
    connect(row.MouseButton1Down, function()
        playButtonRipple(row)
    end)
    connect(row.MouseButton1Click, function()
        toggleConfiguredFlag(o.id, o.label or o.name)
    end)
end
function Card:slider(o)
    local row = self:_row(o.name, nil, slideMobile and 62 or 56, 80, true)
    local step = o.step or 1
    local valueLabel = _SlideHelpers.text({
        Parent = row,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -10, 0, 8),
        Size = UDim2.fromOffset(80, 18),
        TextXAlignment = RIGHT,
        FontFace = Fonts.SemiBold,
        TextSize = 13,
        TextColor3 = "SubText",
    })
    local track = _SlideHelpers.create("Frame", {
        Parent = row,
        Position = UDim2.new(0, 10, 0, slideMobile and 42 or 37),
        Size = UDim2.new(1, -20, 0, slideMobile and 8 or 6),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.9,
    }, { _SlideHelpers.round() })
    local fill = _SlideHelpers.create("Frame", { Parent = track, Size = UDim2.fromScale(0, 1), BackgroundColor3 = "Accent" }, { _SlideHelpers.round() })
    local knob = _SlideHelpers.create("Frame", {
        Parent = track,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0, 0.5),
        Size = UDim2.fromOffset(slideMobile and 18 or 14, slideMobile and 18 or 14),
        BackgroundColor3 = WHITE,
    }, { _SlideHelpers.round(), _SlideHelpers.create("UIStroke", { Color = "Accent", Thickness = 2 }) })
    local hit = _SlideHelpers.button({ Parent = row, Position = UDim2.new(0, 4, 0, slideMobile and 29 or 26), Size = UDim2.new(1, -8, 0, slideMobile and 34 or 26), BackgroundTransparency = 1 })
    local function formatSliderValue(value)
        if o.format then
            return o.format(value)
        end
        return tostring(value) .. (o.suffix or "")
    end
    _SlideHelpers.registerControl(o.id, o.default, function(value, instant)
        local alpha = math.clamp((value - o.min) / math.max(o.max - o.min, 0.001), 0, 1)
        local duration = instant and 0 or 0.25
        _SlideHelpers.tween(fill, duration, { Size = UDim2.fromScale(alpha, 1) })
        _SlideHelpers.tween(knob, duration, { Position = UDim2.fromScale(alpha, 0.5) })
        valueLabel.Text = formatSliderValue(value)
    end)
    local activeInput = nil
    local lastCommitted = nil
    local function updateSliderFromPointerX(x)
        local width = math.max(track.AbsoluteSize.X, 1)
        local alpha = math.clamp((x - track.AbsolutePosition.X) / width, 0, 1)
        local value = math.clamp(o.min + math.floor((o.max - o.min) * alpha / step + 0.5) * step, o.min, o.max)
        if value ~= Flags[o.id] and _SlideHelpers.setFlag(o.id, value) then
            if type(o.onChanged) == "function" then o.onChanged(value) end
        end
    end
    connect(hit.InputBegan, function(input)
        if activeInput or (input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch) then return end
        activeInput = input
        lastCommitted = Flags[o.id]
        _SlideHelpers.tween(knob, 0.2, {Size = UDim2.fromOffset(slideMobile and 22 or 18, slideMobile and 22 or 18)}, BACK)
        _SlideHelpers.tween(valueLabel, 0.2, {TextColor3 = Theme.Text})
        updateSliderFromPointerX(input.Position.X)
    end)
    connect(UserInputService.InputChanged, function(input)
        if not activeInput then return end
        if (activeInput.UserInputType == Enum.UserInputType.Touch and input == activeInput)
            or (activeInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then
            updateSliderFromPointerX(input.Position.X)
        end
    end)
    connect(UserInputService.InputEnded, function(input)
        if not activeInput or (input ~= activeInput and not (activeInput.UserInputType == Enum.UserInputType.MouseButton1
            and input.UserInputType == Enum.UserInputType.MouseButton1)) then return end
        activeInput = nil
        _SlideHelpers.tween(knob, 0.2, {Size = UDim2.fromOffset(slideMobile and 18 or 14, slideMobile and 18 or 14)}, BACK)
        _SlideHelpers.tween(valueLabel, 0.2, {TextColor3 = Theme.SubText})
        if type(o.onCommit) == "function" and lastCommitted ~= Flags[o.id] then
            o.onCommit(Flags[o.id])
        end
    end)
end
local function getDropdownOptionValue(option)
    if type(option) == "table" then return tostring(option.Value or option.Id or option.Name or option.Label or "") end
    return tostring(option)
end
local function getDropdownOptionLabel(option)
    if type(option) == "table" then
        if option.LabelKey then return translatedValue(option.LabelKey, option.Label or option.Name or getDropdownOptionValue(option)) end
        return tostring(option.Label or option.Text or option.Name or getDropdownOptionValue(option))
    end
    return tostring(option)
end
local function resolveDropdownOptionPlayer(value)
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Name == value then return player end
    end
    return nil
end
function Card:select(o)
    local row, title, description = self:_row(o.name, o.desc, o.desc and 52 or 44, slideMobile and 166 or 148)
    local box = createControlSurface({
        Parent = row, AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(slideMobile and 154 or 138, slideMobile and 38 or 32),
    })
    layoutWideControl(row, title, description, box, row.Size.Y.Offset, slideMobile and 166 or 148)
    local selectedFace = o.playerSelect and _SlideHelpers.create("ImageLabel", {
        Parent = box, Position = UDim2.fromOffset(5, slideMobile and 5 or 4), Size = UDim2.fromOffset(slideMobile and 28 or 24, slideMobile and 28 or 24),
        BackgroundColor3 = "Surface", Visible = false, BorderSizePixel = 0,
    }, {_SlideHelpers.corner(6)}) or nil
    local caption = _SlideHelpers.text({Parent = box,
        Position = UDim2.fromOffset(o.playerSelect and (slideMobile and 38 or 34) or 11, 0),
        Size = UDim2.new(1, o.playerSelect and (slideMobile and -60 or -55) or -32, 1, 0),
        TextSize = 12, FontFace = Fonts.Medium,
        TextTruncate = Enum.TextTruncate.AtEnd})
    local chevron = _SlideHelpers.makeIcon("chevron", box, "SubText")
    chevron.Position = UDim2.new(1, -24, 0.5, -8)
    local function choices()
        local ok, values = pcall(function() return type(o.options) == "function" and o.options() or o.options end)
        return ok and type(values) == "table" and values or {}
    end
    local function displayValue(value)
        for _, option in ipairs(choices()) do
            if getDropdownOptionValue(option) == tostring(value) then return getDropdownOptionLabel(option) end
        end
        return tostring(value or "None")
    end
    local rebuildOpenPopup
    local function refreshCaption(value)
        if o.multiple then
            local count = 0
            for _, enabled in pairs(type(value) == "table" and value or {}) do
                if enabled then count += 1 end
            end
            caption.Text = count == 0 and "None" or tostring(count) .. " selected"
        else
            caption.Text = displayValue(value)
        end
        if selectedFace then
            local playerValue
            if o.multiple and type(value) == "table" then
                for username, enabled in pairs(value) do
                    if enabled then playerValue = resolveDropdownOptionPlayer(username) break end
                end
            elseif type(value) == "string" then
                playerValue = resolveDropdownOptionPlayer(value)
            end
            selectedFace.Visible = playerValue ~= nil
            if playerValue then
                selectedFace.Image = "rbxthumb://type=AvatarHeadShot&id=" .. playerValue.UserId .. "&w=150&h=150"
            end
        end
    end
    _SlideHelpers.registerControl(o.id, o.default or (o.multiple and {} or "None"), function(value)
        refreshCaption(value)
    end)
    window:OnLocaleChanged(function()
        if not box.Parent then return end
        refreshCaption(Flags[o.id])
        if rebuildOpenPopup then rebuildOpenPopup() end
    end)
    connect(box.Activated, function()
        local popupWidth = o.playerSelect and 288 or 232
        local popupHeight = math.min(slideMobile and 300 or 360, math.max(112, #choices() * (o.playerSelect and 46 or (slideMobile and 40 or 36)) + 60))
        openPopup(box, popupWidth, popupHeight, function(popup)
            local destroyed = false
            local popupConnections = {}
            local rowConnections = {}
            local search = _SlideHelpers.create("TextBox", {
                Parent = popup, Position = UDim2.fromOffset(8, 7), Size = UDim2.new(1, -16, 0, 30),
                BackgroundColor3 = "Tint", BackgroundTransparency = 0.08,
                Text = "", PlaceholderText = "Search...", ClearTextOnFocus = false,
                FontFace = Fonts.Medium, TextSize = 12, TextColor3 = "Text", PlaceholderColor3 = "Muted",
                TextXAlignment = LEFT,
            }, {_SlideHelpers.corner(7), _SlideHelpers.pad(0, 10, 0, 10)})
            local scrolling = _SlideHelpers.create("ScrollingFrame", {
                Parent = popup, Position = UDim2.fromOffset(7, 43), Size = UDim2.new(1, -14, 1, -50),
                BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
                CanvasSize = UDim2.new(), AutomaticCanvasSize = AUTO_Y,
                ScrollBarImageColor3 = "Muted",
            }, {_SlideHelpers.pad(2), _SlideHelpers.list(VERTICAL, 3)})
            local function rebuild()
                if destroyed or not popup.Parent then return end
                for _, connection in ipairs(rowConnections) do
                    if connection then connection:Disconnect(); RuntimeResourceManager.Root.Connections[connection] = nil end
                end
                table.clear(rowConnections)
                for _, object in ipairs(scrolling:GetChildren()) do
                    if object:IsA("GuiObject") then object:Destroy() end
                end
                local query = search.Text:lower()
                local matches = 0
                for _, option in ipairs(choices()) do
                    local name = getDropdownOptionValue(option)
                    local label = getDropdownOptionLabel(option)
                    local player = o.playerSelect and resolveDropdownOptionPlayer(name) or nil
                    local nickname = player and player.DisplayName or ""
                    if query == "" or name:lower():find(query, 1, true) or label:lower():find(query, 1, true) or nickname:lower():find(query, 1, true) then
                        matches += 1
                        local current = Flags[o.id]
                        local checked = o.multiple and type(current) == "table" and current[name] == true or (not o.multiple and current == name)
                        local tile = _SlideHelpers.button({Parent = scrolling, LayoutOrder = matches,
                            Size = UDim2.new(1, -2, 0, o.playerSelect and (slideMobile and 46 or 42) or (slideMobile and 40 or 32)),
                            BackgroundColor3 = WHITE, BackgroundTransparency = checked and 0.9 or 0.98,
                            ClipsDescendants = true}, {_SlideHelpers.corner(7)})
                        if player then
                            local avatar = _SlideHelpers.create("ImageLabel", {Parent = tile, Position = UDim2.fromOffset(6, 5),
                                Size = UDim2.fromOffset(32, 32), BackgroundColor3 = "Surface", BorderSizePixel = 0,
                                Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(player.UserId) .. "&w=150&h=150"}, {_SlideHelpers.corner(8)})
                        end
                        local indent = player and 46 or 10
                        _SlideHelpers.text({Parent = tile, Position = UDim2.fromOffset(indent, o.playerSelect and 3 or 0),
                            Size = UDim2.new(1, -indent - 28, 0, o.playerSelect and 20 or 32),
                            Text = player and nickname or label, FontFace = Fonts.Medium, TextSize = 12,
                            TextColor3 = checked and "Accent" or "Text", TextTruncate = Enum.TextTruncate.AtEnd})
                        if player then
                            _SlideHelpers.text({Parent = tile, Position = UDim2.fromOffset(indent, 21),
                                Size = UDim2.new(1, -indent - 26, 0, 16), Text = "@" .. name,
                                TextColor3 = "Muted", TextSize = 10, TextTruncate = Enum.TextTruncate.AtEnd})
                        end
                        if checked then
                            _SlideHelpers.text({Parent = tile, Position = UDim2.new(1, -26, 0, 0),
                                Size = UDim2.fromOffset(18, tile.Size.Y.Offset), Text = "✓",
                                TextColor3 = "Accent", TextSize = 15, TextXAlignment = RIGHT})
                        end
                        local tileConnection = connect(tile.Activated, function()
                            if o.multiple then
                                local nextValue = table.clone(type(Flags[o.id]) == "table" and Flags[o.id] or {})
                                if checked then nextValue[name] = nil else nextValue[name] = true end
                                if _SlideHelpers.setFlag(o.id, nextValue) then rebuild() end
                            else
                                if _SlideHelpers.setFlag(o.id, name) then closePopup() end
                            end
                        end)
                        rowConnections[#rowConnections + 1] = tileConnection
                    end
                end
                if matches == 0 then
                    _SlideHelpers.text({Parent = scrolling, Size = UDim2.new(1, 0, 0, 32),
                        Text = "No matching options", TextColor3 = "Muted", TextSize = 12})
                end
            end
            rebuildOpenPopup = rebuild
            popupConnections[#popupConnections + 1] = connect(search:GetPropertyChangedSignal("Text"), rebuild)
            if o.playerSelect then
                popupConnections[#popupConnections + 1] = connect(Players.PlayerAdded, rebuild)
                popupConnections[#popupConnections + 1] = connect(Players.PlayerRemoving, function()
                    uiDefer(rebuild)
                end)
            end
            connect(popup.Destroying, function()
                destroyed = true
                if rebuildOpenPopup == rebuild then rebuildOpenPopup = nil end
                for _, connection in ipairs(rowConnections) do
                    if connection then connection:Disconnect(); RuntimeResourceManager.Root.Connections[connection] = nil end
                end
                for _, connection in ipairs(popupConnections) do
                    if connection then connection:Disconnect(); RuntimeResourceManager.Root.Connections[connection] = nil end
                end
                _SlideHelpers.tween(chevron, 0.2, {Rotation = 0})
            end)
            _SlideHelpers.tween(chevron, 0.2, {Rotation = 180})
            rebuild()
        end)
    end)
    return {
        SetOptions = function(options)
            o.options = options or {}
            refreshCaption(Flags[o.id])
            if rebuildOpenPopup then rebuildOpenPopup() end
        end,
        Refresh = function()
            refreshCaption(Flags[o.id])
            if rebuildOpenPopup then rebuildOpenPopup() end
        end,
    }
end
function Card:dropdown(o)
    o.multiple = false
    return self:select(o)
end
function Card:multiSelect(o)
    o.multiple = true
    return self:select(o)
end
function Card:textInput(o)
    local row, title, description = self:_row(o.name, o.desc, o.desc and 50 or 40, slideMobile and 156 or 136)
    local field = _SlideHelpers.create("TextBox", {
        Parent = row, AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(slideMobile and 146 or 126, slideMobile and 36 or 30),
        BackgroundColor3 = WHITE, BackgroundTransparency = 0.94,
        FontFace = Fonts.Medium, TextSize = 12, TextColor3 = "Text",
        TextTruncate = Enum.TextTruncate.AtEnd, ClearTextOnFocus = false,
        PlaceholderText = o.placeholder or "Enter value", TextXAlignment = LEFT,
    }, {_SlideHelpers.corner(8), _SlideHelpers.pad(0, 7, 0, 7)})
    _SlideHelpers.lightStroke(field, 0.86)
    if o.placeholderKey then Slide:Localize(field, o.placeholderKey, "PlaceholderText", o.placeholder or "Enter value") end
    layoutWideControl(row, title, description, field, row.Size.Y.Offset, slideMobile and 156 or 136)
    _SlideHelpers.registerControl(o.id, o.default or "", function(value)
        if not field:IsFocused() then field.Text = tostring(value or "") end
    end)
    connect(field.FocusLost, function()
        local value = field.Text
        if o.maxLength and #value > o.maxLength then value = value:sub(1, o.maxLength) end
        if type(o.validate) == "function" and not o.validate(value) then
            field.Text = tostring(Flags[o.id] or "")
            return
        end
        if not _SlideHelpers.setFlag(o.id, value) then
            field.Text = tostring(Flags[o.id] or "")
        else
            field.Text = tostring(Flags[o.id] or "")
            if type(o.onCommit) == "function" then o.onCommit(Flags[o.id]) end
        end
    end)
end
SlideBindings.KEY_MODES = {
    { name = "Toggle", desc = "Press to switch on or off" },
    { name = "Hold", desc = "Active only while held" },
}
local function createKeybindControl(parent, o)
    local box, edge = createControlSurface({ Parent = parent, Size = UDim2.fromOffset(0, 28), AutomaticSize = AUTO_X })
    _SlideHelpers.pad(0, 10, 0, 10).Parent = box
    _SlideHelpers.create("UISizeConstraint", { Parent = box, MinSize = Vector2.new(52, 28) })
    _SlideHelpers.list(HORIZONTAL, 6, {
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        VerticalAlignment = Enum.VerticalAlignment.Center,
    }).Parent = box
    local keyLabel = _SlideHelpers.text({ Parent = box, LayoutOrder = 1, Size = UDim2.fromScale(0, 1), AutomaticSize = AUTO_X, FontFace = Fonts.SemiBold, TextSize = 13 })
    local modeLabel = o.modes and _SlideHelpers.text({ Parent = box, LayoutOrder = 2, Size = UDim2.fromScale(0, 1), AutomaticSize = AUTO_X, FontFace = Fonts.Bold, TextSize = 10, TextColor3 = "Muted" })
    local clearButton = nil
    if not o.keyboardOnly then
        clearButton = _SlideHelpers.button({
            Parent = box,
            LayoutOrder = 3,
            Size = UDim2.fromOffset(16, 16),
            BackgroundColor3 = WHITE,
            BackgroundTransparency = 0.9,
        }, { _SlideHelpers.round() })
        local clearIcon, paintClear = _SlideHelpers.makeIcon("close", clearButton, "Muted")
        clearIcon.AnchorPoint = Vector2.new(0.5, 0.5)
        clearIcon.Position = UDim2.fromScale(0.5, 0.5)
        _SlideHelpers.create("UIScale", { Parent = clearIcon, Scale = 0.55 })
        connect(clearButton.MouseEnter, function()
            _SlideHelpers.tween(clearButton, 0.2, { BackgroundColor3 = Theme.Danger, BackgroundTransparency = 0.75 })
            paintClear(Theme.Danger, 0.2)
        end)
        connect(clearButton.MouseLeave, function()
            _SlideHelpers.tween(clearButton, 0.2, { BackgroundColor3 = WHITE, BackgroundTransparency = 0.9 })
            paintClear(Theme.Muted, 0.2)
        end)
        connect(clearButton.MouseButton1Click, function()
            _SlideHelpers.setFlag(o.id, "None")
        end)
    end
    _SlideHelpers.registerControl(o.id, o.default or "None", function(value)
        local display = value
        if typeof(display) == "EnumItem" then
            local mouseNumber = display.EnumType == Enum.UserInputType and display.Name:match("^MouseButton(%d+)$")
            display = mouseNumber and ("MB" .. mouseNumber) or display.Name
        end
        if type(display) ~= "string" then display = "None" end
        keyLabel.Text = display
        local bound = display ~= "None"
        if modeLabel then
            modeLabel.Visible = bound
        end
        if clearButton then
            clearButton.Visible = bound
        end
    end)
    if o.modes then
        _SlideHelpers.registerControl(o.id .. "_mode", o.mode or "Toggle", function(value)
            modeLabel.Text = string.upper(value)
        end)
        connect(box.MouseButton2Click, function()
            openPopup(box, 196, 36 + #SlideBindings.KEY_MODES * 44, function(popup)
                _SlideHelpers.pad(6).Parent = popup
                _SlideHelpers.list(VERTICAL, 2).Parent = popup
                _SlideHelpers.text({ Parent = popup, LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 26), Text = "ACTIVATION", FontFace = Fonts.Bold, TextSize = 10, TextColor3 = Theme.Muted }, { _SlideHelpers.pad(0, 0, 0, 8) })
                for i, mode in ipairs(SlideBindings.KEY_MODES) do
                    local selected = Flags[o.id .. "_mode"] == mode.name
                    local item = _SlideHelpers.button({
                        Parent = popup,
                        LayoutOrder = i,
                        Size = UDim2.new(1, 0, 0, 42),
                        BackgroundColor3 = WHITE,
                        BackgroundTransparency = selected and 0.92 or 1,
                        ClipsDescendants = true,
                    }, { _SlideHelpers.corner(8) })
                    _SlideHelpers.text({ Parent = item, Position = UDim2.fromOffset(10, 5), Size = UDim2.new(1, -36, 0, 17), Text = mode.name, FontFace = Fonts.SemiBold, TextSize = 13, TextColor3 = selected and Theme.Accent or Theme.Text })
                    _SlideHelpers.text({ Parent = item, Position = UDim2.fromOffset(10, 22), Size = UDim2.new(1, -36, 0, 14), Text = mode.desc, TextSize = 11, TextColor3 = Theme.SubText })
                    if selected then
                        _SlideHelpers.create("Frame", { Parent = item, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(6, 6), BackgroundColor3 = Theme.Accent }, { _SlideHelpers.round() })
                    end
                    connect(item.MouseEnter, function()
                        _SlideHelpers.tween(item, 0.2, { BackgroundTransparency = 0.92 })
                    end)
                    connect(item.MouseLeave, function()
                        _SlideHelpers.tween(item, 0.2, { BackgroundTransparency = selected and 0.92 or 1 })
                    end)
                    connect(item.MouseButton1Click, function()
                        _SlideHelpers.setFlag(o.id .. "_mode", mode.name)
                        closePopup()
                    end)
                end
            end)
        end)
    end
    connect(box.MouseButton1Click, function()
        if SlideBindings.KeybindManager.Capture then return end
        keyLabel.Text = "Press a key"
        keyLabel.TextColor3 = Theme.Accent
        _SlideHelpers.tween(edge, 0.2, { Transparency = 0.5 })
        SlideBindings.KeybindManager:Begin(function(name)
            keyLabel.TextColor3 = Theme.Text
            _SlideHelpers.tween(edge, 0.2, { Transparency = 0.86 })
            if name == "Escape" then
                name = o.keyboardOnly and Flags[o.id] or "None"
            end
            if o.keyboardOnly and name:sub(1, 2) == "MB" then name = Flags[o.id] end
            if not _SlideHelpers.setFlag(o.id, name) then
                keyLabel.Text = tostring(Flags[o.id] or "None")
            end
        end)
    end)
    return box
end
function Card:keybind(o)
    local row, title, description = self:_row(o.name, o.desc, o.desc and 50 or 40, 120)
    local box = createKeybindControl(row, o)
    box.AnchorPoint = Vector2.new(1, 0.5)
    box.Position = UDim2.new(1, -10, 0.5, 0)
    layoutWideControl(row, title, description, box, row.Size.Y.Offset, 120)
end
do
    local SWATCHES = { "FFFFFF", "F4A6B8", "FF6B81", "FFB86B", "FDE68A", "7EE0B5", "5EEAD4", "9FD8FF", "A5B4FC", "C4B5FD" }
    local HUE_SEQUENCE = (function()
        local points = {}
        for i = 0, 6 do
            table.insert(points, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i / 6) % 1, 1, 1)))
        end
        return ColorSequence.new(points)
    end)()
    local PICKER_WIDTH, PICKER_HEIGHT, PICKER_INNER = 236, 248, 212
    function Card:color(o)
        local row = self:_row(o.name, o.desc, o.desc and 50 or 40, slideMobile and 56 or 50)
        local swatch = _SlideHelpers.button({
            Parent = row,
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -10, 0.5, 0),
            Size = UDim2.fromOffset(slideMobile and 44 or 40, slideMobile and 30 or 24),
        }, { _SlideHelpers.corner(7) })
        _SlideHelpers.lightStroke(swatch, 0.6)
        _SlideHelpers.registerControl(o.id, o.default, function(value, instant)
            _SlideHelpers.tween(swatch, instant and 0 or 0.3, { BackgroundColor3 = value })
        end)
        connect(swatch.MouseButton1Click, function()
            openPopup(swatch, PICKER_WIDTH, PICKER_HEIGHT, function(popup)
                local h, s, v = Flags[o.id]:ToHSV()
                local dragging = nil
                local pointer = nil
                local pickerConnections = {}
                local apply
                local square = _SlideHelpers.button({
                    Parent = popup,
                    Position = UDim2.fromOffset(12, 12),
                    Size = UDim2.fromOffset(PICKER_INNER, 130),
                    BackgroundColor3 = Color3.fromHSV(h, 1, 1),
                }, { _SlideHelpers.corner(8) })
                _SlideHelpers.create("Frame", { Parent = square, Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE }, {
                    _SlideHelpers.corner(8),
                    _SlideHelpers.create("UIGradient", { Transparency = NumberSequence.new(0, 1) }),
                })
                _SlideHelpers.create("Frame", { Parent = square, Size = UDim2.fromScale(1, 1), BackgroundColor3 = SlideBindings.BLACK }, {
                    _SlideHelpers.corner(8),
                    _SlideHelpers.create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }),
                })
                local squareCursor = _SlideHelpers.create("Frame", {
                    Parent = square,
                    ZIndex = 3,
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Size = UDim2.fromOffset(14, 14),
                    BackgroundTransparency = 1,
                }, { _SlideHelpers.round(), _SlideHelpers.create("UIStroke", { Color = WHITE, Thickness = 2 }) })
                local hueBar = _SlideHelpers.button({
                    Parent = popup,
                    Position = UDim2.fromOffset(12, 154),
                    Size = UDim2.fromOffset(PICKER_INNER, 10),
                    BackgroundColor3 = WHITE,
                }, { _SlideHelpers.round(), _SlideHelpers.create("UIGradient", { Color = HUE_SEQUENCE }) })
                local hueKnob = _SlideHelpers.create("Frame", {
                    Parent = hueBar,
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Size = UDim2.fromOffset(16, 16),
                }, { _SlideHelpers.round(), _SlideHelpers.create("UIStroke", { Color = WHITE, Thickness = 2 }) })
                local step = (PICKER_INNER - 18) / (#SWATCHES - 1)
                for i, hex in ipairs(SWATCHES) do
                    local preset = _SlideHelpers.button({
                        Parent = popup,
                        Position = UDim2.fromOffset(12 + (i - 1) * step, 178),
                        Size = UDim2.fromOffset(18, 18),
                        BackgroundColor3 = Color3.fromHex(hex),
                    }, { _SlideHelpers.round() })
                    local presetStroke = _SlideHelpers.create("UIStroke", { Parent = preset, Color = WHITE, Thickness = 1.5, Transparency = 1 })
                    connect(preset.MouseEnter, function()
                        _SlideHelpers.tween(presetStroke, 0.2, { Transparency = 0.2 })
                    end)
                    connect(preset.MouseLeave, function()
                        _SlideHelpers.tween(presetStroke, 0.2, { Transparency = 1 })
                    end)
                    connect(preset.MouseButton1Click, function()
                        h, s, v = Color3.fromHex(hex):ToHSV()
                        apply()
                    end)
                end
                local previewDot = _SlideHelpers.create("Frame", { Parent = popup, Position = UDim2.fromOffset(12, 208), Size = UDim2.fromOffset(28, 28) }, { _SlideHelpers.round() })
                _SlideHelpers.lightStroke(previewDot, 0.6)
                local hexBox = _SlideHelpers.create("TextBox", {
                    Parent = popup,
                    Position = UDim2.fromOffset(48, 208),
                    Size = UDim2.new(1, -60, 0, 28),
                    BackgroundColor3 = WHITE,
                    BackgroundTransparency = 0.94,
                    FontFace = Fonts.SemiBold,
                    TextSize = 13,
                    TextColor3 = Theme.Text,
                    TextXAlignment = LEFT,
                    ClearTextOnFocus = false,
                }, { _SlideHelpers.corner(7), _SlideHelpers.pad(0, 10, 0, 10) })
                _SlideHelpers.lightStroke(hexBox, 0.88)
                function apply(silent)
                    local color = Color3.fromHSV(h, s, v)
                    square.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
                    squareCursor.Position = UDim2.fromScale(s, 1 - v)
                    hueKnob.Position = UDim2.fromScale(h, 0.5)
                    hueKnob.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
                    previewDot.BackgroundColor3 = color
                    hexBox.Text = "#" .. string.upper((silent and Flags[o.id] or color):ToHex())
                    if not silent then
                        _SlideHelpers.setFlag(o.id, color)
                    end
                end
                local function dragFloatingControlTo(position)
                    if dragging == square then
                    s = math.clamp((position.X - square.AbsolutePosition.X) / math.max(square.AbsoluteSize.X, 1), 0, 1)
                    v = 1 - math.clamp((position.Y - square.AbsolutePosition.Y) / math.max(square.AbsoluteSize.Y, 1), 0, 1)
                    else
                    h = math.clamp((position.X - hueBar.AbsolutePosition.X) / math.max(hueBar.AbsoluteSize.X, 1), 0, 0.999)
                    end
                    apply()
                end
                for _, target in ipairs({square, hueBar}) do
                    connect(target.InputBegan, function(input)
                        if dragging or (input.UserInputType ~= Enum.UserInputType.MouseButton1
                            and input.UserInputType ~= Enum.UserInputType.Touch) then return end
                        dragging, pointer = target, input
                        dragFloatingControlTo(Vector2.new(input.Position.X, input.Position.Y))
                    end)
                end
                pickerConnections[#pickerConnections + 1] = connect(UserInputService.InputChanged, function(input)
                    if not dragging then return end
                    local isTouch = pointer.UserInputType == Enum.UserInputType.Touch and input == pointer
                    local isMouse = pointer.UserInputType == Enum.UserInputType.MouseButton1
                        and input.UserInputType == Enum.UserInputType.MouseMovement
                    if isTouch or isMouse then
                        dragFloatingControlTo(Vector2.new(input.Position.X, input.Position.Y))
                    end
                end)
                pickerConnections[#pickerConnections + 1] = connect(UserInputService.InputEnded, function(input)
                    if not dragging then return end
                    if input == pointer or (pointer.UserInputType == Enum.UserInputType.MouseButton1
                        and input.UserInputType == Enum.UserInputType.MouseButton1) then
                        dragging, pointer = nil, nil
                    end
                end)
                connect(popup.Destroying, function()
                    for _, c in ipairs(pickerConnections) do
                        c:Disconnect()
                    end
                end)
                connect(hexBox.FocusLost, function()
                    local hex = string.gsub(string.gsub(hexBox.Text, "#", ""), "%s", "")
                    if #hex == 6 and string.match(hex, "^%x+$") then
                        h, s, v = Color3.fromHex(hex):ToHSV()
                        apply()
                    else
                        hexBox.Text = "#" .. string.upper(Flags[o.id]:ToHex())
                    end
                end)
                apply(true)
            end)
        end)
    end
end
function Card:buttons(defs)
    self.order += 1
    local wrap = _SlideHelpers.create("Frame", {
        Parent = self.body,
        LayoutOrder = self.order,
        Size = UDim2.new(1, 0, 0, 42),
        BackgroundTransparency = 1,
    }, { _SlideHelpers.pad(3, 4, 3, 4), _SlideHelpers.list(HORIZONTAL, 8) })
    local count = #defs
    local names = {}
    for i, def in ipairs(defs) do
        table.insert(names, def.name)
        local primary = def.style == "primary"
        local danger = def.style == "danger"
        local restTransparency = primary and 0 or 0.93
        local btn = _SlideHelpers.button({
            Parent = wrap,
            LayoutOrder = i,
            Size = UDim2.new(1 / count, -math.ceil(8 * (count - 1) / count), 1, 0),
            BackgroundColor3 = primary and "Accent" or WHITE,
            BackgroundTransparency = restTransparency,
            Text = def.name,
            FontFace = Fonts.SemiBold,
            TextSize = 14,
            TextColor3 = (danger and Theme.Danger) or (primary and "OnAccent") or "Text",
            ClipsDescendants = true,
        }, { _SlideHelpers.corner(9) })
        _SlideHelpers.lightStroke(btn, primary and 0.6 or 0.86)
        local btnScale = _SlideHelpers.create("UIScale", { Parent = btn })
        connect(btn.MouseEnter, function()
            _SlideHelpers.tween(btn, 0.2, { BackgroundTransparency = primary and 0.12 or 0.88 })
        end)
        connect(btn.MouseLeave, function()
            _SlideHelpers.tween(btn, 0.2, { BackgroundTransparency = restTransparency })
            _SlideHelpers.tween(btnScale, 0.3, { Scale = 1 }, BACK)
        end)
        connect(btn.MouseButton1Down, function()
            playButtonRipple(btn)
            _SlideHelpers.tween(btnScale, 0.12, { Scale = 0.97 }, QUAD)
        end)
        connect(btn.MouseButton1Up, function()
            _SlideHelpers.tween(btnScale, 0.35, { Scale = 1 }, BACK)
        end)
        local busy = false
        local originalText = def.nameKey and Slide:Translate(def.nameKey) or def.name
        if def.nameKey then Slide:Localize(btn, def.nameKey, "Text", def.name) end
        local disabled = def.disabled == true
        btn.Active = not disabled
        btn.Interactable = not disabled
        btn.AutoButtonColor = false
        btn.TextTransparency = disabled and 0.45 or 0
        connect(btn.Activated, function()
            if busy or disabled or not btn.Parent then return end
            busy = true
            btn.Text = def.loadingText or "Working..."
            btn.TextTransparency = 0.25
            uiSpawn(function()
                local ok, failure = pcall(def.callback)
                busy = false
                if btn.Parent then
                    btn.Text = def.nameKey and translatedValue(def.nameKey, def.name) or originalText
                    btn.TextTransparency = disabled and 0.45 or 0
                end
                if not ok then warn("[Slide] Button callback failed: " .. tostring(failure)) end
            end)
        end)
    end
    table.insert(self.rows, { frame = wrap, search = string.lower(table.concat(names, " ")) })
end
function Card:assetGrid(o)
    local name = o.name or "Assets"
    local title = self:_row(name, o.desc, o.desc and 50 or 40, 0)
    local slot = self:custom(0)
    local grid = _SlideHelpers.create("Frame", {
        Parent = slot, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
    })
    local gap = math.max(0, tonumber(o.gap) or 8)
    local cellHeight = math.max(1, tonumber(o.cellHeight) or 98)
    local cellWidth = math.max(cellHeight, tonumber(o.minCellWidth) or 105)
    local gridLayout = _SlideHelpers.create("UIGridLayout", {
        Parent = grid, SortOrder = Enum.SortOrder.LayoutOrder,
        CellPadding = UDim2.fromOffset(gap, gap),
        CellSize = UDim2.fromOffset(cellWidth, cellHeight),
    })
    local currentOptions = o.options or {}
    local cells = {}
    local lastGridWidth = -1
    local function layoutGrid(force)
        local scale = math.max(SlideBindings.holderScale.Scale, 0.01)
        local width = grid.AbsoluteSize.X / scale
        if width <= 1 then width = slot.AbsoluteSize.X / scale end
        if width <= 1 then return end
        if not force and math.abs(width - lastGridWidth) < 0.5 then return end
        lastGridWidth = width
        local columns = math.max(1, math.floor((width + gap) / (cellWidth + gap)))
        columns = math.min(columns, math.max(1, #cells))
        gridLayout.FillDirectionMaxCells = columns
        local rows = math.ceil(#cells / columns)
        slot.Size = UDim2.new(1, 0, 0, rows > 0 and rows * cellHeight + (rows - 1) * gap or 0)
    end
    local function choices()
        local ok, values = pcall(function() return type(currentOptions) == "function" and currentOptions() or currentOptions end)
        return ok and type(values) == "table" and values or {}
    end
    local function valueOf(option)
        if type(option) ~= "table" then return tostring(option) end
        return tostring(option.Value or option.AssetId or option.Id or option.Image or option.Asset or "")
    end
    local function updateSelection(value)
        for _, item in ipairs(cells) do
            if item.Stroke and item.Stroke.Parent then
                item.Stroke.Color = tostring(item.Value) == tostring(value) and Theme.Accent or Theme.Border
                item.Stroke.Transparency = tostring(item.Value) == tostring(value) and 0.1 or 0.65
            end
        end
    end
    local function rebuild()
        for _, cell in ipairs(cells) do
            if cell.Connection then
                cell.Connection:Disconnect()
                RuntimeResourceManager.Root.Connections[cell.Connection] = nil
            end
            if cell.Button then cell.Button:Destroy() end
        end
        table.clear(cells)
        for index, option in ipairs(choices()) do
            local value = valueOf(option)
            local image = type(option) == "table" and (option.AssetId or option.Image or option.Asset or option.Value or option.Id) or value
            local label = getDropdownOptionLabel(option)
            local cell = _SlideHelpers.button({
                Parent = grid, LayoutOrder = index, BackgroundColor3 = "Surface", BackgroundTransparency = 0.08,
                Size = UDim2.fromOffset(cellWidth, cellHeight), ClipsDescendants = true,
            }, {_SlideHelpers.corner(9)})
            local stroke = _SlideHelpers.create("UIStroke", {Parent = cell, Color = Theme.Border, Transparency = 0.65, Thickness = 1.5})
            _SlideHelpers.create("ImageLabel", {Parent = cell, Position = UDim2.fromOffset(3, 3),
                Size = UDim2.new(1, -6, 1, -25), BackgroundTransparency = 1, Image = normalizeAsset(image),
                ScaleType = Enum.ScaleType.Crop}, {_SlideHelpers.corner(7)})
            _SlideHelpers.text({Parent = cell, Position = UDim2.new(0, 4, 1, -21), Size = UDim2.new(1, -8, 0, 19),
                Text = label, TextSize = 11, TextXAlignment = CENTER, FontFace = Fonts.SemiBold,
                TextTruncate = Enum.TextTruncate.AtEnd})
            local connection = connect(cell.Activated, function() _SlideHelpers.setFlag(o.id, value) end)
            cells[#cells + 1] = {Button = cell, Stroke = stroke, Value = value, Connection = connection}
        end
        layoutGrid(true)
        updateSelection(Flags[o.id])
    end
    _SlideHelpers.registerControl(o.id, tostring(o.default or ""), updateSelection)
    window:OnLocaleChanged(rebuild)
    connect(grid:GetPropertyChangedSignal("AbsoluteSize"), function()
        if grid.Parent then layoutGrid(false) end
    end)
    connect(SlideBindings.holderScale:GetPropertyChangedSignal("Scale"), function()
        if grid.Parent then layoutGrid(true) end
    end)
    rebuild()
    return {
        SetOptions = function(values) currentOptions = values or {}; rebuild() end,
        Refresh = rebuild,
    }
end
function Card:custom(height)
    self.order += 1
    return _SlideHelpers.create("Frame", {
        Parent = self.body,
        LayoutOrder = self.order,
        Size = UDim2.new(1, 0, 0, height),
        BackgroundTransparency = 1,
    })
end
function Card:info(name, value)
    local row = self:_row(name, nil, 34, 170)
    return _SlideHelpers.text({
        Parent = row,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -10, 0, 0),
        Size = UDim2.new(0, 170, 1, 0),
        Text = value,
        TextXAlignment = RIGHT,
        FontFace = Fonts.Medium,
        TextSize = 13,
        TextColor3 = "SubText",
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
end
local InterfaceController = {State = "Mounted"}
local shutdownInterface
function InterfaceController:Stop(reason)
    if self.State == "Stopped" or self.State == "Stopping" then return false end
    self.State = "Stopping"
    SlideBindings.KeybindManager:Cancel()
    closePopup()
    for _, connection in ipairs(SlideBindings.connections) do
        pcall(function() connection:Disconnect() end)
    end
    table.clear(SlideBindings.connections)
    Store.Subscribers = {}
    Store.All = {}
    Store.Bindings = {}
    if screen.Parent then
        screen:SetAttribute("Unloaded", true)
        screen:Destroy()
    end
    if env.SlideUnload == shutdownInterface then env.SlideUnload = nil end
    self.State = "Stopped"
    if RuntimeLifecycle.State == "Running" then RuntimeLifecycle:Stop(reason or "Slide interface unloaded") end
    return true
end
shutdownInterface = function() return window:Destroy() end
local statSession, setFpsStat, setPingStat, statPlayers
if window.Options.AutoHome ~= false then
local home = createPage("Home", "home", "OVERVIEW", "Your session at a glance")
do
    local function getGreetingText()
        local hour = tonumber(os.date("%H"))
        if hour < 12 then
            return "Good morning"
        elseif hour < 18 then
            return "Good afternoon"
        end
        return "Good evening"
    end
    local greet = createGlassCard(home, {
        Parent = home.scroll,
        LayoutOrder = 2,
        Size = UDim2.new(1, 0, 0, 100),
        ClipsDescendants = true,
    }, 14)
    _SlideHelpers.create("Frame", { Parent = greet, ZIndex = 0, Size = UDim2.fromScale(1, 1), BackgroundColor3 = "Accent" }, {
        _SlideHelpers.corner(14),
        _SlideHelpers.create("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.55, 1), NumberSequenceKeypoint.new(1, 0.9) }) }),
    })
    for gx = 0, 15 do
        for gy = 0, 5 do
            _SlideHelpers.create("Frame", {
                Parent = greet,
                Position = UDim2.new(1, -300 + gx * 14, 0, 15 + gy * 14),
                Size = UDim2.fromOffset(2, 2),
                BackgroundColor3 = WHITE,
                BackgroundTransparency = 0.97 - gx * 0.006,
            }, { _SlideHelpers.round() })
        end
    end
    local greetAvatar = _SlideHelpers.create("ImageLabel", {
        Parent = greet,
        Position = UDim2.fromOffset(20, 20),
        Size = UDim2.fromOffset(60, 60),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.92,
        Image = SlideBindings.HEADSHOT,
    }, { _SlideHelpers.round() })
    _SlideHelpers.create("UIStroke", { Parent = greetAvatar, Color = "Accent", Thickness = 2, Transparency = 0.2 })
    local drawGreetStatus = Account.statusDot(greetAvatar, 16)
    local greetTitle = _SlideHelpers.text({ Parent = greet, Position = UDim2.fromOffset(98, 26), Size = UDim2.fromOffset(320, 26), FontFace = Fonts.Bold, TextSize = 21, TextTruncate = Enum.TextTruncate.AtEnd })
    local greetLine = _SlideHelpers.text({
        Parent = greet,
        Position = UDim2.fromOffset(98, 54),
        Size = UDim2.fromOffset(320, 17),
        TextSize = 13,
        TextColor3 = "SubText",
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    Account.watch(function(account)
        greetTitle.Text = getGreetingText() .. ", " .. account.name
        greetLine.Text = "@" .. account.handle .. "  ·  Welcome to " .. window.Options.Title
        greetAvatar.Image = account.avatar
        drawGreetStatus(account)
    end)
    local gameName = _SlideHelpers.text({
        Parent = greet,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -20, 0, 32),
        Size = UDim2.fromOffset(220, 18),
        Text = "Loading experience...",
        TextXAlignment = RIGHT,
        FontFace = Fonts.SemiBold,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    _SlideHelpers.text({
        Parent = greet,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -20, 0, 52),
        Size = UDim2.fromOffset(220, 15),
        Text = "Place " .. game.PlaceId,
        TextXAlignment = RIGHT,
        TextSize = 12,
        TextColor3 = "Muted",
    })
    uiSpawn(function()
        local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, game.PlaceId)
        gameName.Text = ok and info.Name or "Unknown experience"
    end)
    local statsRow = _SlideHelpers.create("Frame", {
        Parent = home.scroll,
        LayoutOrder = 3,
        Size = UDim2.new(1, 0, 0, 90),
        BackgroundTransparency = 1,
    }, { _SlideHelpers.list(HORIZONTAL, 12) })
    local function createStatisticsCard(order, title, iconName, caption)
        local card = createGlassCard(home, { Parent = statsRow, LayoutOrder = order, Size = UDim2.new(0.25, -9, 1, 0) }, 12)
        _SlideHelpers.text({ Parent = card, Position = UDim2.fromOffset(14, 13), Size = UDim2.new(1, -50, 0, 14), Text = title, FontFace = Fonts.Bold, TextSize = 11, TextColor3 = "Muted" })
        _SlideHelpers.makeIcon(iconName, card, "Accent").Position = UDim2.new(1, -30, 0, 13)
        local value = _SlideHelpers.text({ Parent = card, Position = UDim2.fromOffset(14, 32), Size = UDim2.new(1, -28, 0, 30), Text = "N/A", FontFace = Fonts.Bold, TextSize = 26 })
        _SlideHelpers.text({ Parent = card, Position = UDim2.fromOffset(14, 63), Size = UDim2.new(1, -28, 0, 15), Text = caption, TextSize = 12, TextColor3 = "SubText" })
        local counter = RuntimeResourceManager.Root:NewInstance("NumberValue")
        connect(counter.Changed, function(current)
            if RuntimeLifecycle.State == "Running" then
                value.Text = tostring(math.floor(current + 0.5))
            end
        end)
        return value, function(target)
            _SlideHelpers.tween(counter, 0.6, { Value = target }, QUART)
        end
    end
    statSession = createStatisticsCard(1, "SESSION", "clock", "since launch")
    setFpsStat = select(2, createStatisticsCard(2, "FRAMERATE", "activity", "frames per second"))
    setPingStat = select(2, createStatisticsCard(3, "LATENCY", "signal", "milliseconds"))
    statPlayers = createStatisticsCard(4, "SERVER", "player", "players online")
end
    window.Home = {Raw = home, Name = "Home"}
end

local function createExpandableModule(page, options)
    local title = tostring(options.Name or options.Title or "Module")
    local description = tostring(options.Description or "")
    local flag = options.Flag or options.EnabledFlag
    local columnsCount = options.Columns == 2 and 2 or 1
    cardOrder += 1
    local frame = createGlassCard(page, {
        Parent = page.scroll,
        LayoutOrder = cardOrder,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = AUTO_Y,
    }, 12)
    local stackFrame = _SlideHelpers.create("Frame", {
        Parent = frame,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = AUTO_Y,
        BackgroundTransparency = 1,
    }, {_SlideHelpers.list(VERTICAL, 0)})
    local header = _SlideHelpers.button({
        Parent = stackFrame,
        LayoutOrder = 1,
        Size = UDim2.new(1, 0, 0, slideMobile and 70 or 64),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 1,
        ClipsDescendants = true,
    }, {_SlideHelpers.corner(12)})
    local badge = _SlideHelpers.create("Frame", {
        Parent = header,
        Position = UDim2.fromOffset(14, slideMobile and 17 or 14),
        Size = UDim2.fromOffset(36, 36),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 0.94,
    }, {_SlideHelpers.corner(10)})
    _SlideHelpers.lightStroke(badge, 0.86)
    local icon, paintIcon = _SlideHelpers.makeIcon(options.Icon or "settings", badge, "SubText")
    icon.Position = UDim2.fromOffset(10, 10)
    local titleLine = _SlideHelpers.create("Frame", {
        Parent = header,
        Position = UDim2.fromOffset(62, 13),
        Size = UDim2.new(1, -(62 + (flag and 196 or 50)), 0, 20),
        BackgroundTransparency = 1,
    }, {_SlideHelpers.list(HORIZONTAL, 6, {VerticalAlignment = Enum.VerticalAlignment.Center})})
    local titleLabel = _SlideHelpers.text({
        Parent = titleLine,
        LayoutOrder = 1,
        Size = UDim2.fromScale(0, 1),
        AutomaticSize = AUTO_X,
        Text = title,
        FontFace = Fonts.SemiBold,
        TextSize = 15,
    })
    if options.NameKey then Slide:Localize(titleLabel, options.NameKey, "Text", title) end
    if type(options.Chip) == "string" and SlideBindings.CHIP_COLORS[options.Chip] then
        createStatusChip(titleLine, options.Chip)
    end
    local descriptionLabel = _SlideHelpers.text({
        Parent = header,
        Position = UDim2.fromOffset(62, 34),
        Size = UDim2.new(1, -(62 + (flag and 196 or 50)), 0, 16),
        Text = description,
        TextSize = 12,
        TextColor3 = "SubText",
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    if options.DescriptionKey then Slide:Localize(descriptionLabel, options.DescriptionKey, "Text", description) end
    local right = _SlideHelpers.create("Frame", {
        Parent = header,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 0.5, 0),
        Size = UDim2.fromOffset(0, 32),
        AutomaticSize = AUTO_X,
        BackgroundTransparency = 1,
    }, {_SlideHelpers.list(HORIZONTAL, 8, {
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        VerticalAlignment = Enum.VerticalAlignment.Center,
    })})
    connect(right:GetPropertyChangedSignal("AbsoluteSize"), function()
        local reserved = 62 + right.AbsoluteSize.X / math.max(SlideBindings.holderScale.Scale, 0.01) + 24
        titleLine.Size = UDim2.new(1, -reserved, 0, 20)
        descriptionLabel.Size = UDim2.new(1, -reserved, 0, 16)
    end)
    local divider = _SlideHelpers.create("Frame", {
        Parent = stackFrame,
        LayoutOrder = 2,
        Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 1,
    })
    local clip = _SlideHelpers.create("Frame", {
        Parent = stackFrame,
        LayoutOrder = 3,
        Size = UDim2.new(1, 0, 0, 0),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
    })
    local body = _SlideHelpers.create("Frame", {
        Parent = clip,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = AUTO_Y,
        BackgroundTransparency = 1,
    }, {_SlideHelpers.pad(10, 12, 14, 12)})
    local columns = {}
    if columnsCount == 2 then
        columns[1] = _SlideHelpers.create("Frame", {
            Parent = body,
            Size = UDim2.new(0.5, -6, 0, 0),
            AutomaticSize = AUTO_Y,
            BackgroundTransparency = 1,
        }, {_SlideHelpers.list(VERTICAL, 10)})
        columns[2] = _SlideHelpers.create("Frame", {
            Parent = body,
            Position = UDim2.new(0.5, 6, 0, 0),
            Size = UDim2.new(0.5, -6, 0, 0),
            AutomaticSize = AUTO_Y,
            BackgroundTransparency = 1,
        }, {_SlideHelpers.list(VERTICAL, 10)})
    else
        columns[1] = _SlideHelpers.create("Frame", {
            Parent = body,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = AUTO_Y,
            BackgroundTransparency = 1,
        }, {_SlideHelpers.list(VERTICAL, 10)})
        columns[2] = columns[1]
    end
    if slideMobile and columns[2] ~= columns[1] then
        SlideBindings.mobileColumnLayouts[#SlideBindings.mobileColumnLayouts + 1] = {
            Container = body, Left = columns[1], Right = columns[2], Layout = nil,
        }
        if mobileLayoutUpdate then mobileLayoutUpdate(holder.Size.X.Offset) end
    end
    local module = {
        frame = frame,
        header = header,
        clip = clip,
        body = body,
        columns = columns,
        rows = {},
        order = 0,
        expanded = false,
        userExpanded = false,
        search = string.lower(title .. " " .. description),
        enabled = false,
    }
    local gear = _SlideHelpers.button({
        Parent = right,
        LayoutOrder = 3,
        Size = UDim2.fromOffset(32, 32),
        BackgroundColor3 = WHITE,
        BackgroundTransparency = 1,
        ClipsDescendants = true,
    }, {_SlideHelpers.corner(8)})
    local gearIcon, paintGear = _SlideHelpers.makeIcon("gear", gear, "SubText")
    gearIcon.AnchorPoint = Vector2.new(0.5, 0.5)
    gearIcon.Position = UDim2.fromScale(0.5, 0.5)
    connect(gear.MouseEnter, function()
        _SlideHelpers.tween(gear, 0.2, {BackgroundTransparency = 0.92})
    end)
    connect(gear.MouseLeave, function()
        _SlideHelpers.tween(gear, 0.2, {BackgroundTransparency = 1})
    end)
    if flag then
        local enabledButton = _SlideHelpers.button({
            Parent = right,
            LayoutOrder = 2,
            Size = UDim2.fromOffset(slideMobile and 52 or 42, slideMobile and 38 or 32),
            BackgroundTransparency = 1,
        })
        local track = createToggleSwitch(enabledButton, flag, options.Default == true)
        track.AnchorPoint = Vector2.new(0.5, 0.5)
        track.Position = UDim2.fromScale(0.5, 0.5)
        connect(enabledButton.MouseButton1Down, function() playButtonRipple(enabledButton) end)
        connect(enabledButton.MouseButton1Click, function() toggleConfiguredFlag(flag, title) end)
        Store:Subscribe(flag, function(value)
            module.enabled = value == true
            _SlideHelpers.tween(badge, 0.3, {
                BackgroundColor3 = module.enabled and Theme.Accent or WHITE,
                BackgroundTransparency = module.enabled and 0.84 or 0.94,
            })
            paintIcon(module.enabled and Theme.Accent or Theme.SubText, 0.3)
        end)
        module.enabled = Flags[flag] == true
        if module.enabled then
            badge.BackgroundColor3 = Theme.Accent
            badge.BackgroundTransparency = 0.84
            paintIcon(Theme.Accent, 0)
        end
        local keybindSpec = options.HeaderKeybind
        if keybindSpec == nil then keybindSpec = options.Keybind end
        if keybindSpec == nil then keybindSpec = options.key end
        if keybindSpec == true or type(keybindSpec) == "table" then
            local keyOptions = type(keybindSpec) == "table" and keybindSpec or {}
            local bindId = keyOptions.Flag or keyOptions.Id or keyOptions.id or options.KeybindFlag or (flag .. "_bind")
            assert(type(bindId) == "string" and bindId ~= "" and bindId ~= flag, "Module keybind requires a unique flag")
            assert(not SlideBindings.bindIds[bindId] and not SlideBindings.independentKeys[bindId]
                and Store.Defaults[bindId] == nil and Store.Defaults[bindId .. "_mode"] == nil,
                "Duplicate module keybind flag: " .. bindId)
            local defaultKey = keyOptions.Default or keyOptions.default or keyOptions.Key or keyOptions.key or options.DefaultKey or "None"
            defaultKey = normalizeKeybindInput(defaultKey)
            assert(isValidKeybindInput(defaultKey), "Invalid default module key")
            local keyMode = keyOptions.Mode or keyOptions.mode or options.KeybindMode or "Toggle"
            assert(keyMode == "Toggle" or keyMode == "Hold", "Module keybind mode must be Toggle or Hold")
            SlideBindings.bindIds[bindId] = true
            SlideBindings.slidePreferences[bindId] = true
            SlideBindings.slidePreferences[bindId .. "_mode"] = true
            if not slideMobile then
                createKeybindControl(right, {
                    id = bindId,
                    default = defaultKey,
                    modes = true,
                    mode = keyMode,
                }).LayoutOrder = 1
            else
                Store:Register(bindId, defaultKey)
                Store:Register(bindId .. "_mode", keyMode)
            end
            module.keybindFlag = bindId
            SlideBindings.toggleMeta[flag] = {module = title, bind = bindId}
            table.insert(SlideBindings.moduleOrder, flag)
            local assigned = {}
            local menuKey = Flags.ui_menu_key
            if isValidMenuKeybind(menuKey) then assigned[menuKey] = true end
            for _, moduleFlag in ipairs(SlideBindings.moduleOrder) do
                local metadata = SlideBindings.toggleMeta[moduleFlag]
                local key = metadata and Flags[metadata.bind]
                if key and key ~= "None" then
                    if not isValidKeybindInput(key) or assigned[key] then
                        Store:Set(metadata.bind, "None", {Source = "keybind"})
                    else
                        assigned[key] = true
                    end
                end
                if metadata and Flags[metadata.bind .. "_mode"] == "Hold" and Flags[moduleFlag] then
                    setHolding(moduleFlag, false)
                end
            end
        end
    end
    local function getModuleHeight()
        local scale = math.max(SlideBindings.holderScale.Scale, 0.01)
        local contentHeight = 0
        for index, column in ipairs(columns) do
            if index == 1 or column ~= columns[1] then
                local height = column.AbsoluteSize.Y
                local layout = column:FindFirstChildOfClass("UIListLayout")
                if layout then height = math.max(height, layout.AbsoluteContentSize.Y) end
                contentHeight = math.max(contentHeight, height)
            end
        end
        return math.max(body.AbsoluteSize.Y / scale, contentHeight / scale + 24)
    end
    local scheduleHeightRefresh
    function module.setExpanded(expanded, fromUser)
        expanded = expanded == true
        if fromUser then
            module.userExpanded = expanded
            if expanded and options.SingleOpen ~= false then
                local previous = page.openModule
                page.openModule = module
                if previous and previous ~= module then previous.setExpanded(false, true) end
            elseif not expanded and page.openModule == module then
                page.openModule = nil
            end
        end
        if fromUser and type(options.OnExpanded) == "function" then
            options.OnExpanded(expanded)
        end
        if module.expanded == expanded then return end
        module.expanded = expanded
        _SlideHelpers.tween(clip, 0.32, {Size = UDim2.new(1, 0, 0, expanded and getModuleHeight() or 0)})
        if expanded then
            body.Position = UDim2.fromOffset(0, -12)
            _SlideHelpers.tween(body, 0.55, {Position = UDim2.fromOffset(0, 0)})
            if scheduleHeightRefresh then scheduleHeightRefresh() end
        end
        _SlideHelpers.tween(gearIcon, 0.5, {Rotation = expanded and 90 or 0})
        paintGear(expanded and Theme.Accent or Theme.SubText, 0.3)
        _SlideHelpers.tween(divider, 0.3, {BackgroundTransparency = expanded and 0.94 or 1})
    end
    function module.onSearch(matched, cleared)
        if cleared then
            module.setExpanded(module.userExpanded, false)
        elseif matched then
            module.setExpanded(true, false)
        end
    end
    local function refreshHeight()
        if not module.expanded or not clip.Parent then return end
        local height = getModuleHeight()
        if math.abs(clip.Size.Y.Offset - height) > 0.5 then
            clip.Size = UDim2.new(1, 0, 0, height)
        end
    end
    local heightRefreshQueued = false
    scheduleHeightRefresh = function()
        if not module.expanded or heightRefreshQueued then return end
        heightRefreshQueued = true
        uiSpawn(function()
            RunService.RenderStepped:Wait()
            RunService.RenderStepped:Wait()
            heightRefreshQueued = false
            refreshHeight()
        end)
    end
    module.RefreshHeight = scheduleHeightRefresh
    connect(body:GetPropertyChangedSignal("AbsoluteSize"), scheduleHeightRefresh)
    connect(body.DescendantAdded, scheduleHeightRefresh)
    connect(body.DescendantRemoving, scheduleHeightRefresh)
    for index, column in ipairs(columns) do
        if index == 1 or column ~= columns[1] then
            connect(column:GetPropertyChangedSignal("AbsoluteSize"), scheduleHeightRefresh)
            local layout = column:FindFirstChildOfClass("UIListLayout")
            if layout then connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), scheduleHeightRefresh) end
        end
    end
    connect(header.MouseButton1Down, function() playButtonRipple(header) end)
    connect(header.MouseButton1Click, function() module.setExpanded(not module.expanded, true) end)
    connect(gear.MouseButton1Down, function() playButtonRipple(gear) end)
    connect(gear.MouseButton1Click, function() module.setExpanded(not module.expanded, true) end)
    function module:section(titleText, column)
        self.order += 1
        local frame = _SlideHelpers.create("Frame", {
            Parent = self.columns[column == 2 and 2 or 1],
            LayoutOrder = self.order,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = AUTO_Y,
            BackgroundColor3 = WHITE,
            BackgroundTransparency = 0.975,
        }, {_SlideHelpers.corner(10), _SlideHelpers.pad(2, 2, 6, 2), _SlideHelpers.list(VERTICAL, 2)})
        if titleText then
            _SlideHelpers.text({
                Parent = frame,
                LayoutOrder = 0,
                Size = UDim2.new(1, 0, 0, 26),
                Text = string.upper(titleText),
                FontFace = Fonts.Bold,
                TextSize = 10,
                TextColor3 = "Muted",
                TextYAlignment = Enum.TextYAlignment.Bottom,
            }, {_SlideHelpers.pad(0, 0, 4, 10)})
        end
        return setmetatable({body = frame, rows = self.rows, order = 0}, Card)
    end
    table.insert(page.cards, module)
    if flag and options.Keybind == true and refreshKeybindPanel then refreshKeybindPanel() end
    return module
end

local function completeWindow()
local api = window
local Tab = {}; Tab.__index = Tab
local Module = {}; Module.__index = Module
api.Flags = Flags
api.Store = Store
api.Screen = screen
api.Frame = holder
api.Icon = _SlideHelpers.makeIcon
api.Theme = Theme
api.InterfaceController = InterfaceController
api.Unload = shutdownInterface
api.Config = native.Config
api.Elements = {
    Screen = screen, Window = holder, Header = header, Sidebar = sidebar,
    Nav = navList, Content = content, Wallpaper = slideWallpaper,
    Search = searchBox, Watermark = watermarkView.Frame, KeybindList = SlideBindings.keybindPanel,
}
api.Tabs = {}
api.TabsByName = {}
api.Modules = {}
api.Defaults = Store.Defaults
api.HeldFlags = SlideBindings.heldKeys
api.PendingTab = api.ConfigValues["interface.selectedtab"]
local function syncControl(id, value)
    if Store.Defaults[id] ~= nil and not areFlagValuesEqual(Flags[id], value) then
        Store:Publish(id, value)
    end
end

function window:CreateWatermark(options)
    if SlideBindings.watermark and SlideBindings.watermark.Parent then SlideBindings.watermark:Destroy() end
    watermarkView = createWatermark(options or {})
    SlideBindings.watermark.Visible = Flags.ui_watermark == true
    self.Elements.Watermark = watermarkView.Frame
    return watermarkView.Frame
end
function window:CreateKeybindList(options)
    options = options or {}
    if options.Position then SlideBindings.keybindPanel.Position = options.Position end
    if options.Width then SlideBindings.keybindPanel.Size = UDim2.new(0, options.Width, 0, 0) end
    SlideBindings.keybindPanel.Visible = options.Visible == true or options.Visible == nil and Flags.ui_keybindlist == true
    return SlideBindings.keybindPanel
end
function window:Notify(title, message, kind)
    if type(title) == "table" then
        local options = title
        local content = options.MessageKey and Slide:Translate(options.MessageKey, table.unpack(options.Args or {})) or options.Message or options.Text or options.Content or ""
        local kind = options.Type or options.Kind
        if kind == "error" then kind = "danger" elseif kind == "done" then kind = "success" end
        return notify(options.TitleKey and Slide:Translate(options.TitleKey) or options.Title or self.Options.Title, tostring(content), kind)
    end
    return notify(title or self.Options.Title, tostring(message or ""), kind)
end
function window:SetFlag(flag, value, options)
    if type(options) == "boolean" then options = {Silent = options} end
    options = options or {}
    if options.Save == false then
        local suppress = native.Config.SuppressSave
        native.Config.SuppressSave = true
        local ok = Store:Set(flag, value, options)
        native.Config.SuppressSave = suppress
        return ok
    end
    return Store:Set(flag, value, options)
end
function window:GetFlag(flag, fallback)
    local value = Flags[flag]
    return value ~= nil and value or fallback
end
function window:SetKeybind(flag, key, mode)
    local metadata = SlideBindings.toggleMeta[flag]
    if not metadata then return false, "Keybinds disabled for this control" end
    local bindId = metadata.bind
    key = normalizeKeybindInput(key)
    if not isValidKeybindInput(key) then return false, "Invalid key" end
    if mode ~= nil and mode ~= "Toggle" and mode ~= "Hold" then return false, "Invalid keybind mode" end
    if not self:SetFlag(bindId, key) then return false, "Unable to set keybind" end
    if mode ~= nil and not self:SetFlag(bindId .. "_mode", mode) then return false, "Unable to set keybind mode" end
    return true
end
function window:GetKeybind(flag)
    local metadata = SlideBindings.toggleMeta[flag]
    if not metadata then return nil end
    return self:GetFlag(metadata.bind, "None"), self:GetFlag(metadata.bind .. "_mode", "Toggle")
end
function window:SetKeybindMode(flag, mode)
    local metadata = SlideBindings.toggleMeta[flag]
    if not metadata then return false, "Keybinds disabled for this control" end
    if mode ~= "Toggle" and mode ~= "Hold" then return false, "Invalid keybind mode" end
    return self:SetFlag(metadata.bind .. "_mode", mode)
end
function window:OnChanged(flag, callback)
    return Store:Subscribe(flag, function(value, _, info) callback(value, info or {Flag = flag, Source = "code"}) end)
end
function window:SetInterfaceSize(percent, device)
    percent = math.clamp(tonumber(percent) or 75, self.Options.MinScale, self.Options.MaxScale)
    local target = device or (slideMobile and "Mobile" or "Desktop")
    if target == "Mobile" then
        RuntimeLifecycle.Editable.Interface.ScalePreferenceMobile = percent / 100
        self.ConfigValues["interface.size.mobile"] = percent
    else
        UI.ScalePreference = percent / 100
        self.ConfigValues["interface.size.desktop"] = percent
    end
    syncControl(target == "Mobile" and "interface.size.mobile" or "interface.size.desktop", percent)
    if UI.ApplyInterfaceScale then UI.ApplyInterfaceScale() end
    self:_scheduleSave()
end
function window:SetBackground(image, transparency)
    self.Background = normalizeAsset(image)
    slideWallpaper.Image = self.Background
    self.ConfigValues["interface.background"] = self.Background
    syncControl("interface.background", self.Background)
    if type(transparency) == "number" then
        slideWallpaper.ImageTransparency = math.clamp(transparency, 0, 1)
        self.ConfigValues["interface.background.transparency"] = slideWallpaper.ImageTransparency
        syncControl("interface.background.transparency", slideWallpaper.ImageTransparency)
    end
    self:_scheduleSave()
end
function window:CreateBackground(options)
    if type(options) == "table" then
        self:SetBackground(options.Image or options.Asset or options.Id, options.Transparency)
        return slideWallpaper
    end
    self:SetBackground(options)
    return slideWallpaper
end
function window:AddBackground(options, image)
    if type(options) ~= "table" then options = {Name = tostring(options), Image = image} end
    table.insert(self.Backgrounds, {Name = options.Name or options.Title or "Custom", Image = normalizeAsset(options.Image or options.Asset or options.Id)})
    if self.RefreshBackgrounds then self:RefreshBackgrounds() end
end
function window:SetMobileButtonAsset(value)
    self.Options.MobileButtonAsset = normalizeAsset(value)
    self.ConfigValues["interface.mobile.button.asset"] = self.Options.MobileButtonAsset
    syncControl("interface.mobile.button.asset", self.Options.MobileButtonAsset)
    if slideMobileToggle then slideMobileToggle.Image = self.Options.MobileButtonAsset end
    self:_scheduleSave()
end
function window:SetMobileButtonOpacity(percent)
    percent = math.clamp(tonumber(percent) or 100, 0, 100)
    self.ConfigValues["interface.mobile.button.opacity"] = percent
    syncControl("ui_mobile_opacity", percent)
    if slideMobileToggle then slideMobileToggle.ImageTransparency = 1 - percent / 100 end
    self:_scheduleSave()
end
function window:CreateMobileButton(options)
    options = options or {}
    if options.Asset then self:SetMobileButtonAsset(options.Asset) end
    if options.Opacity then self:SetMobileButtonOpacity(options.Opacity) end
    if slideMobileToggle and options.Position then slideMobileToggle.Position = options.Position end
    return slideMobileToggle
end
local dragTarget
local function collectVisibilityFade(window)
    local entries = _SlideHelpers.collectFade(holder)
    local targets = window.VisibilityFadeTargets
    if not targets then
        targets = setmetatable({}, {__mode = "k"})
        window.VisibilityFadeTargets = targets
    end
    for _, entry in ipairs(entries) do
        local instanceTargets = targets[entry[1]]
        if not instanceTargets then
            instanceTargets = {}
            targets[entry[1]] = instanceTargets
        end
        local target = instanceTargets[entry[2]]
        if target == nil then
            target = entry[3]
            instanceTargets[entry[2]] = target
        end
        entry[3] = target
    end
    return entries
end
local function restoreVisibilityFade(window)
    for instance, properties in pairs(window.VisibilityFadeTargets or {}) do
        if instance.Parent and instance:IsDescendantOf(holder) then
            for property, target in pairs(properties) do instance[property] = target end
        end
    end
end
local function cancelVisibilityTweens(window)
    for _, tween in ipairs(window.VisibilityTweens or {}) do
        pcall(function() tween:Cancel() end)
    end
    table.clear(window.VisibilityTweens or {})
end
local function playVisibilityTween(window, instance, duration, goal, style, direction)
    local tween = _SlideHelpers.tween(instance, duration, goal, style, direction)
    if tween then
        window.VisibilityTweens = window.VisibilityTweens or {}
        window.VisibilityTweens[#window.VisibilityTweens + 1] = tween
    end
    return tween
end
function window:SetVisible(open)
    if self.Destroyed then return end
    open = open == true
    if self.Visible == open then return end
    cancelVisibilityTweens(self)
    restoreVisibilityFade(self)
    self.Visible = open
    closePopup()
    if open then
        self.VisibilityRevision = (self.VisibilityRevision or 0) + 1
        holder.Position = dragTarget + UDim2.fromOffset(0, 15)
        holder.Visible = true
        local entries = collectVisibilityFade(self)
        for _, entry in ipairs(entries) do entry[1][entry[2]] = 1 end
        for _, entry in ipairs(entries) do playVisibilityTween(self, entry[1], 0.37, {[entry[2]] = entry[3]}, QUART) end
        playVisibilityTween(self, holder, 0.46, {Position = dragTarget}, QUINT)
    else
        local tick = (self.VisibilityRevision or 0) + 1
        self.VisibilityRevision = tick
        local entries = collectVisibilityFade(self)
        for _, entry in ipairs(entries) do playVisibilityTween(self, entry[1], 0.22, {[entry[2]] = 1}, QUAD, IN) end
        playVisibilityTween(self, holder, 0.24, {Position = dragTarget + UDim2.fromOffset(0, 15)}, QUAD, IN)
        uiDelay(0.24, function()
            if self.VisibilityRevision == tick and not self.Visible then
                holder.Visible = false
                for _, entry in ipairs(entries) do
                    if entry[1] and entry[1].Parent then entry[1][entry[2]] = entry[3] end
                end
            end
        end)
    end
end
function window:Toggle()
    self:SetVisible(not self.Visible)
end
function window:SelectTab(tab)
    if type(tab) == "string" then tab = self.TabsByName[tab] end
    if not tab then return false end
    self.SelectedTab = tab
    setActiveNavigationPage(tab.Raw)
    self.ConfigValues["interface.selectedtab"] = tab.Name
    if screen.Parent then self:_scheduleSave() end
    return true
end
function window:CreateTab(spec)
    if type(spec) == "string" then spec = {Name = spec} end
    assert(type(spec) == "table", "CreateTab expects a table")
    local name = spec.Name or spec.Title
    assert(type(name) == "string" and name ~= "", "Tab requires Name")
    assert(not self.TabsByName[name], "Duplicate tab: " .. name)
    local group = spec.Group or "FEATURES"
    if self.LastGroup ~= group then
        createNavigationGroup(string.upper(group))
        self.LastGroup = group
    end
    local raw = createPage(name, spec.Icon or "settings", spec.Breadcrumb or string.upper(group .. " / " .. name), spec.Description or "", spec.SideWidth, spec)
    local tab = setmetatable({Window = self, Raw = raw, Name = name, Options = spec, Modules = {}, NextColumn = 0}, Tab)
    table.insert(self.Tabs, tab)
    self.TabsByName[name] = tab
    raw.Tab = tab
    if not currentPage then setActiveNavigationPage(raw) end
    if self.PendingTab == name then
        self:SelectTab(tab)
        self.PendingTab = nil
    end
    return tab
end
local function controlOptions(options, name)
    if type(options) == "table" then return options end
    return {Name = tostring(options or name or "Control")}
end
local function prepareControl(module, spec)
    local name = spec.Name or spec.Title or spec.Flag or spec.Id
    local flag = spec.Flag or spec.Id or (module.Tab.Name .. "/" .. module.Name .. "/" .. name)
    flag = tostring(flag)
    assert(module.Window.Controls[flag] == nil, "Duplicate flag " .. flag)
    return name, flag
end
function Tab:CreateModule(spec)
    spec = controlOptions(spec, "Module")
    local name = tostring(spec.Name or spec.Title or "Module")
    local flag = spec.Flag or spec.EnabledFlag
    if spec.Toggle == true and not flag then
        flag = "module." .. sanitize(self.Name, "Tab") .. "." .. sanitize(name, "Module")
    end
    local moduleKeybind = spec.HeaderKeybind
    if moduleKeybind == nil then moduleKeybind = spec.Keybind end
    if moduleKeybind == nil then moduleKeybind = spec.key end
    if (moduleKeybind == true or type(moduleKeybind) == "table") and not flag then
        error("Module keybind requires a module Flag or Toggle = true", 2)
    end
    if flag then
        assert(type(flag) == "string" and flag ~= "", "Module Flag must be a string")
        assert(not self.Window.Controls[flag], "Duplicate module flag: " .. flag)
    end
    local moduleOptions = {}
    for key, value in pairs(spec) do moduleOptions[key] = value end
    moduleOptions.Name = name
    moduleOptions.Flag = flag
    local expansionKey = "interface.module.expanded." .. sanitize(self.Name, "Tab") .. "." .. sanitize(name, "Module")
    if spec.PersistExpanded ~= false then
        moduleOptions.OnExpanded = function(expanded)
            self.Window.ConfigValues[expansionKey] = expanded
            self.Window:_scheduleSave()
        end
    end
    local raw = createExpandableModule(self.Raw, moduleOptions)
    local module = setmetatable({
        Window = self.Window, Tab = self, Raw = raw, Name = name,
        Options = spec, Controls = {}, ColumnCards = {}, Flag = flag,
        Frame = raw.frame, Header = raw.header, Body = raw.body, Native = raw,
    }, Module)
    module.ColumnCards[1] = raw:section(spec.Section, 1)
    if spec.Columns == 2 then module.ColumnCards[2] = raw:section(spec.RightSection, 2) end
    module.RawCard = module.ColumnCards[1]
    module.Raw = module.RawCard
    function module:SetExpanded(expanded)
        raw.setExpanded(expanded, true)
    end
    function module:IsExpanded()
        return raw.expanded
    end
    function module:ToggleExpanded()
        raw.setExpanded(not raw.expanded, true)
    end
    function module:SetEnabled(enabled)
        assert(self.Flag, "This module has no header toggle; use Toggle = true or Flag")
        return self.Window:SetFlag(self.Flag, enabled == true)
    end
    function module:GetEnabled()
        return self.Flag and self.Window:GetFlag(self.Flag, false) or nil
    end
    module.KeybindFlag = raw.keybindFlag
    function module:HasKeybind()
        return self.KeybindFlag ~= nil
    end
    function module:SetKeybind(key, mode)
        assert(self.Flag and self.KeybindFlag, "Header keybind is not enabled for this module")
        return self.Window:SetKeybind(self.Flag, key, mode)
    end
    function module:GetKeybind()
        if not self.Flag or not self.KeybindFlag then return nil end
        return self.Window:GetKeybind(self.Flag)
    end
    function module:SetKeybindMode(mode)
        assert(self.Flag and self.KeybindFlag, "Header keybind is not enabled for this module")
        return self.Window:SetKeybindMode(self.Flag, mode)
    end
    function module:GetKeybindMode()
        local _, mode = self:GetKeybind()
        return mode
    end
    function module:ClearKeybind()
        return self:SetKeybind("None")
    end
    function module:_cardFor(controlSpec)
        local which = (controlSpec.Column == "Right" or controlSpec.Column == 2) and 2 or 1
        return self.ColumnCards[which] or self.ColumnCards[1]
    end
    function module:AddSection(title, column)
        local which = (column == "Right" or column == 2) and 2 or 1
        local spec = type(title) == "table" and title or {Name = title}
        local heading = spec.Name or spec.Title or spec.Text
        local card = raw:section(heading, which)
        if spec.NameKey and heading then
            for _, child in ipairs(card.body:GetChildren()) do
                if child:IsA("TextLabel") and child.Text == string.upper(heading) then
                    Slide:Localize(child, spec.NameKey, "Text", string.upper(heading))
                end
            end
        end
        self.ColumnCards[which] = card
        if which == 1 then self.Raw = card end
        return card
    end
    if flag then
        local control = {Flag = flag, Name = name, Type = "Toggle", Window = self.Window, Module = module, Instance = raw.frame}
        function control:Get() return self.Window:GetFlag(self.Flag, false) end
        function control:Set(value) return self.Window:SetFlag(self.Flag, value) end
        self.Window.Controls[flag] = control
        self.Window:OnChanged(flag, function(value)
            if type(spec.Callback) == "function" then spec.Callback(value) end
        end)
        if spec.FireOnInit and type(spec.Callback) == "function" then spec.Callback(self.Window:GetFlag(flag, false)) end
    end
    table.insert(self.Modules, module)
    table.insert(self.Window.Modules, module)
    if spec.NameKey then
        self.Window:OnLocaleChanged(function()
            if module.Frame and module.Frame.Parent then
                local metadata = flag and SlideBindings.toggleMeta[flag]
                if metadata then metadata.module = translatedValue(spec.NameKey, name) end
                if refreshKeybindPanel then refreshKeybindPanel() end
            end
        end)
    end
    local initiallyExpanded = spec.DefaultExpanded == true
    if spec.PersistExpanded ~= false and type(self.Window.ConfigValues[expansionKey]) == "boolean" then
        initiallyExpanded = self.Window.ConfigValues[expansionKey]
    end
    if initiallyExpanded then
        uiDefer(function()
            if raw.frame.Parent and not self.Window.Destroyed then module:SetExpanded(true) end
        end)
    end
    return module
end
Tab.CreateSection = Tab.CreateModule
function Module:_bindControl(spec, kind, nativeMethod, payload)
    local name, flag = prepareControl(self, spec)
    payload = payload or {}
    payload.id, payload.name, payload.desc = flag, name, spec.Description
    if payload.default == nil then payload.default = spec.Default end
    local nativeCard = self:_cardFor(spec)
    local nativeResult = nativeMethod(nativeCard, payload)
    local row = nativeCard.rows[#nativeCard.rows]
    if row and row.frame then
        for _, child in ipairs(row.frame:GetDescendants()) do
            if child:IsA("TextLabel") then
                if spec.NameKey and child.Text == tostring(name) then Slide:Localize(child, spec.NameKey, "Text", name)
                elseif spec.DescriptionKey and child.Text == tostring(spec.Description) then Slide:Localize(child, spec.DescriptionKey, "Text", spec.Description) end
            end
        end
    end
    local control = {Window = self.Window, Module = self, Flag = flag, Name = name, Type = kind, Instance = row and row.frame}
    function control:Get() return self.Window:GetFlag(self.Flag) end
    function control:Set(value, silent) return self.Window:SetFlag(self.Flag, value, {Silent = silent == true, Source = "code"}) end
    function control:OnChanged(callback) return self.Window:OnChanged(self.Flag, callback) end
    function control:SetVisible(visible)
        if not self.Instance or not self.Instance.Parent then return false end
        self.Instance.Visible = visible == true
        return true
    end
    function control:IsVisible()
        return self.Instance ~= nil and self.Instance.Parent ~= nil and self.Instance.Visible == true
    end
    function control:Destroy()
        if self.Instance then self.Instance:Destroy() end
        self.Window.Controls[self.Flag] = nil
    end
    control.Native = nativeResult
    if nativeResult and type(nativeResult.SetOptions) == "function" then
        function control:SetOptions(options, keepSelection)
            self.Native.SetOptions(options)
            if keepSelection == false then self:Set(kind == "MultiDropdown" and {} or "None", true) end
            return self
        end
        function control:RefreshOptions() self.Native.Refresh() end
    end
    self.Window.Controls[flag] = control
    table.insert(self.Controls, control)
    if type(spec.Callback) == "function" then
        self.Window:OnChanged(flag, spec.Callback)
        if spec.FireOnInit then spec.Callback(Flags[flag], {Flag = flag, Source = "init"}) end
    end
    return control
end
function Module:Toggle(spec)
    spec = controlOptions(spec, "Toggle")
    spec.Default = spec.Default == true
    local control = self:_bindControl(spec, "Toggle", Card.toggle, {chip = spec.Chip, compact = spec.Compact})
    local allows = spec.Keybind
    if allows == nil then allows = self.Options.AllowKeybinds == true end
    if allows then
        local bindId = control.Flag .. "_bind"
        SlideBindings.bindIds[bindId] = control.Flag
        local row = control.Instance
        if row and not slideMobile then
            local title = row:FindFirstChildWhichIsA("Frame")
            if title and title:IsA("GuiObject") then title.Size = UDim2.new(1, -155, title.Size.Y.Scale, title.Size.Y.Offset) end
            local box = createKeybindControl(row, {id = bindId, default = spec.DefaultKey or "None", modes = true, mode = spec.KeybindMode or "Toggle"})
            box.AnchorPoint = Vector2.new(1, 0.5)
            box.Position = UDim2.new(1, -62, 0.5, 0)
        else
            Store:Register(bindId, spec.DefaultKey or "None")
            Store:Register(bindId .. "_mode", spec.KeybindMode or "Toggle")
        end
        SlideBindings.toggleMeta[control.Flag] = {module = control.Name, bind = bindId}
        table.insert(SlideBindings.moduleOrder, control.Flag)
        if refreshKeybindPanel then refreshKeybindPanel() end
        function control:SetKeybind(key, mode)
            self.Window:SetFlag(bindId, key or "None")
            if mode then self.Window:SetFlag(bindId .. "_mode", mode) end
        end
    end
    return control
end
function Module:Slider(spec)
    spec = controlOptions(spec, "Slider")
    assert(type(spec.Min) == "number" and type(spec.Max) == "number" and spec.Max > spec.Min, "Slider needs Min < Max")
    if spec.Default == nil then spec.Default = spec.Min end
    return self:_bindControl(spec, "Slider", Card.slider, {min = spec.Min, max = spec.Max, step = spec.Step or 1, suffix = spec.Suffix, format = spec.Format})
end
function Module:Dropdown(spec)
    spec = controlOptions(spec, "Dropdown")
    return self:_bindControl(spec, "Dropdown", Card.dropdown, {options = spec.Options or spec.Values, default = spec.Default or "None", playerSelect = spec.PlayerSelect == true})
end
function Module:MultiDropdown(spec)
    spec = controlOptions(spec, "MultiDropdown")
    local flag = tostring(spec.Flag or spec.Id or (self.Tab.Name .. "/" .. self.Name .. "/" .. (spec.Name or spec.Title or "MultiDropdown")))
    Store.Multi[flag] = true
    spec.Default = normalizeMulti(spec.Default or {})
    local control = self:_bindControl(spec, "MultiDropdown", Card.multiSelect, {options = spec.Options or spec.Values, default = spec.Default, playerSelect = spec.PlayerSelect == true})
    function control:GetArray()
        local result = {}
        for key, enabled in pairs(self:Get() or {}) do if enabled then result[#result + 1] = key end end
        table.sort(result)
        return result
    end
    return control
end
function Module:AssetGrid(spec)
    spec = controlOptions(spec, "AssetGrid")
    return self:_bindControl(spec, "AssetGrid", Card.assetGrid, {
        options = spec.Options or spec.Values, default = spec.Default,
        columns = spec.Columns, gap = spec.Gap, minCellWidth = spec.MinCellWidth, cellHeight = spec.CellHeight,
    })
end
Module.AddAssetGrid = Module.AssetGrid
function Module:Textbox(spec)
    spec = controlOptions(spec, "Textbox")
    return self:_bindControl(spec, "Textbox", Card.textInput, {maxLength = spec.MaxLength, default = tostring(spec.Default or ""), placeholder = spec.Placeholder, placeholderKey = spec.PlaceholderKey, validate = spec.Validate, onCommit = spec.OnCommit})
end
function Module:Colorpicker(spec)
    spec = controlOptions(spec, "Colorpicker")
    spec.Default = typeof(spec.Default) == "Color3" and spec.Default or Color3.new(1, 1, 1)
    return self:_bindControl(spec, "Colorpicker", Card.color, {})
end
function Module:Keybind(spec)
    spec = controlOptions(spec, "Keybind")
    local name, flag = prepareControl(self, spec)
    local nativeCard = self:_cardFor(spec)
    spec.Default = normalizeKeybindInput(spec.Default or "None")
    SlideBindings.independentKeys[flag] = {Mode = spec.Mode == "Hold" and "Hold" or "Toggle", Callback = spec.Callback, OnPressed = spec.OnPressed, OnReleased = spec.OnReleased, ToggleFlag = spec.ToggleFlag}
    table.insert(SlideBindings.independentOrder, flag)
    nativeCard:keybind({id = flag, name = name, desc = spec.Description, default = spec.Default, mode = spec.Mode, keyboardOnly = spec.KeyboardOnly == true})
    local row = nativeCard.rows[#nativeCard.rows]
    local control = {Window = self.Window, Flag = flag, Name = name, Instance = row and row.frame, Type = "Keybind"}
    function control:Get() return self.Window:GetFlag(self.Flag) end
    function control:Set(value) return self.Window:SetFlag(self.Flag, value) end
    self.Window.Controls[flag] = control
    table.insert(self.Controls, control)
    function control:SetKeybind(key) return self:Set(key) end
    function control:GetKeybind() return self:Get() end
    function control:OnChanged(callback) return self.Window:OnChanged(self.Flag, callback) end
    if spec.NameKey and row and row.frame then
        for _, label in ipairs(row.frame:GetDescendants()) do
            if label:IsA("TextLabel") then
                if spec.NameKey and label.Text == name then Slide:Localize(label, spec.NameKey, "Text", name)
                elseif spec.DescriptionKey and label.Text == spec.Description then Slide:Localize(label, spec.DescriptionKey, "Text", spec.Description) end
            end
        end
    end
    if type(spec.OnBindChanged) == "function" then self.Window:OnChanged(flag, spec.OnBindChanged) end
    return control
end
function Module:Button(spec)
    spec = controlOptions(spec, "Button")
    local callback = spec.Callback or function() end
    local nativeCard = self:_cardFor(spec)
    nativeCard:buttons({{name = spec.Name or spec.Title or "Action", nameKey = spec.NameKey, style = spec.Style, callback = callback, disabled = spec.Disabled}})
    return nativeCard.rows[#nativeCard.rows]
end
function Module:Paragraph(spec)
    spec = controlOptions(spec, "Paragraph")
    local value = self:_cardFor(spec):custom(spec.Height or 55)
    local heading = _SlideHelpers.text({Parent = value, Size = UDim2.new(1, -15, 0, 22), Text = spec.Name or "", FontFace = Fonts.SemiBold, TextSize = 14})
    local content = _SlideHelpers.text({Parent = value, Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, -12, 1, -23), Text = spec.Content or spec.Description or "", TextSize = 12, TextColor3 = "SubText", TextWrapped = true})
    if spec.NameKey then Slide:Localize(heading, spec.NameKey, "Text", spec.Name) end
    if spec.ContentKey or spec.DescriptionKey then Slide:Localize(content, spec.ContentKey or spec.DescriptionKey, "Text", spec.Content or spec.Description) end
    return value
end
function Module:Divider()
    local slot = self.Raw:custom(7)
    _SlideHelpers.create("Frame", {Parent = slot, Position = UDim2.fromOffset(6, 3), Size = UDim2.new(1, -12, 0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.92})
    return slot
end
function Module:Info(name, value)
    return self.Raw:info(name, value)
end
function Module:Custom(height)
    return self.Raw:custom(height)
end
Module.Select = Module.Dropdown
Module.MultiSelect = Module.MultiDropdown
Module.Input = Module.Textbox
Module.ColorPicker = Module.Colorpicker

dragTarget = SlideBindings.slideDefaultPosition
local userMoved = false
local dragActive, dragInput, dragOrigin, dragStart
local visibilityAnimating = 0
updateWindowOrigin = function(position)
    if not userMoved then
        dragTarget = position
        holder.Position = dragTarget
    end
end
connect(dragHandle.InputBegan, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragActive, dragInput, dragStart, dragOrigin = true, input, input.Position, holder.Position
    end
end)
connect(UserInputService.InputChanged, function(input)
    if not dragActive then return end
    if input == dragInput or dragInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - dragStart
        dragTarget = dragOrigin + UDim2.fromOffset(delta.X, delta.Y)
        holder.Position = dragTarget
        userMoved = true
    end
end)
connect(UserInputService.InputEnded, function(input)
    if dragActive and (input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 and dragInput.UserInputType == Enum.UserInputType.MouseButton1) then
        dragActive = false
    end
end)
function window:ResetWindowPosition()
    userMoved = false
    dragTarget = SlideBindings.slideDefaultPosition
    _SlideHelpers.tween(holder, 0.3, {Position = dragTarget})
    self.ConfigValues["interface.window.position"] = nil
    self:_scheduleSave()
end
userMoved = false
dragTarget = UDim2.fromScale(0.5, 0.5)
holder.Position = dragTarget
local function createMobileToggle()
    if not slideMobile or api.Options.ShowMobileButton == false then return end
    local mobileToggle = _SlideHelpers.create("ImageButton", {
        Parent = screen, Name = "SlideMobileToggle", BackgroundTransparency = 1,
        Image = api.Options.MobileButtonAsset, AutoButtonColor = false,
        ImageTransparency = 1 - math.clamp(tonumber(api.ConfigValues["interface.mobile.button.opacity"] or Flags.ui_mobile_opacity) or 100, 0, 100) / 100,
        Size = UDim2.fromOffset(48, 48), Position = UDim2.fromOffset(18, 95),
        ZIndex = 800, Active = true, ScaleType = Enum.ScaleType.Fit,
    }, {_SlideHelpers.round()})
    slideMobileToggle = mobileToggle
    InterfaceRuntimeState.Toggle = mobileToggle
    local activeInput, mouseInput, startPoint, origin, moved = nil, false, nil, nil, false
    connect(mobileToggle.InputBegan, function(input)
        if activeInput or input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
        activeInput, mouseInput = input, input.UserInputType == Enum.UserInputType.MouseButton1
        startPoint = Vector2.new(input.Position.X, input.Position.Y)
        origin, moved = mobileToggle.Position, false
    end)
    connect(UserInputService.InputChanged, function(input)
        if not activeInput or input ~= activeInput and not (mouseInput and input.UserInputType == Enum.UserInputType.MouseMovement) then return end
        local delta = Vector2.new(input.Position.X, input.Position.Y) - startPoint
        if delta.Magnitude >= 7 then moved = true end
        if moved then
            local viewport = screen.AbsoluteSize
            mobileToggle.Position = UDim2.fromOffset(math.clamp(origin.X.Offset + delta.X, 0, math.max(0, viewport.X - 48)), math.clamp(origin.Y.Offset + delta.Y, 0, math.max(0, viewport.Y - 48)))
        end
    end)
    connect(UserInputService.InputEnded, function(input)
        if not activeInput or input ~= activeInput and not (mouseInput and input.UserInputType == Enum.UserInputType.MouseButton1) then return end
        if not moved then api:Toggle() end
        activeInput = nil
    end)
end
createMobileToggle()
connect(closeButton.MouseButton1Click, function() api:SetVisible(false) end)
connect(minimizeButton.MouseButton1Click, function()
    local collapsed = not holder:GetAttribute("Minimized")
    holder:SetAttribute("Minimized", collapsed)
    sidebar.Visible = not collapsed
    content.Visible = not collapsed
    fitSlideToScreen()
end)
_SlideHelpers.registerControl("ui_navcollapsed", false, function(value, instant)
    if setSidebarCollapsed then setSidebarCollapsed(value, instant) end
end)
connect(collapseButton.MouseButton1Click, function()
    Store:Set("ui_navcollapsed", not Flags.ui_navcollapsed)
end)
connect(searchBox:GetPropertyChangedSignal("Text"), function()
    local text = searchBox.Text:lower()
    local active = currentPage
    if not active then return end
    local visible = 0
    for _, card in ipairs(active.cards) do
        local match = text == "" or type(card.search) == "string" and card.search:find(text, 1, true) ~= nil
        if not match then
            for _, row in ipairs(card.rows or {}) do
                if row.search and row.search:find(text, 1, true) then match = true; break end
            end
        end
        card.frame.Visible = match
        if type(card.onSearch) == "function" then card.onSearch(match, text == "") end
        if match then visible += 1 end
    end
    active.noResults.Visible = text ~= "" and visible == 0
end)
connect(UserInputService.InputBegan, function(input, consumed)
    if SlideBindings.KeybindManager:Handle(input) then return end
    if consumed or UserInputService:GetFocusedTextBox() then return end
    local key = _SlideHelpers.inputName(input)
    if key == Flags.ui_menu_key then api:Toggle(); return end
    for _, id in ipairs(SlideBindings.moduleOrder) do
        local metadata = SlideBindings.toggleMeta[id]
        if metadata and Flags[metadata.bind] == key then
            if Flags[metadata.bind .. "_mode"] == "Hold" then
                setHolding(id, true)
            else
                Store:Set(id, not Flags[id], {Source = "keybind"})
            end
        end
    end
    for _, id in ipairs(SlideBindings.independentOrder) do
        local entry = SlideBindings.independentKeys[id]
        if entry and Flags[id] == key and key ~= "None" then
            local hold = entry.Mode == "Hold"
            if not SlideBindings.independentHeld[id] then
                SlideBindings.independentHeld[id] = true
                if type(entry.ToggleFlag) == "string" then
                    local current = Flags[entry.ToggleFlag] == true
                    Store:Set(entry.ToggleFlag, hold or not current, {Source = "keybind"})
                end
                if type(entry.OnPressed) == "function" then pcall(entry.OnPressed, input) end
                if type(entry.Callback) == "function" then pcall(entry.Callback, Flags[id], "press", input) end
            end
        end
    end
end)
connect(UserInputService.InputEnded, function(input)
    local key = _SlideHelpers.inputName(input)
    if not key then return end
    for _, id in ipairs(SlideBindings.moduleOrder) do
        local metadata = SlideBindings.toggleMeta[id]
        if metadata and Flags[metadata.bind] == key and Flags[metadata.bind .. "_mode"] == "Hold" then setHolding(id, false) end
    end
    for _, id in ipairs(SlideBindings.independentOrder) do
        local entry = SlideBindings.independentKeys[id]
        if entry and Flags[id] == key and SlideBindings.independentHeld[id] then
            SlideBindings.independentHeld[id] = nil
            if entry.Mode == "Hold" and type(entry.ToggleFlag) == "string" then Store:Set(entry.ToggleFlag, false, {Source = "keybind"}) end
            if type(entry.OnReleased) == "function" then pcall(entry.OnReleased, input) end
            if type(entry.Callback) == "function" then pcall(entry.Callback, Flags[id], "release", input) end
        end
    end
end)
connect(UserInputService.WindowFocusReleased, function()
    for flag in pairs(SlideBindings.heldKeys) do setHolding(flag, false) end
    for id in pairs(SlideBindings.independentHeld) do
        local entry = SlideBindings.independentKeys[id]
        SlideBindings.independentHeld[id] = nil
        if entry then
            if entry.Mode == "Hold" and type(entry.ToggleFlag) == "string" then Store:Set(entry.ToggleFlag, false, {Source = "keybind"}) end
            if type(entry.OnReleased) == "function" then pcall(entry.OnReleased) end
            if type(entry.Callback) == "function" then pcall(entry.Callback, Flags[id], "release") end
        end
    end
end)
Store:SubscribeAll(function(id, value)
    for _, moduleFlag in ipairs(SlideBindings.moduleOrder) do
        local metadata = SlideBindings.toggleMeta[moduleFlag]
        if metadata and (id == metadata.bind or id == metadata.bind .. "_mode") then
            if SlideBindings.heldKeys[moduleFlag] then setHolding(moduleFlag, false) end
            if id == metadata.bind .. "_mode" and value == "Hold" and Flags[moduleFlag] then
                setHolding(moduleFlag, false)
            end
        end
    end
    if id == "ui_watermark" then SlideBindings.watermark.Visible = value == true end
    if id == "ui_keybindlist" then SlideBindings.keybindPanel.Visible = value == true end
    if refreshKeybindPanel then refreshKeybindPanel() end
end)
SlideBindings.watermark.Visible = Flags.ui_watermark == true
SlideBindings.keybindPanel.Visible = Flags.ui_keybindlist == true
local fps, elapsed, frames = 0, 0, 0
connect(RunService.RenderStepped, function(dt)
    elapsed += dt
    frames += 1
    if elapsed >= 0.6 then
        fps = math.floor(frames / math.max(elapsed, 0.001) + 0.5)
        elapsed, frames = 0, 0
        local ok, value = pcall(LocalPlayer.GetNetworkPing, LocalPlayer)
        local ping = ok and math.floor(value * 1000 + 0.5) or 0
        if watermarkView.FPS and watermarkView.FPS.Parent then watermarkView.FPS.Text = fps .. " fps" end
        if watermarkView.Ping and watermarkView.Ping.Parent then watermarkView.Ping.Text = ping .. " ms" end
        if watermarkView.Time and watermarkView.Time.Parent then watermarkView.Time.Text = os.date("%H:%M") end
        if statSession and statSession.Parent then statSession.Text = _SlideHelpers.formatDuration(os.clock() - SlideBindings.SESSION_START) end
        if setFpsStat then setFpsStat(fps) end
        if setPingStat then setPingStat(ping) end
        if statPlayers and statPlayers.Parent then statPlayers.Text = #Players:GetPlayers() .. "/" .. Players.MaxPlayers end
    end
end)
function window:CreateSettings()
    if self.Settings then return self.Settings end
    local tab = self:CreateTab({Name = "Settings", Icon = "settings", Group = "SYSTEM", Breadcrumb = "SYSTEM  /  SETTINGS", Description = "Interface and execution preferences"})
    self.Settings = tab
    local left, right = tab.Raw.columns()
    local preferences = createCard(tab.Raw, left, "General Settings", "Interface and appearance")
    preferences:toggle({id = "ui_watermark", name = "Watermark", desc = "Show live FPS, ping and time", default = false})
    preferences:toggle({id = "ui_keybindlist", name = "Show Keybinds", desc = "Floating list of active shortcuts", default = false})
    preferences:toggle({id = "ui_notifications", name = "Notifications", desc = "Animated toast messages", default = false})
    if not slideMobile then preferences:keybind({id = "ui_menu_key", name = "Menu key", desc = "Toggle the Slide interface", default = self.Options.MenuKey, keyboardOnly = true}) end
    local sizeFlag = slideMobile and "interface.size.mobile" or "interface.size.desktop"
    local currentSize = slideMobile and RuntimeLifecycle.Editable.Interface.ScalePreferenceMobile * 100 or UI.ScalePreference * 100
    preferences:slider({id = sizeFlag, name = "Interface Size", min = self.Options.MinScale, max = self.Options.MaxScale,
        default = self.ConfigValues[sizeFlag] or currentSize, step = 1, suffix = "%", onChanged = function(value)
            self:SetInterfaceSize(value)
        end})
    if slideMobile then
        preferences:slider({id = "ui_mobile_opacity", name = "Mobile button opacity", min = 0, max = 100, step = 1, default = 100, suffix = "%", onChanged = function(value)
            self:SetMobileButtonOpacity(value)
        end})
        preferences:textInput({id = "interface.mobile.button.asset", name = "Floating button asset", default = self.Options.MobileButtonAsset,
            onCommit = function(value) self:SetMobileButtonAsset(value) end})
    end
    local appearance = createCard(tab.Raw, right, "Backgrounds", "Wallpapers and custom assets")
    appearance:textInput({id = "interface.background", name = "Background asset", default = self.Background or "", onCommit = function(value) self:SetBackground(value) end})
    appearance:slider({id = "interface.background.transparency", name = "Background transparency", min = 0, max = 1, step = 0.05,
        default = self.ConfigValues["interface.background.transparency"] or self.Options.BackgroundTransparency,
        onChanged = function(value) self:SetBackground(self.Background, value) end})
    local gallery = appearance:custom(114)
    local galleryScroll = _SlideHelpers.create("ScrollingFrame", {Parent = gallery, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
        CanvasSize = UDim2.new(), AutomaticCanvasSize = AUTO_X, ScrollBarThickness = 3, ScrollingDirection = Enum.ScrollingDirection.X},
        {_SlideHelpers.list(HORIZONTAL, 8), _SlideHelpers.pad(3, 4, 4, 4)})
    function self:RefreshBackgrounds()
        for _, child in ipairs(galleryScroll:GetChildren()) do
            if child:IsA("GuiObject") then child:Destroy() end
        end
        for _, background in ipairs(self.Backgrounds) do
            local preview = _SlideHelpers.button({Parent = galleryScroll, Size = UDim2.fromOffset(110, 90), BackgroundColor3 = WHITE, BackgroundTransparency = 0.93, ClipsDescendants = true}, {_SlideHelpers.corner(9)})
            _SlideHelpers.create("ImageLabel", {Parent = preview, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
                Image = background.Image, ImageTransparency = 0.08, ScaleType = Enum.ScaleType.Crop}, {_SlideHelpers.corner(9)})
            _SlideHelpers.text({Parent = preview, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 5, 1, -5), Size = UDim2.new(1, -10, 0, 22), Text = background.Name,
                TextSize = 11, FontFace = Fonts.SemiBold, TextTruncate = Enum.TextTruncate.AtEnd})
            connect(preview.Activated, function()
                self:SetBackground(background.Image)
                Store:Set("interface.background", background.Image)
            end)
        end
    end
    self:RefreshBackgrounds()
    local config = createCard(tab.Raw, right, "Persistence", self.Folder .. "/Settings")
    config:info("Config", self.Options.ConfigName)
    config:buttons({
        {name = "Save", callback = function() self:SaveConfig() end, style = "primary"},
        {name = "Reload", callback = function() self:ReloadConfig() end},
        {name = "Reset", callback = function() self:ResetConfig() end, style = "danger"},
    })
    Account.openSettings = function() self:SelectTab(tab) end
    return tab
end
function window:ReloadConfig()
    if not self:LoadConfig() then return false end
    for id, default in pairs(Store.Defaults) do
        local stored = self.ConfigValues["interface.slide." .. id]
        if stored ~= nil then self:SetFlag(id, stored, {Save = false, Source = "config"}) end
    end
    local size = self.ConfigValues[slideMobile and "interface.size.mobile" or "interface.size.desktop"]
    if size then self:SetInterfaceSize(size) end
    if self.ConfigValues["interface.background"] then self:SetBackground(self.ConfigValues["interface.background"], self.ConfigValues["interface.background.transparency"]) end
    return true
end
function window:ResetConfig()
    native.Config.SuppressSave = true
    for id, default in pairs(Store.Defaults) do Store:Set(id, default, {Source = "reset"}) end
    native.Config.SuppressSave = false
    self.ConfigValues = {}
    self:SetInterfaceSize(slideMobile and self.Options.MobileSize or self.Options.DesktopSize)
    self:SetBackground(self.Options.Background, self.Options.BackgroundTransparency)
    self:ResetWindowPosition()
    self:_scheduleSave()
end
if window.Options.AutoHome ~= false and window.Home then
    local homeTab = setmetatable({Window = window, Raw = home, Name = "Home", Options = {Name = "Home"}, Modules = {}, NextColumn = 0}, Tab)
    window.Home = homeTab
    home.Tab = homeTab
    table.insert(window.Tabs, homeTab)
    window.TabsByName.Home = homeTab
end
if window.Options.AutoSettings ~= false then window:CreateSettings() end
if window.Options.Backgrounds then
    for _, option in ipairs(window.Options.Backgrounds) do window:AddBackground(option) end
end
if window.ConfigValues["interface.background"] ~= nil then
    window:SetBackground(window.ConfigValues["interface.background"], window.ConfigValues["interface.background.transparency"])
end
if window.ConfigValues["interface.mobile.button.asset"] then window:SetMobileButtonAsset(window.ConfigValues["interface.mobile.button.asset"]) end
local selected = window.ConfigValues["interface.selectedtab"]
if selected and window.TabsByName[selected] then
    window:SelectTab(selected)
    window.PendingTab = nil
elseif window.Home then
    window:SelectTab(window.Home)
    if selected then window.ConfigValues["interface.selectedtab"] = selected end
else
    local first = window.Tabs[1]
    if first then window:SelectTab(first) end
    if selected then window.ConfigValues["interface.selectedtab"] = selected end
end
if slideMobile then
    UI.ScalePreference = RuntimeLifecycle.Editable.Interface.ScalePreferenceMobile
end
local root
if window.Options.Parent and typeof(window.Options.Parent) == "Instance" then root = window.Options.Parent end
if not root and window.Options.RootMode ~= "PlayerGui" and type(gethui) == "function" then
    local ok, value = pcall(gethui)
    if ok and typeof(value) == "Instance" then root = value end
end
if not root then root = LocalPlayer:WaitForChild("PlayerGui") end
screen.Parent = root
userMoved = false
dragTarget = UDim2.fromScale(0.5, 0.5)
holder.Position = dragTarget
window.Visible = window.Options.Visible ~= false
holder.Visible = window.Visible
fitSlideToScreen()
uiSpawn(function()
    RunService.RenderStepped:Wait()
    if currentPage and navPill.Parent then placeNavigationIndicator(currentPage, true) end
end)
if not window.Visible then holder.Visible = false end
if window.Options.LoadOriginalLogo ~= false then uiSpawn(Logo.load) end
if window.Options.Exclusive ~= false then env.SlideUnload = shutdownInterface end
return window
end
return completeWindow()
end
function Window:Destroy()
    if self.Destroyed then return end
    self.SaveGeneration += 1
    if self.Options.AutoSave then self:SaveConfig() end
    self.Destroyed = true
    self:_runDestroyCallbacks()
    if self.InterfaceController and self.InterfaceController.State ~= "Stopped" then
        self.InterfaceController:Stop("Window destroyed")
    elseif self.RuntimeLifecycle then
        self.RuntimeLifecycle:Stop()
    end
    if self.Registry[self.Key] == self then self.Registry[self.Key] = nil end
    if Slide.Windows[self.Id] == self then Slide.Windows[self.Id] = nil end
end
Window.Unload = Window.Destroy
Window.Close = Window.Destroy
function Slide:CreateWindow(options)
    options = options or {}
    local defaults = {
        Id = "Slide", Title = "Slide", Width = 900, Height = IsMobile and 610 or 660,
        Folder = "Slide", ConfigName = "default", AutoSave = true, AutoLoad = true,
        SaveDelay = 0.65, DesktopSize = 75, MobileSize = 45,
        MinScale = 25, MaxScale = 175, MenuKey = "X",
        Background = "84010790949905", BackgroundTransparency = 0.48,
        MobileButtonAsset = "86160466363148", ShowMobileButton = true,
        AutoHome = true, AutoSettings = true, Backgrounds = {},
        ToggleNotifications = false, Exclusive = true,
    }
    for key, value in pairs(options) do defaults[key] = value end
    defaults.Id = sanitize(defaults.Id, "Slide")
    local requestedFolder = sanitize(defaults.FolderName or defaults.Folder, "Slide")
    defaults.Folder = requestedFolder:sub(1, 5):lower() == "slide" and requestedFolder or ("Slide" .. requestedFolder)
    defaults.ConfigName = sanitize(defaults.ConfigName, "default")
    if defaults.Logo == nil and defaults.Icon then defaults.Logo = defaults.Icon end
    if type(defaults.Language) == "string" then Slide:SetLanguage(defaults.Language) end
    local registry = environment()
    local key = "__SlideOriginalWindow_" .. defaults.Id
    local previous = registry[key]
    if type(previous) == "table" and type(previous.Destroy) == "function" then previous:Destroy() end
    local colors = {}
    for k, v in pairs(BASE_THEME) do colors[k] = v end
    for k, v in pairs(defaults.Theme or {}) do colors[k] = v end
    local window = setmetatable({
        Id = defaults.Id, Options = defaults, Registry = registry, Key = key,
        Theme = colors, Folder = defaults.Folder,
        ConfigPath = defaults.Folder .. "/Settings/" .. defaults.ConfigName .. ".json",
        ConfigValues = {}, SaveGeneration = 0, Destroyed = false,
        Backgrounds = {}, Controls = {}, Visible = nil,
        Background = normalizeAsset(defaults.Background),
    }, Window)
    if defaults.AutoLoad then window:LoadConfig() end
    if type(window.ConfigValues["interface.size.mobile"]) == "number" then defaults.MobileSize = math.clamp(window.ConfigValues["interface.size.mobile"], defaults.MinScale, defaults.MaxScale) end
    if type(window.ConfigValues["interface.size.desktop"]) == "number" then defaults.DesktopSize = math.clamp(window.ConfigValues["interface.size.desktop"], defaults.MinScale, defaults.MaxScale) end
    if window.ConfigValues["interface.mobile.button.asset"] then defaults.MobileButtonAsset = window.ConfigValues["interface.mobile.button.asset"] end
    registry[key] = window
    Slide.Windows[defaults.Id] = window
    local runtime, resources = createRuntime(window)
    runtime:OnStop(function() window:_runDestroyCallbacks() end)
    local config = window:_createConfig()
    local UI = {Config = config, ScalePreference = defaults.DesktopSize / 100}
    local InterfaceRuntimeState = {}
    local ok, result = pcall(initializeNativeSlideInterface, window, runtime, resources, UI, InterfaceRuntimeState)
    if not ok then
        window:Destroy()
        error(result, 0)
    end
    window.RuntimeLifecycle = runtime
    window.Resources = resources.Root
    return result
end
Slide.Create = Slide.CreateWindow
Slide.CreateUI = Slide.CreateWindow
Slide.Window = Window
Slide.Tab = Tab
Slide.Module = Module
Slide.IsMobile = IsMobile
return Slide
