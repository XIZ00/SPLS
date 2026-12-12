--[[
	✦ AetherFX Ultimate · 苍穹光影 v4.0（三合一终极融合版）
	Roblox 客户端全能光影引擎（仅本地生效，不影响其他玩家）

	▸ 执行器:  直接粘贴运行，或 loadstring(game:HttpGet("你的RAW链接"))()
	▸ Studio:  新建 LocalScript 放入 StarterPlayer > StarterPlayerScripts（同步支持 Preset / Strength 属性）

	▸ 快捷键（电脑端）:
	  · RightShift : 显示 / 隐藏主面板
	  · F6         : 快速切换下一款滤镜
	  · F7         : 一键开启 / 关闭光影

	▸ 融合核心特性:
	  · 18 套精选滤镜（融合 LumaFX / Nebula / AetherFX 全部热门风格）
	  · 双引擎切换：「全能光影模式」与「Luma 纯净滤镜模式」（不动原图光照，防冲突稳帧）
	  · 按地图自动记忆：支持一键绑定当前 PlaceId，下次进同一地图自动应用专属画质
	  · 迷你极速胶囊：最小化面板后变为可拖动小条，手机单手即可秒切 18 套滤镜
	  · 智能角色追焦景深 + 原生体积云 + 按住「对比」秒看原画 + 自由时间/太阳角/FOV + 3 组本地存档槽
]]

--==[ DEFAULT CONFIG ]==--
local DEFAULT_CONFIG = {
	DefaultPreset       = "rtx",                    -- 启动默认滤镜（"none" = 启动时不自动开）
	PlacePresets        = {                         -- 静态地图预设映射（优先级低于 UI 绑定存档）
		-- [123456789] = "natural",
	},
	ToggleKey           = Enum.KeyCode.RightShift,  -- 开关面板快捷键
	NextKey             = Enum.KeyCode.F6,          -- 快捷切下一款滤镜
	PowerKey            = Enum.KeyCode.F7,          -- 快捷开关光影
	ShowGUI             = true,                     -- 启动时展开主面板（false 则仅显示悬浮球）
	AutoLoadSaved       = true,                     -- 自动加载本地保存的上次配置与地图绑定
	OverlayOnly         = false,                    -- true = Luma 纯净滤镜模式（不动原图光照/天空/云层）
	Intensity           = 1.0,                      -- 滤镜总强度 0 ~ 1
	TransitionTime      = 0.85,                     -- 切换平滑过渡时间（秒）
	RealisticLighting   = true,                     -- 启用 Realistic / Future 高质量光照
	OverrideGameEffects = true,                     -- 全能模式下暂停原图 Bloom/SunRays/DOF 防过曝
	AutoFocusDOF        = true,                     -- 智能角色追焦景深
	VolumetricClouds    = true,                     -- 原生体积云联动
	DepthOfField        = true,                     -- 景深虚化
	SunRays             = true,                     -- 阳光丁达尔
	Shadows             = true,                     -- 全局实时阴影
	Vignette            = true,                     -- 电影暗角
	Letterbox           = false,                    -- 宽银幕黑边
	LockLighting        = false,                    -- 锁定光影防地图脚本改回
	KeepGameTime        = false,                    -- 保持地图原时间
	Notifications       = true,                     -- 状态通知
}
--==[ CONFIG END ]==--

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local Services = {
	Players     = game:GetService("Players"),
	Lighting    = game:GetService("Lighting"),
	Tween       = game:GetService("TweenService"),
	Input       = game:GetService("UserInputService"),
	Run         = game:GetService("RunService"),
	StarterGui  = game:GetService("StarterGui"),
	Http        = game:GetService("HttpService"),
}

local LocalPlayer = Services.Players.LocalPlayer
while not LocalPlayer do
	task.wait()
	LocalPlayer = Services.Players.LocalPlayer
end

local VERSION   = "4.0"
local SAVE_FILE = "AetherFX_v4_Ultimate.json"
local PLACE_KEY = tostring(game.PlaceId)
local ENV       = (type(getgenv) == "function" and getgenv()) or _G

-- 重复注入自动卸载旧实例
if type(ENV.__AetherFX) == "table" and type(ENV.__AetherFX.Destroy) == "function" then
	pcall(ENV.__AetherFX.Destroy)
end

------------------------------------------------------------------
-- 配置合并
------------------------------------------------------------------
local Config = {}
for k, v in pairs(DEFAULT_CONFIG) do Config[k] = v end
if type(ENV.AetherFXConfig) == "table" then
	for k, v in pairs(ENV.AetherFXConfig) do Config[k] = v end
end

local function resolveKey(val, fallback)
	if typeof(val) == "EnumItem" then return val end
	if type(val) == "string" then
		local ok, item = pcall(function() return Enum.KeyCode[val] end)
		if ok and item then return item end
	end
	return fallback
end

Config.ToggleKey      = resolveKey(Config.ToggleKey, Enum.KeyCode.RightShift)
Config.NextKey        = resolveKey(Config.NextKey, Enum.KeyCode.F6)
Config.PowerKey       = resolveKey(Config.PowerKey, Enum.KeyCode.F7)
Config.Intensity      = math.clamp(tonumber(Config.Intensity) or 1, 0, 1)
Config.TransitionTime = math.max(tonumber(Config.TransitionTime) or 0.85, 0)

------------------------------------------------------------------
-- 工具库
------------------------------------------------------------------
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local WARM  = Color3.fromRGB(255, 206, 154)
local COOL  = Color3.fromRGB(164, 198, 255)

local Util = {}
function Util.rgb(r, g, b) return Color3.fromRGB(r, g, b) end

function Util.lerp(a, b, t)
	if type(a) == "number" and type(b) == "number" then return a + (b - a) * t end
	if typeof(a) == "Color3" and typeof(b) == "Color3" then return a:Lerp(b, t) end
	return (t >= 0.5) and b or a
end

function Util.approx(a, b)
	local ta = typeof(a)
	if ta ~= typeof(b) then return false end
	if ta == "number" then return math.abs(a - b) < 1e-3 end
	if ta == "Color3" then
		return math.abs(a.R - b.R) < 0.004 and math.abs(a.G - b.G) < 0.004 and math.abs(a.B - b.B) < 0.004
	end
	return a == b
end

function Util.mulColor(a, b)
	return Color3.new(a.R * b.R, a.G * b.G, a.B * b.B)
end

function Util.tempTint(t)
	return (t >= 0) and WHITE:Lerp(WARM, t) or WHITE:Lerp(COOL, -t)
end

function Util.trySet(inst, prop, val)
	local ok = pcall(function() inst[prop] = val end)
	if not ok and type(sethiddenproperty) == "function" then
		ok = pcall(sethiddenproperty, inst, prop, val)
	end
	return ok
end

function Util.tryGet(inst, prop)
	local ok, val = pcall(function() return inst[prop] end)
	if ok then return val end
	if type(gethiddenproperty) == "function" then
		local ok2, v2 = pcall(gethiddenproperty, inst, prop)
		if ok2 then return v2 end
	end
	return nil
end

function Util.formatClock(hours)
	if hours < 0 then return "跟随预设" end
	local h = math.floor(hours) % 24
	local m = math.floor((hours - math.floor(hours)) * 60 + 0.5)
	if m >= 60 then m = 0; h = (h + 1) % 24 end
	return string.format("%02d:%02d", h, m)
end

function Util.notify(title, text, duration)
	task.spawn(function()
		for _ = 1, 4 do
			local ok = pcall(function()
				Services.StarterGui:SetCore("SendNotification", {
					Title = title, Text = text, Duration = duration or 4,
				})
			end)
			if ok then break end
			task.wait(0.8)
		end
	end)
end

