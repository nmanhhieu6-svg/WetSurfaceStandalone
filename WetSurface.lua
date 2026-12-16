--[[
	WetSurfaceStandalone (LocalScript - Client-only)
	Location: StarterPlayer > StarterPlayerScripts > WetSurfaceStandalone
	Chạy độc lập 100% ở phía Client (không cần WetSurfaceServer hay ModuleScript trong ReplicatedStorage).
]]
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = {}

----------------------------------------------------------------------
-- GENERAL
----------------------------------------------------------------------
Config.Debug = false                 -- prints + on-screen stats (also: workspace attribute "WetSurfaceDebug" = true)
Config.Seed = 20260612               -- changes puddle layout
Config.SurfaceTag = "WetSurface"     -- CollectionService tag for wet floors
Config.AutoTagNames = { "Baseplate" }-- Workspace children that are tagged automatically
Config.AutoTagFolderName = "WetSurfaces" -- every BasePart inside Workspace.WetSurfaces is tagged automatically
Config.IncludeTerrain = false        -- true = puddles may also spawn on Terrain (Terrain itself cannot be darkened)
Config.UpdateInterval = 0.2          -- seconds between puddle streaming checks (not per frame)

----------------------------------------------------------------------
-- QUALITY
-- Config.Quality: "Auto" | "Low" | "Medium" | "High" | "Ultra"
-- Runtime override: workspace:SetAttribute("WetSurfaceQuality", "High")
----------------------------------------------------------------------
Config.Quality = "Auto"

Config.AutoQuality = {
	Mobile = "Medium",     -- touch device without keyboard
	Console = "Medium",    -- ten-foot interface
	Desktop = "High",
	AllowDowngrade = true, -- step down one preset when the frame rate stays low
	MinFps = 40,
	SampleSeconds = 4,
	WarmupSeconds = 8,
}

Config.Presets = {
	Low = {
		PuddleRange = 60, MaxPuddles = 8, BlobsPerPuddle = 1, PuddleRim = false, PuddleShimmer = false,
		CellBudget = 10,
		MaxRipples = 5, RipplesPerSecond = 3, MaxRipplesPerPuddle = 1,
		BackdropLayers = 1,
		ColorCorrection = true, Bloom = false, SunRays = false, DepthOfField = false,
	},
	Medium = {
		PuddleRange = 100, MaxPuddles = 16, BlobsPerPuddle = 2, PuddleRim = true, PuddleShimmer = false,
		CellBudget = 18,
		MaxRipples = 9, RipplesPerSecond = 5, MaxRipplesPerPuddle = 1,
		BackdropLayers = 2,
		ColorCorrection = true, Bloom = true, SunRays = false, DepthOfField = false,
	},
	High = {
		PuddleRange = 150, MaxPuddles = 30, BlobsPerPuddle = 3, PuddleRim = true, PuddleShimmer = true,
		CellBudget = 28,
		MaxRipples = 16, RipplesPerSecond = 8, MaxRipplesPerPuddle = 2,
		BackdropLayers = 3,
		ColorCorrection = true, Bloom = true, SunRays = true, DepthOfField = true,
	},
	Ultra = {
		PuddleRange = 210, MaxPuddles = 48, BlobsPerPuddle = 4, PuddleRim = true, PuddleShimmer = true,
		CellBudget = 40,
		MaxRipples = 26, RipplesPerSecond = 12, MaxRipplesPerPuddle = 2,
		BackdropLayers = 3,
		ColorCorrection = true, Bloom = true, SunRays = true, DepthOfField = true,
	},
}

----------------------------------------------------------------------
-- LIGHTING (applied by the server)
-- Lighting.Technology cannot be set from a script: set it to Future in Studio.
----------------------------------------------------------------------
Config.Lighting = {
	Enabled = false,                 -- false: giữ nguyên Lighting/thời tiết gốc của game
	ClockTime = 17.7,                 -- low sun; raise toward 18.3 for a later sunset
	Brightness = 2.3,
	ExposureCompensation = 0,
	Ambient = Color3.fromRGB(44, 47, 58),          -- cool shadow fill
	OutdoorAmbient = Color3.fromRGB(86, 88, 100),
	ColorShift_Top = Color3.fromRGB(255, 206, 158),-- warm sun colour
	EnvironmentDiffuseScale = 0.8,
	EnvironmentSpecularScale = 1,     -- strength of sky reflections on glossy parts
	ShadowSoftness = 0.3,
	Atmosphere = {
		Density = 0.22,
		Offset = 0.2,
		Color = Color3.fromRGB(204, 184, 170),
		Decay = Color3.fromRGB(112, 94, 92),
		Glare = 0.4,
		Haze = 0.8,
	},
	Clouds = {
		Enabled = true,
		Cover = 0.62,
		Density = 0.55,
		Color = Color3.fromRGB(176, 168, 164),
	},
}

----------------------------------------------------------------------
-- POST PROCESSING (created on the client, enabled per quality preset)
----------------------------------------------------------------------
Config.PostFX = {
	Enabled = true,
	ColorCorrection = { Brightness = 0.01, Contrast = 0.1, Saturation = -0.06, TintColor = Color3.fromRGB(255, 246, 236) },
	Bloom = { Intensity = 0.22, Size = 18, Threshold = 1.35 },
	SunRays = { Intensity = 0.07, Spread = 0.55 },
	DepthOfField = { FarIntensity = 0.05, FocusDistance = 80, InFocusRadius = 150, NearIntensity = 0 },
}

