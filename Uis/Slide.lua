local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local Marketplace = game:GetService("MarketplaceService")
local LocalPlayer = Players.LocalPlayer or Players.PlayerAdded:Wait()
local Mobile = Input.TouchEnabled and not Input.MouseEnabled
local Slide = {Version = "1.0.1", Windows = {}, Icons = {}, IconLoading = {}, IconListeners = {}, IconFailed = {}}
Slide.IconSources = {
    Lucide = "https://raw.githubusercontent.com/Skinny-yz/NullUI-Assets/main/icons/LucideIcons.luau",
    Material = "https://raw.githubusercontent.com/Skinny-yz/NullUI-Assets/main/icons/MaterialIcons.luau",
    Phosphor = "https://raw.githubusercontent.com/Skinny-yz/NullUI-Assets/main/icons/Phosphor.luau",
    ["Phosphor-Filled"] = "https://raw.githubusercontent.com/Skinny-yz/NullUI-Assets/main/icons/Phosphor%20Filled.luau",
    SF = "https://raw.githubusercontent.com/Skinny-yz/NullUI-Assets/main/icons/SFSymbols.luau"
}
local ThemeDefault = {
    Background = Color3.fromRGB(13,13,16), Surface = Color3.fromRGB(25,25,30),
    Raised = Color3.fromRGB(42,42,48), Sidebar = Color3.fromRGB(19,19,23),
    Border = Color3.fromRGB(70,70,81), Text = Color3.fromRGB(243,243,247),
    SubText = Color3.fromRGB(176,176,188), Muted = Color3.fromRGB(117,117,132),
    Accent = Color3.fromRGB(222,222,233), Active = Color3.fromRGB(158,141,239),
    Success = Color3.fromRGB(81,216,164), Danger = Color3.fromRGB(245,109,123)
}
local FontPath = "rbxasset://fonts/families/BuilderSans.json"
local Fonts = {
    Regular = Font.new(FontPath, Enum.FontWeight.Regular),
    Medium = Font.new(FontPath, Enum.FontWeight.Medium),
    SemiBold = Font.new(FontPath, Enum.FontWeight.SemiBold),
    Bold = Font.new(FontPath, Enum.FontWeight.Bold)
}
local function merge(a,b)
    local c = {}
    for k,v in pairs(a or {}) do c[k]=v end
    for k,v in pairs(b or {}) do c[k]=v end
    return c
end
local function asset(value)
    if value == nil then return "" end
    if type(value) == "number" then return "rbxassetid://" .. tostring(math.floor(value)) end
    local valueString = tostring(value)
    if valueString:match("^%d+$") then return "rbxassetid://" .. valueString end
    return valueString
end
local function component(value)
    value = tostring(value or "default"):gsub("[^%w_%-]", "_")
    return value ~= "" and value or "default"
end
local function environment()
    if type(getgenv) == "function" then
        local ok, value = pcall(getgenv)
        if ok and type(value) == "table" then return value end
    end
    return _G
end
local function fileFn(name)
    local env = environment()
    return type(env[name]) == "function" and env[name] or type(_G[name]) == "function" and _G[name] or nil
end
local function ensureFolder(folder)
    local mkdir, exists = fileFn("makefolder"), fileFn("isfolder")
    if not mkdir then return false end
    local prefix = ""
    for part in folder:gmatch("[^/]+") do
        prefix = prefix == "" and part or prefix .. "/" .. part
        local ok, found = exists and pcall(exists, prefix)
        if not (ok and found) then pcall(mkdir, prefix) end
    end
    return true
end
local function serialize(v)
    if typeof(v) == "Color3" then return {__slide_type = "Color3", r=v.R, g=v.G, b=v.B} end
    if typeof(v) == "EnumItem" then return {__slide_type = "Enum", kind=tostring(v.EnumType), name=v.Name} end
    if type(v) == "table" then
        local result = {}
        for k, entry in pairs(v) do
            if type(k) == "number" or type(k) == "string" then result[k] = serialize(entry) end
        end
        return result
    end
    if type(v) == "number" or type(v) == "string" or type(v) == "boolean" then return v end
    return nil
end
local function deserialize(v)
    if type(v) ~= "table" then return v end
    if v.__slide_type == "Color3" then return Color3.new(v.r or 1,v.g or 1,v.b or 1) end
    if v.__slide_type == "Enum" then
        local kind = tostring(v.kind):match("Enum%.(.+)")
        if kind and Enum[kind] then return Enum[kind][v.name] end
        return nil
    end
    local result = {}
    for k,entry in pairs(v) do result[k] = deserialize(entry) end
    return result
end
local function create(class,parent,props)
    local object = Instance.new(class)
    if object:IsA("GuiObject") then object.BorderSizePixel=0 end
    for k,v in pairs(props or {}) do object[k]=v end
    object.Parent=parent
    return object
end
local function round(parent,radius)
    return create("UICorner",parent,{CornerRadius=UDim.new(0,radius or 8)})
end
local function outline(parent,color,alpha)
    return create("UIStroke",parent,{Color=color,Thickness=1,Transparency=alpha or .55})
end
local function padding(parent,t,r,b,l)
    return create("UIPadding",parent,{PaddingTop=UDim.new(0,t or 0),PaddingRight=UDim.new(0,r or 0),PaddingBottom=UDim.new(0,b or 0),PaddingLeft=UDim.new(0,l or 0)})
end
local function list(parent,gap,horizontal)
    return create("UIListLayout",parent,{SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,gap or 0),FillDirection=horizontal and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical,VerticalAlignment=horizontal and Enum.VerticalAlignment.Center or Enum.VerticalAlignment.Top})
end
local function label(parent,stringValue,style,props)
    local data = {Text=tostring(stringValue or ""),FontFace=Fonts.Regular,TextSize=13,TextColor3=style.Text,BackgroundTransparency=1,TextXAlignment=Enum.TextXAlignment.Left}
    for k,v in pairs(props or {}) do data[k]=v end
    return create("TextLabel",parent,data)
end
local function button(parent,stringValue,style,props)
    local data = {Text=tostring(stringValue or ""),FontFace=Fonts.Medium,TextSize=13,TextColor3=style.Text,BackgroundColor3=style.Raised,AutoButtonColor=false}
    for k,v in pairs(props or {}) do data[k]=v end
    local object=create("TextButton",parent,data)
    round(object,8)
    return object
end
local function normalOptions(v,name)
    if type(v)=="table" then return v end
    return {Name=tostring(v or name or "Untitled")}
end
local function keyName(input)
    if input.UserInputType==Enum.UserInputType.Keyboard then return input.KeyCode.Name end
    if input.UserInputType==Enum.UserInputType.MouseButton1 then return "Mouse1" end
    if input.UserInputType==Enum.UserInputType.MouseButton2 then return "Mouse2" end
    if input.UserInputType==Enum.UserInputType.MouseButton3 then return "Mouse3" end
end
local function validKey(key)
    return key=="None" or key=="Mouse1" or key=="Mouse2" or key=="Mouse3" or type(key)=="string" and Enum.KeyCode[key]~=nil and key~="Unknown"
end
function Slide:PreloadIcons(sources)
    for _, source in ipairs(sources or {"Lucide"}) do
        if not self.IconLoading[source] and not self.Icons[source] and not self.IconFailed[source] then
            self.IconLoading[source] = true
            task.spawn(function()
                local url = self.IconSources[source]
                if url and type(loadstring)=="function" then
                    local ok, result = pcall(function() return loadstring(game:HttpGet(url))() end)
                    if ok and type(result)=="table" then self.Icons[source]=result else self.IconFailed[source]=true end
                else
                    self.IconFailed[source]=true
                end
                self.IconLoading[source]=nil
                local listeners=self.IconListeners[source]
                self.IconListeners[source]=nil
                for _,fn in ipairs(listeners or {}) do pcall(fn) end
            end)
        end
    end
end
function Slide:GetIcon(spec)
    if type(spec)~="string" then return asset(spec) end
    if spec:find("://",1,true) or spec:match("^%d+$") then return asset(spec) end
    local source,name=spec:match("^([%w%-]+):(.+)$")
    source,name=source or "Lucide",name or spec
    if not self.Icons[source] then self:PreloadIcons({source}) end
    local id=self.Icons[source] and self.Icons[source][name]
    return id and asset(id) or ""
end
function Slide:SetIconSource(name,url)
    assert(type(name)=="string" and type(url)=="string","Invalid icon source")
    self.IconSources[name]=url
    self.Icons[name]=nil
    self.IconFailed[name]=nil