------------------------------------------------------------------
-- 18 套终极融合预设（含 Luma 纯滤镜独立微调参数，保证双模式均出片）
------------------------------------------------------------------
local Presets, PresetOrder
do
	local rgb = Util.rgb
	Presets = {
		rtx = {
			Name = "光追质感", Desc = "高反射通透 · 全能首选", Accent = rgb(78, 178, 255), Style = "Realistic", Vignette = 0.16,
			Lighting = {
				Brightness = 2.65, ExposureCompensation = 0.12, ShadowSoftness = 0.14,
				Ambient = rgb(58, 62, 74), OutdoorAmbient = rgb(120, 126, 140),
				ColorShift_Top = rgb(135, 126, 110), ColorShift_Bottom = rgb(14, 18, 26),
				EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 1,
			},
			Bloom = { Intensity = 0.36, Size = 28, Threshold = 1.22 },
			ColorCorrection = { Brightness = 0.02, Contrast = 0.16, Saturation = 0.14, TintColor = rgb(255, 252, 246) },
			SunRays = { Intensity = 0.085, Spread = 0.72 },
			DepthOfField = { FarIntensity = 0.12, NearIntensity = 0, FocusDistance = 75, InFocusRadius = 40 },
			Atmosphere = { Density = 0.28, Offset = 0.25, Color = rgb(198, 214, 232), Decay = rgb(104, 118, 138), Glare = 0.28, Haze = 1.25 },
			Clouds = { Cover = 0.52, Density = 0.65, Color = rgb(245, 248, 255) },
		},
		natural = { -- 融合自 LumaFX Natural
			Name = "自然清透", Desc = "Luma 清爽增色 · 不刺眼", Accent = rgb(118, 224, 172), Style = "Realistic", Vignette = 0.08,
			Lighting = {
				Brightness = 2.45, ExposureCompensation = 0.08, ShadowSoftness = 0.22,
				Ambient = rgb(86, 90, 96), OutdoorAmbient = rgb(136, 140, 148),
				ColorShift_Top = rgb(126, 124, 112), ColorShift_Bottom = rgb(22, 26, 32),
				EnvironmentDiffuseScale = 0.92, EnvironmentSpecularScale = 0.85,
			},
			Bloom = { Intensity = 0.18, Size = 22, Threshold = 1.05 },
			ColorCorrection = { Brightness = 0.0225, Contrast = 0.217, Saturation = 0.18, TintColor = rgb(249, 246, 221) },
			SunRays = { Intensity = 0.055, Spread = 0.42 },
			DepthOfField = { FarIntensity = 0, NearIntensity = 0, FocusDistance = 90, InFocusRadius = 50 },
			Atmosphere = { Density = 0.24, Offset = 0.28, Color = rgb(214, 224, 232), Decay = rgb(126, 136, 148), Glare = 0.18, Haze = 0.9 },
			Clouds = { Cover = 0.42, Density = 0.5, Color = rgb(252, 252, 248) },
			Luma = {
				Bloom = { Intensity = 0.13, Size = 22, Threshold = 1.05 },
				ColorCorrection = { Brightness = 0.0225, Contrast = 0.217, Saturation = 0.18, TintColor = rgb(249, 246, 221) },
				SunRays = { Intensity = 0.052, Spread = 0.32 },
				DepthOfField = { FarIntensity = 0, NearIntensity = 0, FocusDistance = 75, InFocusRadius = 40 },
			},
		},
		cinematic = {
			Name = "电影大片", Desc = "青橙胶片调 · 剧情冒险", Accent = rgb(255, 148, 66), Style = "Realistic", Vignette = 0.36,
			Lighting = {
				Brightness = 2.25, ExposureCompensation = 0.02, ShadowSoftness = 0.12,
				Ambient = rgb(40, 50, 62), OutdoorAmbient = rgb(90, 106, 124),
				ColorShift_Top = rgb(156, 112, 72), ColorShift_Bottom = rgb(18, 46, 64),
				EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 1,
			},
			Bloom = { Intensity = 0.52, Size = 36, Threshold = 1.05 },
			ColorCorrection = { Brightness = -0.015, Contrast = 0.25, Saturation = -0.06, TintColor = rgb(255, 239, 224) },
			SunRays = { Intensity = 0.13, Spread = 0.62 },
			DepthOfField = { FarIntensity = 0.22, NearIntensity = 0.08, FocusDistance = 42, InFocusRadius = 28 },
			Atmosphere = { Density = 0.35, Offset = 0.14, Color = rgb(172, 194, 216), Decay = rgb(88, 110, 136), Glare = 0.36, Haze = 1.65 },
			Clouds = { Cover = 0.58, Density = 0.75, Color = rgb(236, 224, 214) },
			Luma = {
				Bloom = { Intensity = 0.16, Size = 32, Threshold = 0.99 },
				ColorCorrection = { Brightness = 0.0075, Contrast = 0.182, Saturation = -0.18, TintColor = rgb(211, 248, 245) },
				SunRays = { Intensity = 0.067, Spread = 0.32 },
				DepthOfField = { FarIntensity = 0.18, NearIntensity = 0.045, FocusDistance = 42, InFocusRadius = 28 },
			},
		},
		golden = { -- 融合 LumaFX GoldenHour
			Name = "落日余晖", Desc = "暖阳丁达尔 · 开放世界", Accent = rgb(255, 186, 74), Style = "Realistic", Vignette = 0.24, ClockTime = 17.55,
			Lighting = {
				Brightness = 2.45, ExposureCompensation = 0.14, ShadowSoftness = 0.2, GeographicLatitude = 36,
				Ambient = rgb(92, 62, 50), OutdoorAmbient = rgb(154, 108, 82),
				ColorShift_Top = rgb(210, 124, 52), ColorShift_Bottom = rgb(90, 52, 38),
				EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 1,
			},
			Bloom = { Intensity = 0.65, Size = 38, Threshold = 0.92 },
			ColorCorrection = { Brightness = 0.02, Contrast = 0.17, Saturation = 0.26, TintColor = rgb(255, 232, 196) },
			SunRays = { Intensity = 0.22, Spread = 0.85 },
			DepthOfField = { FarIntensity = 0.14, NearIntensity = 0, FocusDistance = 65, InFocusRadius = 42 },
			Atmosphere = { Density = 0.38, Offset = 0.2, Color = rgb(255, 194, 144), Decay = rgb(206, 110, 78), Glare = 0.95, Haze = 2.15 },
			Clouds = { Cover = 0.62, Density = 0.7, Color = rgb(255, 206, 162) },
			Luma = {
				Bloom = { Intensity = 0.29, Size = 36, Threshold = 0.86 },
				ColorCorrection = { Brightness = -0.015, Contrast = 0.147, Saturation = 0.29, TintColor = rgb(255, 238, 201) },
				SunRays = { Intensity = 0.095, Spread = 0.32 },
				DepthOfField = { FarIntensity = 0, NearIntensity = 0, FocusDistance = 65, InFocusRadius = 42 },
			},
		},
		morning = {
			Name = "清晨微光", Desc = "清冷晨雾 · 治愈风景", Accent = rgb(138, 222, 232), Style = "Realistic", Vignette = 0.12, ClockTime = 6.75,
			Lighting = {
				Brightness = 2.35, ExposureCompensation = 0.16, ShadowSoftness = 0.24, GeographicLatitude = 42,
				Ambient = rgb(88, 100, 118), OutdoorAmbient = rgb(144, 158, 178),
				ColorShift_Top = rgb(196, 168, 142), ColorShift_Bottom = rgb(62, 82, 108),
				EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 0.9,
			},
			Bloom = { Intensity = 0.45, Size = 34, Threshold = 1.02 },
			ColorCorrection = { Brightness = 0.03, Contrast = 0.1, Saturation = 0.12, TintColor = rgb(246, 250, 255) },
			SunRays = { Intensity = 0.18, Spread = 0.9 },
			DepthOfField = { FarIntensity = 0.12, NearIntensity = 0, FocusDistance = 70, InFocusRadius = 45 },
			Atmosphere = { Density = 0.42, Offset = 0.18, Color = rgb(216, 232, 248), Decay = rgb(154, 176, 206), Glare = 0.65, Haze = 2.0 },
			Clouds = { Cover = 0.5, Density = 0.55, Color = rgb(255, 240, 232) },
		},
		sakura = { -- 融合 LumaFX Sakura
			Name = "樱花绮梦", Desc = "柔粉高光 · 休闲拍照", Accent = rgb(255, 152, 204), Style = "Soft", Vignette = 0.14,
			Lighting = {
				Brightness = 2.75, ExposureCompensation = 0.18, ShadowSoftness = 0.55,
				Ambient = rgb(136, 118, 146), OutdoorAmbient = rgb(174, 156, 186),
				ColorShift_Top = rgb(186, 134, 166), ColorShift_Bottom = rgb(94, 88, 140),
				EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 0.7,
			},
			Bloom = { Intensity = 0.6, Size = 45, Threshold = 0.91 },
			ColorCorrection = { Brightness = 0.04, Contrast = -0.03, Saturation = 0.24, TintColor = rgb(255, 225, 241) },
			SunRays = { Intensity = 0.13, Spread = 0.9 },
			DepthOfField = { FarIntensity = 0.2, NearIntensity = 0.05, FocusDistance = 48, InFocusRadius = 30 },
			Atmosphere = { Density = 0.32, Offset = 0.26, Color = rgb(252, 218, 238), Decay = rgb(198, 166, 214), Glare = 0.45, Haze = 1.4 },
			Clouds = { Cover = 0.48, Density = 0.5, Color = rgb(255, 232, 245) },
			Luma = {
				Bloom = { Intensity = 0.25, Size = 45, Threshold = 0.91 },
				ColorCorrection = { Brightness = 0.039, Contrast = -0.044, Saturation = 0.187, TintColor = rgb(255, 225, 241) },
				SunRays = { Intensity = 0.053, Spread = 0.32 },
				DepthOfField = { FarIntensity = 0.17, NearIntensity = 0.04, FocusDistance = 48, InFocusRadius = 30 },
			},
		},
		cyberpunk = { -- 融合 LumaFX Neon
			Name = "赛博霓虹", Desc = "紫青辉光 · 夜景科幻", Accent = rgb(255, 74, 208), Style = "Realistic", Vignette = 0.34, ClockTime = 21.6,
			Lighting = {
				Brightness = 1.65, ExposureCompensation = 0.34, ShadowSoftness = 0.28,
				Ambient = rgb(68, 40, 102), OutdoorAmbient = rgb(86, 54, 136),
				ColorShift_Top = rgb(206, 44, 164), ColorShift_Bottom = rgb(0, 128, 210),
				EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 1,
			},
			Bloom = { Intensity = 0.94, Size = 44, Threshold = 0.8 },
			ColorCorrection = { Brightness = 0.02, Contrast = 0.26, Saturation = 0.48, TintColor = rgb(228, 208, 255) },
			SunRays = { Intensity = 0.045, Spread = 0.35 },
			DepthOfField = { FarIntensity = 0.15, NearIntensity = 0, FocusDistance = 52, InFocusRadius = 36 },
			Atmosphere = { Density = 0.4, Offset = 0.05, Color = rgb(124, 62, 208), Decay = rgb(36, 178, 255), Glare = 0.24, Haze = 2.0 },
			Clouds = { Cover = 0.65, Density = 0.8, Color = rgb(146, 86, 210) },
			Luma = {
				Bloom = { Intensity = 0.42, Size = 25, Threshold = 0.78 },
				ColorCorrection = { Brightness = 0.015, Contrast = 0.196, Saturation = 0.55, TintColor = rgb(224, 205, 255) },
				SunRays = { Intensity = 0.045, Spread = 0.32 },
				DepthOfField = { FarIntensity = 0, NearIntensity = 0, FocusDistance = 52, InFocusRadius = 36 },
			},
		},
		anime = {
			Name = "清新动漫", Desc = "明亮通透 · 格斗二次元", Accent = rgb(116, 210, 255), Style = "Soft", Vignette = 0,
			Lighting = {
				Brightness = 2.95, ExposureCompensation = 0.2, ShadowSoftness = 0.58,
				Ambient = rgb(134, 138, 160), OutdoorAmbient = rgb(170, 174, 196),
				ColorShift_Top = rgb(134, 126, 132), ColorShift_Bottom = rgb(92, 116, 158),
				EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 0.55,
			},
			Bloom = { Intensity = 0.5, Size = 38, Threshold = 1.02 },
			ColorCorrection = { Brightness = 0.035, Contrast = 0.02, Saturation = 0.32, TintColor = rgb(252, 248, 255) },
			SunRays = { Intensity = 0.12, Spread = 0.95 },
			DepthOfField = { FarIntensity = 0, NearIntensity = 0, FocusDistance = 90, InFocusRadius = 50 },
			Atmosphere = { Density = 0.22, Offset = 0.32, Color = rgb(208, 228, 255), Decay = rgb(166, 200, 255), Glare = 0.32, Haze = 0.75 },
			Clouds = { Cover = 0.55, Density = 0.45, Color = WHITE },
		},
		polar = { -- 融合 LumaFX Polar + 冰雪冷调
			Name = "极地蓝调", Desc = "清冽冰蓝 · 雪景探索", Accent = rgb(146, 216, 255), Style = "Realistic", Vignette = 0.16,
			Lighting = {
				Brightness = 2.75, ExposureCompensation = 0.1, ShadowSoftness = 0.24,
				Ambient = rgb(108, 128, 156), OutdoorAmbient = rgb(148, 172, 206),
				ColorShift_Top = rgb(112, 140, 178), ColorShift_Bottom = rgb(68, 96, 146),
				EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 1,
			},
			Bloom = { Intensity = 0.48, Size = 38, Threshold = 0.98 },
			ColorCorrection = { Brightness = 0.03, Contrast = 0.115, Saturation = 0.08, TintColor = rgb(204, 236, 255) },
			SunRays = { Intensity = 0.09, Spread = 0.78 },
			DepthOfField = { FarIntensity = 0.1, NearIntensity = 0, FocusDistance = 75, InFocusRadius = 48 },
			Atmosphere = { Density = 0.4, Offset = 0.2, Color = rgb(202, 224, 248), Decay = rgb(146, 182, 234), Glare = 0.36, Haze = 1.9 },
			Clouds = { Cover = 0.66, Density = 0.7, Color = rgb(228, 242, 255) },
			Luma = {
				Bloom = { Intensity = 0.18, Size = 38, Threshold = 0.96 },
				ColorCorrection = { Brightness = 0.028, Contrast = 0.092, Saturation = 0.1, TintColor = rgb(204, 236, 255) },
				SunRays = { Intensity = 0, Spread = 0.32 },
				DepthOfField = { FarIntensity = 0, NearIntensity = 0, FocusDistance = 75, InFocusRadius = 48 },
			},
		},
		vintage = { -- 融合 LumaFX Film
			Name = "复古胶片", Desc = "暖棕褪色 · 怀旧纪实", Accent = rgb(218, 174, 118), Style = "Realistic", Vignette = 0.44,
			Lighting = {
				Brightness = 2.05, ExposureCompensation = 0.06, ShadowSoftness = 0.3,
				Ambient = rgb(100, 86, 72), OutdoorAmbient = rgb(140, 122, 98),
				ColorShift_Top = rgb(164, 132, 92), ColorShift_Bottom = rgb(60, 46, 30),
				EnvironmentDiffuseScale = 0.82, EnvironmentSpecularScale = 0.6,
			},
			Bloom = { Intensity = 0.44, Size = 30, Threshold = 1.08 },
			ColorCorrection = { Brightness = 0.025, Contrast = -0.07, Saturation = -0.3, TintColor = rgb(255, 235, 195) },
			SunRays = { Intensity = 0.09, Spread = 0.68 },
			DepthOfField = { FarIntensity = 0.16, NearIntensity = 0, FocusDistance = 58, InFocusRadius = 38 },
			Atmosphere = { Density = 0.32, Offset = 0.15, Color = rgb(222, 196, 162), Decay = rgb(150, 122, 92), Glare = 0.2, Haze = 1.75 },
			Clouds = { Cover = 0.45, Density = 0.6, Color = rgb(242, 224, 196) },
			Luma = {
				Bloom = { Intensity = 0.14, Size = 30, Threshold = 0.88 },
				ColorCorrection = { Brightness = 0.01, Contrast = -0.073, Saturation = -0.224, TintColor = rgb(255, 235, 195) },
				SunRays = { Intensity = 0.038, Spread = 0.32 },
				DepthOfField = { FarIntensity = 0, NearIntensity = 0, FocusDistance = 58, InFocusRadius = 38 },
			},
		},
		moonlight = {
			Name = "月夜静谧", Desc = "银蓝月色 · 夜间漫步", Accent = rgb(134, 146, 255), Style = "Realistic", Vignette = 0.34, ClockTime = 23.4,
			Lighting = {
				Brightness = 2.05, ExposureCompensation = 0.44, ShadowSoftness = 0.28,
				Ambient = rgb(44, 54, 86), OutdoorAmbient = rgb(66, 80, 126),
				ColorShift_Top = rgb(82, 102, 174), ColorShift_Bottom = rgb(16, 24, 48),
				EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 1,
			},
			Bloom = { Intensity = 0.66, Size = 40, Threshold = 0.9 },
			ColorCorrection = { Brightness = 0.02, Contrast = 0.15, Saturation = -0.16, TintColor = rgb(206, 218, 255) },
			SunRays = { Intensity = 0.06, Spread = 0.5 },
			DepthOfField = { FarIntensity = 0.15, NearIntensity = 0, FocusDistance = 58, InFocusRadius = 40 },
			Atmosphere = { Density = 0.38, Offset = 0.06, Color = rgb(82, 104, 166), Decay = rgb(30, 44, 94), Glare = 0.12, Haze = 1.5 },
			Clouds = { Cover = 0.46, Density = 0.62, Color = rgb(130, 148, 196) },
		},
		midnight = { -- 融合自 LumaFX Midnight
			Name = "暗夜迷雾", Desc = "Luma 低饱和蓝雾 · 悬疑氛围", Accent = rgb(118, 152, 224), Style = "Realistic", Vignette = 0.42, ClockTime = 22.2,
			Lighting = {
				Brightness = 1.45, ExposureCompensation = 0.05, ShadowSoftness = 0.34,
				Ambient = rgb(36, 46, 68), OutdoorAmbient = rgb(54, 68, 96),
				ColorShift_Top = rgb(72, 92, 134), ColorShift_Bottom = rgb(12, 18, 30),
				EnvironmentDiffuseScale = 0.78, EnvironmentSpecularScale = 0.9,
			},
			Bloom = { Intensity = 0.28, Size = 30, Threshold = 0.86 },
			ColorCorrection = { Brightness = 0, Contrast = 0.11, Saturation = -0.46, TintColor = rgb(204, 225, 255) },
			SunRays = { Intensity = 0, Spread = 0.4 },
			DepthOfField = { FarIntensity = 0.22, NearIntensity = 0.055, FocusDistance = 40, InFocusRadius = 28 },
			Atmosphere = { Density = 0.48, Offset = 0.04, Color = rgb(104, 124, 158), Decay = rgb(34, 48, 76), Glare = 0.06, Haze = 2.4 },
			Clouds = { Cover = 0.72, Density = 0.82, Color = rgb(102, 118, 148) },
			Luma = {
				Bloom = { Intensity = 0.22, Size = 30, Threshold = 0.83 },
				ColorCorrection = { Brightness = 0, Contrast = 0.098, Saturation = -0.48, TintColor = rgb(204, 225, 255) },
				SunRays = { Intensity = 0, Spread = 0.32 },
				DepthOfField = { FarIntensity = 0.22, NearIntensity = 0.055, FocusDistance = 40, InFocusRadius = 28 },
			},
		},
		horror = {
			Name = "恐怖阴森", Desc = "深雾冷暗 · 恐怖解谜", Accent = rgb(228, 66, 76), Style = "Realistic", Vignette = 0.58,
			Lighting = {
				Brightness = 1.15, ExposureCompensation = -0.32, ShadowSoftness = 0.34,
				Ambient = rgb(26, 32, 32), OutdoorAmbient = rgb(48, 58, 58),
				ColorShift_Top = rgb(60, 80, 70), ColorShift_Bottom = rgb(10, 20, 16),
				EnvironmentDiffuseScale = 0.6, EnvironmentSpecularScale = 0.85,
			},
			Bloom = { Intensity = 0.2, Size = 22, Threshold = 1.55 },
			ColorCorrection = { Brightness = -0.04, Contrast = 0.32, Saturation = -0.48, TintColor = rgb(208, 226, 216) },
			SunRays = { Intensity = 0, Spread = 0.5 },
			DepthOfField = { FarIntensity = 0.28, NearIntensity = 0, FocusDistance = 32, InFocusRadius = 24 },
			Atmosphere = { Density = 0.54, Offset = 0, Color = rgb(92, 106, 102), Decay = rgb(40, 50, 46), Glare = 0, Haze = 2.9 },
			Clouds = { Cover = 0.84, Density = 0.92, Color = rgb(86, 94, 92) },
		},
		dreamy = {
			Name = "梦幻仙境", Desc = "紫罗兰柔焦 · 跑酷幻想", Accent = rgb(202, 138, 255), Style = "Soft", Vignette = 0.14,
			Lighting = {
				Brightness = 2.6, ExposureCompensation = 0.2, ShadowSoftness = 0.68,
				Ambient = rgb(130, 102, 154), OutdoorAmbient = rgb(170, 142, 194),
				ColorShift_Top = rgb(172, 122, 174), ColorShift_Bottom = rgb(100, 82, 182),
				EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 0.8,
			},
			Bloom = { Intensity = 0.86, Size = 54, Threshold = 0.86 },
			ColorCorrection = { Brightness = 0.04, Contrast = 0, Saturation = 0.24, TintColor = rgb(254, 236, 252) },
			SunRays = { Intensity = 0.18, Spread = 1 },
			DepthOfField = { FarIntensity = 0.18, NearIntensity = 0, FocusDistance = 58, InFocusRadius = 38 },
			Atmosphere = { Density = 0.34, Offset = 0.25, Color = rgb(240, 204, 255), Decay = rgb(182, 144, 255), Glare = 0.58, Haze = 1.7 },
			Clouds = { Cover = 0.54, Density = 0.52, Color = rgb(248, 224, 255) },
		},
		wasteland = {
			Name = "末日废土", Desc = "沙尘暖褐 · 生存枪战", Accent = rgb(234, 142, 62), Style = "Realistic", Vignette = 0.38,
			Lighting = {
				Brightness = 2.3, ExposureCompensation = 0, ShadowSoftness = 0.2,
				Ambient = rgb(92, 72, 52), OutdoorAmbient = rgb(132, 102, 72),
				ColorShift_Top = rgb(172, 110, 60), ColorShift_Bottom = rgb(60, 40, 20),
				EnvironmentDiffuseScale = 0.82, EnvironmentSpecularScale = 0.62,
			},
			Bloom = { Intensity = 0.44, Size = 30, Threshold = 1.15 },
			ColorCorrection = { Brightness = 0, Contrast = 0.2, Saturation = -0.26, TintColor = rgb(255, 226, 186) },
			SunRays = { Intensity = 0.15, Spread = 0.8 },
			DepthOfField = { FarIntensity = 0.18, NearIntensity = 0, FocusDistance = 55, InFocusRadius = 38 },
			Atmosphere = { Density = 0.5, Offset = 0.1, Color = rgb(202, 152, 102), Decay = rgb(142, 92, 52), Glare = 0.4, Haze = 2.6 },
			Clouds = { Cover = 0.6, Density = 0.78, Color = rgb(214, 174, 134) },
		},
		noir = {
			Name = "黑白默片", Desc = "高反差黑白 · 艺术摄影", Accent = rgb(206, 208, 216), Style = "Realistic", Vignette = 0.54,
			Lighting = {
				Brightness = 2.35, ExposureCompensation = 0.02, ShadowSoftness = 0.1,
				Ambient = rgb(50, 50, 50), OutdoorAmbient = rgb(94, 94, 94),
				ColorShift_Top = rgb(92, 92, 92), ColorShift_Bottom = BLACK,
				EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 1,
			},
			Bloom = { Intensity = 0.44, Size = 30, Threshold = 1.1 },
			ColorCorrection = { Brightness = 0, Contrast = 0.42, Saturation = -1, TintColor = WHITE },
			SunRays = { Intensity = 0.1, Spread = 0.6 },
			DepthOfField = { FarIntensity = 0.2, NearIntensity = 0, FocusDistance = 48, InFocusRadius = 32 },
			Atmosphere = { Density = 0.34, Offset = 0.1, Color = rgb(182, 182, 182), Decay = rgb(92, 92, 92), Glare = 0, Haze = 1.4 },
			Clouds = { Cover = 0.55, Density = 0.75, Color = rgb(210, 210, 210) },
		},
		competitive = {
			Name = "竞技清晰", Desc = "零雾高对比 · FPS/PVP", Accent = rgb(74, 232, 158), Style = "Realistic", Vignette = 0,
			Lighting = {
				Brightness = 2.85, ExposureCompensation = 0.18, ShadowSoftness = 0.1,
				Ambient = rgb(122, 122, 126), OutdoorAmbient = rgb(152, 152, 156),
				ColorShift_Top = BLACK, ColorShift_Bottom = BLACK,
				EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 0.45,
			},
			Bloom = { Intensity = 0.08, Size = 16, Threshold = 2 },
			ColorCorrection = { Brightness = 0.03, Contrast = 0.11, Saturation = 0.18, TintColor = WHITE },
			SunRays = { Intensity = 0, Spread = 0.5 },
			DepthOfField = { FarIntensity = 0, NearIntensity = 0, FocusDistance = 100, InFocusRadius = 50 },
			Atmosphere = { Density = 0.08, Offset = 0, Color = rgb(200, 208, 218), Decay = rgb(108, 114, 128), Glare = 0, Haze = 0 },
			Clouds = { Cover = 0, Density = 0, Color = WHITE },
		},
		lite = {
			Name = "极致流畅", Desc = "低配稳帧 · 轻度美化", Accent = rgb(164, 226, 92), Style = "Soft", Performance = true, NoShadows = true, Vignette = 0,
			Lighting = {
				Brightness = 2.45, ExposureCompensation = 0.1, ShadowSoftness = 0.5,
				Ambient = rgb(112, 112, 120), OutdoorAmbient = rgb(142, 142, 150),
				ColorShift_Top = BLACK, ColorShift_Bottom = BLACK,
				EnvironmentDiffuseScale = 0.5, EnvironmentSpecularScale = 0.25,
			},
			Bloom = { Intensity = 0, Size = 24, Threshold = 2 },
			ColorCorrection = { Brightness = 0.02, Contrast = 0.09, Saturation = 0.12, TintColor = WHITE },
			SunRays = { Intensity = 0, Spread = 0.5 },
			DepthOfField = { FarIntensity = 0, NearIntensity = 0, FocusDistance = 100, InFocusRadius = 50 },
			Atmosphere = { Density = 0.18, Offset = 0.1, Color = rgb(200, 212, 226), Decay = rgb(108, 118, 134), Glare = 0, Haze = 0.4 },
			Clouds = { Cover = 0, Density = 0, Color = WHITE },
		},
	}

	PresetOrder = {
		"rtx", "natural", "cinematic", "golden", "morning", "sakura",
		"cyberpunk", "anime", "polar", "vintage", "moonlight", "midnight",
		"horror", "dreamy", "wasteland", "noir", "competitive", "lite",
	}