----------------------------------------------------------------------
-- WET SURFACES (applied by the server to tagged parts)
-- Per-part override: part:SetAttribute("Wetness", 0..1)
-- Global multiplier:  workspace:SetAttribute("WetnessScale", 0..1)  (fades over TweenTime)
----------------------------------------------------------------------
Config.Surface = {
	GlobalScale = 1,
	DefaultWetness = 0.85,
	WetnessVariation = 0.25,   -- spread of automatic per-part wetness
	MinWetness = 0.25,
	NoiseScale = 0.006,
	MaxDarken = 0.5,           -- brightness lost at wetness 1
	SaturationBoost = 0.12,
	WetReflectance = 0.26,     -- Part.Reflectance of fully wet ground (sky reflection only)
	MaterialThreshold = 0.35,  -- below this the original material is kept
	MaterialOverrides = {
		[Enum.Material.Plastic] = Enum.Material.SmoothPlastic,
		[Enum.Material.Grass] = Enum.Material.SmoothPlastic,
	},
	TextureFadeTo = 0.88,      -- Texture/Decal children (e.g. Baseplate studs) fade to this transparency
	TweenTime = 4,
}

----------------------------------------------------------------------
-- PUDDLES (client-side, streamed around the camera)
----------------------------------------------------------------------
Config.Puddles = {
	Enabled = true,
	CellSize = 20,
	Coverage = 0.5,
	ClusterScale = 0.09,
	MinRadius = 1.6,
	MaxRadius = 6.5,
	MinWetness = 0.3,
	MinNormalY = 0.97,          -- only (almost) flat surfaces
	RequireSkyExposure = true,  -- no puddles under roofs
	SkyCheckHeight = 80,
	RayStartAbove = 20,
	RayLength = 300,

	Material = Enum.Material.Glass,
	Thickness = 0.04,
	CoreHeight = 0.035,
	RimHeight = 0.015,
	CoreColor = Color3.fromRGB(36, 44, 42),
	CoreReflectance = 0.82,
	CoreTransparency = 0.22,     -- hơi trong để hòa với màu sàn bên dưới
	RimColor = Color3.fromRGB(28, 34, 34),
	RimReflectance = 0.3,
	RimTransparency = 0.65,
	RimScale = 1.45,
	FadeInTime = 0.8,
}

----------------------------------------------------------------------
-- RIPPLES / RAIN IMPACTS (client-side, pooled)
----------------------------------------------------------------------
Config.Ripples = {
	Color = Color3.fromRGB(205, 214, 220),
	StartTransparency = 0.45,
	Thickness = 2,                           -- ring thickness in pixels
	PixelsPerStud = 64,
	SmallSize = NumberRange.new(0.35, 0.8),  -- rain impacts
	LargeSize = NumberRange.new(0.9, 1.8),   -- slow rings
	LargeChance = 0.3,
	SmallLife = NumberRange.new(0.7, 1.1),
	LargeLife = NumberRange.new(1.3, 2.0),
}

----------------------------------------------------------------------
-- DISTANT MOUNTAIN SILHOUETTES (client-side, softened by Atmosphere)
----------------------------------------------------------------------
Config.Backdrop = {
	Enabled = true,
	Center = Vector3.new(0, 0, 0),
	BaseY = -40,
	Thickness = 400,
	MaxChord = 1200,
	Material = Enum.Material.SmoothPlastic,
	Layers = {
		{ Radius = 2800, Height = NumberRange.new(320, 760), Color = Color3.fromRGB(52, 58, 72) },
		{ Radius = 4000, Height = NumberRange.new(420, 900), Color = Color3.fromRGB(72, 78, 92) },
		{ Radius = 5400, Height = NumberRange.new(520, 1050), Color = Color3.fromRGB(96, 100, 112) },
	},
}

----------------------------------------------------------------------
-- SHARED HELPERS
----------------------------------------------------------------------
-- Effective wetness (0..1) of a part: per-part attribute x global scale.
function Config.EffectiveWetness(part)
	local wetness = part:GetAttribute("Wetness")
	if type(wetness) ~= "number" then
		wetness = Config.Surface.DefaultWetness
	end
	local scale = workspace:GetAttribute("WetnessScale")
	if type(scale) ~= "number" then
		scale = Config.Surface.GlobalScale
	end
	return math.clamp(wetness * scale, 0, 1)
end
local P = Config.Puddles
local RIP = Config.Ripples
local BACK = Config.Backdrop
local FX = Config.PostFX

local player = Players.LocalPlayer
local rng = Random.new()

local function debugLog(...)
	if Config.Debug then
		print("[WetSurface/Client]", ...)
	end
end

----------------------------------------------------------------------
-- ROOT FOLDERS (local only)
----------------------------------------------------------------------
local root = Instance.new("Folder")
root.Name = "WetSurfaceClient"
root.Parent = Workspace

local puddleFolder = Instance.new("Folder")
puddleFolder.Name = "Puddles"
puddleFolder.Parent = root

local rippleFolder = Instance.new("Folder")
rippleFolder.Name = "Ripples"
rippleFolder.Parent = root

local backdropFolder = Instance.new("Folder")
backdropFolder.Name = "Backdrop"
backdropFolder.Parent = root

----------------------------------------------------------------------
-- STATE
----------------------------------------------------------------------
local QUALITY_ORDER = { "Low", "Medium", "High", "Ultra" }
local KEY_OFFSET = 32768
local KEY_STRIDE = 65536

local qualityName = nil
local Q = nil
local autoMode = true
local autoQuality = "Medium"

local surfaces = {}            -- [BasePart] = true
local surfaceConnections = {}  -- [BasePart] = RBXScriptConnection
local surfaceList = {}
local filterDirty = true
local fullReset = true
local clearEmpty = false
local dirty = true
local lastCX = nil
local lastCZ = nil

local cells = {}               -- [key] = puddle | false (evaluated, empty)
local activeList = {}
local puddlePool = {}
local puddleCreated = 0

local ripplePool = {}
local rippleCreated = 0
local rippleActive = 0
local activeRipples = {}       -- [ripple] = true
local rippleToken = 0
local RIPPLE_PART_DIAMETER = RIP.LargeSize.Max + 0.3
local RIPPLE_HEIGHT = P.CoreHeight + P.Thickness / 2 + 0.015

local totalFrames = 0

local function indexOf(name)
	for index, value in ipairs(QUALITY_ORDER) do
		if value == name then
			return index
		end
	end
	return nil