end
local Window = {}
Window.__index = Window
local Tab = {}
Tab.__index = Tab
local Module = {}
Module.__index = Module
function Window:_connect(event,callback)
    local connection=event:Connect(function(...)
        if not self.Destroyed then callback(...) end
    end)
    self.Connections[#self.Connections+1]=connection
    return connection
end
function Window:_icon(parent,spec,size,pos,color)
    local image = create("ImageLabel",parent,{BackgroundTransparency=1,Size=UDim2.fromOffset(size or 18,size or 18),Position=pos or UDim2.new(),Image=Slide:GetIcon(spec),ImageColor3=color or self.Theme.SubText,ScaleType=Enum.ScaleType.Fit})
    if type(spec)=="string" and image.Image=="" and not spec:find("://",1,true) and not spec:match("^%d+$") then
        local source=spec:match("^([%w%-]+):") or "Lucide"
        Slide.IconListeners[source]=Slide.IconListeners[source] or {}
        table.insert(Slide.IconListeners[source],function()
            if image.Parent and not self.Destroyed then image.Image=Slide:GetIcon(spec) end
        end)
        Slide:PreloadIcons({source})
    end
    return image
end
function Window:_animate(object,properties,duration)
    if not object or not object.Parent then return end
    local ok,tween=pcall(function() return TweenService:Create(object,TweenInfo.new(duration or .2,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),properties) end)
    if ok then tween:Play() else for k,v in pairs(properties) do object[k]=v end end
end
function Window:_readConfig()
    if not self.Options.AutoLoad then return false end
    local read=fileFn("readfile")
    local ok,raw=false,nil
    if read then ok,raw=pcall(read,self.ConfigPath) end
    if (not ok or type(raw)~="string") and read then
        for _,path in ipairs(self.Options.LegacyConfigPaths or {}) do
            local loaded,result=pcall(read,path)
            if loaded and type(result)=="string" then raw=result;break end
        end
    end
    if type(raw)~="string" then
        local memory=self.Registry.__SlideMemoryConfigs
        raw=type(memory)=="table" and memory[self.ConfigPath] or nil
        if type(raw)~="string" then return false end
    end
    local success,data=pcall(HttpService.JSONDecode,HttpService,raw)
    if not success or type(data)~="table" then return false end
    if type(data.Data)=="table" and data.Schema then data=data.Data end
    local flags=data.Flags or data.flags or (data.Schema==nil and data or {})
    if type(flags)=="table" then
        for old,value in pairs(flags) do
            local target=self.Options.Migrations[old] or old
            self.Values[target]=deserialize(value)
        end
    end
    if type(data.Bindings)=="table" then self.Bindings=data.Bindings end
    if type(data.Preferences)=="table" then
        for k,value in pairs(data.Preferences) do self.Preferences[k]=deserialize(value) end
    end
    return true
end
function Window:SaveConfig(force)
    if self.Destroyed or not (self.Options.AutoSave or force) then return false end
    local write=fileFn("writefile")
    local flags,preferences={},{}
    for k,v in pairs(self.Values) do
        if self.HoldPrevious[k]~=nil then v=self.HoldPrevious[k] end
        flags[k]=serialize(v)
    end
    for k,v in pairs(self.Preferences) do preferences[k]=serialize(v) end
    local ok,payload=pcall(HttpService.JSONEncode,HttpService,{Schema=1,Version=Slide.Version,Flags=flags,Bindings=self.Bindings,Preferences=preferences})
    if not ok then return false end
    local memory=self.Registry.__SlideMemoryConfigs
    if type(memory)~="table" then
        memory={}
        self.Registry.__SlideMemoryConfigs=memory
    end
    memory[self.ConfigPath]=payload
    if not write then return false end
    ensureFolder(self.Folder.."/Settings")
    local written,result=pcall(write,self.ConfigPath,payload)
    return written and result~=false
end
function Window:_saveLater()
    if self.Destroyed or not self.Options.AutoSave or self.IsApplyingConfig then return end
    self.SaveRevision+=1
    local revision=self.SaveRevision
    task.delay(self.Options.SaveDelay,function()
        if not self.Destroyed and revision==self.SaveRevision then self:SaveConfig() end
    end)
end
function Window:GetFlag(flag,fallback)
    local value=self.Values[flag]
    if value==nil then return fallback end
    return value
end
function Window:SetFlag(flag,value,source)
    assert(type(flag)=="string" and flag~="","Flag must be a non-empty string")
    local control=self.Controls[flag]
    if control and control.Normalize then value=control:Normalize(value) end
    local before=self.Values[flag]
    self.Values[flag]=value
    if control and control.Refresh then control:Refresh() end
    if before~=value then
        if control and control.Callback then control.Callback(value,{Flag=flag,Previous=before,Source=source or "api"}) end
        if source~="hold" and source~="load" then self:_saveLater() end
        self:_refreshKeybinds()
    end
    return value
end
function Window:OnChanged(flag,callback)
    local control=self.Controls[flag]
    if not control then return false end
    local previous=control.Callback
    control.Callback=function(value,info)
        if previous then previous(value,info) end
        callback(value,info)
    end
    return true
end
function Window:_control(spec,kind,row,normalize,refresh)
    local flag=spec.Flag or spec.Id
    assert(type(flag)=="string" and flag~="",kind.." requires Flag")
    assert(not self.Controls[flag],"Duplicate flag: "..flag)
    local control={Window=self,Flag=flag,Name=spec.Name or spec.Title or flag,Type=kind,Instance=row,Callback=spec.Callback,Normalize=normalize,Refresh=refresh,Default=spec.Default}
    function control:Get() return self.Window:GetFlag(self.Flag) end
    function control:Set(value) return self.Window:SetFlag(self.Flag,value) end
    function control:SetKeybind(key,mode) return self.Window:SetKeybind(self.Flag,key,mode) end
    function control:SetKeybindMode(mode) return self.Window:SetKeybindMode(self.Flag,mode) end
    function control:Destroy()
        if self.Window.Controls[self.Flag]==self then self.Window.Controls[self.Flag]=nil end
        if self.Instance then self.Instance:Destroy() end
    end
    self.Controls[flag]=control
    local initial=self.Values[flag]
    if initial==nil then initial=spec.Default end
    if initial~=nil then self.Values[flag]=normalize and normalize(control,initial) or initial end
    if control.Refresh then control:Refresh() end
    if spec.FireOnInit and control.Callback then control.Callback(self.Values[flag],{Flag=flag,Source="init"}) end
    return control
end
function Window:SetKeybind(flag,key,mode)
    if not validKey(key) then return false end
    self.Bindings[flag]={Key=key,Mode=mode=="Hold" and "Hold" or "Toggle"}
    if flag==self.MenuKeyFlag and key~="None" then self.Preferences.MenuKey=key end
    local control=self.Controls[flag]
    if control and control.RefreshBind then control:RefreshBind() end
    self:_refreshKeybinds()
    self:_saveLater()
    return true
end
function Window:GetKeybind(flag) return self.Bindings[flag] end
function Window:SetKeybindMode(flag,mode)
    local binding=self.Bindings[flag]
    if not binding then return false end
    return self:SetKeybind(flag,binding.Key,mode)
end
function Window:_capture(flag,ui)
    if Mobile then return end
    self.Capture={Flag=flag,Button=ui}
    ui.Text="Press a key..."
end
function Window:_refreshKeybinds()
    if not self.KeybindList then return end
    for _,item in ipairs(self.KeybindList:GetChildren()) do
        if item:IsA("TextLabel") then item:Destroy() end
    end
    for flag,binding in pairs(self.Bindings) do
        local control=self.Controls[flag]
        if control and type(binding)=="table" and binding.Key and binding.Key~="None" then
            label(self.KeybindList,control.Name.."   ["..binding.Key.."]",self.Theme,{Size=UDim2.new(1,0,0,21),TextSize=11,TextColor3=self.Theme.SubText})
        end
    end
end
function Window:_refreshPreferences()
    if self.Destroyed then return end
    if self.Watermark then self.Watermark.Visible=self.Preferences.Watermark==true end
    if self.KeybindPanel then self.KeybindPanel.Visible=self.Preferences.ShowKeybinds==true end
    if self.Floating then
        self.Floating.Image=asset(self.Preferences.MobileButtonAsset)
        self.Floating.ImageTransparency=1-math.clamp(tonumber(self.Preferences.MobileButtonOpacity) or 100,0,100)/100
    end
    if self.BackgroundImage then
        local value=asset(self.Preferences.Background)
        self.BackgroundImage.Image=value
        self.BackgroundImage.Visible=value~=""
        self.BackgroundImage.ImageTransparency=math.clamp(tonumber(self.Preferences.BackgroundTransparency) or .44,0,1)
    end
    if self._fit then self:_fit() end
    for _,fn in ipairs(self.PreferenceRefreshers) do fn() end
end
function Window:SetPreference(name,value)
    self.Preferences[name]=value
    self:_refreshPreferences()
    self:_saveLater()
end
function Window:GetPreference(name,fallback)
    local value=self.Preferences[name]
    return value==nil and fallback or value
end
function Window:SetInterfaceSize(value,device)
    local key=device=="Mobile" and "MobileSize" or device=="Desktop" and "DesktopSize" or (Mobile and "MobileSize" or "DesktopSize")
    self:SetPreference(key,math.clamp(tonumber(value) or 75,self.Options.MinScale,self.Options.MaxScale))
end
function Window:SetMobileButtonAsset(value) self:SetPreference("MobileButtonAsset",asset(value)) end
function Window:SetBackground(value) self:SetPreference("Background",asset(value)) end
function Window:SetBackgroundTransparency(value) self:SetPreference("BackgroundTransparency",math.clamp(tonumber(value) or .44,0,1)) end
function Window:AddBackground(name,image)
    if type(name)=="table" then image,name=name.Image or name.Asset or name.Id,name.Name or name.Title end
    self.Backgrounds[#self.Backgrounds+1]={Name=tostring(name or "Background"),Image=asset(image)}
    if self.RefreshBackgrounds then self:RefreshBackgrounds() end
end
function Window:LoadBackgroundCatalog(url)
    if type(url)~="string" or type(loadstring)~="function" then return false end
    local ok,data=pcall(function() return loadstring(game:HttpGet(url))() end)
    if not ok or type(data)~="table" then return false end
    local entries=data.Options or data.Items or data.Backgrounds or data
    if type(entries)~="table" then return false end
    for _,option in pairs(entries) do
        if type(option)=="table" then
            self:AddBackground(option.Name or option.Label or option.Title or "Background",option.Image or option.Preview or option.AssetId or option.Value or option.Id)
        end
    end
    return true
end
function Window:SetVisible(value)
    if self.Destroyed then return end
    self.Visible=value==true
    self.Holder.Visible=self.Visible
end
function Window:Toggle() self:SetVisible(not self.Visible) end
function Window:Notify(title,message,duration,force)
    if self.Destroyed or not (force or self.Preferences.Notifications) then return end
    local toast=create("Frame",self.Screen,{AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-18,0,20),Size=UDim2.fromOffset(300,65),BackgroundColor3=self.Theme.Surface,ZIndex=300})
    round(toast,11)
    outline(toast,self.Theme.Border,.2)
    label(toast,title or "Notification",self.Theme,{Position=UDim2.fromOffset(12,7),Size=UDim2.new(1,-24,0,22),FontFace=Fonts.Bold,ZIndex=301})
    label(toast,message or "",self.Theme,{Position=UDim2.fromOffset(12,29),Size=UDim2.new(1,-24,0,29),TextColor3=self.Theme.SubText,TextWrapped=true,TextSize=11,ZIndex=301})
    task.delay(duration or 3,function() if toast.Parent then toast:Destroy() end end)
end
function Window:_closePopup()
    if self.Popup then self.Popup:Destroy(); self.Popup=nil end
end
function Window:Destroy()
    if self.Destroyed then return end
    self.SaveRevision+=1
    self:SaveConfig()
    self.Destroyed=true
    self:_closePopup()
    for _,c in ipairs(self.Connections) do if c.Connected then c:Disconnect() end end
    table.clear(self.Connections)
    if self.Screen then self.Screen:Destroy() end
    if self.Registry[self.RegistryKey]==self then self.Registry[self.RegistryKey]=nil end
    if self.Registry.SlideUnload==self.Unload then self.Registry.SlideUnload=nil end
    if Slide.Windows[self.Id]==self then Slide.Windows[self.Id]=nil end
end
Window.Close=Window.Destroy
function Window:_fit()
    if not self.Holder or not self.Screen then return end
    local viewport=self.Screen.AbsoluteSize
    if viewport.X<100 or viewport.Y<100 then
        viewport=workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280,720)
    end
    local margin=Mobile and 14 or 20
    local top=Mobile and math.max(70,viewport.Y*.12) or margin
    local bottom=Mobile and 22 or margin
    local width=math.max(1,viewport.X-margin*2)
    local height=math.max(1,viewport.Y-top-bottom)
    local requested=(tonumber(Mobile and self.Preferences.MobileSize or self.Preferences.DesktopSize) or (Mobile and 45 or 75))/100
    local naturalWidth,naturalHeight=self.Options.Width,self.Options.Height
    if Mobile then
        local effective=math.min(requested*1.12,1.6)
        local logicalWidth=math.clamp(math.floor(width/math.max(effective,.2)),300,naturalWidth)
        local logicalHeight=math.clamp(math.floor(height/math.max(effective,.2)),220,naturalHeight)
        self.Scale.Scale=math.max(.15,math.min(effective,width/logicalWidth,height/logicalHeight))
        self.Holder.Size=UDim2.fromOffset(logicalWidth,self.Minimized and 58 or logicalHeight)
        if self.Search then self.Search.Visible=logicalWidth>=630 end
        local collapsed=logicalWidth<565
        local sidebarWidth=collapsed and 70 or 194
        self.Sidebar.Size=UDim2.new(0,sidebarWidth,1,-58)
        self.Main.Position=UDim2.fromOffset(sidebarWidth,58)
        self.Main.Size=UDim2.new(1,-sidebarWidth,1,-58)
        for _,entry in ipairs(self.NavLabels) do entry.Visible=not collapsed end
        if self.AvatarName then self.AvatarName.Visible=not collapsed end
        if self.AvatarHandle then self.AvatarHandle.Visible=not collapsed end
    else
        self.Scale.Scale=math.max(.15,math.min(requested,width/naturalWidth,height/naturalHeight))
        self.Holder.Size=UDim2.fromOffset(naturalWidth,self.Minimized and 58 or naturalHeight)
        if self.Search then self.Search.Visible=true end
    end