end

local CONST = {
	NEUTRAL = {
		Bloom           = { Intensity = 0, Size = 24, Threshold = 2 },
		ColorCorrection = { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = WHITE },
		SunRays         = { Intensity = 0, Spread = 1 },
		DepthOfField    = { FarIntensity = 0, NearIntensity = 0, FocusDistance = 100, InFocusRadius = 50 },
	},
	EFFECT_CLASS = {
		Bloom = "BloomEffect",
		ColorCorrection = "ColorCorrectionEffect",
		SunRays = "SunRaysEffect",
		DepthOfField = "DepthOfFieldEffect",
	},
	OVERRIDE_CLASS = { BloomEffect = true, SunRaysEffect = true, DepthOfFieldEffect = true },
	ATMOS_PROPS = { "Density", "Offset", "Color", "Decay", "Glare", "Haze" },
	CLOUD_PROPS = { "Cover", "Density", "Color" },
	LIGHT_PROPS = {
		"Ambient", "OutdoorAmbient", "Brightness", "ExposureCompensation", "ShadowSoftness",
		"ColorShift_Top", "ColorShift_Bottom", "EnvironmentDiffuseScale", "EnvironmentSpecularScale",
		"GlobalShadows", "ClockTime", "GeographicLatitude", "FogColor",
	},
}

------------------------------------------------------------------
-- 运行状态与数据容器
------------------------------------------------------------------
local staticPlacePreset = type(Config.PlacePresets) == "table" and Config.PlacePresets[game.PlaceId]
local initialPreset = (staticPlacePreset and Presets[staticPlacePreset]) and staticPlacePreset
	or (Presets[Config.DefaultPreset] and Config.DefaultPreset or "rtx")

local State = {
	Enabled        = false,
	Preset         = initialPreset,
	OverlayOnly    = Config.OverlayOnly == true, -- Luma 纯净滤镜模式
	Intensity      = Config.Intensity,
	Exposure       = 0,
	Contrast       = 0,
	Saturation     = 0,
	Temperature    = 0,
	BloomMul       = 1,
	ClockOverride  = -0.5,
	SunAngle       = -1,
	FOVOffset      = 0,
	DepthOfField   = Config.DepthOfField ~= false,
	AutoFocus      = Config.AutoFocusDOF ~= false,
	Clouds         = Config.VolumetricClouds ~= false,
	SunRays        = Config.SunRays ~= false,
	Shadows        = Config.Shadows ~= false,
	Vignette       = Config.Vignette ~= false,
	Letterbox      = Config.Letterbox == true,
	Lock           = Config.LockLighting == true,
	KeepTime       = Config.KeepGameTime == true,
	PhotoMode      = false,
}

local Runtime = {
	Alive           = true,
	Comparing       = false,
	LoadedFromMap   = false,
	Original        = {},
	Modified        = {},
	HiddenOriginal  = {},
	OriginalFOV     = nil,
	Effects         = {},
	EffectToken     = {},
	Overridden      = {},
	Atmos           = { Mode = "none" },
	Clouds          = { Mode = "none" },
	ActiveTweens    = {},
	Connections     = {},
	CamViewportConn = nil,
	LastTargets     = nil,
	LastStyleKey    = nil,
	CleanupToken    = nil,
	TransitionUntil = 0,
	CustomSlots     = ENV.__AetherFXSlots or {},
	PlaceBindings   = ENV.__AetherFXPlaces or {},
}

local function bind(conn)
	table.insert(Runtime.Connections, conn)
	return conn
end

------------------------------------------------------------------
-- 本地持久化（支持全局记忆 + 3 自定义槽 + 按 PlaceId 自动绑定）
------------------------------------------------------------------
local Storage = {}
Storage.HasFS = type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"

local SAVE_KEYS = {
	"Preset", "OverlayOnly", "Intensity", "Exposure", "Contrast", "Saturation", "Temperature",
	"BloomMul", "ClockOverride", "SunAngle", "FOVOffset",
	"DepthOfField", "AutoFocus", "Clouds", "SunRays", "Shadows",
	"Vignette", "Letterbox", "Lock", "KeepTime",
}

function Storage.PackState()
	local out = {}
	for _, k in ipairs(SAVE_KEYS) do out[k] = State[k] end
	return out
end

function Storage.ApplyPacked(data)
	if type(data) ~= "table" then return end
	for _, k in ipairs(SAVE_KEYS) do
		if data[k] ~= nil then
			if k == "Preset" then
				if Presets[data[k]] then State.Preset = data[k] end
			elseif type(State[k]) == type(data[k]) then
				State[k] = data[k]
			end
		end
	end
end

function Storage.SaveAll()
	ENV.__AetherFXSlots  = Runtime.CustomSlots
	ENV.__AetherFXPlaces = Runtime.PlaceBindings
	if not Storage.HasFS then return false end
	local payload = {
		Version       = VERSION,
		LastState     = Storage.PackState(),
		Slots         = Runtime.CustomSlots,
		PlaceBindings = Runtime.PlaceBindings,
	}
	return pcall(function()
		writefile(SAVE_FILE, Services.Http:JSONEncode(payload))
	end)
end

function Storage.LoadAll()
	if Storage.HasFS then
		local ok, raw = pcall(function() return isfile(SAVE_FILE) and readfile(SAVE_FILE) or nil end)
		if ok and type(raw) == "string" and #raw > 0 then
			local ok2, data = pcall(function() return Services.Http:JSONDecode(raw) end)
			if ok2 and type(data) == "table" then
				if type(data.Slots) == "table" then
					Runtime.CustomSlots = data.Slots
					ENV.__AetherFXSlots = data.Slots
				end
				if type(data.PlaceBindings) == "table" then
					Runtime.PlaceBindings = data.PlaceBindings
					ENV.__AetherFXPlaces = data.PlaceBindings
				end
				if Config.AutoLoadSaved then
					if type(Runtime.PlaceBindings[PLACE_KEY]) == "table" then
						Storage.ApplyPacked(Runtime.PlaceBindings[PLACE_KEY])
						Runtime.LoadedFromMap = true
						return true
					elseif type(data.LastState) == "table" and not staticPlacePreset then
						Storage.ApplyPacked(data.LastState)
					end
				end
			end
		end
	elseif Config.AutoLoadSaved and type(Runtime.PlaceBindings[PLACE_KEY]) == "table" then
		Storage.ApplyPacked(Runtime.PlaceBindings[PLACE_KEY])
		Runtime.LoadedFromMap = true
	end
	return false
end

Storage.LoadAll()

------------------------------------------------------------------
-- 双模式渲染引擎（全能光影引擎 + Luma 纯净滤镜引擎）
------------------------------------------------------------------
local Engine = {}
local UI = {}