end

----------------------------------------------------------------------
-- RAYCAST PARAMS
----------------------------------------------------------------------
local downParams = RaycastParams.new()
downParams.FilterType = Enum.RaycastFilterType.Include
downParams.FilterDescendantsInstances = {}

local skyParams = RaycastParams.new()
skyParams.FilterType = Enum.RaycastFilterType.Exclude
skyParams.RespectCanCollide = true

local function updateSkyFilter()
	local list = { root }
	if player.Character then
		list[#list + 1] = player.Character
	end
	skyParams.FilterDescendantsInstances = list
end
updateSkyFilter()
player.CharacterAdded:Connect(updateSkyFilter)

----------------------------------------------------------------------
-- GEOMETRY HELPER
-- CFrame whose Y axis is `normal` and whose origin is `position`.
----------------------------------------------------------------------
local function surfaceCFrame(position, normal, yaw)
	local right = normal:Cross(Vector3.zAxis)
	if right.Magnitude < 0.001 then
		right = normal:Cross(Vector3.xAxis)
	end
	right = right.Unit
	local back = right:Cross(normal)
	return CFrame.fromMatrix(position, right, normal, back) * CFrame.Angles(0, yaw, 0)
end

----------------------------------------------------------------------
-- POST PROCESSING
----------------------------------------------------------------------
local effects = {}

local function setEffect(key, className, properties, enabled)
	local effect = effects[key]
	if enabled then
		if not effect then
			effect = Instance.new(className)
			effect.Name = "WetSurface_" .. key
			effects[key] = effect
		end
		for name, value in pairs(properties) do
			effect[name] = value
		end
		effect.Parent = Lighting
	elseif effect then
		effect.Parent = nil
	end
end

local function applyPostFX()
	local on = FX.Enabled
	setEffect("ColorCorrection", "ColorCorrectionEffect", FX.ColorCorrection, on and Q.ColorCorrection)
	setEffect("Bloom", "BloomEffect", FX.Bloom, on and Q.Bloom)
	setEffect("SunRays", "SunRaysEffect", FX.SunRays, on and Q.SunRays)
	setEffect("DepthOfField", "DepthOfFieldEffect", FX.DepthOfField, on and Q.DepthOfField)
end

----------------------------------------------------------------------
-- BACKDROP (distant mountains from WedgeParts)
----------------------------------------------------------------------
-- A WedgePart's tall vertical edge lies on one local Z side. Measure it once
-- with a raycast instead of assuming, so the silhouettes can never be upside down.
local function detectWedgeSign()
	local wedge = Instance.new("WedgePart")
	wedge.Anchored = true
	wedge.Size = Vector3.new(2, 10, 10)
	wedge.CFrame = CFrame.new(0, 20000, 0)
	wedge.Parent = Workspace
	task.wait() -- let the spatial query structure register the new part

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { wedge }

	local atBack = Workspace:Raycast(Vector3.new(0, 20100, 4), Vector3.new(0, -200, 0), params)
	local atFront = Workspace:Raycast(Vector3.new(0, 20100, -4), Vector3.new(0, -200, 0), params)
	wedge:Destroy()

	if atBack and atFront and atBack.Position.Y < atFront.Position.Y then
		return -1
	end
	return 1
end

local wedgeSign = nil
local backdropModel = nil
local backdropToken = 0

local function makeWedge(center, tallDirection, length, height, color)
	local wedge = Instance.new("WedgePart")
	wedge.Anchored = true
	wedge.CanCollide = false
	wedge.CanTouch = false
	wedge.CanQuery = false
	wedge.CastShadow = false
	wedge.Material = BACK.Material
	wedge.Color = color
	wedge.Size = Vector3.new(BACK.Thickness, height, length)
	local zAxis = tallDirection * wedgeSign
	local xAxis = Vector3.yAxis:Cross(zAxis)
	wedge.CFrame = CFrame.fromMatrix(center, xAxis, Vector3.yAxis, zAxis)
	return wedge
end

local function buildBackdrop()
	backdropToken = backdropToken + 1
	local token = backdropToken
	if backdropModel then
		backdropModel:Destroy()
		backdropModel = nil
	end
	if not BACK.Enabled or not Q or Q.BackdropLayers <= 0 then
		return
	end
	if not wedgeSign then
		local ok, sign = pcall(detectWedgeSign) -- yields once
		wedgeSign = ok and sign or 1
		if token ~= backdropToken then
			return -- a newer build started while measuring
		end
	end

	backdropModel = Instance.new("Model")
	backdropModel.Name = "Mountains"
	local random = Random.new(Config.Seed)
	local twoPi = math.pi * 2

	for layerIndex = 1, math.min(Q.BackdropLayers, #BACK.Layers) do
		local layer = BACK.Layers[layerIndex]
		local peakCount = math.ceil(twoPi * layer.Radius / BACK.MaxChord)
		local chord = twoPi * layer.Radius / peakCount
		local startAngle = random:NextNumber(0, twoPi)

		for i = 0, peakCount - 1 do
			local angle = startAngle + (i + random:NextNumber(-0.25, 0.25)) * (twoPi / peakCount)
			local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
			local height = random:NextNumber(layer.Height.Min, layer.Height.Max)
			if i % 2 == 1 then
				height = height * random:NextNumber(0.45, 0.75)
			end
			local lengthLeft = math.min(chord * random:NextNumber(0.6, 1), 2040)
			local lengthRight = math.min(chord * random:NextNumber(0.6, 1), 2040)
			local peak = BACK.Center + radial * layer.Radius
			local centerY = BACK.BaseY + height / 2
			local peakPosition = Vector3.new(peak.X, centerY, peak.Z)

			makeWedge(peakPosition - tangent * (lengthLeft / 2), tangent, lengthLeft, height, layer.Color).Parent = backdropModel
			makeWedge(peakPosition + tangent * (lengthRight / 2), -tangent, lengthRight, height, layer.Color).Parent = backdropModel
		end
	end

	backdropModel.Parent = backdropFolder
end

----------------------------------------------------------------------
-- PUDDLE POOL
----------------------------------------------------------------------
local function addActive(puddle)
	activeList[#activeList + 1] = puddle
	puddle.index = #activeList
end

local function removeActive(puddle)
	local last = activeList[#activeList]
	activeList[puddle.index] = last
	last.index = puddle.index
	activeList[#activeList] = nil
	puddle.index = nil
end

local function createBlobPart(isRim)
	local part = Instance.new("Part")
	part.Name = isRim and "PuddleRim" or "PuddleCore"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Shape = Enum.PartType.Cylinder
	part.Material = P.Material
	if isRim then
		part.Color = P.RimColor
		part.Reflectance = P.RimReflectance
	else
		part.Color = P.CoreColor
		part.Reflectance = P.CoreReflectance
	end
	part.Transparency = 1
	return part
end

local function newPuddle()
	local puddle = {
		cores = {},
		rim = nil,
		blobs = {},
		cf = CFrame.new(),
		generation = 0,
		ripples = 0,
		slots = {},
		tweens = {},
		key = nil,
		surface = nil,
		index = nil,
	}
	for i = 1, Q.BlobsPerPuddle do
		puddle.cores[i] = createBlobPart(false)
	end
	if Q.PuddleRim then
		puddle.rim = createBlobPart(true)
	end
	puddleCreated = puddleCreated + 1
	return puddle
end

local function canAcquirePuddle()
	return #puddlePool > 0 or puddleCreated < Q.MaxPuddles
end

local function acquirePuddle()
	local puddle = table.remove(puddlePool)
	if puddle then
		return puddle
	end
	if puddleCreated < Q.MaxPuddles then
		return newPuddle()
	end
	return nil
end

local function releasePuddle(puddle)
	for _, tween in ipairs(puddle.tweens) do
		tween:Cancel()
	end
	puddle.tweens = {}
	for _, part in ipairs(puddle.cores) do
		part.Parent = nil
	end
	if puddle.rim then
		puddle.rim.Parent = nil
	end
	if puddle.index then
		removeActive(puddle)
	end
	puddle.generation = puddle.generation + 1
	puddle.ripples = 0
	puddle.slots = {}
	puddle.key = nil
	puddle.surface = nil
	puddlePool[#puddlePool + 1] = puddle
end

local function destroyPuddle(puddle)
	for _, part in ipairs(puddle.cores) do
		part:Destroy()
	end
	if puddle.rim then
		puddle.rim:Destroy()
	end
end

local function resetPuddles(destroyPool)
	while #activeList > 0 do
		releasePuddle(activeList[#activeList])
	end
	cells = {}
	lastCX = nil
	lastCZ = nil
	if destroyPool then
		for _, puddle in ipairs(puddlePool) do
			destroyPuddle(puddle)
		end
		puddlePool = {}
		puddleCreated = 0
	end
end

local function buildPuddle(puddle, data)
	local cf = surfaceCFrame(data.position, data.normal, data.yaw)
	local r = data.rng
	puddle.cf = cf
	puddle.surface = data.surface
	puddle.blobs = {}
	puddle.tweens = {}

	local fadeInfo = TweenInfo.new(P.FadeInTime, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)

	for i = 1, #puddle.cores do
		local part = puddle.cores[i]
		local scale = 1
		local offsetX = 0
		local offsetZ = 0
		if i > 1 then
			scale = r:NextNumber(0.45, 0.8)
			local angle = r:NextNumber(0, math.pi * 2)
			local distance = data.radius * r:NextNumber(0.35, 0.7)
			offsetX = math.cos(angle) * distance
			offsetZ = math.sin(angle) * distance
		end
		local rx = data.radius * scale
		local rz = rx * r:NextNumber(0.55, 0.95)
		local blobCF = CFrame.new(offsetX, 0, offsetZ) * CFrame.Angles(0, r:NextNumber(0, math.pi), 0)
		puddle.blobs[i] = { cf = blobCF, rx = rx, rz = rz }

		part.Size = Vector3.new(P.Thickness, rx * 2, rz * 2)
		part.CFrame = cf * CFrame.new(0, P.CoreHeight + (i - 1) * 0.003, 0) * blobCF * CFrame.Angles(0, 0, math.pi / 2)
		part.Transparency = 1
		part.Parent = puddleFolder

		local coreTransparency = P.CoreTransparency or 0.22
		local tween = TweenService:Create(part, fadeInfo, { Transparency = coreTransparency })
		tween:Play()
		puddle.tweens[#puddle.tweens + 1] = tween
	end

	local rim = puddle.rim
	if rim then
		local rimRadius = data.radius * P.RimScale
		rim.Size = Vector3.new(P.Thickness * 0.5, rimRadius * 2, rimRadius * 2 * r:NextNumber(0.8, 1))
		rim.CFrame = cf * CFrame.new(0, P.RimHeight, 0) * CFrame.Angles(0, r:NextNumber(0, math.pi), 0) * CFrame.Angles(0, 0, math.pi / 2)
		rim.Transparency = 1
		rim.Parent = puddleFolder

		local fade = TweenService:Create(rim, fadeInfo, { Transparency = P.RimTransparency })
		fade:Play()
		puddle.tweens[#puddle.tweens + 1] = fade

		if Q.PuddleShimmer then
			local generation = puddle.generation
			fade.Completed:Once(function()
				if puddle.generation ~= generation then
					return
				end
				local shimmerInfo = TweenInfo.new(rng:NextNumber(2.5, 4.5), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
				local shimmer = TweenService:Create(rim, shimmerInfo, { Transparency = math.min(P.RimTransparency + 0.14, 1) })
				shimmer:Play()
				puddle.tweens[#puddle.tweens + 1] = shimmer
			end)
		end
	end

	addActive(puddle)
end

----------------------------------------------------------------------
-- PUDDLE PLACEMENT (deterministic per grid cell)
----------------------------------------------------------------------
local function refreshSurfaceFilter()
	filterDirty = false
	local list = {}
	for surface in pairs(surfaces) do
		list[#list + 1] = surface
	end
	if Config.IncludeTerrain then
		list[#list + 1] = Workspace.Terrain
	end
	surfaceList = list
	downParams.FilterDescendantsInstances = list
end

-- Returns (data | nil, usedRaycast)
local function evaluateCell(cx, cz, originY)
	local seed = (cx * 73856093 + cz * 19349663 + Config.Seed * 83492791) % 2147483647
	local r = Random.new(seed)
	local noise = math.noise(cx * P.ClusterScale + 0.37, cz * P.ClusterScale + 0.61, (Config.Seed % 97) * 0.1 + 0.13)
	local cluster = math.clamp(0.5 + noise * 1.8, 0, 1)
	local chance = P.Coverage * (0.3 + cluster * 1.4)

	local x = (cx + r:NextNumber(0.15, 0.85)) * P.CellSize
	local z = (cz + r:NextNumber(0.15, 0.85)) * P.CellSize
	local roll = r:NextNumber()
	local sizeRoll = r:NextNumber()
	local yaw = r:NextNumber(0, math.pi * 2)

	if roll > chance or #surfaceList == 0 then
		return nil, false
	end

	local result = Workspace:Raycast(
		Vector3.new(x, originY + P.RayStartAbove, z),
		Vector3.new(0, -P.RayLength, 0),
		downParams
	)
	if not result or result.Normal.Y < P.MinNormalY then
		return nil, true
	end

	local instance = result.Instance
	local wetness = Config.EffectiveWetness(instance)
	if wetness < P.MinWetness or roll > chance * (wetness ^ 1.5) then
		return nil, true
	end

	local radius = P.MinRadius + (P.MaxRadius - P.MinRadius) * (sizeRoll ^ 2) * (0.6 + 0.6 * wetness)
	radius = math.min(radius, P.MaxRadius)

	-- keep the puddle on the part (no overhang past the edge)
	if not instance:IsA("Terrain") then
		local partCF = instance.CFrame
		if result.Normal:Dot(partCF.UpVector) > 0.99 then
			local localPosition = partCF:PointToObjectSpace(result.Position)
			local margin = math.min(
				instance.Size.X / 2 - math.abs(localPosition.X),
				instance.Size.Z / 2 - math.abs(localPosition.Z)
			)
			local fit = margin / 1.5
			if fit < P.MinRadius then
				return nil, true
			end
			radius = math.min(radius, fit)
		end
	end

	if P.RequireSkyExposure then
		local blocked = Workspace:Raycast(
			result.Position + result.Normal * 0.3,
			Vector3.new(0, P.SkyCheckHeight, 0),
			skyParams
		)
		if blocked then
			return nil, true
		end
	end

	return {
		position = result.Position,
		normal = result.Normal,
		radius = radius,
		yaw = yaw,
		surface = instance,
		rng = r,
	}, true
end

local offsetsCache = {}

local function getOffsets(cellRadius)
	local list = offsetsCache[cellRadius]
	if list then
		return list
	end
	list = {}
	for dx = -cellRadius, cellRadius do
		for dz = -cellRadius, cellRadius do
			local d2 = dx * dx + dz * dz
			if d2 <= cellRadius * cellRadius then
				list[#list + 1] = { dx = dx, dz = dz, d2 = d2 }
			end
		end
	end
	table.sort(list, function(a, b)
		return a.d2 < b.d2
	end)
	offsetsCache[cellRadius] = list
	return list
end

local function stepPuddles()
	if not P.Enabled or not Q then
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end

	if filterDirty then
		refreshSurfaceFilter()
	end
	if fullReset then
		fullReset = false
		resetPuddles(false)
		dirty = true
	end
	if clearEmpty then
		clearEmpty = false
		for key, value in pairs(cells) do
			if value == false then
				cells[key] = nil
			end
		end
		dirty = true
	end

	local cameraPosition = camera.CFrame.Position
	local cellSize = P.CellSize
	local cameraCX = math.floor(cameraPosition.X / cellSize)
	local cameraCZ = math.floor(cameraPosition.Z / cellSize)
	if not dirty and cameraCX == lastCX and cameraCZ == lastCZ then
		return
	end
	dirty = false
	lastCX = cameraCX
	lastCZ = cameraCZ

	local range = Q.PuddleRange
	local releaseRange = range + cellSize * 1.5
	local releaseSq = releaseRange * releaseRange

	-- forget cells that left the range
	for key, value in pairs(cells) do
		local cx = math.floor(key / KEY_STRIDE) - KEY_OFFSET
		local cz = key % KEY_STRIDE - KEY_OFFSET
		local dx = (cx + 0.5) * cellSize - cameraPosition.X
		local dz = (cz + 0.5) * cellSize - cameraPosition.Z
		if dx * dx + dz * dz > releaseSq then
			if value then
				releasePuddle(value)
			end
			cells[key] = nil
		end
	end

	-- evaluate new cells, nearest first
	local rangeSq = range * range
	local budget = Q.CellBudget
	local offsets = getOffsets(math.ceil(range / cellSize))
	for _, offset in ipairs(offsets) do
		local cx = cameraCX + offset.dx
		local cz = cameraCZ + offset.dz
		local key = (cx + KEY_OFFSET) * KEY_STRIDE + (cz + KEY_OFFSET)
		if cells[key] == nil then
			local dx = (cx + 0.5) * cellSize - cameraPosition.X
			local dz = (cz + 0.5) * cellSize - cameraPosition.Z
			if dx * dx + dz * dz <= rangeSq then
				if not canAcquirePuddle() then
					break
				end
				local data, usedRaycast = evaluateCell(cx, cz, cameraPosition.Y)
				if data then
					local puddle = acquirePuddle()
					if puddle then
						puddle.key = key
						buildPuddle(puddle, data)
						cells[key] = puddle
					end
				else
					cells[key] = false
				end
				if usedRaycast then
					budget = budget - 1
					if budget <= 0 then
						dirty = true -- continue on the next tick
						break
					end
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- RIPPLE POOL
----------------------------------------------------------------------
local function newRipple()
	local part = Instance.new("Part")
	part.Name = "Ripple"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(RIPPLE_PART_DIAMETER, 0.02, RIPPLE_PART_DIAMETER)

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = RIP.PixelsPerStud
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.Parent = part

	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(0, 0)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = RIP.Color
	stroke.Thickness = RIP.Thickness
	stroke.Transparency = 1
	stroke.Parent = frame

	return {
		part = part,
		frame = frame,
		stroke = stroke,
		tweens = {},
		token = 0,
		owner = nil,
		generation = 0,
	}
end

local function releaseRipple(ripple)
	if not activeRipples[ripple] then
		return
	end
	activeRipples[ripple] = nil
	for _, tween in ipairs(ripple.tweens) do
		tween:Cancel()
	end
	ripple.tweens = {}
	ripple.token = -1
	ripple.part.Parent = nil
	rippleActive = rippleActive - 1
	local owner = ripple.owner
	if owner and owner.generation == ripple.generation then
		owner.ripples = owner.ripples - 1
	end
	ripple.owner = nil
	ripplePool[#ripplePool + 1] = ripple
end

local function resetRipples(destroyPool)
	for ripple in pairs(activeRipples) do
		releaseRipple(ripple)
	end
	if destroyPool then
		for _, ripple in ipairs(ripplePool) do
			ripple.part:Destroy()
		end
		ripplePool = {}
		rippleCreated = 0
	end
end

local function trySpawnRipple()
	local count = #activeList
	if count == 0 or rippleActive >= Q.MaxRipples then
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local cameraPosition = camera.CFrame.Position

	-- bias toward puddles that are closer to the camera
	local a = activeList[rng:NextInteger(1, count)]
	local b = activeList[rng:NextInteger(1, count)]
	local puddle = a
	if (b.cf.Position - cameraPosition).Magnitude < (a.cf.Position - cameraPosition).Magnitude then
		puddle = b
	end
	if puddle.ripples >= Q.MaxRipplesPerPuddle or #puddle.blobs == 0 then
		return
	end

	local large = rng:NextNumber() < RIP.LargeChance
	local sizeRange = large and RIP.LargeSize or RIP.SmallSize
	local lifeRange = large and RIP.LargeLife or RIP.SmallLife
	local diameter = rng:NextNumber(sizeRange.Min, sizeRange.Max)
	local life = rng:NextNumber(lifeRange.Min, lifeRange.Max)

	local now = os.clock()
	local chosen = nil
	for _ = 1, 3 do
		local blob = puddle.blobs[rng:NextInteger(1, #puddle.blobs)]
		local limit = math.min(blob.rx, blob.rz)
		local size = math.min(diameter, limit * 1.5)
		local usable = math.max(1 - (size / 2) / limit, 0.15)
		local angle = rng:NextNumber(0, math.pi * 2)
		local distance = math.sqrt(rng:NextNumber()) * usable
		local localPosition = blob.cf * Vector3.new(
			blob.rx * distance * math.cos(angle),
			0,
			blob.rz * distance * math.sin(angle)
		)

		local free = true
		local i = 1
		while i <= #puddle.slots do
			local slot = puddle.slots[i]
			if slot.expires < now then
				table.remove(puddle.slots, i)
			else
				local dx = slot.x - localPosition.X
				local dz = slot.z - localPosition.Z
				local minimum = (slot.r + size / 2) * 0.9
				if dx * dx + dz * dz < minimum * minimum then
					free = false
				end
				i = i + 1
			end
		end

		if free then
			chosen = localPosition
			diameter = size
			break
		end
	end
	if not chosen then
		return
	end

	local ripple = table.remove(ripplePool)
	if not ripple then
		ripple = newRipple()
		rippleCreated = rippleCreated + 1
	end

	rippleToken = rippleToken + 1
	local token = rippleToken
	ripple.token = token
	ripple.owner = puddle
	ripple.generation = puddle.generation
	activeRipples[ripple] = true
	rippleActive = rippleActive + 1
	puddle.ripples = puddle.ripples + 1
	puddle.slots[#puddle.slots + 1] = { x = chosen.X, z = chosen.Z, r = diameter / 2, expires = now + life }

	local fraction = math.clamp(diameter / RIPPLE_PART_DIAMETER, 0.05, 1)
	ripple.part.CFrame = puddle.cf * CFrame.new(chosen.X, RIPPLE_HEIGHT, chosen.Z)
	ripple.frame.Size = UDim2.fromScale(fraction * 0.12, fraction * 0.12)
	ripple.stroke.Transparency = RIP.StartTransparency
	ripple.part.Parent = rippleFolder

	local sizeTween = TweenService:Create(
		ripple.frame,
		TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = UDim2.fromScale(fraction, fraction) }
	)
	local fadeTween = TweenService:Create(
		ripple.stroke,
		TweenInfo.new(life, Enum.EasingStyle.Sine, Enum.EasingDirection.In),
		{ Transparency = 1 }
	)
	ripple.tweens = { sizeTween, fadeTween }
	sizeTween:Play()
	fadeTween:Play()

	task.delay(life + 0.05, function()
		if ripple.token == token then
			releaseRipple(ripple)
		end
	end)
end

----------------------------------------------------------------------
-- QUALITY
----------------------------------------------------------------------
local function platformDefault()
	local auto = Config.AutoQuality
	if GuiService:IsTenFootInterface() then
		return auto.Console
	end
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return auto.Mobile
	end
	return auto.Desktop
end

local function graphicsCap()
	local ok, level = pcall(function()
		return UserSettings().GameSettings.SavedQualityLevel.Value
	end)
	if not ok or type(level) ~= "number" or level <= 0 then
		return nil
	end
	if level <= 3 then
		return "Low"
	elseif level <= 6 then
		return "Medium"
	elseif level <= 8 then
		return "High"
	end
	return "Ultra"
end

local function resolveAutoQuality()
	local base = platformDefault()
	local cap = graphicsCap()
	if cap and indexOf(cap) < indexOf(base) then
		base = cap
	end
	return base
end

local function setQuality(name)
	local preset = Config.Presets[name]
	if not preset then
		warn("[WetSurface] Unknown quality preset: " .. tostring(name))
		return
	end
	if name == qualityName then
		return
	end
	resetRipples(true)
	resetPuddles(true)
	qualityName = name
	Q = preset
	applyPostFX()
	dirty = true
	debugLog("quality ->", name)
	buildBackdrop() -- may yield on first use, keep it last
end

local function applyDesiredQuality()
	local desired = Workspace:GetAttribute("WetSurfaceQuality")
	if type(desired) ~= "string" or desired == "" then
		desired = Config.Quality
	end
	if desired == "Auto" then
		autoMode = true
		autoQuality = resolveAutoQuality()
		setQuality(autoQuality)
	else
		autoMode = false
		setQuality(desired)
	end
end

----------------------------------------------------------------------
-- SURFACE TAGS
----------------------------------------------------------------------
local function onSurfaceAdded(instance)
	if not instance:IsA("BasePart") or instance:IsA("Terrain") or surfaces[instance] then
		return
	end
	surfaces[instance] = true
	surfaceConnections[instance] = instance:GetAttributeChangedSignal("Wetness"):Connect(function()
		fullReset = true
	end)
	filterDirty = true
	clearEmpty = true
end

local function onSurfaceRemoved(instance)
	if not surfaces[instance] then
		return
	end
	surfaces[instance] = nil
	local connection = surfaceConnections[instance]
	if connection then
		connection:Disconnect()
		surfaceConnections[instance] = nil
	end
	filterDirty = true
	for key, value in pairs(cells) do
		if value and value.surface == instance then
			releasePuddle(value)
			cells[key] = nil
		end
	end
end

CollectionService:GetInstanceAddedSignal(Config.SurfaceTag):Connect(onSurfaceAdded)
CollectionService:GetInstanceRemovedSignal(Config.SurfaceTag):Connect(onSurfaceRemoved)
for _, tagged in ipairs(CollectionService:GetTagged(Config.SurfaceTag)) do
	onSurfaceAdded(tagged)
end

Workspace:GetAttributeChangedSignal("WetnessScale"):Connect(function()
	fullReset = true
end)
Workspace:GetAttributeChangedSignal("WetSurfaceQuality"):Connect(applyDesiredQuality)

----------------------------------------------------------------------
-- LOOPS (all timer based, nothing runs per frame except a frame counter)
----------------------------------------------------------------------
RunService.Heartbeat:Connect(function()
	totalFrames = totalFrames + 1
end)

-- puddle streaming
task.spawn(function()
	while true do
		local ok, err = pcall(stepPuddles)
		if not ok then
			warn("[WetSurface] puddle step failed: " .. tostring(err))
		end
		task.wait(Config.UpdateInterval)
	end
end)

-- ripples / rain impacts at random intervals
task.spawn(function()
	while true do
		local interval = 0.5
		if Q and Q.RipplesPerSecond > 0 then
			interval = (1 / Q.RipplesPerSecond) * rng:NextNumber(0.5, 1.5)
		end
		task.wait(interval)
		if Q then
			local ok, err = pcall(trySpawnRipple)
			if not ok then
				warn("[WetSurface] ripple failed: " .. tostring(err))
			end
		end
	end
end)

-- automatic downgrade when the frame rate stays low
task.spawn(function()
	local auto = Config.AutoQuality
	task.wait(auto.WarmupSeconds)
	local lastFrames = totalFrames
	local lastTime = os.clock()
	while true do
		task.wait(auto.SampleSeconds)
		local now = os.clock()
		local elapsed = now - lastTime
		local fps = (totalFrames - lastFrames) / elapsed
		lastFrames = totalFrames
		lastTime = now
		-- elapsed far above the sample length means the app was backgrounded: ignore
		if autoMode and auto.AllowDowngrade and elapsed < auto.SampleSeconds * 1.6 and fps < auto.MinFps then
			local index = indexOf(autoQuality)
			if index and index > 1 then
				autoQuality = QUALITY_ORDER[index - 1]
				debugLog("low fps (" .. string.format("%.0f", fps) .. "), downgrading to", autoQuality)
				setQuality(autoQuality)
			end
		end
	end
end)

----------------------------------------------------------------------
-- DEBUG OVERLAY
----------------------------------------------------------------------
local debugStarted = false

local function startDebugOverlay()
	if debugStarted then
		return
	end
	debugStarted = true

	local gui = Instance.new("ScreenGui")
	gui.Name = "WetSurfaceDebug"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1000
	gui.Parent = player:WaitForChild("PlayerGui")

	local label = Instance.new("TextLabel")
	label.Position = UDim2.new(0, 8, 1, -120)
	label.Size = UDim2.fromOffset(260, 110)
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.BackgroundTransparency = 0.45
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Font = Enum.Font.Code
	label.TextSize = 14
	label.Parent = gui

	task.spawn(function()
		local lastFrames = totalFrames
		while true do
			task.wait(1)
			local fps = totalFrames - lastFrames
			lastFrames = totalFrames
			local surfaceCount = 0
			for _ in pairs(surfaces) do
				surfaceCount = surfaceCount + 1
			end
			label.Text = string.format(
				" quality  %s%s\n fps      %d\n surfaces %d\n puddles  %d / %d (pool %d)\n ripples  %d / %d\n cells    %d",
				tostring(qualityName),
				autoMode and " (auto)" or "",
				fps,
				surfaceCount,
				#activeList,
				Q and Q.MaxPuddles or 0,
				#puddlePool,
				rippleActive,
				Q and Q.MaxRipples or 0,
				(function()
					local n = 0
					for _ in pairs(cells) do
						n = n + 1
					end
					return n
				end)()
			)
		end
	end)
end

if Config.Debug or Workspace:GetAttribute("WetSurfaceDebug") == true then
	startDebugOverlay()
end
Workspace:GetAttributeChangedSignal("WetSurfaceDebug"):Connect(function()
	if Workspace:GetAttribute("WetSurfaceDebug") == true then
		startDebugOverlay()
	end
end)


----------------------------------------------------------------------
-- CLIENT-SIDE SURFACE WETTING & AUTO-TAGGING (thay cho Server script)
----------------------------------------------------------------------
local SURFACE = Config.Surface
local originals = {}
local activeTweens = {}
local wetConnections = {}

local function cancelSurfaceTweens(part)
	local list = activeTweens[part]
	if list then
		for _, tween in ipairs(list) do
			tween:Cancel()
		end
		activeTweens[part] = nil
	end
end

local function snapshotSurface(part)
	local textures = {}
	for _, child in ipairs(part:GetChildren()) do
		if child:IsA("Decal") then
			textures[#textures + 1] = { instance = child, transparency = child.Transparency }
		end
	end
	originals[part] = {
		Color = part.Color,
		Reflectance = part.Reflectance,
		Material = part.Material,
		Textures = textures,
	}
end

local function computeDefaultWetness(part)
	local position = part.Position
	local noise = math.noise(
		position.X * SURFACE.NoiseScale + 0.37,
		position.Z * SURFACE.NoiseScale + 0.61,
		(Config.Seed % 97) * 0.1 + 0.13
	)
	return math.clamp(SURFACE.DefaultWetness + noise * 2 * SURFACE.WetnessVariation, SURFACE.MinWetness, 1)
end

local function applySurfaceWetness(part, wetness, animate)
	local original = originals[part]
	if not original then return end

	local h, s, v = original.Color:ToHSV()
	local color = Color3.fromHSV(
		h,
		math.clamp(s * (1 + SURFACE.SaturationBoost * wetness), 0, 1),
		v * (1 - SURFACE.MaxDarken * wetness)
	)
	local wetReflectance = math.max(SURFACE.WetReflectance, original.Reflectance)
	local reflectance = original.Reflectance + (wetReflectance - original.Reflectance) * wetness

	local override = SURFACE.MaterialOverrides[original.Material]
	if override and wetness >= SURFACE.MaterialThreshold then
		part.Material = override
	else
		part.Material = original.Material
	end

	cancelSurfaceTweens(part)

	local goals = {}
	for _, entry in ipairs(original.Textures) do
		if entry.instance.Parent then
			local fadeTo = math.max(SURFACE.TextureFadeTo, entry.transparency)
			goals[#goals + 1] = {
				instance = entry.instance,
				transparency = entry.transparency + (fadeTo - entry.transparency) * wetness,
			}
		end
	end

	if animate then
		local info = TweenInfo.new(SURFACE.TweenTime, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		local tweens = { TweenService:Create(part, info, { Color = color, Reflectance = reflectance }) }
		for _, goal in ipairs(goals) do
			tweens[#tweens + 1] = TweenService:Create(goal.instance, info, { Transparency = goal.transparency })
		end
		activeTweens[part] = tweens
		for _, tween in ipairs(tweens) do
			tween:Play()
		end
	else
		part.Color = color
		part.Reflectance = reflectance
		for _, goal in ipairs(goals) do
			goal.instance.Transparency = goal.transparency
		end
	end
end

local function registerWetLook(part)
	if not part:IsA("BasePart") or part:IsA("Terrain") or originals[part] then return end
	snapshotSurface(part)
	if type(part:GetAttribute("Wetness")) ~= "number" then
		part:SetAttribute("Wetness", computeDefaultWetness(part))
	end
	applySurfaceWetness(part, Config.EffectiveWetness(part), false)
	wetConnections[part] = part:GetAttributeChangedSignal("Wetness"):Connect(function()
		applySurfaceWetness(part, Config.EffectiveWetness(part), true)
	end)
end

local function unregisterWetLook(part)
	local original = originals[part]
	if not original then return end
	cancelSurfaceTweens(part)
	local conn = wetConnections[part]
	if conn then
		conn:Disconnect()
		wetConnections[part] = nil
	end
	if part.Parent then
		part.Color = original.Color
		part.Reflectance = original.Reflectance
		part.Material = original.Material
		for _, entry in ipairs(original.Textures) do
			if entry.instance.Parent then
				entry.instance.Transparency = entry.transparency
			end
		end
	end
	originals[part] = nil
end

local function tagIfPart(inst)
	if inst:IsA("BasePart") and not inst:IsA("Terrain") then
		CollectionService:AddTag(inst, Config.SurfaceTag)
	end
end

if type(Workspace:GetAttribute("WetnessScale")) ~= "number" then
	Workspace:SetAttribute("WetnessScale", SURFACE.GlobalScale)
end

CollectionService:GetInstanceAddedSignal(Config.SurfaceTag):Connect(registerWetLook)
CollectionService:GetInstanceRemovedSignal(Config.SurfaceTag):Connect(unregisterWetLook)

Workspace:GetAttributeChangedSignal("WetnessScale"):Connect(function()
	for part in pairs(originals) do
		applySurfaceWetness(part, Config.EffectiveWetness(part), true)
	end
end)

for _, name in ipairs(Config.AutoTagNames) do
	local found = Workspace:FindFirstChild(name)
	if found then tagIfPart(found) end
end

local autoFolder = Workspace:FindFirstChild(Config.AutoTagFolderName)
if autoFolder then
	for _, descendant in ipairs(autoFolder:GetDescendants()) do
		tagIfPart(descendant)
	end
	autoFolder.DescendantAdded:Connect(tagIfPart)
end

for _, tagged in ipairs(CollectionService:GetTagged(Config.SurfaceTag)) do
	registerWetLook(tagged)
end

----------------------------------------------------------------------
-- START
----------------------------------------------------------------------
applyDesiredQuality()