end
function Window:_base()
    local theme=self.Theme
    local root=self.Options.Parent
    if typeof(root)~="Instance" then root=nil end
    if not root and self.Options.RootMode~="PlayerGui" and type(gethui)=="function" then
        local ok,value=pcall(gethui)
        if ok and typeof(value)=="Instance" then root=value end
    end
    if not root and self.Options.RootMode=="CoreGui" then
        local ok,value=pcall(game.GetService,game,"CoreGui")
        if ok then root=value end
    end
    root=root or LocalPlayer:WaitForChild("PlayerGui")
    local screen=create("ScreenGui",root,{Name="SlideGui_"..component(self.Id),ResetOnSpawn=false,DisplayOrder=self.Options.DisplayOrder,IgnoreGuiInset=true,ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
    self.Screen=screen
    local holder=create("Frame",screen,{Name="Window",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(self.Options.Width,self.Options.Height),BackgroundColor3=theme.Background,ClipsDescendants=true})
    self.Holder=holder
    round(holder,14)
    outline(holder,theme.Border,.15)
    self.Scale=create("UIScale",holder,{Scale=1})
    self.BackgroundImage=create("ImageLabel",holder,{Name="Wallpaper",Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ScaleType=Enum.ScaleType.Crop,Image="",ZIndex=0})
    round(self.BackgroundImage,14)
    create("Frame",holder,{Size=UDim2.fromScale(1,1),BackgroundColor3=theme.Background,BackgroundTransparency=.33,ZIndex=1})
    local top=create("Frame",holder,{Name="Header",Size=UDim2.new(1,0,0,58),BackgroundColor3=theme.Sidebar,BackgroundTransparency=.08,ZIndex=5})
    self.Header=top
    create("Frame",top,{Position=UDim2.new(0,0,1,-1),Size=UDim2.new(1,0,0,1),BackgroundColor3=theme.Border,BackgroundTransparency=.35,ZIndex=6})
    self:_icon(top,self.Options.Icon,30,UDim2.fromOffset(18,14),theme.Accent).ZIndex=7
    label(top,self.Options.Title,theme,{Position=UDim2.fromOffset(60,10),Size=UDim2.new(.62,-70,0,24),TextSize=16,FontFace=Fonts.Bold,ZIndex=7,TextTruncate=Enum.TextTruncate.AtEnd})
    label(top,self.Options.Subtitle,theme,{Position=UDim2.fromOffset(60,33),Size=UDim2.new(.62,-70,0,14),TextSize=10,TextColor3=theme.Muted,ZIndex=7,TextTruncate=Enum.TextTruncate.AtEnd})
    local minimize=button(top,"−",theme,{AnchorPoint=Vector2.new(1,.5),Position=UDim2.new(1,-52,.5,0),Size=UDim2.fromOffset(29,28),TextSize=19,BackgroundTransparency=1,ZIndex=7})
    local close=button(top,"×",theme,{AnchorPoint=Vector2.new(1,.5),Position=UDim2.new(1,-14,.5,0),Size=UDim2.fromOffset(29,28),TextSize=20,BackgroundTransparency=1,ZIndex=7})
    self:_connect(minimize.Activated,function()
        self.Minimized=not self.Minimized
        self:_fit()
        self.Sidebar.Visible=not self.Minimized
        self.Main.Visible=not self.Minimized
    end)
    self:_connect(close.Activated,function() self:SetVisible(false) end)
    local sidebarWidth=Mobile and 194 or 212
    local sidebar=create("Frame",holder,{Name="Navigation",Position=UDim2.fromOffset(0,58),Size=UDim2.new(0,sidebarWidth,1,-58),BackgroundColor3=theme.Sidebar,BackgroundTransparency=.12,ZIndex=3})
    self.Sidebar=sidebar
    create("Frame",sidebar,{Position=UDim2.new(1,-1,0,0),Size=UDim2.new(0,1,1,0),BackgroundColor3=theme.Border,BackgroundTransparency=.5,ZIndex=4})
    local nav=create("ScrollingFrame",sidebar,{Name="TabList",Position=UDim2.fromOffset(9,12),Size=UDim2.new(1,-18,1,-88),BackgroundTransparency=1,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollBarThickness=0,ZIndex=5})
    self.Nav=nav
    list(nav,4)
    local headshot="rbxthumb://type=AvatarHeadShot&id="..LocalPlayer.UserId.."&w=150&h=150"
    local avatar=create("ImageLabel",sidebar,{Position=UDim2.new(0,12,1,-53),Size=UDim2.fromOffset(36,36),Image=headshot,BackgroundColor3=theme.Raised,ZIndex=5})
    round(avatar,18)
    self.AvatarName=label(sidebar,LocalPlayer.DisplayName,theme,{Position=UDim2.new(0,57,1,-52),Size=UDim2.new(1,-66,0,19),TextSize=12,FontFace=Fonts.SemiBold,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=5})
    self.AvatarHandle=label(sidebar,"@"..LocalPlayer.Name,theme,{Position=UDim2.new(0,57,1,-32),Size=UDim2.new(1,-66,0,16),TextSize=10,TextColor3=theme.Muted,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=5})
    local main=create("Frame",holder,{Name="Content",Position=UDim2.fromOffset(sidebarWidth,58),Size=UDim2.new(1,-sidebarWidth,1,-58),BackgroundTransparency=1,ZIndex=3})
    self.Main=main
    self.Crumb=label(main,"",theme,{Position=UDim2.fromOffset(22,16),Size=UDim2.new(1,-44,0,14),TextColor3=theme.Muted,TextSize=10,FontFace=Fonts.Bold,ZIndex=5})
    self.PageTitle=label(main,"",theme,{Position=UDim2.fromOffset(22,33),Size=UDim2.new(1,-44,0,32),TextSize=24,FontFace=Fonts.Bold,ZIndex=5})
    self.PageDescription=label(main,"",theme,{Position=UDim2.fromOffset(22,69),Size=UDim2.new(1,-44,0,18),TextSize=12,TextColor3=theme.SubText,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=5})
    self.Search=create("TextBox",main,{Name="Search",Position=UDim2.new(1,-189,0,34),Size=UDim2.fromOffset(164,28),BackgroundColor3=theme.Raised,BackgroundTransparency=.18,Text="",PlaceholderText="Search...",ClearTextOnFocus=false,TextSize=12,FontFace=Fonts.Medium,TextColor3=theme.Text,PlaceholderColor3=theme.Muted,ZIndex=7})
    round(self.Search,7)
    padding(self.Search,0,8,0,8)
    self:_connect(self.Search:GetPropertyChangedSignal("Text"),function() self:_filter() end)
    local floating=create("ImageButton",screen,{Name="MobileMenuButton",Visible=Mobile and self.Options.ShowMobileButton,AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-16,0,74),Size=UDim2.fromOffset(49,49),BackgroundColor3=theme.Surface,BackgroundTransparency=.12,Image="",ScaleType=Enum.ScaleType.Fit,AutoButtonColor=false,ZIndex=100})
    self.Floating=floating
    local savedMobile=self.Preferences.MobileButtonPosition
    if type(savedMobile)=="table" and #savedMobile==4 then
        floating.Position=UDim2.new(savedMobile[1],savedMobile[2],savedMobile[3],savedMobile[4])
    end
    round(floating,13)
    outline(floating,theme.Border,.3)
    local floatingDrag
    local floatingMoved=false
    self:_connect(floating.InputBegan,function(event)
        if event.UserInputType==Enum.UserInputType.Touch then floatingDrag={Input=event,Start=event.Position,Position=floating.Position};floatingMoved=false end
    end)
    self:_connect(Input.InputChanged,function(event)
        if floatingDrag and event.UserInputType==Enum.UserInputType.Touch then
            local delta=event.Position-floatingDrag.Start
            if delta.Magnitude>6 then floatingMoved=true end
            if floatingMoved then floating.Position=floatingDrag.Position+UDim2.fromOffset(delta.X,delta.Y) end
        end
    end)
    self:_connect(Input.InputEnded,function(event)
        if floatingDrag and event.UserInputType==Enum.UserInputType.Touch then
            if floatingMoved then
                self.Preferences.MobileButtonPosition={floating.Position.X.Scale,floating.Position.X.Offset,floating.Position.Y.Scale,floating.Position.Y.Offset}
                self:_saveLater()
            end
            floatingDrag=nil
            task.defer(function() floatingMoved=false end)
        end
    end)
    self:_connect(floating.Activated,function() if not floatingMoved then self:Toggle() end end)
    self.Watermark=label(screen,self.Options.Title.."  ·  Slide",theme,{Position=UDim2.fromOffset(15,12),Size=UDim2.fromOffset(280,25),Visible=false,ZIndex=99,FontFace=Fonts.SemiBold})
    local keys=create("Frame",screen,{Position=UDim2.new(1,-219,0,140),Size=UDim2.fromOffset(202,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundColor3=theme.Surface,Visible=false,ZIndex=99})
    round(keys,11)
    outline(keys,theme.Border,.3)
    padding(keys,9,10,9,10)
    list(keys,5)
    self.KeybindPanel=keys
    label(keys,"KEYBINDS",theme,{LayoutOrder=1,Size=UDim2.new(1,0,0,25),FontFace=Fonts.Bold,ZIndex=100,TextSize=11})
    self.KeybindList=create("Frame",keys,{LayoutOrder=2,Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1})
    list(self.KeybindList,3)
    self:_connect(Input.InputBegan,function(event,processed)
        local name=keyName(event)
        if self.Capture then
            if not name then return end
            local capture=self.Capture
            self.Capture=nil
            if name=="Escape" then
                local control=self.Controls[capture.Flag]
                if control and control.RefreshBind then control:RefreshBind() end
                return
            end
            if name=="Delete" or name=="Backspace" then name="None" end
            self:SetKeybind(capture.Flag,name,(self.Bindings[capture.Flag] or {}).Mode)
            return
        end
        if processed or Input:GetFocusedTextBox() then return end
        if name==self.Preferences.MenuKey then self:Toggle();return end
        for flag,binding in pairs(self.Bindings) do
            if type(binding)=="table" and binding.Key==name and binding.Key~="None" then
                local control=self.Controls[flag]
                if control and control.Type=="Toggle" then
                    if binding.Mode=="Hold" then
                        if self.HoldPrevious[flag]==nil then self.HoldPrevious[flag]=control:Get() end
                        self:SetFlag(flag,true,"hold")
                    else
                        self:SetFlag(flag,not control:Get(),"keybind")
                    end
                elseif control and control.Type=="Keybind" and control.Callback then control.Callback(true,{Flag=flag,Source="keybind"}) end
            end
        end
    end)
    self:_connect(Input.InputEnded,function(event)
        local name=keyName(event)
        for flag,binding in pairs(self.Bindings) do
            if type(binding)=="table" and binding.Key==name and binding.Mode=="Hold" then
                local control=self.Controls[flag]
                if control and control.Type=="Toggle" then
                    local before=self.HoldPrevious[flag]
                    self.HoldPrevious[flag]=nil
                    if before~=nil then self:SetFlag(flag,before,"hold") end
                end
            end
        end
    end)
    local moving,dragStart,original
    self:_connect(top.InputBegan,function(event)
        if event.UserInputType==Enum.UserInputType.MouseButton1 or event.UserInputType==Enum.UserInputType.Touch then moving=true;dragStart=event.Position;original=holder.Position end
    end)
    self:_connect(Input.InputChanged,function(event)
        if moving and (event.UserInputType==Enum.UserInputType.MouseMovement or event.UserInputType==Enum.UserInputType.Touch) then
            holder.Position=original+UDim2.fromOffset(event.Position.X-dragStart.X,event.Position.Y-dragStart.Y)
        end
    end)
    self:_connect(Input.InputEnded,function(event)
        if moving and (event.UserInputType==Enum.UserInputType.MouseButton1 or event.UserInputType==Enum.UserInputType.Touch) then
            moving=false
            self.Preferences.WindowPosition={holder.Position.X.Scale,holder.Position.X.Offset,holder.Position.Y.Scale,holder.Position.Y.Offset}
            self:_saveLater()
        end
    end)
    self:_connect(screen:GetPropertyChangedSignal("AbsoluteSize"),function() self:_fit() end)
    local saved=self.Preferences.WindowPosition
    if type(saved)=="table" and #saved==4 then holder.Position=UDim2.new(saved[1],saved[2],saved[3],saved[4]) end
    self:_refreshPreferences()
end
function Window:_filter()
    local tab=self.ActiveTab
    if not tab then return end
    local query=self.Search.Text:lower()
    for _,module in ipairs(tab.Modules) do
        local match=query=="" or module.Name:lower():find(query,1,true)~=nil
        if not match then
            for _,item in ipairs(module.Items) do
                if tostring(item.Name):lower():find(query,1,true) then match=true;break end
            end
        end
        module.Frame.Visible=match
    end
end
function Window:SelectTab(tab)
    if type(tab)=="string" then tab=self.TabsByName[tab] end
    if not tab then return false end
    for _,candidate in ipairs(self.Tabs) do
        local active=candidate==tab
        candidate.Scroll.Visible=active
        candidate.Navigation.BackgroundTransparency=active and .85 or 1
        candidate.NavigationLabel.TextColor3=active and self.Theme.Text or self.Theme.SubText
        candidate.Icon.ImageColor3=active and self.Theme.Accent or self.Theme.SubText
    end
    self.ActiveTab=tab
    self.Crumb.Text=string.upper(tab.Options.Breadcrumb or (tab.Options.Group.." / "..tab.Name))
    self.PageTitle.Text=tab.Name
    self.PageDescription.Text=tab.Options.Description or "Customize your interface"
    self.Search.Text=""
    self.Preferences.SelectedTab=tab.Name
    self:_saveLater()
    return true
end
function Window:_navGroup(name)
    if self.Groups[name] then return end
    self.Groups[name]=true
    local heading=label(self.Nav,string.upper(name),self.Theme,{Size=UDim2.new(1,0,0,27),TextSize=10,FontFace=Fonts.Bold,TextColor3=self.Theme.Muted,LayoutOrder=self.NavOrder,ZIndex=6})
    self.NavLabels[#self.NavLabels+1]=heading
    self.NavOrder+=1
end
function Window:CreateTab(options)
    local o=normalOptions(options,"Tab")
    assert(type(o.Name)=="string" and o.Name~="","Tab needs Name")
    assert(not self.TabsByName[o.Name],"Duplicate tab: "..o.Name)
    o.Group=o.Group or "GENERAL"
    self:_navGroup(o.Group)
    local nav=button(self.Nav,"",self.Theme,{Size=UDim2.new(1,0,0,39),LayoutOrder=self.NavOrder,BackgroundColor3=self.Theme.Accent,BackgroundTransparency=1,ZIndex=6})
    self.NavOrder+=1
    local icon=self:_icon(nav,o.Icon or "Lucide:layout-grid",18,UDim2.fromOffset(13,10),self.Theme.SubText)
    icon.ZIndex=7
    local navName=label(nav,o.Name,self.Theme,{Position=UDim2.fromOffset(43,0),Size=UDim2.new(1,-49,1,0),TextSize=13,TextColor3=self.Theme.SubText,FontFace=Fonts.Medium,ZIndex=7,TextTruncate=Enum.TextTruncate.AtEnd})
    self.NavLabels[#self.NavLabels+1]=navName
    local scroll=create("ScrollingFrame",self.Main,{Name="Page_"..component(o.Name),Position=UDim2.fromOffset(20,105),Size=UDim2.new(1,-40,1,-119),BackgroundTransparency=1,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollBarThickness=3,ScrollBarImageColor3=self.Theme.Muted,ScrollingDirection=Enum.ScrollingDirection.Y,Visible=false,ZIndex=4})
    padding(scroll,3,3,15,3)
    list(scroll,12)
    local tab=setmetatable({Window=self,Name=o.Name,Options=o,Scroll=scroll,Navigation=nav,NavigationLabel=navName,Icon=icon,Modules={},Order=0},Tab)
    self.Tabs[#self.Tabs+1]=tab
    self.TabsByName[o.Name]=tab
    self:_connect(nav.Activated,function() self:SelectTab(tab) end)
    if not self.ActiveTab then self:SelectTab(tab) end
    return tab
end
function Tab:CreateModule(options)
    local o=normalOptions(options,"Module")
    local w=self.Window
    self.Order+=1
    local frame=create("Frame",self.Scroll,{LayoutOrder=self.Order,Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundColor3=w.Theme.Surface,BackgroundTransparency=.14})
    round(frame,12)
    outline(frame,w.Theme.Border,.7)
    local content=create("Frame",frame,{Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1})
    padding(content,11,12,12,12)
    list(content,5)
    label(content,o.Name,w.Theme,{LayoutOrder=0,Size=UDim2.new(1,0,0,24),TextSize=15,FontFace=Fonts.SemiBold})
    if o.Description then label(content,o.Description,w.Theme,{LayoutOrder=1,Size=UDim2.new(1,0,0,21),TextSize=11,TextColor3=w.Theme.Muted,TextTruncate=Enum.TextTruncate.AtEnd}) end
    local body=create("Frame",content,{LayoutOrder=2,Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1})
    list(body,5)
    local module=setmetatable({Window=w,Tab=self,Name=o.Name,Options=o,Frame=frame,Body=body,Items={},Order=0},Module)
    if o.Collapsible~=false then
        local toggle=button(frame,"⌄",w.Theme,{AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-16,0,10),Size=UDim2.fromOffset(27,24),TextSize=18,BackgroundTransparency=1,ZIndex=8})
        w:_connect(toggle.Activated,function()
            body.Visible=not body.Visible
            toggle.Text=body.Visible and "⌄" or "›"
        end)
    end
    self.Modules[#self.Modules+1]=module
    return module
end
Tab.CreateSection=Tab.CreateModule
function Module:_row(name,description,height)
    self.Order+=1
    local theme=self.Window.Theme
    local row=create("Frame",self.Body,{LayoutOrder=self.Order,Size=UDim2.new(1,0,0,height or 50),BackgroundColor3=theme.Raised,BackgroundTransparency=.54})
    round(row,8)
    label(row,name,theme,{Position=UDim2.fromOffset(11,5),Size=UDim2.new(1,-148,0,description and 20 or (height or 50)-10),FontFace=Fonts.Medium,TextSize=13,TextTruncate=Enum.TextTruncate.AtEnd})
    if description then label(row,description,theme,{Position=UDim2.fromOffset(11,27),Size=UDim2.new(1,-147,0,18),TextSize=10,TextColor3=theme.Muted,TextTruncate=Enum.TextTruncate.AtEnd}) end
    return row
end
function Module:Paragraph(options)
    local o=normalOptions(options)
    self.Order+=1
    local frame=create("Frame",self.Body,{LayoutOrder=self.Order,Size=UDim2.new(1,0,0,o.Height or 56),BackgroundTransparency=1})
    label(frame,o.Name,self.Window.Theme,{Size=UDim2.new(1,0,0,22),FontFace=Fonts.SemiBold})
    label(frame,o.Content or o.Description or "",self.Window.Theme,{Position=UDim2.fromOffset(0,23),Size=UDim2.new(1,0,1,-23),TextWrapped=true,TextColor3=self.Window.Theme.SubText,TextSize=11,TextYAlignment=Enum.TextYAlignment.Top})
    return frame
end
function Module:Divider()
    self.Order+=1
    return create("Frame",self.Body,{LayoutOrder=self.Order,Size=UDim2.new(1,0,0,1),BackgroundColor3=self.Window.Theme.Border,BackgroundTransparency=.55})
end
function Module:Button(options)
    local o=normalOptions(options)
    local row=self:_row(o.Name,o.Description,50)
    local b=button(row,o.ButtonText or "Run",self.Window.Theme,{AnchorPoint=Vector2.new(1,.5),Position=UDim2.new(1,-11,.5,0),Size=UDim2.fromOffset(92,30)})
    self.Window:_connect(b.Activated,function() if o.Callback then o.Callback() end end)
    local control={Name=o.Name,Instance=row,Click=function() if o.Callback then o.Callback() end end}
    self.Items[#self.Items+1]=control
    return control
end
function Module:Toggle(options)
    local o=normalOptions(options)
    o.Default=o.Default==true
    local w=self.Window
    local row=self:_row(o.Name,o.Description,50)
    local track=button(row,"",w.Theme,{AnchorPoint=Vector2.new(1,.5),Position=UDim2.new(1,-12,.5,0),Size=UDim2.fromOffset(46,25),BackgroundColor3=w.Theme.Border})
    round(track,16)
    local knob=create("Frame",track,{Size=UDim2.fromOffset(17,17),Position=UDim2.fromOffset(4,4),BackgroundColor3=Color3.new(1,1,1)})
    round(knob,9)
    local enabled=o.Keybind
    if enabled==nil then enabled=self.Options.AllowKeybinds==true end
    local keyButton
    if enabled and not Mobile then
        keyButton=button(row,"None",w.Theme,{AnchorPoint=Vector2.new(1,.5),Position=UDim2.new(1,-71,.5,0),Size=UDim2.fromOffset(73,26),TextSize=11,BackgroundTransparency=.4})
    end
    local control=w:_control(o,"Toggle",row,function(_,value) return value==true end,function(self)
        local on=self:Get()==true
        track.BackgroundColor3=on and w.Theme.Active or w.Theme.Border
        knob.Position=UDim2.fromOffset(on and 25 or 4,4)
    end)
    self.Items[#self.Items+1]=control
    w:_connect(track.Activated,function() control:Set(not control:Get()) end)
    if enabled then
        w.Bindings[control.Flag]=w.Bindings[control.Flag] or {Key=o.DefaultKey or "None",Mode=o.KeybindMode or "Toggle"}
        function control:RefreshBind() if keyButton then keyButton.Text=(w.Bindings[self.Flag] or {}).Key or "None" end end
        control:RefreshBind()
        if keyButton then w:_connect(keyButton.Activated,function() w:_capture(control.Flag,keyButton) end) end
    end
    return control
end
function Module:Slider(options)
    local o=normalOptions(options)
    assert(type(o.Min)=="number" and type(o.Max)=="number" and o.Max>o.Min,"Slider needs Min and Max")
    local w=self.Window
    o.Default=o.Default==nil and o.Min or o.Default
    local row=self:_row(o.Name,o.Description,72)
    local valueText=label(row,"",w.Theme,{Position=UDim2.new(1,-114,0,6),Size=UDim2.fromOffset(102,22),TextSize=12,FontFace=Fonts.SemiBold,TextColor3=w.Theme.SubText,TextXAlignment=Enum.TextXAlignment.Right})
    local line=create("Frame",row,{Position=UDim2.new(0,14,1,-19),Size=UDim2.new(1,-28,0,5),BackgroundColor3=w.Theme.Border})
    round(line,4)
    local fill=create("Frame",line,{Size=UDim2.fromScale(0,1),BackgroundColor3=w.Theme.Active})
    round(fill,4)
    local knob=create("Frame",line,{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(0,.5),Size=UDim2.fromOffset(14,14),BackgroundColor3=w.Theme.Text})
    round(knob,7)
    local hit=button(row,"",w.Theme,{Position=UDim2.new(0,5,1,-34),Size=UDim2.new(1,-10,0,32),BackgroundTransparency=1})
    local step=math.max(tonumber(o.Step) or 1,.000001)
    local function normalize(_,value)
        local v=math.clamp(tonumber(value) or o.Min,o.Min,o.Max)
        local n=math.floor((v-o.Min)/step+.5)*step+o.Min
        return math.clamp(tonumber(string.format("%.6f",n)) or n,o.Min,o.Max)
    end
    local control=w:_control(o,"Slider",row,normalize,function(self)
        local v=self:Get() or o.Min
        local fraction=math.clamp((v-o.Min)/(o.Max-o.Min),0,1)
        valueText.Text=tostring(v)..(o.Suffix or "")
        fill.Size=UDim2.new(fraction,0,1,0)
        knob.Position=UDim2.new(fraction,0,.5,0)
    end)
    self.Items[#self.Items+1]=control
    local dragging=false
    local function apply(inputPosition)
        if line.AbsoluteSize.X<=0 then return end
        local fraction=math.clamp((inputPosition.X-line.AbsolutePosition.X)/line.AbsoluteSize.X,0,1)
        control:Set(o.Min+(o.Max-o.Min)*fraction)
    end
    w:_connect(hit.InputBegan,function(event)
        if event.UserInputType==Enum.UserInputType.MouseButton1 or event.UserInputType==Enum.UserInputType.Touch then dragging=true;apply(event.Position) end
    end)
    w:_connect(Input.InputChanged,function(event)
        if dragging and (event.UserInputType==Enum.UserInputType.MouseMovement or event.UserInputType==Enum.UserInputType.Touch) then apply(event.Position) end
    end)
    w:_connect(Input.InputEnded,function(event)
        if event.UserInputType==Enum.UserInputType.MouseButton1 or event.UserInputType==Enum.UserInputType.Touch then dragging=false end
    end)
    return control
end
function Window:_popup(anchor,height)
    self:_closePopup()
    local screenSize=self.Screen.AbsoluteSize
    local width=220
    local x=math.clamp(anchor.AbsolutePosition.X+anchor.AbsoluteSize.X-width,8,math.max(8,screenSize.X-width-8))
    local y=anchor.AbsolutePosition.Y+anchor.AbsoluteSize.Y+5
    if y+height>screenSize.Y-10 then y=math.max(8,anchor.AbsolutePosition.Y-height-6) end
    local popup=create("ScrollingFrame",self.Screen,{Name="SlidePopup",Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(width,height),BackgroundColor3=self.Theme.Surface,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollBarThickness=3,ScrollBarImageColor3=self.Theme.Muted,ZIndex=151})
    round(popup,10)
    outline(popup,self.Theme.Border,.2)
    padding(popup,6,6,6,6)
    list(popup,4)
    self.Popup=popup
    return popup
end
function Module:Dropdown(options)
    local o=normalOptions(options)
    local w=self.Window
    local values=o.Values or o.Options or {}
    o.Default=o.Default or values[1]
    local row=self:_row(o.Name,o.Description,50)
    local selectButton=button(row,"Select...",w.Theme,{AnchorPoint=Vector2.new(1,.5),Position=UDim2.new(1,-11,.5,0),Size=UDim2.fromOffset(148,30),TextTruncate=Enum.TextTruncate.AtEnd})
    local function idOf(item) return type(item)=="table" and (item.Value or item.Name) or item end
    local function normalize(_,value)
        for _,item in ipairs(values) do if idOf(item)==value then return value end end
        return idOf(values[1])
    end
    local control=w:_control(o,"Dropdown",row,normalize,function(self) selectButton.Text=tostring(self:Get() or "Select...").."  ⌄" end)
    self.Items[#self.Items+1]=control
    function control:SetOptions(nextValues)
        values=nextValues or {}
        self:Set(self:Get())
        self:Refresh()
    end
    w:_connect(selectButton.Activated,function()
        local popup=w:_popup(selectButton,math.min(242,#values*35+12))
        for _,item in ipairs(values) do
            local id=idOf(item)
            local title=type(item)=="table" and (item.Name or tostring(id)) or tostring(item)
            local choice=button(popup,title,w.Theme,{Size=UDim2.new(1,-4,0,31),TextXAlignment=Enum.TextXAlignment.Left,ZIndex=152})
            padding(choice,0,10,0,10)
            w:_connect(choice.Activated,function() control:Set(id);w:_closePopup() end)
        end
    end)
    return control
end
Module.Select=Module.Dropdown
function Module:MultiDropdown(options)
    local o=normalOptions(options)
    local w=self.Window
    local values=o.Values or o.Options or {}
    o.Default=o.Default or {}
    local row=self:_row(o.Name,o.Description,50)
    local selectButton=button(row,"Select...",w.Theme,{AnchorPoint=Vector2.new(1,.5),Position=UDim2.new(1,-11,.5,0),Size=UDim2.fromOffset(145,30),TextTruncate=Enum.TextTruncate.AtEnd})
    local function idOf(item) return type(item)=="table" and (item.Value or item.Name) or item end
    local function normalize(_,selected)
        local result={}
        if type(selected)=="table" then
            for _,item in ipairs(values) do
                local id=idOf(item)
                if selected[id]==true or table.find(selected,id) then result[id]=true end
            end
        end
        return result
    end
    local control=w:_control(o,"MultiDropdown",row,normalize,function(self)
        local count=0
        for _,selected in pairs(self:Get() or {}) do if selected then count+=1 end end
        selectButton.Text=tostring(count).." selected  ⌄"
    end)
    self.Items[#self.Items+1]=control
    function control:SetOptions(nextValues) values=nextValues or {};self:Set(self:Get()) end
    w:_connect(selectButton.Activated,function()
        local popup=w:_popup(selectButton,math.min(242,#values*35+12))
        for _,item in ipairs(values) do
            local id=idOf(item)
            local title=type(item)=="table" and (item.Name or tostring(id)) or tostring(item)
            local chosen=(control:Get() or {})[id]==true
            local entry=button(popup,(chosen and "✓  " or "")..title,w.Theme,{Size=UDim2.new(1,-4,0,31),TextXAlignment=Enum.TextXAlignment.Left,ZIndex=152})
            padding(entry,0,9,0,9)
            w:_connect(entry.Activated,function()
                local copy=table.clone(control:Get() or {})
                copy[id]=not copy[id]
                control:Set(copy)
                entry.Text=(copy[id] and "✓  " or "")..title
            end)
        end
    end)
    return control
end
Module.MultiSelect=Module.MultiDropdown
function Module:Textbox(options)
    local o=normalOptions(options)
    local w=self.Window
    o.Default=tostring(o.Default or "")
    local row=self:_row(o.Name,o.Description,50)
    local input=create("TextBox",row,{AnchorPoint=Vector2.new(1,.5),Position=UDim2.new(1,-10,.5,0),Size=UDim2.fromOffset(162,30),BackgroundColor3=w.Theme.Surface,Text="",PlaceholderText=o.Placeholder or "Enter value...",PlaceholderColor3=w.Theme.Muted,TextColor3=w.Theme.Text,FontFace=Fonts.Medium,TextSize=12,ClearTextOnFocus=false})
    round(input,7)
    padding(input,0,8,0,8)
    local control=w:_control(o,"Textbox",row,function(_,value) return tostring(value or "") end,function(self) if not input:IsFocused() then input.Text=self:Get() or "" end end)
    self.Items[#self.Items+1]=control
    w:_connect(input.FocusLost,function() control:Set(input.Text) end)
    return control
end
Module.Input=Module.Textbox
Module.TextInput=Module.Textbox
function Module:Keybind(options)
    local o=normalOptions(options)
    o.Default=o.Default or "None"
    local w=self.Window
    local row=self:_row(o.Name,o.Description,50)
    local captureButton=button(row,"None",w.Theme,{AnchorPoint=Vector2.new(1,.5),Position=UDim2.new(1,-11,.5,0),Size=UDim2.fromOffset(126,30)})
    local control=w:_control(o,"Keybind",row,nil,function(_,value) return tostring(value or "None") end,function(self) captureButton.Text=(w.Bindings[self.Flag] or {}).Key or "None" end)
    self.Items[#self.Items+1]=control
    w.Bindings[control.Flag]=w.Bindings[control.Flag] or {Key=o.Default,Mode=o.Mode or "Toggle"}
    function control:RefreshBind() captureButton.Text=(w.Bindings[self.Flag] or {}).Key or "None" end
    control:RefreshBind()
    if Mobile then captureButton.Visible=false else w:_connect(captureButton.Activated,function() w:_capture(control.Flag,captureButton) end) end
    return control
end
function Module:Colorpicker(options)
    local o=normalOptions(options)
    o.Default=o.Default or Color3.new(1,1,1)
    local w=self.Window
    local row=self:_row(o.Name,o.Description,54)
    local sample=button(row,"",w.Theme,{AnchorPoint=Vector2.new(1,.5),Position=UDim2.new(1,-11,.5,0),Size=UDim2.fromOffset(100,30)})
    local control=w:_control(o,"Colorpicker",row,function(_,value) return typeof(value)=="Color3" and value or o.Default end,function(self) sample.BackgroundColor3=self:Get() end)
    self.Items[#self.Items+1]=control
    w:_connect(sample.Activated,function()
        w:_closePopup()
        local size=w.Screen.AbsoluteSize
        local x=math.clamp(sample.AbsolutePosition.X-125,8,math.max(8,size.X-234))
        local y=sample.AbsolutePosition.Y+35
        if y+145>size.Y then y=math.max(8,sample.AbsolutePosition.Y-148) end
        local popup=create("Frame",w.Screen,{Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(225,143),BackgroundColor3=w.Theme.Surface,ZIndex=152})
        round(popup,10)
        outline(popup,w.Theme.Border,.2)
        w.Popup=popup
        for index,name in ipairs({"R","G","B"}) do
            label(popup,name,w.Theme,{Position=UDim2.fromOffset(13,11+(index-1)*42),Size=UDim2.fromOffset(24,30),ZIndex=153})
            local current=control:Get()
            local channel=index==1 and current.R or index==2 and current.G or current.B
            local field=create("TextBox",popup,{Position=UDim2.fromOffset(48,11+(index-1)*42),Size=UDim2.fromOffset(158,30),Text=tostring(math.floor(channel*255+.5)),ClearTextOnFocus=false,BackgroundColor3=w.Theme.Raised,TextColor3=w.Theme.Text,FontFace=Fonts.Medium,TextSize=12,ZIndex=153})
            round(field,6)
            w:_connect(field.FocusLost,function()
                local color=control:Get()
                local channels={color.R,color.G,color.B}
                channels[index]=math.clamp((tonumber(field.Text) or 0)/255,0,1)
                control:Set(Color3.new(channels[1],channels[2],channels[3]))
            end)
        end
    end)
    return control
end
Module.ColorPicker=Module.Colorpicker
function Window:_home()
    local home=self:CreateTab({Name="Home",Icon="Lucide:house",Group="OVERVIEW",Description="Your session at a glance"})
    local greeting=home:CreateModule({Name="Welcome",Description="Your current session",Collapsible=false})
    greeting:Paragraph({Name="Hello, "..LocalPlayer.DisplayName,Content="@"..LocalPlayer.Name.." · Slide UI ready",Height=65})
    local experience=home:CreateModule({Name="Experience",Description="Current Roblox game",Collapsible=false})
    local gameName=experience:Paragraph({Name="Place "..game.PlaceId,Content="Loading game information...",Height=53})
    task.spawn(function()
        local ok,data=pcall(Marketplace.GetProductInfo,Marketplace,game.PlaceId)
        if not self.Destroyed and ok and data and data.Name and gameName.Parent then
            local captions=gameName:GetChildren()
            for _,child in ipairs(captions) do
                if child:IsA("TextLabel") then child.Text=data.Name;break end
            end
        end
    end)
    local stats=home:CreateModule({Name="Statistics",Description="Live session information",Collapsible=false})
    local frame=stats:Paragraph({Name="Session status",Content="Collecting data...",Height=93})
    local info
    for _,child in ipairs(frame:GetChildren()) do
        if child:IsA("TextLabel") and child.Text=="Collecting data..." then info=child end
    end
    local start=os.clock()
    local count,elapsed=0,0
    self:_connect(RunService.RenderStepped,function(dt)
        count+=1
        elapsed+=dt
        if elapsed<.7 then return end
        local fps=math.floor(count/math.max(elapsed,.001)+.5)
        count,elapsed=0,0
        local total=math.floor(os.clock()-start)
        local ok,ping=pcall(LocalPlayer.GetNetworkPing,LocalPlayer)
        if info then
            info.Text=string.format("FPS: %d  ·  Ping: %s ms\nPlayers: %d/%d  ·  Session: %02d:%02d:%02d",fps,ok and tostring(math.floor(ping*1000+.5)) or "N/A",#Players:GetPlayers(),Players.MaxPlayers,math.floor(total/3600),math.floor(total%3600/60),total%60)
        end
    end)
    return home
end
function Window:_settings()
    local settings=self:CreateTab({Name="Settings",Icon="Lucide:settings",Group="SYSTEM",Description="Interface and configuration"})
    local interface=settings:CreateModule({Name="Interface",Description="Customize appearance and behavior"})
    local function preferenceToggle(name,key)
        return interface:Toggle({Name=name,Flag="__slide."..key,Default=self:GetPreference(key,false),Callback=function(v) self:SetPreference(key,v) end})
    end
    preferenceToggle("Watermark","Watermark")
    preferenceToggle("Show Keybinds","ShowKeybinds")
    preferenceToggle("Notifications","Notifications")
    local menu=interface:Keybind({Name="Menu key",Flag="__slide.menuKey",Default=self.Preferences.MenuKey})
    self.Bindings[menu.Flag]={Key=self.Preferences.MenuKey,Mode="Toggle"}
    menu:RefreshBind()
    self.MenuKeyFlag=menu.Flag
    local device=Mobile and "MobileSize" or "DesktopSize"
    local size=interface:Slider({Name="Interface Size",Flag="__slide."..device,Default=self.Preferences[device],Min=self.Options.MinScale,Max=self.Options.MaxScale,Step=1,Suffix="%",Callback=function(v) self:SetInterfaceSize(v) end})
    self.PreferenceRefreshers[#self.PreferenceRefreshers+1]=function()
        local current=self.Preferences[device]
        if size:Get()~=current then self:SetFlag(size.Flag,current,"load") end
    end
    if Mobile then
        interface:Slider({Name="Mobile button opacity",Flag="__slide.mobileOpacity",Default=self.Preferences.MobileButtonOpacity,Min=0,Max=100,Step=1,Suffix="%",Callback=function(v) self:SetPreference("MobileButtonOpacity",v) end})
        interface:Textbox({Name="Mobile button asset",Flag="__slide.mobileAsset",Default=self.Preferences.MobileButtonAsset,Placeholder="Asset ID or URL",Callback=function(v) self:SetMobileButtonAsset(v) end})
    end
    local backgrounds=settings:CreateModule({Name="Backgrounds",Description="Choose an asset or a preset"})
    local backgroundId=backgrounds:Textbox({Name="Background asset",Flag="__slide.background",Default=self.Preferences.Background,Placeholder="Roblox image asset",Callback=function(v) self:SetBackground(v) end})
    backgrounds:Slider({Name="Background transparency",Flag="__slide.backgroundAlpha",Default=self.Preferences.BackgroundTransparency,Min=0,Max=1,Step=.05,Callback=function(v) self:SetBackgroundTransparency(v) end})
    self.RefreshBackgrounds=function(window)
        if window.BackgroundButtons then
            for _,entry in ipairs(window.BackgroundButtons) do if entry.Instance then entry.Instance:Destroy() end end
        end
        window.BackgroundButtons={}
        for _,item in ipairs(window.Backgrounds) do
            backgrounds.Order+=1
            local option=item
            local row=create("Frame",backgrounds.Body,{LayoutOrder=backgrounds.Order,Size=UDim2.new(1,0,0,76),BackgroundColor3=window.Theme.Raised,BackgroundTransparency=.48})
            round(row,8)
            local thumbnail=create("ImageButton",row,{Position=UDim2.fromOffset(9,9),Size=UDim2.fromOffset(108,58),Image=option.Image,ScaleType=Enum.ScaleType.Crop,BackgroundColor3=window.Theme.Surface,AutoButtonColor=false})
            round(thumbnail,7)
            label(row,option.Name,window.Theme,{Position=UDim2.fromOffset(125,13),Size=UDim2.new(1,-220,0,21),FontFace=Fonts.SemiBold,TextSize=12,TextTruncate=Enum.TextTruncate.AtEnd})
            local apply=button(row,"Apply",window.Theme,{AnchorPoint=Vector2.new(1,.5),Position=UDim2.new(1,-10,.5,0),Size=UDim2.fromOffset(77,29)})
            local function select()
                window:SetBackground(option.Image)
                backgroundId:Set(option.Image)
            end
            window:_connect(thumbnail.Activated,select)
            window:_connect(apply.Activated,select)
            local entry={Name=option.Name,Instance=row}
            backgrounds.Items[#backgrounds.Items+1]=entry
            window.BackgroundButtons[#window.BackgroundButtons+1]=entry
        end
    end
    self:RefreshBackgrounds()
    local config=settings:CreateModule({Name="Configuration",Description=self.ConfigPath})
    config:Button({Name="Save configuration",ButtonText="Save",Callback=function() self:SaveConfig(true) end})
    config:Button({Name="Reload configuration",ButtonText="Load",Callback=function() self:LoadConfig() end})
    config:Button({Name="Reset configuration",ButtonText="Reset",Callback=function() self:ResetConfig() end})
    return settings
end
function Window:LoadConfig()
    if self.Destroyed then return false end
    local previous=self.Values
    self.Values={}
    self.IsApplyingConfig=true
    local success=self:_readConfig()
    if not success then self.Values=previous;self.IsApplyingConfig=false;return false end
    for flag,control in pairs(self.Controls) do
        local nextValue=self.Values[flag]
        if nextValue~=nil then
            self.Values[flag]=previous[flag]
            self:SetFlag(flag,nextValue,"load")
        else
            self.Values[flag]=previous[flag]
        end
        if control.Refresh then control:Refresh() end
    end
    if self.Controls["__slide.menuKey"] then
        self.Bindings["__slide.menuKey"]={Key=self.Preferences.MenuKey,Mode="Toggle"}
        self.Controls["__slide.menuKey"]:RefreshBind()
    end
    self:_refreshPreferences()
    self.IsApplyingConfig=false
    return true
end
function Window:ResetConfig()
    self.IsApplyingConfig=true
    self.Bindings={}
    self.HoldPrevious={}
    self.Preferences=merge({},self.DefaultPreferences)
    local settingsDefaults={
        ["__slide.Watermark"]=self.DefaultPreferences.Watermark,
        ["__slide.ShowKeybinds"]=self.DefaultPreferences.ShowKeybinds,
        ["__slide.Notifications"]=self.DefaultPreferences.Notifications,
        ["__slide.DesktopSize"]=self.DefaultPreferences.DesktopSize,
        ["__slide.MobileSize"]=self.DefaultPreferences.MobileSize,
        ["__slide.mobileOpacity"]=self.DefaultPreferences.MobileButtonOpacity,
        ["__slide.mobileAsset"]=self.DefaultPreferences.MobileButtonAsset,
        ["__slide.background"]=self.DefaultPreferences.Background,
        ["__slide.backgroundAlpha"]=self.DefaultPreferences.BackgroundTransparency,
    }
    for flag,control in pairs(self.Controls) do
        local value=settingsDefaults[flag]
        if value==nil then value=control.Default end
        if value~=nil then self:SetFlag(flag,value,"load") end
    end
    for flag,control in pairs(self.Controls) do
        if control.Type=="Toggle" and control.RefreshBind then
            self.Bindings[flag]={Key="None",Mode="Toggle"}
            control:RefreshBind()
        end
    end
    if self.Controls["__slide.menuKey"] then
        self.Bindings["__slide.menuKey"]={Key=self.Preferences.MenuKey,Mode="Toggle"}
        self.Controls["__slide.menuKey"]:RefreshBind()
    end
    self:_refreshPreferences()
    self.IsApplyingConfig=false
    self:_saveLater()
end
function Slide:CreateWindow(options)
    local config=merge({Id="Slide",Title="Slide",Subtitle="UI Library",Icon="Lucide:layers",Width=900,Height=660,
        Folder="Slide",ConfigName="default",AutoSave=true,AutoLoad=true,SaveDelay=.55,
        AutoHome=true,AutoSettings=true,ShowMobileButton=true,MobileButtonAsset="rbxassetid://97937774926465",
        Background="",BackgroundTransparency=.44,DesktopSize=75,MobileSize=45,MinScale=25,MaxScale=200,
        RootMode="Auto",DisplayOrder=999,Migrations={},LegacyConfigPaths={},Backgrounds={},Exclusive=true},options or {})
    config.Id=component(config.Id)
    local requestedFolder=tostring(config.FolderName or config.ConfigFolder or config.Folder)
    local parts={}
    for part in requestedFolder:gsub("\\","/"):gmatch("[^/]+") do
        parts[#parts+1]=component(part)
    end
    config.Folder=#parts>0 and table.concat(parts,"/") or "Slide"
    config.ConfigName=component(config.ConfigName)
    local env=environment()
    local key="__SlideWindow_"..config.Id
    local prior=env[key]
    if type(prior)=="table" and type(prior.Destroy)=="function" then prior:Destroy() end
    local legacyUnload=env.SlideUnload
    if config.Exclusive~=false and type(legacyUnload)=="function" then
        pcall(legacyUnload)
    end
    local defaults={DesktopSize=config.DesktopSize,MobileSize=config.MobileSize,MenuKey=config.MenuKey or "X",MobileButtonAsset=asset(config.MobileButtonAsset),MobileButtonOpacity=100,Background=asset(config.Background),BackgroundTransparency=config.BackgroundTransparency,Watermark=false,ShowKeybinds=false,Notifications=false}
    local window=setmetatable({Id=config.Id,Options=config,Folder=config.Folder,ConfigPath=config.Folder.."/Settings/"..config.ConfigName..".json",Registry=env,RegistryKey=key,Theme=merge(ThemeDefault,config.Theme),
        Values={},Controls={},Bindings={},HoldPrevious={},Preferences=merge({},defaults),DefaultPreferences=defaults,PreferenceRefreshers={},Connections={},Tabs={},TabsByName={},Groups={},NavOrder=0,NavLabels={},Backgrounds={},SaveRevision=0,Visible=true,Destroyed=false},Window)
    window:_readConfig()
    local savedTab=window.Preferences.SelectedTab
    env[key]=window
    self.Windows[config.Id]=window
    window.Unload=function() window:Destroy() end
    env.SlideUnload=window.Unload
    for _,item in ipairs(config.Backgrounds) do window:AddBackground(item) end
    window:_base()
    if config.AutoHome then window.Home=window:_home() end
    if config.AutoSettings then window.Settings=window:_settings() end
    if savedTab and window.TabsByName[savedTab] then window:SelectTab(savedTab) end
    if type(config.BackgroundCatalog)=="string" then
        task.spawn(function() if not window.Destroyed then window:LoadBackgroundCatalog(config.BackgroundCatalog) end end)
    end
    window:_fit()
    window:_refreshPreferences()
    return window
end
Slide.Create=Slide.CreateWindow
Slide.CreateUI=Slide.CreateWindow
Slide.Window=Window
Slide.Tab=Tab
Slide.Module=Module
Slide.IsMobile=Mobile
return Slide