do
	local Lighting = Services.Lighting
	local TweenService = Services.Tween

	local function playTween(inst, info, props)
		local ok, tw = pcall(function() return TweenService:Create(inst, info, props) end)
		if not ok or not tw then return false end
		Runtime.ActiveTweens[tw] = true
		tw.Completed:Connect(function() Runtime.ActiveTweens[tw] = nil end)
		tw:Play()
		return true
	end

	local function cancelTweens()
		for tw in pairs(Runtime.ActiveTweens) do pcall(function() tw:Cancel() end) end
		Runtime.ActiveTweens = {}
	end

	local function tweenProps(inst, props, duration)
		if not inst then return end
		local tweenable, count = {}, 0
		for prop, val in pairs(props) do
			local kind = typeof(val)
			if duration > 0 and (kind == "number" or kind == "Color3") then
				tweenable[prop] = val
				count = count + 1
			else
				Util.trySet(inst, prop, val)
			end
		end
		if count > 0 then
			local info = TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			if not playTween(inst, info, tweenable) then
				for prop, val in pairs(tweenable) do Util.trySet(inst, prop, val) end
			end
		end
	end

	local function tweenClock(target, duration)
		local cur = Util.tryGet(Lighting, "ClockTime") or target
		if duration > 0 and math.abs(cur - target) <= 12 then
			tweenProps(Lighting, { ClockTime = target }, duration)
		else
			Util.trySet(Lighting, "ClockTime", target)
		end
	end

	-- 底层暗角 + 电影黑边
	local OverlayGui = Instance.new("ScreenGui")
	OverlayGui.Name = "AetherOverlay"
	OverlayGui.IgnoreGuiInset = true
	OverlayGui.ResetOnSpawn = false
	OverlayGui.DisplayOrder = -1000
	OverlayGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	pcall(function() OverlayGui.ScreenInsets = Enum.ScreenInsets.None end)
	Engine.OverlayGui = OverlayGui

	local VignetteEdges = {}
	local function makeEdge(size, pos, rot)
		local f = Instance.new("Frame")
		f.BorderSizePixel, f.BackgroundColor3, f.BackgroundTransparency = 0, BLACK, 1
		f.Size, f.Position = size, pos
		pcall(function() f.Interactable = false end)
		local g = Instance.new("UIGradient")
		g.Rotation = rot
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.45, 0.7),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Parent, f.Parent = f, OverlayGui
		table.insert(VignetteEdges, f)
	end
	makeEdge(UDim2.new(1, 0, 0.30, 0), UDim2.new(0, 0, 0, 0), 90)
	makeEdge(UDim2.new(1, 0, 0.30, 0), UDim2.new(0, 0, 0.70, 0), -90)
	makeEdge(UDim2.new(0.24, 0, 1, 0), UDim2.new(0, 0, 0, 0), 0)
	makeEdge(UDim2.new(0.24, 0, 1, 0), UDim2.new(0.76, 0, 0, 0), 180)

	local function makeBar(ay)
		local b = Instance.new("Frame")
		b.BorderSizePixel, b.BackgroundColor3 = 0, BLACK
		b.AnchorPoint, b.Position, b.Size = Vector2.new(0, ay), UDim2.new(0, 0, ay, 0), UDim2.new(1, 0, 0, 0)
		pcall(function() b.Interactable = false end)
		b.Parent = OverlayGui
		return b
	end
	local BarTop, BarBottom = makeBar(0), makeBar(1)
	pcall(function()
		OverlayGui.Parent = LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 10)
	end)

	local lastVig, lastBar = -1, -1
	function Engine.UpdateOverlays(duration, forceZero)
		local preset = (not forceZero) and State.Enabled and Presets[State.Preset]
		local vig = (preset and State.Vignette) and ((preset.Vignette or 0) * State.Intensity) or 0
		local bar = (not forceZero and State.Enabled and State.Letterbox) and 0.105 or 0
		if math.abs(vig - lastVig) < 1e-3 and math.abs(bar - lastBar) < 1e-3 then return end
		lastVig, lastBar = vig, bar
		if duration <= 0 then
			for _, e in ipairs(VignetteEdges) do e.BackgroundTransparency = 1 - vig end
			BarTop.Size, BarBottom.Size = UDim2.new(1, 0, bar, 0), UDim2.new(1, 0, bar, 0)
		else
			local info = TweenInfo.new(math.max(duration, 0.2), Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
			for _, e in ipairs(VignetteEdges) do
				TweenService:Create(e, info, { BackgroundTransparency = 1 - vig }):Play()
			end
			TweenService:Create(BarTop, info, { Size = UDim2.new(1, 0, bar, 0) }):Play()
			TweenService:Create(BarBottom, info, { Size = UDim2.new(1, 0, bar, 0) }):Play()
		end
	end

	-- 清理旧版 LumaFX / AetherFX 残留的托管特效
	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA("PostEffect") and (child:GetAttribute("AetherShader") == true or child:GetAttribute("LumaFXManaged") == true) then
			pcall(function() child:Destroy() end)
		end
	end

	function Engine.Snapshot()
		Runtime.Original = {}
		for _, prop in ipairs(CONST.LIGHT_PROPS) do
			local val = Util.tryGet(Lighting, prop)
			if val ~= nil then Runtime.Original[prop] = val end
		end
		local cam = workspace.CurrentCamera
		if cam and not Runtime.Modified.FOV then Runtime.OriginalFOV = cam.FieldOfView end
	end

	function Engine.SetupAtmosphere()
		local existing = Lighting:FindFirstChildOfClass("Atmosphere")
		if existing then
			local orig = {}
			for _, p in ipairs(CONST.ATMOS_PROPS) do orig[p] = existing[p] end
			Runtime.Atmos = { Mode = "atmos", Instance = existing, Created = false, Original = orig }
		elseif (tonumber(Lighting.FogEnd) or 100000) < 5000 then
			Runtime.Atmos = { Mode = "fog" }
		else
			local atm = Instance.new("Atmosphere")
			atm.Name = "AetherAtmosphere"
			atm.Density, atm.Offset, atm.Glare, atm.Haze = 0, 0, 0, 0
			atm:SetAttribute("AetherShader", true)
			atm.Parent = Lighting
			Runtime.Atmos = {
				Mode = "atmos", Instance = atm, Created = true,
				Original = { Density = 0, Offset = 0, Color = Util.rgb(199, 199, 199), Decay = Util.rgb(106, 112, 125), Glare = 0, Haze = 0 },
			}
		end
	end

	function Engine.SetupClouds()
		local okT, terrain = pcall(function() return workspace.Terrain end)
		if not okT or not terrain then Runtime.Clouds = { Mode = "none" }; return end
		local existing = terrain:FindFirstChildOfClass("Clouds")
		if existing then
			local orig = { Enabled = existing.Enabled }
			for _, p in ipairs(CONST.CLOUD_PROPS) do orig[p] = existing[p] end
			Runtime.Clouds = { Mode = "clouds", Instance = existing, Created = false, Original = orig }
		else
			local okC, clouds = pcall(Instance.new, "Clouds")
			if okC and clouds then
				clouds.Name = "AetherClouds"
				clouds.Cover, clouds.Density, clouds.Color, clouds.Enabled = 0, 0, WHITE, false
				clouds:SetAttribute("AetherShader", true)
				clouds.Parent = terrain
				Runtime.Clouds = {
					Mode = "clouds", Instance = clouds, Created = true,
					Original = { Enabled = false, Cover = 0, Density = 0, Color = WHITE },
				}
			else
				Runtime.Clouds = { Mode = "none" }
			end
		end
	end

	local function isOurs(inst)
		return inst:GetAttribute("AetherShader") == true or inst:GetAttribute("LumaFXManaged") == true
	end

	function Engine.EnsureEffects()
		local recreated = false
		for key, className in pairs(CONST.EFFECT_CLASS) do
			local inst = Runtime.Effects[key]
			if not inst or inst.Parent ~= Lighting then
				local reparented = inst and pcall(function() inst.Parent = Lighting end)
				if not reparented then
					local ok, fresh = pcall(Instance.new, className)
					if ok and fresh then
						fresh.Name, fresh.Enabled = "Aether" .. key, false
						for p, v in pairs(CONST.NEUTRAL[key]) do Util.trySet(fresh, p, v) end
						fresh:SetAttribute("AetherShader", true)
						fresh:SetAttribute("LumaFXManaged", true)
						Runtime.Effects[key] = fresh
						fresh.Parent = Lighting
					end
				end
				recreated = true
			end
		end
		return recreated
	end

	function Engine.OverrideGameEffect(inst)
		if not (State.Enabled and Config.OverrideGameEffects) or State.OverlayOnly or Runtime.Comparing then return end
		if not CONST.OVERRIDE_CLASS[inst.ClassName] or isOurs(inst) then return end
		if Runtime.Overridden[inst] == nil then Runtime.Overridden[inst] = inst.Enabled end
		if inst.Enabled then pcall(function() inst.Enabled = false end) end
	end

	function Engine.ScanGameEffects()
		if not Config.OverrideGameEffects or State.OverlayOnly then return end
		for _, c in ipairs(Lighting:GetChildren()) do Engine.OverrideGameEffect(c) end
		local cam = workspace.CurrentCamera
		if cam then
			for _, c in ipairs(cam:GetChildren()) do Engine.OverrideGameEffect(c) end
		end
	end

	function Engine.RestoreGameEffects(keepMap)
		for inst, wasEnabled in pairs(Runtime.Overridden) do
			pcall(function() if inst.Parent then inst.Enabled = wasEnabled end end)
		end
		if not keepMap then Runtime.Overridden = {} end
	end

	local function setEffectActive(key, inst, active, duration)
		Runtime.EffectToken[key] = (Runtime.EffectToken[key] or 0) + 1
		if active then inst.Enabled = true; return end
		if duration <= 0 then inst.Enabled = false; return end
		local token = Runtime.EffectToken[key]
		task.delay(duration + 0.05, function()
			if Runtime.EffectToken[key] == token and inst.Parent then inst.Enabled = false end
		end)
	end

	local function rememberHidden(prop)
		if Runtime.HiddenOriginal[prop] == nil then
			Runtime.HiddenOriginal[prop] = { value = Util.tryGet(Lighting, prop) }
		end
	end

	function Engine.ApplyLightingStyle(preset)
		if not Config.RealisticLighting or State.OverlayOnly then return end
		local styleName = preset.Style or "Realistic"
		local styled = false
		local okE, style = pcall(function() return Enum.LightingStyle[styleName] end)
		if okE and style then
			rememberHidden("LightingStyle")
			rememberHidden("PrioritizeLightingQuality")
			styled = Util.trySet(Lighting, "LightingStyle", style)
			Util.trySet(Lighting, "PrioritizeLightingQuality", not preset.Performance)
		end
		if not styled and type(sethiddenproperty) == "function" then
			local techName = (styleName == "Soft") and "ShadowMap" or "Future"
			local okT, tech = pcall(function() return Enum.Technology[techName] end)
			if okT and tech then
				rememberHidden("Technology")
				pcall(sethiddenproperty, Lighting, "Technology", tech)
			end
		end
	end

	function Engine.RestoreLightingStyle()
		for prop, rec in pairs(Runtime.HiddenOriginal) do
			if rec.value ~= nil then Util.trySet(Lighting, prop, rec.value) end
		end
		Runtime.HiddenOriginal = {}
		Runtime.LastStyleKey = nil
	end

	-- 切入 Luma 纯净滤镜模式时，温和还原所有地图级光照，仅留后期特效
	function Engine.RevertWorldLighting(duration)
		local restore = {}
		for prop in pairs(Runtime.Modified) do
			if prop ~= "ClockTime" and prop ~= "FOV" and Runtime.Original[prop] ~= nil then
				restore[prop] = Runtime.Original[prop]
			end
		end
		tweenProps(Lighting, restore, duration)
		if Runtime.Modified.ClockTime and Runtime.Original.ClockTime then
			tweenClock(Runtime.Original.ClockTime, duration)
		end
		if Runtime.Atmos.Instance and Runtime.Atmos.Original then
			tweenProps(Runtime.Atmos.Instance, Runtime.Atmos.Original, duration)
			if Runtime.Atmos.Created then
				local inst = Runtime.Atmos.Instance
				task.delay(duration + 0.08, function()
					if State.OverlayOnly and inst.Parent then pcall(function() inst:Destroy() end) end
				end)
			end
		end
		Runtime.Atmos = { Mode = "none" }
		if Runtime.Clouds.Instance and Runtime.Clouds.Original then
			tweenProps(Runtime.Clouds.Instance, {
				Cover = Runtime.Clouds.Original.Cover,
				Density = Runtime.Clouds.Original.Density,
				Color = Runtime.Clouds.Original.Color,
			}, duration)
			if Runtime.Clouds.Created then
				local inst = Runtime.Clouds.Instance
				task.delay(duration + 0.08, function()
					if State.OverlayOnly and inst.Parent then pcall(function() inst:Destroy() end) end
				end)
			else
				Runtime.Clouds.Instance.Enabled = Runtime.Clouds.Original.Enabled
			end
		end
		Runtime.Clouds = { Mode = "none" }
		Engine.RestoreGameEffects(false)
		Engine.RestoreLightingStyle()
		local keepFOV = Runtime.Modified.FOV
		Runtime.Modified = keepFOV and { FOV = true } or {}
	end

	function Engine.ComputeTargets()
		local preset = Presets[State.Preset]
		local k = State.Intensity
		local T = { Lighting = {}, Effects = {}, Atmosphere = nil, Clouds = nil, ClockTime = nil }

		-- 后期特效计算（在 Luma 模式下优先使用专属 Luma 非破坏配方）
		local effectSource = (State.OverlayOnly and preset.Luma) or preset
		for key, neutral in pairs(CONST.NEUTRAL) do
			local src = effectSource[key] or preset[key] or {}
			local out = {}
			for prop, nv in pairs(neutral) do
				local pv = (src[prop] ~= nil) and src[prop] or nv
				out[prop] = Util.lerp(nv, pv, k)
			end
			T.Effects[key] = out
		end

		-- Luma 纯净模式若没有独立配方，适当收敛泛光避免与原图叠加过曝
		if State.OverlayOnly and not preset.Luma then
			T.Effects.Bloom.Intensity = T.Effects.Bloom.Intensity * 0.55
		end

		local bloom, cc = T.Effects.Bloom, T.Effects.ColorCorrection
		local rays, dof = T.Effects.SunRays, T.Effects.DepthOfField
		bloom.Intensity = bloom.Intensity * State.BloomMul
		cc.Contrast     = math.clamp(cc.Contrast + State.Contrast, -1, 1)
		cc.Saturation   = math.clamp(cc.Saturation + State.Saturation, -1, 1)
		cc.TintColor    = Util.mulColor(cc.TintColor, Util.tempTint(State.Temperature))
		if State.OverlayOnly then
			-- 纯净模式下把“曝光”滑块平滑映射到亮度微调
			cc.Brightness = math.clamp(cc.Brightness + State.Exposure * 0.14, -0.5, 0.5)
		end
		if not State.SunRays then rays.Intensity = 0 end
		if not State.DepthOfField then dof.FarIntensity, dof.NearIntensity = 0, 0 end

		if State.OverlayOnly then
			return T
		end

		-- 全能光影模式：叠加完整世界光照、时间、大气与体积云
		for prop, val in pairs(preset.Lighting) do
			local base = Runtime.Original[prop]
			if base ~= nil then T.Lighting[prop] = Util.lerp(base, val, k) end
		end
		local exp = (T.Lighting.ExposureCompensation or Runtime.Original.ExposureCompensation or 0) + State.Exposure
		T.Lighting.ExposureCompensation = math.clamp(exp, -3, 3)
		T.Lighting.GlobalShadows = State.Shadows and not preset.NoShadows

		if State.SunAngle >= 0 then T.Lighting.GeographicLatitude = State.SunAngle end
		if State.ClockOverride >= 0 then
			T.ClockTime = State.ClockOverride
		elseif preset.ClockTime and not State.KeepTime and k >= 0.35 then
			T.ClockTime = preset.ClockTime
		end

		if preset.Atmosphere then
			if Runtime.Atmos.Mode == "atmos" and Runtime.Atmos.Original then
				local atm = {}
				for _, p in ipairs(CONST.ATMOS_PROPS) do
					local b, pv = Runtime.Atmos.Original[p], preset.Atmosphere[p]
					if b ~= nil and pv ~= nil then atm[p] = Util.lerp(b, pv, k) end
				end
				T.Atmosphere = atm
			elseif Runtime.Atmos.Mode == "fog" and Runtime.Original.FogColor then
				T.Lighting.FogColor = Runtime.Original.FogColor:Lerp(preset.Atmosphere.Color, 0.55 * k)
			end
		end

		if Runtime.Clouds.Mode == "clouds" and Runtime.Clouds.Original then
			if State.Clouds and preset.Clouds and not preset.Performance then
				local cl = {}
				for _, p in ipairs(CONST.CLOUD_PROPS) do
					local b, pv = Runtime.Clouds.Original[p], preset.Clouds[p]
					if b ~= nil and pv ~= nil then cl[p] = Util.lerp(b, pv, k) end
				end
				T.Clouds = cl
			else
				T.Clouds = {
					Cover = Runtime.Clouds.Original.Cover,
					Density = Runtime.Clouds.Original.Density,
					Color = Runtime.Clouds.Original.Color,
				}
			end
		end

		return T
	end

	function Engine.ApplyFOV()
		local cam = workspace.CurrentCamera
		if not cam then return end
		if Runtime.OriginalFOV == nil then Runtime.OriginalFOV = cam.FieldOfView end
		if not State.Enabled or Runtime.Comparing or math.abs(State.FOVOffset) < 0.01 then
			if Runtime.Modified.FOV then
				cam.FieldOfView = Runtime.OriginalFOV
				Runtime.Modified.FOV = nil
			end
		else
			Runtime.Modified.FOV = true
			cam.FieldOfView = math.clamp(Runtime.OriginalFOV + State.FOVOffset, 40, 110)
		end
	end

	function Engine.Apply(duration)
		local preset = Presets[State.Preset]
		if not State.Enabled or not preset or Runtime.Comparing then return end
		duration = duration or 0
		local T = Engine.ComputeTargets()
		Runtime.LastTargets = T
		Runtime.TransitionUntil = os.clock() + duration + 0.2
		Engine.EnsureEffects()

		if not State.OverlayOnly then
			for prop in pairs(T.Lighting) do Runtime.Modified[prop] = true end
			tweenProps(Lighting, T.Lighting, duration)

			if T.ClockTime then
				Runtime.Modified.ClockTime = true
				tweenClock(T.ClockTime, duration)
			elseif Runtime.Modified.ClockTime then
				Runtime.Modified.ClockTime = nil
				if Runtime.Original.ClockTime then tweenClock(Runtime.Original.ClockTime, duration) end
			end

			if T.Atmosphere and Runtime.Atmos.Instance then
				tweenProps(Runtime.Atmos.Instance, T.Atmosphere, duration)
			end

			if T.Clouds and Runtime.Clouds.Instance then
				local cl = Runtime.Clouds.Instance
				local want = State.Clouds and (T.Clouds.Cover or 0) > 0.01 and (T.Clouds.Density or 0) > 0.01
				if want then
					cl.Enabled = true
					tweenProps(cl, T.Clouds, duration)
				else
					tweenProps(cl, T.Clouds, duration)
					if Runtime.Clouds.Created then
						if duration <= 0 then cl.Enabled = false
						else
							task.delay(duration + 0.05, function()
								if cl.Parent and (not State.Enabled or not State.Clouds or State.OverlayOnly) then
									cl.Enabled = false
								end
							end)
						end
					else
						cl.Enabled = Runtime.Clouds.Original.Enabled
					end
				end
			end

			local styleKey = (preset.Style or "Realistic") .. (preset.Performance and "-perf" or "")
			if styleKey ~= Runtime.LastStyleKey then
				Runtime.LastStyleKey = styleKey
				Engine.ApplyLightingStyle(preset)
			end
		end

		for key, inst in pairs(Runtime.Effects) do
			local props = T.Effects[key]
			local active = true
			if key == "Bloom" or key == "SunRays" then
				active = props.Intensity > 0.001
			elseif key == "DepthOfField" then
				active = props.FarIntensity > 0.001 or props.NearIntensity > 0.001
			end
			setEffectActive(key, inst, active, duration)
			if key == "DepthOfField" and State.AutoFocus then
				tweenProps(inst, { FarIntensity = props.FarIntensity, NearIntensity = props.NearIntensity }, duration)
			else
				tweenProps(inst, props, duration)
			end
		end

		Engine.ApplyFOV()
		Engine.UpdateOverlays(duration, false)
	end

	function Engine.SetOverlayMode(isOverlay, duration)
		State.OverlayOnly = isOverlay
		if not State.Enabled then return end
		if isOverlay then
			Engine.RevertWorldLighting(duration or 0.35)
			Engine.Apply(duration or 0.35)
		else
			if next(Runtime.Original) == nil then Engine.Snapshot() end
			if Runtime.Atmos.Mode == "none" then Engine.SetupAtmosphere() end
			if Runtime.Clouds.Mode == "none" then Engine.SetupClouds() end
			Engine.ScanGameEffects()
			Engine.Apply(duration or 0.45)
		end
	end

	function Engine.Enable(id, duration)
		if not Presets[id] then id = PresetOrder[1] end
		Runtime.CleanupToken = nil
		if not State.Enabled then
			if next(Runtime.Original) == nil then Engine.Snapshot() end
			if not State.OverlayOnly then
				if Runtime.Atmos.Mode == "none" then Engine.SetupAtmosphere() end
				if Runtime.Clouds.Mode == "none" then Engine.SetupClouds() end
			end
			State.Enabled = true
			Engine.ScanGameEffects()
		end
		State.Preset = id
		Engine.Apply(duration)
	end

	function Engine.Disable(duration)
		if not State.Enabled then return end
		State.Enabled, Runtime.Comparing = false, false
		duration = duration or 0
		Runtime.LastTargets = nil
		Runtime.TransitionUntil = os.clock() + duration + 0.2

		local restore = {}
		for prop in pairs(Runtime.Modified) do
			if prop ~= "ClockTime" and prop ~= "FOV" and Runtime.Original[prop] ~= nil then
				restore[prop] = Runtime.Original[prop]
			end
		end
		tweenProps(Lighting, restore, duration)
		if Runtime.Modified.ClockTime and Runtime.Original.ClockTime then
			tweenClock(Runtime.Original.ClockTime, duration)
		end
		Engine.ApplyFOV()

		for key, inst in pairs(Runtime.Effects) do
			tweenProps(inst, CONST.NEUTRAL[key], duration)
			setEffectActive(key, inst, false, duration)
		end
		if Runtime.Atmos.Instance and Runtime.Atmos.Original then
			tweenProps(Runtime.Atmos.Instance, Runtime.Atmos.Original, duration)
		end
		if Runtime.Clouds.Instance and Runtime.Clouds.Original then
			tweenProps(Runtime.Clouds.Instance, {
				Cover = Runtime.Clouds.Original.Cover,
				Density = Runtime.Clouds.Original.Density,
				Color = Runtime.Clouds.Original.Color,
			}, duration)
			if not Runtime.Clouds.Created then
				Runtime.Clouds.Instance.Enabled = Runtime.Clouds.Original.Enabled
			end
		end
		Engine.RestoreLightingStyle()
		Engine.UpdateOverlays(duration, true)

		local token = {}
		Runtime.CleanupToken = token
		task.delay(duration + 0.1, function()
			if Runtime.CleanupToken ~= token or State.Enabled then return end
			Runtime.CleanupToken = nil
			for _, inst in pairs(Runtime.Effects) do pcall(function() inst:Destroy() end) end
			Runtime.Effects = {}
			if Runtime.Atmos.Created and Runtime.Atmos.Instance then
				pcall(function() Runtime.Atmos.Instance:Destroy() end)
			end
			Runtime.Atmos = { Mode = "none" }
			if Runtime.Clouds.Created and Runtime.Clouds.Instance then
				pcall(function() Runtime.Clouds.Instance:Destroy() end)
			end
			Runtime.Clouds = { Mode = "none" }
			Engine.RestoreGameEffects(false)
			Runtime.Modified = {}
		end)
	end

	function Engine.SetCompare(active)
		if not State.Enabled or Runtime.Comparing == active then return end
		Runtime.Comparing = active
		cancelTweens()
		if active then
			for prop in pairs(Runtime.Modified) do
				if prop ~= "FOV" and Runtime.Original[prop] ~= nil then
					Util.trySet(Lighting, prop, Runtime.Original[prop])
				end
			end
			for _, inst in pairs(Runtime.Effects) do if inst.Parent then inst.Enabled = false end end
			if Runtime.Atmos.Instance and Runtime.Atmos.Original then
				for p, v in pairs(Runtime.Atmos.Original) do Util.trySet(Runtime.Atmos.Instance, p, v) end
			end
			if Runtime.Clouds.Instance and Runtime.Clouds.Original then
				for _, p in ipairs(CONST.CLOUD_PROPS) do Util.trySet(Runtime.Clouds.Instance, p, Runtime.Clouds.Original[p]) end
				Runtime.Clouds.Instance.Enabled = Runtime.Clouds.Original.Enabled
			end
			Engine.RestoreGameEffects(true)
			Engine.ApplyFOV()
			Engine.UpdateOverlays(0, true)
		else
			Engine.ScanGameEffects()
			Engine.Apply(0)
		end
		if UI.CompareBadge then UI.CompareBadge.Visible = active end
	end

	function Engine.RestoreNow()
		Runtime.CleanupToken, Runtime.Comparing = nil, false
		cancelTweens()
		for prop in pairs(Runtime.Modified) do
			if prop ~= "FOV" and Runtime.Original[prop] ~= nil then
				Util.trySet(Lighting, prop, Runtime.Original[prop])
			end
		end
		State.Enabled, Runtime.LastTargets = false, nil
		Engine.ApplyFOV()
		for _, inst in pairs(Runtime.Effects) do pcall(function() inst:Destroy() end) end
		Runtime.Effects = {}
		if Runtime.Atmos.Instance then
			if Runtime.Atmos.Created then pcall(function() Runtime.Atmos.Instance:Destroy() end)
			elseif Runtime.Atmos.Original then
				for p, v in pairs(Runtime.Atmos.Original) do Util.trySet(Runtime.Atmos.Instance, p, v) end
			end
		end
		Runtime.Atmos = { Mode = "none" }
		if Runtime.Clouds.Instance then
			if Runtime.Clouds.Created then pcall(function() Runtime.Clouds.Instance:Destroy() end)
			elseif Runtime.Clouds.Original then
				for _, p in ipairs(CONST.CLOUD_PROPS) do Util.trySet(Runtime.Clouds.Instance, p, Runtime.Clouds.Original[p]) end
				Runtime.Clouds.Instance.Enabled = Runtime.Clouds.Original.Enabled
			end
		end
		Runtime.Clouds = { Mode = "none" }
		Engine.RestoreGameEffects(false)
		Engine.RestoreLightingStyle()
		Runtime.Modified = {}
	end
end

------------------------------------------------------------------
-- UI 构建（主面板 + 迷你极速胶囊条 + 悬浮球）
------------------------------------------------------------------
local Destroy
do
	local rgb = Util.rgb
	local Theme = {
		Bg            = rgb(13, 15, 23),
		Panel         = rgb(21, 24, 36),
		Item          = rgb(28, 32, 47),
		ItemHi        = rgb(38, 44, 64),
		Stroke        = rgb(54, 60, 84),
		Text          = rgb(240, 243, 252),
		Sub           = rgb(146, 154, 182),
		DefaultAccent = rgb(78, 178, 255),
		Accent        = rgb(78, 178, 255),
	}

	local function new(cls, props, children)
		local inst = Instance.new(cls)
		local parent = nil
		for k, v in pairs(props or {}) do
			if k == "Parent" then parent = v else inst[k] = v end
		end
		for _, c in ipairs(children or {}) do c.Parent = inst end
		if parent then inst.Parent = parent end
		return inst
	end
	local function corner(r) return new("UICorner", { CornerRadius = UDim.new(0, r) }) end
	local function stroke(col, thick, trans)
		return new("UIStroke", {
			Color = col, Thickness = thick or 1, Transparency = trans or 0,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		})
	end
	local function uiTween(inst, dur, props, style)
		local tw = Services.Tween:Create(inst, TweenInfo.new(dur, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
		tw:Play()
		return tw
	end

	local AccentHooks = {}
	local function onAccent(fn) table.insert(AccentHooks, fn); fn(Theme.Accent, true) end
	local function accentProp(inst, prop)
		onAccent(function(col, instant)
			if instant then inst[prop] = col else uiTween(inst, 0.28, { [prop] = col }) end
		end)
		return inst
	end
	local function setAccent(col)
		Theme.Accent = col
		for _, fn in ipairs(AccentHooks) do pcall(fn, col, false) end
	end

	local function getGuiParent()
		if type(gethui) == "function" then
			local ok, c = pcall(gethui)
			if ok and typeof(c) == "Instance" then return c end
		end
		local ok, cg = pcall(function()
			local c = game:GetService("CoreGui")
			local p = Instance.new("Folder"); p.Parent = c; p:Destroy()
			return c
		end)
		if ok and cg then return cg end
		return LocalPlayer:WaitForChild("PlayerGui")
	end

	local Gui = new("ScreenGui", {
		Name = "AetherFX_UltimateUI",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 65,
	})
	pcall(function() if syn and syn.protect_gui then syn.protect_gui(Gui) end end)
	Gui.Parent = getGuiParent()
	UI.Gui = Gui

	local function getViewport()
		local cam = workspace.CurrentCamera
		return cam and cam.ViewportSize or Vector2.new(1280, 720)
	end

	local function clampToScreen(frame, topPad)
		local vp = getViewport()
		local sz = frame.AbsoluteSize
		local minY = topPad or 52
		local maxX = math.max(8, vp.X - sz.X - 8)
		local maxY = math.max(minY, vp.Y - sz.Y - 8)
		local pos = frame.Position
		frame.Position = UDim2.fromOffset(math.clamp(pos.X.Offset, 8, maxX), math.clamp(pos.Y.Offset, minY, maxY))
	end

	local function makeDraggable(handle, target, onTap)
		local dragInput, moved, dragStart, startPos = nil, false, nil, nil
		handle.InputBegan:Connect(function(input)
			local t = input.UserInputType
			if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
				dragInput, moved, dragStart, startPos = input, false, input.Position, target.Position
			end
		end)
		bind(Services.Input.InputChanged:Connect(function(input)
			if not dragInput then return end
			if input == dragInput or (dragInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then
				local delta = input.Position - dragStart
				if delta.Magnitude > 6 then moved = true end
				if moved or not onTap then
					target.Position = UDim2.fromOffset(startPos.X.Offset + delta.X, startPos.Y.Offset + delta.Y)
					clampToScreen(target, 54)
				end
			end
		end))
		bind(Services.Input.InputEnded:Connect(function(input)
			if dragInput and input == dragInput then
				dragInput = nil
				if not moved and onTap then onTap() end
			end
		end))
	end

	-- 顶部原画对比提示条
	UI.CompareBadge = new("TextLabel", {
		Text = "原画对比中 · 松开恢复光影",
		Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = WHITE,
		BackgroundColor3 = rgb(16, 18, 26), BackgroundTransparency = 0.14, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 56),
		Size = UDim2.fromOffset(210, 30), Visible = false, Parent = Gui,
	}, { corner(15), stroke(rgb(255, 200, 90), 1.2, 0.2) })

	-- 主面板
	local PANEL_W, PANEL_H = 380, 448
	local Main = new("Frame", {
		Name = "Main", Position = UDim2.fromOffset(68, 66), Size = UDim2.fromOffset(PANEL_W, PANEL_H),
		BackgroundColor3 = Theme.Bg, BackgroundTransparency = 0.08, BorderSizePixel = 0,
		Active = true, ClipsDescendants = true, Visible = Config.ShowGUI ~= false, Parent = Gui,
	}, { corner(14), stroke(Theme.Stroke, 1, 0.12) })
	local MainScale = new("UIScale", { Parent = Main })

	accentProp(new("Frame", {
		Size = UDim2.new(1, -44, 0, 2), Position = UDim2.fromOffset(22, 0), BorderSizePixel = 0, Parent = Main,
	}, { corner(1) }), "BackgroundColor3")

	-- 标题栏
	local Header = new("Frame", { Size = UDim2.new(1, 0, 0, 54), BackgroundTransparency = 1, Parent = Main })
	local Logo = accentProp(new("Frame", {
		Size = UDim2.fromOffset(32, 32), Position = UDim2.fromOffset(12, 11), BorderSizePixel = 0, Parent = Header,
	}, { corner(9) }), "BackgroundColor3")
	new("TextLabel", {
		Text = "✦", Font = Enum.Font.GothamBlack, TextSize = 16, TextColor3 = Theme.Bg,
		BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = Logo,
	})
	new("TextLabel", {
		Text = "苍穹光影 Ultimate", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Theme.Text,
		BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(52, 10), Size = UDim2.new(1, -236, 0, 17), Parent = Header,
	})
	local StatusLabel = new("TextLabel", {
		Text = "", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.Sub,
		BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(52, 29), Size = UDim2.new(1, -236, 0, 14), Parent = Header,
	})

	local function hdrBtn(text, x, w, sz)
		return new("TextButton", {
			Text = text, Font = Enum.Font.GothamBold, TextSize = sz or 13, TextColor3 = Theme.Sub,
			AutoButtonColor = false, BackgroundColor3 = Theme.Item, BorderSizePixel = 0,
			Size = UDim2.fromOffset(w or 26, 26), Position = UDim2.new(1, x, 0, 14), Parent = Header,
		}, { corner(8) })
	end
	local CompareBtn = hdrBtn("对比", -176, 44, 11)
	local PowerBtn   = hdrBtn("开启", -126, 52, 11)
	local MinBtn     = hdrBtn("–", -68, 26, 15)
	local CloseBtn   = hdrBtn("×", -36, 26, 15)

	-- 3 标签栏
	local TabBar = new("Frame", {
		Position = UDim2.fromOffset(12, 56), Size = UDim2.new(1, -24, 0, 32),
		BackgroundColor3 = Theme.Panel, BorderSizePixel = 0, Parent = Main,
	}, { corner(9) })
	local TabIndicator = new("Frame", {
		Position = UDim2.fromOffset(3, 3), Size = UDim2.new(1 / 3, -4, 1, -6),
		BackgroundColor3 = Theme.ItemHi, BorderSizePixel = 0, Parent = TabBar,
	}, { corner(7) })
	local TabButtons = {}
	for i, name in ipairs({ "风格滤镜", "光影微调", "场景工具" }) do
		TabButtons[i] = new("TextButton", {
			Text = name, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Sub,
			BackgroundTransparency = 1, ZIndex = 2,
			Position = UDim2.new((i - 1) / 3, 0, 0, 0), Size = UDim2.new(1 / 3, 0, 1, 0), Parent = TabBar,
		})
	end

	local Pages = new("Frame", {
		Position = UDim2.fromOffset(0, 94), Size = UDim2.new(1, 0, 1, -118), BackgroundTransparency = 1, Parent = Main,
	})
	local function makePage()
		return new("ScrollingFrame", {
			Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -18, 1, 0),
			BackgroundTransparency = 1, BorderSizePixel = 0,
			ScrollBarThickness = 3, ScrollBarImageColor3 = Theme.Stroke,
			CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y, Parent = Pages,
		})
	end

	local PresetPage = makePage()
	new("UIGridLayout", { CellSize = UDim2.new(0.5, -8, 0, 54), CellPadding = UDim2.fromOffset(8, 7), SortOrder = Enum.SortOrder.LayoutOrder, Parent = PresetPage })
	new("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 10), PaddingRight = UDim.new(0, 6), Parent = PresetPage })

	local TunePage = makePage()
	TunePage.Visible = false
	new("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder, Parent = TunePage })
	new("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 10), PaddingRight = UDim.new(0, 8), Parent = TunePage })

	local ToolsPage = makePage()
	ToolsPage.Visible = false
	new("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder, Parent = ToolsPage })
	new("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 10), PaddingRight = UDim.new(0, 8), Parent = ToolsPage })

	new("TextLabel", {
		Text = "F6 下一款 · F7 开关 · " .. Config.ToggleKey.Name .. " 面板 · v" .. VERSION,
		Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub, BackgroundTransparency = 1,
		Position = UDim2.new(0, 0, 1, -22), Size = UDim2.new(1, 0, 0, 18), Parent = Main,
	})

	-- 迷你极速胶囊条（点主面板「–」切换，适合手机单手连点切滤镜）
	local MiniBar = new("Frame", {
		Name = "MiniBar", Position = UDim2.fromOffset(68, 66), Size = UDim2.fromOffset(252, 38),
		BackgroundColor3 = Theme.Bg, BackgroundTransparency = 0.08, BorderSizePixel = 0,
		Active = true, Visible = false, Parent = Gui,
	}, { corner(19) })
	local MiniStroke = stroke(Theme.Accent, 1.4, 0.15)
	MiniStroke.Parent = MiniBar
	accentProp(MiniStroke, "Color")

	local MiniLabel = new("TextLabel", {
		Text = "✦ 光追质感", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.Text,
		BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(13, 0), Size = UDim2.new(1, -138, 1, 0), Parent = MiniBar,
	})
	local function miniBtn(txt, x, w)
		return new("TextButton", {
			Text = txt, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Text,
			AutoButtonColor = false, BackgroundColor3 = Theme.Item, BorderSizePixel = 0,
			Size = UDim2.fromOffset(w, 26), Position = UDim2.new(1, x, 0.5, -13), Parent = MiniBar,
		}, { corner(13) })
	end
	local MiniNextBtn   = miniBtn("下一款", -126, 48)
	local MiniPowerBtn  = miniBtn("开", -73, 34)
	local MiniExpandBtn = miniBtn("⤢", -34, 28)

	-- 左侧主悬浮球
	local Float = new("TextButton", {
		Name = "Float", Text = "✦", Font = Enum.Font.GothamBlack, TextSize = 18, AutoButtonColor = false,
		Position = UDim2.fromOffset(14, 150), Size = UDim2.fromOffset(42, 42),
		BackgroundColor3 = Theme.Bg, BackgroundTransparency = 0.08, BorderSizePixel = 0, Parent = Gui,
	}, { corner(21) })
	accentProp(Float, "TextColor3")
	local FloatStroke = stroke(Theme.Accent, 2, 0)
	FloatStroke.Parent = Float
	accentProp(FloatStroke, "Color")

	-- 组件工厂
	local function makeSection(parent, order, text)
		new("TextLabel", {
			Text = text, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Sub,
			BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 16), LayoutOrder = order, Parent = parent,
		})
	end

	local function makeSlider(parent, order, label, minV, maxV, initV, step, format, onChange)
		local holder = new("Frame", {
			Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = Theme.Item, BorderSizePixel = 0,
			LayoutOrder = order, Parent = parent,
		}, { corner(9) })
		new("TextLabel", {
			Text = label, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = Theme.Text,
			BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(11, 5), Size = UDim2.new(1, -92, 0, 16), Parent = holder,
		})
		local valLabel = accentProp(new("TextLabel", {
			Text = "", Font = Enum.Font.GothamBold, TextSize = 11, BackgroundTransparency = 1,
			TextXAlignment = Enum.TextXAlignment.Right,
			Position = UDim2.new(1, -84, 0, 5), Size = UDim2.fromOffset(73, 16), Parent = holder,
		}), "TextColor3")
		local track = new("Frame", {
			Position = UDim2.fromOffset(11, 30), Size = UDim2.new(1, -22, 0, 5),
			BackgroundColor3 = Theme.Stroke, BorderSizePixel = 0, Parent = holder,
		}, { corner(3) })
		local fill = accentProp(new("Frame", { Size = UDim2.new(0, 0, 1, 0), BorderSizePixel = 0, Parent = track }, { corner(3) }), "BackgroundColor3")
		local knob = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(13, 13),
			BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2, Parent = track,
		}, { corner(7) })
		local hit = new("TextButton", {
			Text = "", BackgroundTransparency = 1, ZIndex = 3,
			Position = UDim2.fromOffset(4, 18), Size = UDim2.new(1, -8, 0, 26), Parent = holder,
		})

		local current = math.clamp(initV, minV, maxV)
		local function render()
			local alpha = (current - minV) / (maxV - minV)
			fill.Size = UDim2.new(alpha, 0, 1, 0)
			knob.Position = UDim2.new(alpha, 0, 0.5, 0)
			valLabel.Text = format(current)
		end
		local function setFromX(x)
			local w = track.AbsoluteSize.X
			if w <= 0 then return end
			local alpha = math.clamp((x - track.AbsolutePosition.X) / w, 0, 1)
			local snapped = math.floor((minV + (maxV - minV) * alpha) / step + 0.5) * step
			snapped = math.clamp(math.floor(snapped * 1000 + 0.5) / 1000, minV, maxV)
			if math.abs(snapped - current) > 1e-4 then
				current = snapped; render(); onChange(current)
			end
		end

		local activeInput = nil
		hit.InputBegan:Connect(function(input)
			local t = input.UserInputType
			if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
				activeInput = input; parent.ScrollingEnabled = false; setFromX(input.Position.X)
			end
		end)
		bind(Services.Input.InputChanged:Connect(function(input)
			if not activeInput then return end
			if input == activeInput or (activeInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then
				setFromX(input.Position.X)
			end
		end))
		bind(Services.Input.InputEnded:Connect(function(input)
			if activeInput and input == activeInput then activeInput = nil; parent.ScrollingEnabled = true end
		end))
		render()
		return { Set = function(v) current = math.clamp(v, minV, maxV); render() end }
	end

	local function makeToggle(parent, order, label, desc, initV, onChange)
		local holder = new("TextButton", {
			Text = "", AutoButtonColor = false, Size = UDim2.new(1, 0, 0, 44),
			BackgroundColor3 = Theme.Item, BorderSizePixel = 0, LayoutOrder = order, Parent = parent,
		}, { corner(9) })
		new("TextLabel", {
			Text = label, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = Theme.Text,
			BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(11, 6), Size = UDim2.new(1, -66, 0, 16), Parent = holder,
		})
		new("TextLabel", {
			Text = desc, Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub,
			BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(11, 23), Size = UDim2.new(1, -66, 0, 14), Parent = holder,
		})
		local sw = new("Frame", {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -11, 0.5, 0), Size = UDim2.fromOffset(36, 19),
			BackgroundColor3 = Theme.Stroke, BorderSizePixel = 0, Parent = holder,
		}, { corner(10) })
		local knob = new("Frame", {
			AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 2, 0.5, 0), Size = UDim2.fromOffset(15, 15),
			BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = sw,
		}, { corner(8) })
		local val = initV
		local function render(instant)
			local pos = val and UDim2.new(1, -17, 0.5, 0) or UDim2.new(0, 2, 0.5, 0)
			local col = val and Theme.Accent or Theme.Stroke
			if instant then knob.Position, sw.BackgroundColor3 = pos, col
			else uiTween(knob, 0.2, { Position = pos }); uiTween(sw, 0.2, { BackgroundColor3 = col }) end
		end
		onAccent(function(_, instant) render(instant) end)
		holder.Activated:Connect(function() val = not val; render(false); onChange(val) end)
		return { Set = function(v) val = v; render(false) end }
	end

	local function makeBtnRow(parent, order, list)
		local row = new("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, LayoutOrder = order, Parent = parent })
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
		local refs = {}
		for i, item in ipairs(list) do
			local b = new("TextButton", {
				Text = item.Text, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = item.Color or Theme.Text,
				BackgroundColor3 = Theme.Item, BorderSizePixel = 0, AutoButtonColor = true, LayoutOrder = i,
				Size = UDim2.new(1 / #list, -5, 1, 0), Parent = row,
			}, { corner(9), stroke(item.Color or Theme.Stroke, 1, 0.5) })
			b.Activated:Connect(item.Callback)
			refs[i] = b
		end
		return refs
	end

	-- 填充第 1 页：18 套预设卡片
	local PresetButtons = {}
	for idx, id in ipairs(PresetOrder) do
		local p = Presets[id]
		local b = new("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundColor3 = Theme.Item, BorderSizePixel = 0,
			LayoutOrder = idx, Parent = PresetPage,
		}, { corner(10) })
		local st = stroke(Theme.Stroke, 1, 0.5); st.Parent = b
		new("Frame", { Size = UDim2.new(0, 4, 1, -18), Position = UDim2.fromOffset(8, 9), BackgroundColor3 = p.Accent, BorderSizePixel = 0, Parent = b }, { corner(2) })
		new("TextLabel", {
			Text = p.Name, Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Theme.Text,
			BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(19, 9), Size = UDim2.new(1, -34, 0, 17), Parent = b,
		})
		new("TextLabel", {
			Text = p.Desc, Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.Sub,
			BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(19, 28), Size = UDim2.new(1, -24, 0, 14), Parent = b,
		})
		local dot = new("Frame", {
			Size = UDim2.fromOffset(7, 7), Position = UDim2.new(1, -14, 0, 9),
			BackgroundColor3 = p.Accent, BorderSizePixel = 0, Visible = false, Parent = b,
		}, { corner(4) })
		b.MouseEnter:Connect(function() if not (State.Enabled and State.Preset == id) then uiTween(b, 0.14, { BackgroundColor3 = Theme.ItemHi }) end end)
		b.MouseLeave:Connect(function() if not (State.Enabled and State.Preset == id) then uiTween(b, 0.14, { BackgroundColor3 = Theme.Item }) end end)
		b.Activated:Connect(function() UI.SelectPreset(id) end)
		PresetButtons[id] = { Button = b, Stroke = st, Dot = dot }
	end

	-- 填充第 2 页：光影微调
	local Sliders, Toggles = {}, {}
	local function fmtPct(v) return math.floor(v * 100 + 0.5) .. "%" end
	local function fmtSign(v) local n = math.floor(v * 100 + 0.5); return (n > 0 and "+" or "") .. tostring(n) end
	local function fmtExp(v) return (v > 0 and string.format("+%.2f", v)) or string.format("%.2f", v) end
	local function fmtTemp(v)
		local n = math.floor(math.abs(v) * 100 + 0.5)
		return (n == 0) and "中性" or ((v > 0 and "暖 " or "冷 ") .. n)
	end

	makeSection(TunePage, 1, "核心调色")
	Sliders.Intensity   = makeSlider(TunePage, 2, "滤镜总强度", 0, 1, State.Intensity, 0.01, fmtPct, function(v) State.Intensity = v; Engine.Apply(0) end)
	Sliders.Exposure    = makeSlider(TunePage, 3, "画面曝光", -1, 1, State.Exposure, 0.02, fmtExp, function(v) State.Exposure = v; Engine.Apply(0) end)
	Sliders.Contrast    = makeSlider(TunePage, 4, "对比度", -0.5, 0.5, State.Contrast, 0.01, fmtSign, function(v) State.Contrast = v; Engine.Apply(0) end)
	Sliders.Saturation  = makeSlider(TunePage, 5, "饱和度", -0.5, 0.5, State.Saturation, 0.01, fmtSign, function(v) State.Saturation = v; Engine.Apply(0) end)
	Sliders.Temperature = makeSlider(TunePage, 6, "冷暖色温", -1, 1, State.Temperature, 0.02, fmtTemp, function(v) State.Temperature = v; Engine.Apply(0) end)
	Sliders.Bloom       = makeSlider(TunePage, 7, "泛光强度", 0, 2, State.BloomMul, 0.02, fmtPct, function(v) State.BloomMul = v; Engine.Apply(0) end)

	makeSection(TunePage, 8, "时间与镜头（最左 = 跟随预设/原版）")
	Sliders.Clock = makeSlider(TunePage, 9, "自由昼夜时间", -0.5, 24, State.ClockOverride, 0.25, Util.formatClock, function(v)
		State.ClockOverride = v; Engine.Apply(0)
	end)
	Sliders.SunAngle = makeSlider(TunePage, 10, "太阳高度角", -1, 90, State.SunAngle, 1, function(v)
		return (v < 0) and "跟随预设" or (tostring(math.floor(v + 0.5)) .. "°")
	end, function(v) State.SunAngle = v; Engine.Apply(0) end)
	Sliders.FOV = makeSlider(TunePage, 11, "镜头广角偏移 (FOV)", -20, 30, State.FOVOffset, 1, function(v)
		return (math.abs(v) < 0.5) and "原版" or ((v > 0 and "+" or "") .. tostring(math.floor(v + 0.5)))
	end, function(v) State.FOVOffset = v; Engine.ApplyFOV() end)

	-- 填充第 3 页：场景工具与融合功能
	makeSection(ToolsPage, 1, "渲染模式与光影模块")
	Toggles.OverlayOnly = makeToggle(ToolsPage, 2, "Luma 纯净滤镜模式", "仅叠后期滤镜，不动地图光照/云层/时间，零冲突", State.OverlayOnly, function(v)
		Engine.SetOverlayMode(v, 0.4); UI.Refresh(); Storage.SaveAll()
	end)
	Toggles.AutoFocus = makeToggle(ToolsPage, 3, "智能角色追焦 (Auto-DOF)", "自动锁定主角距离，拉远视角绝不模糊", State.AutoFocus, function(v)
		State.AutoFocus = v; Engine.Apply(0.3)
	end)
	Toggles.DepthOfField = makeToggle(ToolsPage, 4, "景深虚化", "背景虚化更有电影层次感", State.DepthOfField, function(v)
		State.DepthOfField = v; Engine.Apply(0.35)
	end)
	Toggles.Clouds = makeToggle(ToolsPage, 5, "原生体积云联动", "动态云量与受光染色（仅全能模式）", State.Clouds, function(v)
		State.Clouds = v; Engine.Apply(0.5)
	end)
	Toggles.SunRays = makeToggle(ToolsPage, 6, "阳光丁达尔", "逆光时的太阳光束特效", State.SunRays, function(v)
		State.SunRays = v; Engine.Apply(0.35)
	end)
	Toggles.Shadows = makeToggle(ToolsPage, 7, "全局实时阴影", "低配手机关闭可显著提帧", State.Shadows, function(v)
		State.Shadows = v; Engine.Apply(0)
	end)
	Toggles.Vignette = makeToggle(ToolsPage, 8, "电影暗角", "四周微暗，突出画面主体", State.Vignette, function(v)
		State.Vignette = v; Engine.UpdateOverlays(0.35, false)
	end)
	Toggles.Letterbox = makeToggle(ToolsPage, 9, "宽银幕黑边", "上下 21:9 黑边，适合截图录屏", State.Letterbox, function(v)
		State.Letterbox = v; Engine.UpdateOverlays(0.35, false)
	end)

	makeSection(ToolsPage, 10, "兼容性与地图专属记忆")
	Toggles.Lock = makeToggle(ToolsPage, 11, "锁定光影", "防止地图脚本把光照刷回原样", State.Lock, function(v)
		State.Lock = v
		if v and State.Enabled and not State.OverlayOnly then Engine.ScanGameEffects(); Engine.Apply(0) end
	end)
	Toggles.KeepTime = makeToggle(ToolsPage, 12, "保持地图原时间", "不使用滤镜自带的昼夜时间", State.KeepTime, function(v)
		State.KeepTime = v; Engine.Apply(Config.TransitionTime)
	end)

	local MapBindBtns
	local function refreshMapBindLabel()
		local bound = Runtime.PlaceBindings[PLACE_KEY]
		if bound and Presets[bound.Preset] then
			MapBindBtns[1].Text = "更新本图(" .. Presets[bound.Preset].Name .. ")"
		else
			MapBindBtns[1].Text = "绑定当前地图"
		end
	end
	MapBindBtns = makeBtnRow(ToolsPage, 13, {
		{ Text = "绑定当前地图", Color = rgb(134, 224, 186), Callback = function()
			Runtime.PlaceBindings[PLACE_KEY] = Storage.PackState()
			refreshMapBindLabel()
			local ok = Storage.SaveAll()
			Util.notify("地图绑定", ok and "已记住本图专属光影，下次进图自动开启" or "已暂存本图配置（当前无本地写文件权限）", 3)
		end },
		{ Text = "清除本图绑定", Callback = function()
			Runtime.PlaceBindings[PLACE_KEY] = nil
			refreshMapBindLabel()
			Storage.SaveAll()
			Util.notify("地图绑定", "已取消当前地图的专属光影绑定", 2.5)
		end },
	})
	refreshMapBindLabel()

	makeSection(ToolsPage, 14, "自定义槽位（点击读取 · 下行存入）")
	local SlotLoadBtns
	local function refreshSlotLabels()
		for i = 1, 3 do
			local s = Runtime.CustomSlots["slot" .. i]
			SlotLoadBtns[i].Text = (s and Presets[s.Preset]) and ("槽" .. i .. "·" .. Presets[s.Preset].Name) or ("空槽位 " .. i)
		end
	end
	SlotLoadBtns = makeBtnRow(ToolsPage, 15, {
		{ Text = "空槽位 1", Callback = function() UI.LoadSlot(1) end },
		{ Text = "空槽位 2", Callback = function() UI.LoadSlot(2) end },
		{ Text = "空槽位 3", Callback = function() UI.LoadSlot(3) end },
	})
	makeBtnRow(ToolsPage, 16, {
		{ Text = "存入槽 1", Color = rgb(120, 200, 255), Callback = function() UI.SaveSlot(1) end },
		{ Text = "存入槽 2", Color = rgb(120, 200, 255), Callback = function() UI.SaveSlot(2) end },
		{ Text = "存入槽 3", Color = rgb(120, 200, 255), Callback = function() UI.SaveSlot(3) end },
	})
	refreshSlotLabels()

	makeSection(ToolsPage, 17, "快捷操作")
	makeBtnRow(ToolsPage, 18, {
		{ Text = "纯净拍照", Color = rgb(134, 232, 174), Callback = function() UI.TogglePhotoMode() end },
		{ Text = "保存配置", Color = rgb(140, 186, 255), Callback = function()
			local ok = Storage.SaveAll()
			Util.notify("苍穹光影", ok and "全局配置已保存到本地" or "当前环境无写文件权限，已暂存内存", 3)
		end },
	})
	makeBtnRow(ToolsPage, 19, {
		{ Text = "重置微调", Callback = function() UI.ResetTune() end },
		{ Text = "卸载还原", Color = rgb(255, 112, 112), Callback = function() UI.Unload() end },
	})

	-- 视口缩放与摄像机更换监听
	local BaseScale = 1
	local function updateScale()
		local vp = getViewport()
		BaseScale = math.clamp(math.min(vp.X / 1060, vp.Y / 600), 0.58, 1)
		MainScale.Scale = BaseScale
		task.defer(function()
			clampToScreen(Main, 54); clampToScreen(Float, 54); clampToScreen(MiniBar, 54)
		end)
	end
	local function hookCamera()
		if Runtime.CamViewportConn then pcall(function() Runtime.CamViewportConn:Disconnect() end) end
		local cam = workspace.CurrentCamera
		if cam then
			Runtime.CamViewportConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
		end
		updateScale()
	end
	hookCamera()
	bind(workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookCamera))

	function UI.SyncControls()
		Sliders.Intensity.Set(State.Intensity)
		Sliders.Exposure.Set(State.Exposure)
		Sliders.Contrast.Set(State.Contrast)
		Sliders.Saturation.Set(State.Saturation)
		Sliders.Temperature.Set(State.Temperature)
		Sliders.Bloom.Set(State.BloomMul)
		Sliders.Clock.Set(State.ClockOverride)
		Sliders.SunAngle.Set(State.SunAngle)
		Sliders.FOV.Set(State.FOVOffset)
		Toggles.OverlayOnly.Set(State.OverlayOnly)
		Toggles.AutoFocus.Set(State.AutoFocus)
		Toggles.DepthOfField.Set(State.DepthOfField)
		Toggles.Clouds.Set(State.Clouds)
		Toggles.SunRays.Set(State.SunRays)
		Toggles.Shadows.Set(State.Shadows)
		Toggles.Vignette.Set(State.Vignette)
		Toggles.Letterbox.Set(State.Letterbox)
		Toggles.Lock.Set(State.Lock)
		Toggles.KeepTime.Set(State.KeepTime)
	end

	function UI.SetVisible(vis)
		if vis then
			State.PhotoMode = false
			MiniBar.Visible = false
			Float.BackgroundTransparency, Float.TextTransparency, FloatStroke.Transparency = 0.08, 0, 0
			Main.Visible = true
			MainScale.Scale = BaseScale * 0.94
			uiTween(MainScale, 0.24, { Scale = BaseScale }, Enum.EasingStyle.Back)
			clampToScreen(Main, 54)
		else
			Main.Visible = false
		end
	end

	function UI.ShowMiniBar()
		Main.Visible = false
		MiniBar.Position = Main.Position
		MiniBar.Visible = true
		clampToScreen(MiniBar, 54)
	end

	function UI.TogglePhotoMode()
		State.PhotoMode = true
		Main.Visible, MiniBar.Visible = false, false
		uiTween(Float, 0.25, { BackgroundTransparency = 0.74, TextTransparency = 0.58 })
		uiTween(FloatStroke, 0.25, { Transparency = 0.78 })
		Util.notify("纯净拍照模式", "已隐藏面板，轻点透明 ✦ 角标即可恢复", 3)
	end

	local PageList = { PresetPage, TunePage, ToolsPage }
	local function showTab(idx)
		for i, page in ipairs(PageList) do page.Visible = (i == idx) end
		uiTween(TabIndicator, 0.22, { Position = UDim2.new((idx - 1) / 3, 2, 0, 3) })
		for i, b in ipairs(TabButtons) do b.TextColor3 = (i == idx) and Theme.Text or Theme.Sub end
	end

	function UI.Refresh()
		local p = Presets[State.Preset]
		local modeTag = State.OverlayOnly and "[Luma]" or "[全能]"
		if State.Enabled and p then
			StatusLabel.Text = modeTag .. " " .. p.Name .. " · " .. p.Desc
			PowerBtn.Text, PowerBtn.TextColor3 = "已开启", Theme.Bg
			uiTween(PowerBtn, 0.22, { BackgroundColor3 = p.Accent })
			MiniLabel.Text = "✦ " .. p.Name
			MiniPowerBtn.Text, MiniPowerBtn.TextColor3 = "开", Theme.Bg
			uiTween(MiniPowerBtn, 0.22, { BackgroundColor3 = p.Accent })
			setAccent(p.Accent)
		else
			StatusLabel.Text = "已关闭 · 原始画质"
			PowerBtn.Text, PowerBtn.TextColor3 = "已关闭", Theme.Sub
			uiTween(PowerBtn, 0.22, { BackgroundColor3 = Theme.Item })
			MiniLabel.Text = "✦ 已关闭"
			MiniPowerBtn.Text, MiniPowerBtn.TextColor3 = "关", Theme.Sub
			uiTween(MiniPowerBtn, 0.22, { BackgroundColor3 = Theme.Item })
			setAccent(Theme.DefaultAccent)
		end
		for id, entry in pairs(PresetButtons) do
			local active = State.Enabled and State.Preset == id
			entry.Stroke.Color = active and Presets[id].Accent or Theme.Stroke
			entry.Stroke.Transparency = active and 0 or 0.5
			entry.Stroke.Thickness = active and 1.5 or 1
			entry.Dot.Visible = active
			uiTween(entry.Button, 0.18, { BackgroundColor3 = active and Theme.ItemHi or Theme.Item })
		end
	end

	function UI.SelectPreset(id)
		if not Presets[id] then return end
		if State.Enabled and State.Preset == id then return end
		Engine.Enable(id, Config.TransitionTime)
		UI.Refresh()
		Storage.SaveAll()
	end

	function UI.NextPreset()
		local idx = table.find(PresetOrder, State.Preset) or 0
		local nextId = PresetOrder[idx % #PresetOrder + 1]
		Engine.Enable(nextId, Config.TransitionTime)
		UI.Refresh()
		Storage.SaveAll()
	end

	function UI.TogglePower()
		if State.Enabled then Engine.Disable(Config.TransitionTime)
		else Engine.Enable(State.Preset, Config.TransitionTime) end
		UI.Refresh()
	end

	function UI.SaveSlot(idx)
		Runtime.CustomSlots["slot" .. idx] = Storage.PackState()
		refreshSlotLabels()
		Storage.SaveAll()
		Util.notify("自定义槽位", "已保存到 槽位 " .. idx, 2.5)
	end

	function UI.LoadSlot(idx)
		local slot = Runtime.CustomSlots["slot" .. idx]
		if not slot then Util.notify("自定义槽位", "槽位 " .. idx .. " 为空，请先点击下方存入", 2.5); return end
		local prevOverlay = State.OverlayOnly
		Storage.ApplyPacked(slot)
		UI.SyncControls()
		if State.Enabled and prevOverlay ~= State.OverlayOnly then
			Engine.SetOverlayMode(State.OverlayOnly, Config.TransitionTime)
		end
		Engine.Enable(State.Preset, Config.TransitionTime)
		UI.Refresh()
	end

	function UI.ResetTune()
		State.Intensity = Config.Intensity
		State.Exposure, State.Contrast, State.Saturation, State.Temperature, State.BloomMul = 0, 0, 0, 0, 1
		State.ClockOverride, State.SunAngle, State.FOVOffset = -0.5, -1, 0
		UI.SyncControls()
		Engine.Apply(0.35)
	end

	function UI.Unload()
		Storage.SaveAll()
		Main.Visible, Float.Visible, MiniBar.Visible, UI.CompareBadge.Visible = false, false, false, false
		Engine.Disable(0.45)
		task.delay(0.55, function() if Destroy then Destroy() end end)
	end

	-- 按钮与快捷键绑定
	PowerBtn.Activated:Connect(UI.TogglePower)
	MinBtn.Activated:Connect(UI.ShowMiniBar)
	CloseBtn.Activated:Connect(function() UI.SetVisible(false) end)
	MiniNextBtn.Activated:Connect(UI.NextPreset)
	MiniPowerBtn.Activated:Connect(UI.TogglePower)
	MiniExpandBtn.Activated:Connect(function() UI.SetVisible(true) end)
	for i, b in ipairs(TabButtons) do b.Activated:Connect(function() showTab(i) end) end

	-- 按住「对比」秒看原画
	do
		local cInput = nil
		CompareBtn.InputBegan:Connect(function(input)
			local t = input.UserInputType
			if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
				cInput = input
				uiTween(CompareBtn, 0.12, { BackgroundColor3 = rgb(255, 196, 86), TextColor3 = Theme.Bg })
				Engine.SetCompare(true)
			end
		end)
		bind(Services.Input.InputEnded:Connect(function(input)
			if cInput and input == cInput then
				cInput = nil
				uiTween(CompareBtn, 0.12, { BackgroundColor3 = Theme.Item, TextColor3 = Theme.Sub })
				Engine.SetCompare(false)
			end
		end))
	end

	makeDraggable(Header, Main)
	makeDraggable(MiniBar, MiniBar)
	makeDraggable(Float, Float, function()
		if MiniBar.Visible then UI.SetVisible(true)
		else UI.SetVisible(not Main.Visible) end
	end)

	bind(Services.Input.InputBegan:Connect(function(input, gp)
		if gp or Services.Input:GetFocusedTextBox() then return end
		if input.KeyCode == Config.ToggleKey then
			if MiniBar.Visible then UI.SetVisible(true) else UI.SetVisible(not Main.Visible) end
		elseif input.KeyCode == Config.NextKey then
			UI.NextPreset()
		elseif input.KeyCode == Config.PowerKey then
			UI.TogglePower()
		end
	end))

	showTab(1)
end

------------------------------------------------------------------
-- 动态追焦景深 + 自愈监控 + Studio Attributes 兼容
------------------------------------------------------------------
bind(Services.Run.RenderStepped:Connect(function(dt)
	if not (Runtime.Alive and State.Enabled and State.DepthOfField and State.AutoFocus) or Runtime.Comparing then return end
	local dof = Runtime.Effects.DepthOfField
	if not dof or not dof.Enabled then return end
	local cam = workspace.CurrentCamera
	local char = LocalPlayer.Character
	local focusPart = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
	if not (cam and focusPart) then return end

	local dist = (cam.CFrame.Position - focusPart.Position).Magnitude
	local alpha = math.min(dt * 10, 1)
	dof.FocusDistance = dof.FocusDistance + (math.clamp(dist, 4, 240) - dof.FocusDistance) * alpha
	dof.InFocusRadius = dof.InFocusRadius + (math.clamp(dist * 0.45 + 12, 14, 65) - dof.InFocusRadius) * alpha
end))

bind(Services.Lighting.Changed:Connect(function(prop)
	if not (State.Enabled and State.Lock and Runtime.LastTargets) or State.OverlayOnly or Runtime.Comparing then return end
	if os.clock() < Runtime.TransitionUntil then return end
	local target = (prop == "ClockTime") and Runtime.LastTargets.ClockTime or Runtime.LastTargets.Lighting[prop]
	if target == nil then return end
	local cur = Util.tryGet(Services.Lighting, prop)
	if cur ~= nil and not Util.approx(cur, target) then Util.trySet(Services.Lighting, prop, target) end
end))

bind(Services.Lighting.ChildAdded:Connect(function(child)
	if State.Enabled and Config.OverrideGameEffects and not State.OverlayOnly and not Runtime.Comparing then
		task.defer(Engine.OverrideGameEffect, child)
	end
end))

task.spawn(function()
	while Runtime.Alive do
		task.wait(1.5)
		if Runtime.Alive and State.Enabled and not Runtime.Comparing and os.clock() > Runtime.TransitionUntil then
			local healed = Engine.EnsureEffects()
			if not State.OverlayOnly and Runtime.Atmos.Mode == "atmos" and (not Runtime.Atmos.Instance or Runtime.Atmos.Instance.Parent ~= Services.Lighting) then
				Runtime.Atmos = { Mode = "none" }; Engine.SetupAtmosphere(); healed = true
			end
			if State.Lock and not State.OverlayOnly then
				Engine.ScanGameEffects(); Engine.Apply(0)
			elseif healed then
				Engine.Apply(0)
			end
		end
	end
end)

-- 兼容 Studio LocalScript 的 Preset / Strength 属性控制（吸收 LumaFX 开发者接口）
do
	local okS, owner = pcall(function() return script end)
	if okS and typeof(owner) == "Instance" then
		bind(owner:GetAttributeChangedSignal("Preset"):Connect(function()
			local v = owner:GetAttribute("Preset")
			if v == "Off" or v == "none" then
				Engine.Disable(Config.TransitionTime); UI.Refresh()
			elseif type(v) == "string" and Presets[v:lower()] then
				UI.SelectPreset(v:lower())
			end
		end))
		bind(owner:GetAttributeChangedSignal("Strength"):Connect(function()
			local v = owner:GetAttribute("Strength")
			if type(v) == "number" then
				State.Intensity = math.clamp(v / 100, 0, 1)
				UI.SyncControls(); Engine.Apply(0)
			end
		end))
		bind(owner.Destroying:Connect(function() if Destroy then Destroy() end end))
	end
end

------------------------------------------------------------------
-- 卸载与全局 API
------------------------------------------------------------------
local API
Destroy = function()
	if not Runtime.Alive then return end
	Runtime.Alive = false
	Engine.RestoreNow()
	if Runtime.CamViewportConn then pcall(function() Runtime.CamViewportConn:Disconnect() end) end
	for _, c in ipairs(Runtime.Connections) do pcall(function() c:Disconnect() end) end
	Runtime.Connections = {}
	pcall(function() UI.Gui:Destroy() end)
	pcall(function() Engine.OverlayGui:Destroy() end)
	if ENV.__AetherFX == API then ENV.__AetherFX, ENV.AetherFX = nil, nil end
end

API = {
	Version        = VERSION,
	Presets        = PresetOrder,
	SetPreset      = function(id) UI.SelectPreset(id) end,
	NextPreset     = function() UI.NextPreset() end,
	SetOverlayMode = function(flag) Engine.SetOverlayMode(flag == true, 0.35); UI.SyncControls(); UI.Refresh() end,
	Enable         = function(id) Engine.Enable(id or State.Preset, Config.TransitionTime); UI.Refresh() end,
	Disable        = function() Engine.Disable(Config.TransitionTime); UI.Refresh() end,
	Toggle         = function() UI.SetVisible(not UI.Gui.Main.Visible) end,
	SaveConfig     = function() return Storage.SaveAll() end,
	Destroy        = function() Destroy() end,
}
ENV.AetherFX   = API
ENV.__AetherFX = API

------------------------------------------------------------------
-- 启动
------------------------------------------------------------------
UI.SyncControls()
UI.Refresh()
if Config.DefaultPreset ~= "none" and Presets[State.Preset] then
	Engine.Enable(State.Preset, Config.TransitionTime)
	UI.Refresh()
end

if Config.Notifications ~= false then
	local isMobile = Services.Input.TouchEnabled and not Services.Input.KeyboardEnabled
	local hint
	if Runtime.LoadedFromMap then
		hint = "已自动恢复本图专属光影：" .. Presets[State.Preset].Name
	elseif isMobile then
		hint = "点 ✦ 开关面板 · 点「–」缩成极速切滤镜胶囊"
	else
		hint = "RightShift 面板 · F6 切滤镜 · F7 开关"
	end
	Util.notify("苍穹光影 Ultimate v" .. VERSION, hint, 5)
end
