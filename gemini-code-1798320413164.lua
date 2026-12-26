-- Pursuer (Die of Death) - Single LocalScript
-- Place in: StarterPlayer > StarterPlayerScripts
-- Works with R6 and R15.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer

---------------- ASSETS (IDs)
local SOUNDS = {
	Theme = "rbxassetid://91917391484676",
	Swing = "rbxassetid://104795204929631",
	SwingHit = "rbxassetid://78772684401169",
	CleaveStart = "rbxassetid://112563457834677",
	CleaveEnd = "rbxassetid://124432822220661",
	CleaveHit = "rbxassetid://139102280595156",
	Howl = "rbxassetid://86681463040934",
	Stalk = "rbxassetid://128264494330925",
	LungeStart = "rbxassetid://103169549651813",
	LungeDash = "rbxassetid://112563457834677",
	LungeEnd = "rbxassetid://124432822220661",
	LungeHit = "rbxassetid://139102280595156",
	Chomp = "rbxassetid://74098301778360",
}

local ICONS = {
	Swing = "80256289333280",
	Cleave = "110046101173771",
	Howl = "123695886089664",
	Stalk = "109770035377547",
	Unshroud = "134488812630632",
	Lunge = "118832054251830",
	Chomp = "99438682248174",
}

local SWORD_MESH_ID = "15827788273"
local STALK_ARROW_DECAL_ID = "1034092667"
local HOWL_WIND_MESH_ID = "2913878791"
local THEME_PITCH = 1.42

local DARK_HEART_BLACK = Color3.fromRGB(16, 16, 20)
local DARK_HEART_GLOW = Color3.fromRGB(65, 22, 32)
local BLEED_RED = Color3.fromRGB(225, 45, 55)
local HOWL_RED = Color3.fromRGB(255, 55, 55)
local HITBOX_RED = Color3.fromRGB(255, 65, 65)
local WIND_WHITE = Color3.new(1, 1, 1)
local UI_OUTLINE_COLOR = Color3.fromRGB(42, 82, 62)
local UI_PANEL_BG = Color3.fromRGB(24, 28, 26)
local UI_BUTTON_BG = Color3.fromRGB(34, 42, 38)

---------------- TUNING
local WALK_SPEED = 8.75
local SPRINT_SPEED = 27.5
local STALK_SPEED = 36.0
local STALK_NEARBY_SPEED = 30.0
local STALK_UNDERGROUND_OFFSET = -2.2
local STALK_WINDUP_DURATION = 3.0
local HOWL_EFFECT_LINGER_DURATION = 1.65

local COOLDOWN = {
	Swing = 0.9,
	Cleave = 22,
	Howl = 20,
	StalkInitial = 5,
	StalkAfter = 25,
	Lunge = 22,
	Chomp = 20,
}

local CLEAVE_HIT_ENDLAG = 0.35
local CLEAVE_MISS_ENDLAG = 1.25

local SWING_REACH_WIDTH = 4.2
local SWING_REACH_HEIGHT = 5.0
local SWING_REACH_LENGTH = 7.2
local SWING_REACH_OFFSET = 3.8

local CLEAVE_HITBOX_HEIGHT = 2.2
local LUNGE_HITBOX_HEIGHT = 2.2
local CHOMP_HITBOX_BITE_SIZE = Vector3.new(6.8, 5.2, 8.6)
local CHOMP_HITBOX_BITE_OFFSET = 4.4
local CHOMP_HITBOX_FOLLOW_SIZE = Vector3.new(7.2, 5.4, 9.2)
local CHOMP_HITBOX_FOLLOW_OFFSET = 4.8
local HOWL_RADIUS = 60

local TELEPORT_LINGER_TIME = 0.24
local WALKFLING_SPEED = 5200
local WALKFLING_SPIN = 4200
local TARGET_FLUNG_SPEED = 90
local WALKFLING_DIRS = {
	Vector3.new(1, -0.05, 0),
	Vector3.new(-1, -0.05, 0),
	Vector3.new(0, -0.05, 1),
	Vector3.new(0, -0.05, -1),
	Vector3.new(1, -0.05, 1),
	Vector3.new(-1, -0.05, -1),
}

---------------- STATE
local isBusy = false
local isSprinting = false
local isStalking = false
local hasUsedStalkOnce = false
local activeStrikes = 0
local sprintLockedUntil = 0
local flatSpeedDelta = 0
local speedMultiplier = 1
local themeMuted = false
local showHitboxes = false

local cooldowns = {}
local readyAt = {}
local recentAbilitySounds = {}

local bleedTargets = setmetatable({}, { __mode = "k" })
local targetHighlights = setmetatable({}, { __mode = "k" })
local disabledMotor6Ds = {}
local hiddenPartsCache = {}

local pursuerSword = nil
local pursuerSwordWeld = nil
local currentThemeSound = nil
local safePositionCFrame = nil
local stalkArrowModel = nil

local BACK_SWORD_C0 = CFrame.new(0, 0.1, 0.65)
	* CFrame.Angles(0, 0, math.rad(45))
	* CFrame.Angles(0, math.rad(45), 0)
	* CFrame.Angles(0, math.rad(90), 0)
	* CFrame.Angles(0, math.rad(90), 0)
local HAND_SWORD_C0 = CFrame.new(0, -0.15, -1.55) * CFrame.Angles(0, math.rad(90), math.rad(-15))
local CLEAVE_LUNGE_HAND_SWORD_C0 = CFrame.new(0, -1.6, -1.55)
	* CFrame.Angles(0, math.rad(90), math.rad(-15))
	* CFrame.Angles(0, 0, math.rad(90))
	* CFrame.Angles(0, 0, math.rad(180))

---------------- HELPERS
local function body()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if hum and root and hum.Health > 0 and root:IsA("BasePart") then
		return char, hum, root
	end
	return nil, nil, nil
end

local function recoverCharacterState(char, hum, root, targetCf)
	if hum and hum.Parent then
		hum.PlatformStand = false
		hum.Sit = false
		if hum.Health > 0 and hum:GetState() ~= Enum.HumanoidStateType.Running then
			hum:ChangeState(Enum.HumanoidStateType.Running)
		end
	end
	if root and root.Parent then
		root.Anchored = false
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		if targetCf and char and char.Parent then
			root.CFrame = targetCf
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		if hum and hum.Parent then
			camera.CameraSubject = hum
		end
	end
end

local function getRootPart(model)
	if not model then return nil end
	local p = model:FindFirstChild("HumanoidRootPart")
		or model:FindFirstChild("Torso")
		or model:FindFirstChild("UpperTorso")
	if p and p:IsA("BasePart") then
		return p
	end
	return nil
end

local function getGroundYAt(pos, ignoreInstances)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local filters = {}
	if player.Character then
		table.insert(filters, player.Character)
	end
	if stalkArrowModel then
		table.insert(filters, stalkArrowModel)
	end
	for _, item in workspace:GetChildren() do
		if item:IsA("Model") and item:FindFirstChildOfClass("Humanoid") then
			table.insert(filters, item)
		end
	end
	if ignoreInstances then
		for _, inst in ignoreInstances do
			if inst then
				table.insert(filters, inst)
			end
		end
	end
	params.FilterDescendantsInstances = filters
	local hit = workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -35, 0), params)
	if hit then
		return hit.Position.Y
	end
	return pos.Y
end

local function getFlatForwardDir(root)
	if root and root.Parent then
		local look = root.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.05 then
			return flat.Unit
		end
	end
	local cam = workspace.CurrentCamera
	if cam then
		local camLook = cam.CFrame.LookVector
		local camFlat = Vector3.new(camLook.X, 0, camLook.Z)
		if camFlat.Magnitude > 0.05 then
			return camFlat.Unit
		end
	end
	return Vector3.new(0, 0, -1)
end

local function isValidTarget(model)
	if not model or model == player.Character or not model:IsA("Model") then return false end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local r = getRootPart(model)
	return hum ~= nil and hum.Health > 0 and r ~= nil
end

local function getAllTargets()
	local list = {}
	for _, item in workspace:GetChildren() do
		if isValidTarget(item) then
			table.insert(list, item)
		end
	end
	return list
end

local function updateHitboxBox(box, cf, size)
	if not showHitboxes then
		if box and box.Parent then
			box:Destroy()
		end
		return nil
	end
	if not box or not box.Parent then
		box = Instance.new("Part")
		box.Name = "PursuerActiveHitbox"
		box.Color = HITBOX_RED
		box.Material = Enum.Material.Neon
		box.Transparency = 0.65
		box.Anchored = true
		box.CanCollide = false
		box.CanQuery = false
		box.CanTouch = false
		box.Parent = workspace
	end
	box.Size = size
	box.CFrame = cf
	return box
end

local function destroyHitboxBox(box)
	if box and box.Parent then
		box:Destroy()
	end
end

local function destroyHitboxList(boxList)
	for i, box in pairs(boxList) do
		destroyHitboxBox(box)
		boxList[i] = nil
	end
end

local function isPointInOrientedBox(point, boxCf, boxSize)
	local localPt = boxCf:PointToObjectSpace(point)
	return math.abs(localPt.X) <= (boxSize.X * 0.5)
		and math.abs(localPt.Y) <= (boxSize.Y * 0.5)
		and math.abs(localPt.Z) <= (boxSize.Z * 0.5)
end

local function setModelHighlight(model, color, duration)
	if not model or not model.Parent then return end
	local hl = targetHighlights[model]
	if not hl or not hl.Parent then
		hl = Instance.new("Highlight")
		hl.Name = "PursuerTargetHighlight"
		hl.Adornee = model
		hl.Parent = model
		targetHighlights[model] = hl
	end
	hl.FillColor = color
	hl.OutlineColor = color
	hl.FillTransparency = 0.35
	hl.OutlineTransparency = 0
	hl.Enabled = true

	if duration and duration > 0 then
		task.delay(duration, function()
			if hl and hl.Parent and hl.FillColor == color then
				hl:Destroy()
				if targetHighlights[model] == hl then
					targetHighlights[model] = nil
				end
			end
		end)
	end
end

local function playSound(soundId, parentOrPos, volume, looped)
	if not soundId or soundId == "" then return nil end
	local guiParent = player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui")
	local parentInstance = guiParent
	local anchorPart = nil

	if typeof(parentOrPos) == "Instance" and parentOrPos.Parent then
		parentInstance = parentOrPos
	elseif typeof(parentOrPos) == "Vector3" then
		anchorPart = Instance.new("Part")
		anchorPart.Name = "PursuerSoundAnchor"
		anchorPart.Size = Vector3.new(0.2, 0.2, 0.2)
		anchorPart.Position = parentOrPos
		anchorPart.Anchored = true
		anchorPart.Transparency = 1
		anchorPart.CanCollide = false
		anchorPart.CanQuery = false
		anchorPart.CanTouch = false
		anchorPart.Parent = workspace
		parentInstance = anchorPart
		Debris:AddItem(anchorPart, 5)
	end

	local s = Instance.new("Sound")
	s.SoundId = soundId
	s.Volume = volume or 1.4
	s.Looped = looped == true
	s.RollOffMaxDistance = 300
	s.Parent = parentInstance
	if not s.Looped then
		s.Ended:Connect(function()
			if s and s.Parent then
				s:Destroy()
			end
			if anchorPart and anchorPart.Parent then
				anchorPart:Destroy()
			end
		end)
		Debris:AddItem(s, 15)
	end
	s:Play()
	return s
end

local function playAbilitySoundOnce(dedupeKey, soundId, parentOrPos, volume, windowSeconds)
	local now = os.clock()
	local lockUntil = recentAbilitySounds[dedupeKey] or 0
	if now < lockUntil then
		return nil
	end
	recentAbilitySounds[dedupeKey] = now + (windowSeconds or 0.35)
	return playSound(soundId, parentOrPos, volume, false)
end

-- Plays hit sound directly on PlayerGui so spatial roll-off or character teleport/fling never swallows M1, Cleave, or Lunge hits
local function playHitSound(soundId, volume)
	if not soundId or soundId == "" then return end
	local guiParent = player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui")
	local s = Instance.new("Sound")
	s.SoundId = soundId
	s.Volume = volume or 2.2
	s.Looped = false
	s.Parent = guiParent
	s.Ended:Connect(function()
		if s and s.Parent then
			s:Destroy()
		end
	end)
	Debris:AddItem(s, 10)
	s:Play()
end

---------------- STALK DIRECTION ARROW (DECAL)
local function destroyStalkArrow()
	if stalkArrowModel and stalkArrowModel.Parent then
		stalkArrowModel:Destroy()
	end
	stalkArrowModel = nil
end

local function updateStalkArrow(root)
	if not isStalking or not root or not root.Parent then
		destroyStalkArrow()
		return
	end
	if not stalkArrowModel or not stalkArrowModel.Parent then
		local m = Instance.new("Model")
		m.Name = "PursuerStalkArrow"
		m.Parent = workspace

		local plate = Instance.new("Part")
		plate.Name = "ArrowDecalPlate"
		plate.Size = Vector3.new(4.2, 0.08, 4.2)
		plate.Transparency = 1
		plate.Anchored = true
		plate.CanCollide = false
		plate.CanQuery = false
		plate.CanTouch = false
		plate.Parent = m

		local decal = Instance.new("Decal")
		decal.Name = "ArrowDecal"
		decal.Texture = "rbxassetid://" .. STALK_ARROW_DECAL_ID
		decal.Face = Enum.NormalId.Top
		decal.Parent = plate

		stalkArrowModel = m
	end

	local plate = stalkArrowModel:FindFirstChild("ArrowDecalPlate")
	if not plate then return end

	local dir = getFlatForwardDir(root)
	local groundY = getGroundYAt(root.Position)
	local basePos = Vector3.new(root.Position.X, groundY + 0.08, root.Position.Z) + dir * 5.2
	plate.CFrame = CFrame.lookAt(basePos, basePos + dir)
end

---------------- THEME SONG (PITCH ALWAYS 1.42, PAUSES IN STALK MODE)
local function syncThemePlayback(soundObj)
	local s = soundObj or currentThemeSound
	if not s or not s.Parent then return end
	s.Pitch = THEME_PITCH
	s.Volume = themeMuted and 0 or 0.6

	if isStalking then
		if s.IsPlaying then
			s:Pause()
		end
	else
		if s.TimePosition > 0 and not s.IsPlaying then
			s:Resume()
		elseif not s.IsPlaying then
			s:Play()
		end
	end
end

local function ensureTheme()
	if currentThemeSound and currentThemeSound.Parent then
		syncThemePlayback(currentThemeSound)
		return currentThemeSound
	end
	local s = Instance.new("Sound")
	s.Name = "PursuerTheme"
	s.SoundId = SOUNDS.Theme
	s.Pitch = THEME_PITCH
	s.Volume = themeMuted and 0 or 0.6
	s.Looped = true
	s.Parent = player:WaitForChild("PlayerGui")
	currentThemeSound = s
	if not isStalking then
		s:Play()
	end
	return s
end

RunService.Heartbeat:Connect(function()
	ensureTheme()
end)

---------------- DARK HEART SWORD ON BACK / HAND (SMOOTH GRAB, RETURN & BACK-LEFT ROTATION)
local function getTorsoPart(char)
	return char:FindFirstChild("Torso")
		or char:FindFirstChild("UpperTorso")
		or char:FindFirstChild("HumanoidRootPart")
end

local function getRightHandPart(char)
	return char:FindFirstChild("Right Arm")
		or char:FindFirstChild("RightHand")
		or char:FindFirstChild("RightLowerArm")
		or char:FindFirstChild("HumanoidRootPart")
end

local function createDarkHeartSword()
	local p = Instance.new("Part")
	p.Name = "PursuerDarkHeartSword"
	p.Size = Vector3.new(0.45, 0.45, 4.4)
	p.Color = DARK_HEART_BLACK
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true

	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = "rbxassetid://" .. SWORD_MESH_ID
	mesh.Scale = Vector3.new(1.15, 1.15, 1.15)
	mesh.Parent = p

	local light = Instance.new("PointLight")
	light.Color = DARK_HEART_GLOW
	light.Brightness = 0.8
	light.Range = 5
	light.Parent = p

	return p
end

local function equipSwordToBack(char)
	if pursuerSword and pursuerSword.Parent then
		pursuerSword:Destroy()
	end
	local torso = getTorsoPart(char)
	if not torso then return end

	local sword = createDarkHeartSword()
	sword.Parent = char

	local weld = Instance.new("Weld")
	weld.Part0 = torso
	weld.Part1 = sword
	weld.C0 = BACK_SWORD_C0
	weld.Parent = sword

	pursuerSword = sword
	pursuerSwordWeld = weld
end

local function ensureSwordExists(char)
	if not pursuerSword or not pursuerSword.Parent or not pursuerSwordWeld or not pursuerSwordWeld.Parent then
		equipSwordToBack(char)
	end
end

-- Rotates character backwards (pitch back / lean back) then left (yaw left) while smoothly moving sword between back and hand
local function playSwordBackLeftMotion(char, toHand, duration, handC0Override)
	local c, h, r = body()
	if not c or not h or not r or c ~= char then return end
	ensureSwordExists(char)

	local torso = getTorsoPart(char)
	local hand = getRightHandPart(char)
	local chosenHandC0 = handC0Override or HAND_SWORD_C0
	local targetPart = toHand and hand or torso
	local targetC0 = toHand and chosenHandC0 or BACK_SWORD_C0

	local baseCf = r.CFrame
	local lookFlat = Vector3.new(baseCf.LookVector.X, 0, baseCf.LookVector.Z)
	local baseYawCf = lookFlat.Magnitude > 0.05
		and CFrame.lookAt(Vector3.zero, lookFlat.Unit)
		or baseCf.Rotation
	local anchorPos = baseCf.Position

	local startSwordCf = pursuerSword and pursuerSword.Parent and pursuerSword.CFrame or (targetPart and targetPart.CFrame * targetC0 or baseCf)
	local dur = math.max(0.08, duration or 0.26)
	local elapsed = 0

	while elapsed < dur do
		local curC, curH, curR = body()
		if not curC or not curH or not curR or curC ~= char then break end

		local alpha = math.clamp(elapsed / dur, 0, 1)
		local backPhase = math.clamp(alpha / 0.55, 0, 1)
		local backCurve = math.sin(backPhase * math.pi)
		local leftPhase = math.clamp((alpha - 0.35) / 0.65, 0, 1)
		local smoothLeft = leftPhase * leftPhase * (3 - 2 * leftPhase)

		local backPitchDeg = -26 * backCurve
		local leftYawDeg = 42 * smoothLeft
		local backZOffset = 0.35 * backCurve

		curR.CFrame = CFrame.new(anchorPos)
			* baseYawCf
			* CFrame.Angles(0, math.rad(leftYawDeg), 0)
			* CFrame.Angles(math.rad(backPitchDeg), 0, 0)
			* CFrame.new(0, 0, backZOffset)
		curR.AssemblyLinearVelocity = Vector3.zero
		curR.AssemblyAngularVelocity = Vector3.zero

		if pursuerSword and pursuerSword.Parent and pursuerSwordWeld and pursuerSwordWeld.Parent and targetPart and targetPart.Parent then
			local swordAlpha = alpha * alpha * (3 - 2 * alpha)
			local goalWorldCf = targetPart.CFrame * targetC0
			pursuerSwordWeld.Part0 = targetPart
			pursuerSwordWeld.C0 = targetPart.CFrame:ToObjectSpace(startSwordCf:Lerp(goalWorldCf, swordAlpha))
		end

		elapsed += RunService.Heartbeat:Wait()
	end

	local endC, endH, endR = body()
	if endC and endH and endR and endC == char then
		endR.CFrame = CFrame.new(anchorPos) * baseYawCf
		endR.AssemblyLinearVelocity = Vector3.zero
		endR.AssemblyAngularVelocity = Vector3.zero
		if pursuerSword and pursuerSword.Parent and pursuerSwordWeld and pursuerSwordWeld.Parent and targetPart and targetPart.Parent then
			pursuerSwordWeld.Part0 = targetPart
			pursuerSwordWeld.C0 = targetC0
		end
	end
end

local function drawSwordSmoothly(char, duration, useBackLeftAnim, handC0Override)
	if useBackLeftAnim then
		playSwordBackLeftMotion(char, true, duration or 0.26, handC0Override)
		return
	end
	local hand = getRightHandPart(char)
	if not hand then return end
	ensureSwordExists(char)
	if pursuerSword and pursuerSwordWeld then
		pursuerSwordWeld.Part0 = hand
		pursuerSwordWeld.C0 = handC0Override or HAND_SWORD_C0
	end
end

local function sheatheSwordSmoothly(char, duration, useBackLeftAnim, handC0Override)
	if useBackLeftAnim then
		playSwordBackLeftMotion(char, false, duration or 0.44, handC0Override)
		return
	end
	local torso = getTorsoPart(char)
	if not torso then return end
	ensureSwordExists(char)
	if pursuerSword and pursuerSwordWeld then
		pursuerSwordWeld.Part0 = torso
		pursuerSwordWeld.C0 = BACK_SWORD_C0
	end
end

---------------- BLEED SYSTEM (STACKING + SPEED BOOST)
local function applyBleed(targetModel, extraSeconds)
	if not targetModel or not targetModel.Parent then return end
	local now = os.clock()
	local entry = bleedTargets[targetModel]
	if not entry then
		entry = { expiresAt = now + 5, stacks = 1, lastTickAt = now }
		bleedTargets[targetModel] = entry
	else
		local baseRemain = math.max(entry.expiresAt, now)
		entry.expiresAt = baseRemain + (extraSeconds or 5)
		entry.stacks += 1
	end
	setModelHighlight(targetModel, BLEED_RED, 5)
end

local function getActiveBleedBonusSpeed()
	local now = os.clock()
	local totalBonus = 0
	for model, entry in pairs(bleedTargets) do
		if entry and now < entry.expiresAt and model and model.Parent then
			totalBonus += 3.5 * math.max(1, entry.stacks)
		else
			bleedTargets[model] = nil
		end
	end
	return totalBonus
end

---------------- TELEPORT WALKFLING (KEEPS USER IN PLACE)
local function teleportFling(model, returnCFrame, power)
	local char, hum, root = body()
	local target = getRootPart(model)
	if not char or not hum or not root or not target or not target.Parent then return end

	activeStrikes += 1
	local anchorCf = returnCFrame or root.CFrame or safePositionCFrame

	local mult = power or 1
	local elapsed = 0
	local step = 0
	local initialPos = target.Position

	while elapsed < TELEPORT_LINGER_TIME do
		if not char.Parent or player.Character ~= char or not root.Parent or not target.Parent then
			break
		end
		step += 1
		local dir = WALKFLING_DIRS[(step - 1) % #WALKFLING_DIRS + 1].Unit
		root.CFrame = CFrame.new(target.Position)
		root.AssemblyLinearVelocity = dir * (WALKFLING_SPEED * mult)
		root.AssemblyAngularVelocity = Vector3.new(WALKFLING_SPIN, WALKFLING_SPIN, WALKFLING_SPIN) * mult

		if elapsed > 0.05 and (target.AssemblyLinearVelocity.Magnitude >= TARGET_FLUNG_SPEED or (target.Position - initialPos).Magnitude > 12) then
			break
		end
		elapsed += RunService.Heartbeat:Wait()
	end

	recoverCharacterState(char, hum, root, anchorCf)
	safePositionCFrame = anchorCf
	activeStrikes = math.max(0, activeStrikes - 1)
end

---------------- STALK / UNSHROUD (TOGGLE MOTOR6DS + HIDE PARTS/SWORD + SAFE UNDERGROUND)
local function setCharacterHiddenForStalk(char, hidden)
	if not char then return end
	if hidden then
		table.clear(hiddenPartsCache)
		for _, desc in char:GetDescendants() do
			if desc:IsA("BasePart") then
				hiddenPartsCache[desc] = {
					Transparency = desc.Transparency,
					LocalTransparencyModifier = desc.LocalTransparencyModifier,
					CanCollide = desc.CanCollide,
					CanTouch = desc.CanTouch,
					CastShadow = desc.CastShadow,
				}
				desc.Transparency = 1
				desc.LocalTransparencyModifier = 1
				desc.CanCollide = false
				desc.CanTouch = false
				desc.CastShadow = false
			elseif desc:IsA("Decal") or desc:IsA("Texture") then
				hiddenPartsCache[desc] = { Transparency = desc.Transparency }
				desc.Transparency = 1
			elseif desc:IsA("PointLight") or desc:IsA("SurfaceLight") or desc:IsA("SpotLight") then
				hiddenPartsCache[desc] = { Enabled = desc.Enabled }
				desc.Enabled = false
			elseif desc:IsA("ParticleEmitter") or desc:IsA("Trail") or desc:IsA("Beam") then
				hiddenPartsCache[desc] = { Enabled = desc.Enabled }
				desc.Enabled = false
			end
		end
	else
		for inst, props in pairs(hiddenPartsCache) do
			if inst and inst.Parent then
				if inst:IsA("BasePart") then
					inst.Transparency = props.Transparency
					inst.LocalTransparencyModifier = props.LocalTransparencyModifier or 0
					inst.CanCollide = props.CanCollide
					inst.CanTouch = props.CanTouch
					inst.CastShadow = props.CastShadow
				elseif inst:IsA("Decal") or inst:IsA("Texture") then
					inst.Transparency = props.Transparency
				elseif inst:IsA("Light") or inst:IsA("ParticleEmitter") or inst:IsA("Trail") or inst:IsA("Beam") then
					inst.Enabled = props.Enabled
				end
			end
		end
		table.clear(hiddenPartsCache)
	end
end

local function setStalkInvisibility(char, invisible)
	if not char then return end
	if invisible then
		table.clear(disabledMotor6Ds)
		for _, desc in char:GetDescendants() do
			if desc:IsA("Motor6D") and desc.Name ~= "RootJoint" and desc.Name ~= "Root" then
				disabledMotor6Ds[desc] = desc.Enabled
				desc.Enabled = false
			end
		end
		setCharacterHiddenForStalk(char, true)
	else
		for motor, prevEnabled in pairs(disabledMotor6Ds) do
			if motor and motor.Parent then
				motor.Enabled = prevEnabled
			end
		end
		table.clear(disabledMotor6Ds)
		setCharacterHiddenForStalk(char, false)
	end
end

local function setStalkCooldown(isAfterUnshroudOrEnd)
	local cd = isAfterUnshroudOrEnd and COOLDOWN.StalkAfter or COOLDOWN.StalkInitial
	local now = os.clock()
	cooldowns.Stalk = now + cd
	readyAt.Stalk = { now + cd, cd }
end

local function hasNearbyPlayerWithin(radius)
	local _, _, root = body()
	if not root then return false end
	for _, m in getAllTargets() do
		local tRoot = getRootPart(m)
		if tRoot and (tRoot.Position - root.Position).Magnitude <= radius then
			return true
		end
	end
	return false
end

local function enterStalk()
	local char, hum, root = body()
	if not char or not hum or not root or isBusy or isStalking then return end
	isBusy = true
	hasUsedStalkOnce = true

	local nearby = hasNearbyPlayerWithin(25)
	local animDuration = STALK_WINDUP_DURATION
	local prevSpeedMult = speedMultiplier
	speedMultiplier = nearby and 0.45 or 0.25

	playSound(SOUNDS.Stalk, root, 1.3)

	local startCf = root.CFrame
	local t0 = os.clock()
	while (os.clock() - t0) < animDuration do
		local c, h, r = body()
		if not c or not h or not r then break end
		local alpha = math.clamp((os.clock() - t0) / animDuration, 0, 1)
		local smoothWindup = alpha * alpha * (3 - 2 * alpha)
		local bowFactor = math.sin(smoothWindup * math.pi)
		local partialSpinDeg = smoothWindup * 95
		local currentLookFlat = Vector3.new(r.CFrame.LookVector.X, 0, r.CFrame.LookVector.Z)
		local yawCf = currentLookFlat.Magnitude > 0.05
			and CFrame.lookAt(Vector3.zero, currentLookFlat.Unit)
			or startCf.Rotation

		r.CFrame = CFrame.new(r.Position)
			* yawCf
			* CFrame.new(0, -1.15 * bowFactor, -0.8 * bowFactor)
			* CFrame.Angles(math.rad(-44 * bowFactor), math.rad(partialSpinDeg), 0)
		RunService.Heartbeat:Wait()
	end

	local c2, h2, r2 = body()
	if c2 and h2 and r2 then
		local groundY = getGroundYAt(r2.Position)
		local lookFlat = Vector3.new(r2.CFrame.LookVector.X, 0, r2.CFrame.LookVector.Z)
		local yawCf = lookFlat.Magnitude > 0.05
			and CFrame.lookAt(Vector3.zero, lookFlat.Unit)
			or startCf.Rotation
		r2.CFrame = CFrame.new(r2.Position.X, groundY + STALK_UNDERGROUND_OFFSET, r2.Position.Z) * yawCf
		r2.AssemblyLinearVelocity = Vector3.zero
		r2.AssemblyAngularVelocity = Vector3.zero
		setStalkInvisibility(c2, true)
		isStalking = true
		syncThemePlayback()
		flatSpeedDelta = 0
		speedMultiplier = 1
		updateStalkArrow(r2)
	else
		speedMultiplier = prevSpeedMult
	end

	isBusy = false
end

local function exitStalk(extraLockDuration, extraFlatDelta, extraMult)
	local char, hum, root = body()
	if not isStalking then return end

	isStalking = false
	syncThemePlayback()
	destroyStalkArrow()
	if char then
		setStalkInvisibility(char, false)
	end
	if char and hum and root then
		local groundY = getGroundYAt(root.Position)
		local lookFlat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
		local yawCf = lookFlat.Magnitude > 0.05
			and CFrame.lookAt(Vector3.zero, lookFlat.Unit)
			or root.CFrame.Rotation
		local surfaceCf = CFrame.new(root.Position.X, groundY + 3, root.Position.Z) * yawCf
		recoverCharacterState(char, hum, root, surfaceCf)
		equipSwordToBack(char)
	end

	setStalkCooldown(true)

	speedMultiplier = extraMult or 0.25
	flatSpeedDelta = extraFlatDelta or 0
	if extraLockDuration and extraLockDuration > 0 then
		sprintLockedUntil = math.max(sprintLockedUntil, os.clock() + extraLockDuration)
	end

	task.delay(1.5, function()
		if not isStalking and not isBusy then
			speedMultiplier = 1
			flatSpeedDelta = 0
		end
	end)
end

---------------- HOWL WIND MESHES, COMPANION WIND & SCREENSHAKE (COMPACT MESHES)
local function spawnHowlWindMeshes(root, duration)
	if not root or not root.Parent then return end
	local howlDur = duration or HOWL_EFFECT_LINGER_DURATION
	local originPos = root.Position + Vector3.new(0, 0.4, 0)

	local windModel = Instance.new("Model")
	windModel.Name = "PursuerHowlWindMeshes"
	windModel.Parent = workspace

	local meshCount = 12
	for i = 1, meshCount do
		local part = Instance.new("Part")
		part.Name = "HowlWindMeshPart" .. i
		part.Size = Vector3.new(0.4, 0.4, 0.4)
		part.Color = WIND_WHITE
		part.Material = Enum.Material.SmoothPlastic
		part.Transparency = 0.52
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false

		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.FileMesh
		mesh.MeshId = "rbxassetid://" .. HOWL_WIND_MESH_ID
		mesh.VertexColor = Vector3.new(1, 1, 1)
		mesh.Parent = part

		local baseScale = 0.85 + math.random() * 1.15
		local startScale = Vector3.new(
			baseScale * (0.85 + math.random() * 0.3),
			baseScale * (0.7 + math.random() * 0.35),
			baseScale * (0.85 + math.random() * 0.3)
		)
		local endScale = startScale * (0.25 + math.random() * 0.15)
		mesh.Scale = startScale

		local angle = (i / meshCount) * math.pi * 2 + (math.random() - 0.5) * 0.35
		local startRadius = 0.6 + math.random() * 1.2
		local driftRadius = 3.2 + math.random() * 3.4
		local startYOffset = (math.random() - 0.4) * 1.4
		local riseY = 0.4 + math.random() * 1.1
		local yawDeg = math.random(0, 360)
		local spinDir = (i % 2 == 0) and 1 or -1
		local spinSpeedDeg = (240 + math.random() * 280) * spinDir
		local startTransp = 0.46 + math.random() * 0.16
		local sheetDur = howlDur * (0.85 + math.random() * 0.25)
		part.Transparency = startTransp
		part.Parent = windModel

		task.spawn(function()
			local radialDir = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local t0 = os.clock()
			while (os.clock() - t0) < sheetDur and part.Parent do
				local elapsed = os.clock() - t0
				local a = math.clamp(elapsed / sheetDur, 0, 1)
				local curRadius = startRadius + (driftRadius - startRadius) * (1 - ((1 - a) ^ 2))
				local curPos = originPos + radialDir * curRadius + Vector3.new(0, startYOffset + riseY * a, 0)
				local curYaw = yawDeg + spinSpeedDeg * elapsed

				-- Spin only left and right (around vertical Y axis)
				part.CFrame = CFrame.new(curPos) * CFrame.Angles(0, math.rad(curYaw), 0)
				mesh.Scale = startScale:Lerp(endScale, a * a)
				local fadeStart = math.clamp((a - 0.45) / 0.55, 0, 1)
				part.Transparency = math.clamp(startTransp + fadeStart * (1 - startTransp), 0, 1)
				RunService.Heartbeat:Wait()
			end
			if part.Parent then
				part:Destroy()
			end
		end)
	end

	-- Compact white wind rings and gusts lingering around the small meshes
	for ring = 1, 4 do
		local ringPart = Instance.new("Part")
		ringPart.Name = "HowlCompanionRing" .. ring
		ringPart.Size = Vector3.new(0.4, 0.08, 0.4)
		ringPart.Color = WIND_WHITE
		ringPart.Material = Enum.Material.Neon
		ringPart.Transparency = 0.55
		ringPart.Anchored = true
		ringPart.CanCollide = false
		ringPart.CanQuery = false
		ringPart.CanTouch = false
		ringPart.CastShadow = false
		ringPart.Parent = windModel

		local ringMesh = Instance.new("SpecialMesh")
		ringMesh.MeshType = Enum.MeshType.Cylinder
		ringMesh.Parent = ringPart

		local maxRad = 2.6 + ring * 1.1
		local yOff = -0.5 + ring * 0.45
		local ringDur = howlDur * (0.8 + (ring / 4) * 0.25)
		task.spawn(function()
			local t0 = os.clock()
			while (os.clock() - t0) < ringDur and ringPart.Parent do
				local a = math.clamp((os.clock() - t0) / ringDur, 0, 1)
				local rad = 0.6 + (maxRad - 0.6) * (1 - ((1 - a) ^ 2))
				ringPart.Size = Vector3.new(0.06 + a * 0.04, rad, rad)
				local fadeStart = math.clamp((a - 0.45) / 0.55, 0, 1)
				ringPart.Transparency = math.clamp(0.55 + fadeStart * 0.45, 0, 1)
				ringPart.CFrame = CFrame.new(originPos + Vector3.new(0, yOff + a * 0.7, 0))
					* CFrame.Angles(0, a * 6 * (ring % 2 == 0 and 1 or -1), math.rad(90))
				RunService.Heartbeat:Wait()
			end
			if ringPart.Parent then
				ringPart:Destroy()
			end
		end)
	end

	for g = 1, 14 do
		local gust = Instance.new("Part")
		gust.Name = "HowlCompanionGust" .. g
		gust.Size = Vector3.new(0.08, 0.08, 1.1 + math.random() * 0.7)
		gust.Color = WIND_WHITE
		gust.Material = Enum.Material.Neon
		gust.Transparency = 0.45
		gust.Anchored = true
		gust.CanCollide = false
		gust.CanQuery = false
		gust.CanTouch = false
		gust.CastShadow = false

		local ang = (g / 14) * math.pi * 2 + math.random() * 0.3
		local spawnPos = originPos + Vector3.new(math.cos(ang) * (0.8 + math.random() * 1.2), (math.random() - 0.5) * 1.6, math.sin(ang) * (0.8 + math.random() * 1.2))
		local tangent = Vector3.new(-math.sin(ang), (math.random() - 0.3) * 0.25, math.cos(ang)).Unit
		local endPos = spawnPos + tangent * (3.5 + math.random() * 2.5)
		local gustDur = howlDur * (0.75 + math.random() * 0.3)
		gust.CFrame = CFrame.lookAt(spawnPos, spawnPos + tangent)
		gust.Parent = windModel

		TweenService:Create(gust, TweenInfo.new(gustDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = endPos,
			Transparency = 1,
		}):Play()
		Debris:AddItem(gust, gustDur + 0.25)
	end

	Debris:AddItem(windModel, howlDur + 0.5)
end

local function startHowlScreenshake(duration)
	local dur = duration or 0.7
	task.spawn(function()
		local t0 = os.clock()
		while (os.clock() - t0) < dur do
			local _, hum = body()
			local cam = workspace.CurrentCamera
			local progress = math.clamp((os.clock() - t0) / dur, 0, 1)
			local falloff = (1 - progress) ^ 1.35

			local posShake = Vector3.new(
				(math.random() * 2 - 1) * 0.85 * falloff,
				(math.random() * 2 - 1) * 0.75 * falloff,
				(math.random() * 2 - 1) * 0.45 * falloff
			)
			if hum and hum.Parent then
				hum.CameraOffset = posShake
			end
			if cam and cam.CameraType == Enum.CameraType.Custom then
				cam.CFrame = cam.CFrame * CFrame.Angles(
					math.rad((math.random() * 2 - 1) * 1.45 * falloff),
					math.rad((math.random() * 2 - 1) * 1.65 * falloff),
					math.rad((math.random() * 2 - 1) * 1.25 * falloff)
				)
			end
			RunService.Heartbeat:Wait()
		end

		local _, humEnd = body()
		if humEnd and humEnd.Parent then
			humEnd.CameraOffset = Vector3.zero
		end
	end)
end

---------------- ABILITIES
local abilities = {}

function abilities.Swing()
	if isStalking then return end
	local char, hum, root = body()
	if not char or not hum or not root or isBusy then return end
	isBusy = true

	local baseCf = root.CFrame
	local t0 = os.clock()
	while (os.clock() - t0) < 0.25 do
		local c, h, r = body()
		if not c or not h or not r then break end
		local a = math.clamp((os.clock() - t0) / 0.25, 0, 1)
		local lookFlat = Vector3.new(r.CFrame.LookVector.X, 0, r.CFrame.LookVector.Z)
		local yawCf = lookFlat.Magnitude > 0.05 and CFrame.lookAt(Vector3.zero, lookFlat.Unit) or baseCf.Rotation
		r.CFrame = CFrame.new(r.Position) * yawCf * CFrame.Angles(math.rad(-14 * a), 0, 0)
		RunService.Heartbeat:Wait()
	end

	local cSlash, hSlash, rSlash = body()
	if not cSlash or not hSlash or not rSlash then
		isBusy = false
		return
	end

	playSound(SOUNDS.Swing, rSlash, 1.3)

	local struckOnePlayer = false
	local hitboxBox = nil
	local slashStart = os.clock()
	while (os.clock() - slashStart) < 0.25 do
		local c, h, r = body()
		if not c or not h or not r then break end

		local rawT = math.clamp((os.clock() - slashStart) / 0.25, 0, 1)
		local sideSnap = math.sin(rawT * math.pi)
		local yawSnapDeg = math.sin(rawT * math.pi * 1.4) * 32
		local lookFlat = Vector3.new(r.CFrame.LookVector.X, 0, r.CFrame.LookVector.Z)
		local yawCf = lookFlat.Magnitude > 0.05
			and CFrame.lookAt(Vector3.zero, lookFlat.Unit)
			or baseCf.Rotation

		r.CFrame = CFrame.new(r.Position)
			* yawCf
			* CFrame.Angles(math.rad(-18 * (1 - rawT * 0.6)), math.rad(yawSnapDeg), math.rad(-12 * sideSnap))

		local boxSize = Vector3.new(SWING_REACH_WIDTH, SWING_REACH_HEIGHT, SWING_REACH_LENGTH)
		local boxCf = r.CFrame * CFrame.new(0, 0, -SWING_REACH_OFFSET)
		hitboxBox = updateHitboxBox(hitboxBox, boxCf, boxSize)

		if not struckOnePlayer then
			local closestModel = nil
			local closestDist = math.huge
			for _, model in getAllTargets() do
				local tRoot = getRootPart(model)
				if tRoot and isPointInOrientedBox(tRoot.Position, boxCf, boxSize) then
					local d = (tRoot.Position - r.Position).Magnitude
					if d < closestDist then
						closestDist = d
						closestModel = model
					end
				end
			end

			if closestModel then
				struckOnePlayer = true
				playHitSound(SOUNDS.SwingHit, 2.3)
				local currentCf = r.CFrame
				task.spawn(function()
					teleportFling(closestModel, currentCf, 1.0)
				end)
			end
		end

		RunService.Heartbeat:Wait()
	end
	destroyHitboxBox(hitboxBox)

	local cEnd, hEnd, rEnd = body()
	if cEnd and hEnd and rEnd then
		recoverCharacterState(cEnd, hEnd, rEnd, rEnd.CFrame)
	end

	isBusy = false
end

function abilities.Cleave()
	local char, hum, root = body()
	if not char or not hum or not root or isBusy or isStalking then return end
	isBusy = true

	playAbilitySoundOnce("CleaveStart", SOUNDS.CleaveStart, root, 1.4, 1.8)
	drawSwordSmoothly(char, 0.25, true, CLEAVE_LUNGE_HAND_SWORD_C0)

	-- Cleave uses 3 torso-width hitboxes that immediately follow the player forward
	local cleaveSpecs = {
		{ offset = -2.4, size = Vector3.new(2.2, CLEAVE_HITBOX_HEIGHT, 2.8) },
		{ offset = -4.6, size = Vector3.new(2.2, CLEAVE_HITBOX_HEIGHT, 2.6) },
		{ offset = -6.8, size = Vector3.new(2.1, CLEAVE_HITBOX_HEIGHT, 2.4) },
	}
	local hitboxList = {}

	local activeStart = os.clock()
	local activeDuration = 1.15
	local hitSet = {}
	local hitAny = false

	while (os.clock() - activeStart) < activeDuration and not hitAny do
		local c, h, r = body()
		if not c or not h or not r then break end

		local elapsed = os.clock() - activeStart
		local rampIn = math.clamp(elapsed / 0.25, 0, 1)
		local smoothRamp = rampIn * rampIn * (3 - 2 * rampIn)
		flatSpeedDelta = 7.5 * smoothRamp

		for idx, spec in cleaveSpecs do
			local boxCf = r.CFrame * CFrame.new(0, 0, spec.offset)
			hitboxList[idx] = updateHitboxBox(hitboxList[idx], boxCf, spec.size)

			for _, model in getAllTargets() do
				if not hitSet[model] then
					local tRoot = getRootPart(model)
					if tRoot and isPointInOrientedBox(tRoot.Position, boxCf, spec.size) then
						hitSet[model] = true
						hitAny = true
						flatSpeedDelta = 0
						applyBleed(model, 5)
						playHitSound(SOUNDS.CleaveHit, 2.4)
						local flatLook = Vector3.new(r.CFrame.LookVector.X, 0, r.CFrame.LookVector.Z)
						local stableCf = CFrame.new(r.Position) * (flatLook.Magnitude > 0.05 and CFrame.lookAt(Vector3.zero, flatLook.Unit) or r.CFrame.Rotation)
						task.spawn(function()
							teleportFling(model, stableCf, 1.2)
						end)
					end
				end
			end
		end

		RunService.Heartbeat:Wait()
	end

	destroyHitboxList(hitboxList)
	flatSpeedDelta = 0

	-- Cleave end sound always plays whether or not a player is hit
	local cReset, hReset, rReset = body()
	if cReset and hReset and rReset then
		playAbilitySoundOnce("CleaveEnd", SOUNDS.CleaveEnd, rReset, 1.45, 1.5)
	end

	-- Miss endlag is heavier than hit endlag
	local endlagDuration = hitAny and CLEAVE_HIT_ENDLAG or CLEAVE_MISS_ENDLAG
	if hitAny then
		flatSpeedDelta = 0
	else
		flatSpeedDelta = -4.5
		sprintLockedUntil = os.clock() + endlagDuration
	end

	local sheatheDuration = 0.44
	local remainingWait = math.max(0, endlagDuration - sheatheDuration)
	if remainingWait > 0 then
		task.wait(remainingWait)
	end
	sheatheSwordSmoothly(char, sheatheDuration, true, CLEAVE_LUNGE_HAND_SWORD_C0)
	flatSpeedDelta = 0
	isBusy = false
end

function abilities.Howl()
	local char, hum, root = body()
	if not char or not hum or not root or isBusy or isStalking then return end
	isBusy = true
	sprintLockedUntil = os.clock() + 0.7

	local standCf = root.CFrame
	local prevSpeedMult = speedMultiplier
	speedMultiplier = 0

	playSound(SOUNDS.Howl, root, 4.5)
	playSound(SOUNDS.Howl, nil, 4.5)
	spawnHowlWindMeshes(root, HOWL_EFFECT_LINGER_DURATION)
	startHowlScreenshake(0.7)

	local t0 = os.clock()
	while (os.clock() - t0) < 0.7 do
		local c, h, r = body()
		if not c or not h or not r then break end
		local progress = (os.clock() - t0) / 0.7
		local aggro = 1.45 - progress * 0.45
		local jitterPos = Vector3.new(
			(math.random() * 2 - 1) * 1.9 * aggro,
			(math.random() * 2 - 1) * 0.75 * aggro,
			(math.random() * 2 - 1) * 1.9 * aggro
		)
		local jitterRot = CFrame.Angles(
			math.rad((math.random() * 2 - 1) * 28 * aggro),
			math.rad((math.random() * 2 - 1) * 65 * aggro),
			math.rad((math.random() * 2 - 1) * 28 * aggro)
		)
		r.CFrame = CFrame.new(standCf.Position + jitterPos) * standCf.Rotation * jitterRot
		r.AssemblyLinearVelocity = Vector3.zero
		RunService.Heartbeat:Wait()
	end

	local cAfter, hAfter, rAfter = body()
	if cAfter and hAfter and rAfter then
		recoverCharacterState(cAfter, hAfter, rAfter, standCf)
		for _, model in getAllTargets() do
			local tRoot = getRootPart(model)
			if tRoot and (tRoot.Position - rAfter.Position).Magnitude <= HOWL_RADIUS then
				setModelHighlight(model, HOWL_RED, 6)
			end
		end
	end

	speedMultiplier = math.max(prevSpeedMult, 1.15)
	isBusy = false

	task.delay(6, function()
		if not isStalking and not isBusy then
			speedMultiplier = 1
		end
	end)
end

function abilities.Stalk()
	if isBusy then return end
	if isStalking then
		exitStalk(0, 0, 0.25)
	else
		enterStalk()
	end
end

function abilities.Lunge()
	local char, hum, root = body()
	if not char or not hum or not root or isBusy or not isStalking then return end
	isBusy = true

	-- Lock exact horizontal direction at start of Lunge; you only travel straight along this direction
	local lockedDir = getFlatForwardDir(root)
	local lockedYawCf = CFrame.lookAt(Vector3.zero, lockedDir)

	isStalking = false
	syncThemePlayback()
	destroyStalkArrow()
	setStalkInvisibility(char, false)
	local groundY = getGroundYAt(root.Position)
	recoverCharacterState(char, hum, root, CFrame.new(root.Position.X, groundY + 3, root.Position.Z) * lockedYawCf)
	setStalkCooldown(true)

	-- Lunge start sound plays once at start of lunge and draws sword into hand without back-left rotation
	playAbilitySoundOnce("LungeStart", SOUNDS.LungeStart, root, 1.45, 1.5)
	drawSwordSmoothly(char, 0.16, false, CLEAVE_LUNGE_HAND_SWORD_C0)
	task.wait(0.14)

	local cDash, hDash, rDash = body()
	if not cDash or not hDash or not rDash then
		isBusy = false
		return
	end

	-- Lunge uses 3 torso-width hitboxes that immediately follow the dash forward
	local lungeSpecs = {
		{ offset = -2.4, size = Vector3.new(2.2, LUNGE_HITBOX_HEIGHT, 2.6) },
		{ offset = -4.8, size = Vector3.new(2.2, LUNGE_HITBOX_HEIGHT, 2.6) },
		{ offset = -7.2, size = Vector3.new(2.1, LUNGE_HITBOX_HEIGHT, 2.6) },
	}
	local hitboxList = {}

	local dashDuration = 0.28
	local startPos = rDash.Position
	local dashDistance = 32
	local midDashSoundPlayed = false
	local hitSet = {}
	local t0 = os.clock()

	while (os.clock() - t0) < dashDuration do
		local c, h, r = body()
		if not c or not h or not r then break end
		local alpha = math.clamp((os.clock() - t0) / dashDuration, 0, 1)

		if not midDashSoundPlayed and alpha >= 0.15 then
			midDashSoundPlayed = true
			playAbilitySoundOnce("LungeDash", SOUNDS.LungeDash, r, 1.45, 1.5)
		end

		local snapCurve = 1 - ((1 - alpha) ^ 2.4)
		local pitchScale = math.sin(alpha * math.pi)
		local dashRot = lockedYawCf * CFrame.Angles(math.rad(-26 * pitchScale), 0, 0)
		local curPos = startPos + lockedDir * (dashDistance * snapCurve)
		r.CFrame = CFrame.new(curPos) * dashRot
		r.AssemblyLinearVelocity = Vector3.zero
		r.AssemblyAngularVelocity = Vector3.zero

		for idx, spec in lungeSpecs do
			local boxCf = r.CFrame * CFrame.new(0, 0, spec.offset)
			hitboxList[idx] = updateHitboxBox(hitboxList[idx], boxCf, spec.size)

			for _, model in getAllTargets() do
				if not hitSet[model] then
					local tRoot = getRootPart(model)
					if tRoot and isPointInOrientedBox(tRoot.Position, boxCf, spec.size) then
						hitSet[model] = true
						applyBleed(model, 5)
						playHitSound(SOUNDS.LungeHit, 2.4)
						local currentCf = r.CFrame
						task.spawn(function()
							teleportFling(model, currentCf, 1.25)
						end)
					end
				end
			end
		end
		RunService.Heartbeat:Wait()
	end

	destroyHitboxList(hitboxList)

	-- Lunge end sound plays once at end of lunge, then performs the slower back-then-left sheath animation
	local cEnd, hEnd, rEnd = body()
	if cEnd and hEnd and rEnd then
		recoverCharacterState(cEnd, hEnd, rEnd, CFrame.new(rEnd.Position) * lockedYawCf)
		playAbilitySoundOnce("LungeEnd", SOUNDS.LungeEnd, rEnd, 1.45, 1.5)
		sheatheSwordSmoothly(cEnd, 0.44, true, CLEAVE_LUNGE_HAND_SWORD_C0)
	end

	flatSpeedDelta = 0
	speedMultiplier = 1
	isBusy = false
end

function abilities.Chomp()
	local char, hum, root = body()
	if not char or not hum or not root or isBusy or not isStalking then return end
	isBusy = true

	playSound(SOUNDS.Chomp, root, 1.65)

	isStalking = false
	syncThemePlayback()
	destroyStalkArrow()
	setStalkInvisibility(char, false)
	local groundY = getGroundYAt(root.Position)
	recoverCharacterState(char, hum, root, CFrame.new(root.Position.X, groundY + 3, root.Position.Z) * root.CFrame.Rotation)
	setStalkCooldown(true)
	flatSpeedDelta = 3
	speedMultiplier = 1
	sprintLockedUntil = os.clock() + 2.5
	task.wait(0.8)

	local cMove, hMove, rMove = body()
	if not cMove or not hMove or not rMove then
		flatSpeedDelta = 0
		speedMultiplier = 1
		isBusy = false
		return
	end

	local startPos = rMove.Position
	local lookFlat = Vector3.new(rMove.CFrame.LookVector.X, 0, rMove.CFrame.LookVector.Z)
	local moveDir = lookFlat.Magnitude > 0.05 and lookFlat.Unit or Vector3.new(0, 0, -1)
	local baseYaw = CFrame.lookAt(Vector3.zero, moveDir)
	local targetPos = startPos + moveDir * 5

	local hitModels = {}
	local hitSet = {}
	local moveStart = os.clock()
	while (os.clock() - moveStart) < 0.2 do
		local c, h, r = body()
		if not c or not h or not r then break end
		local alpha = math.clamp((os.clock() - moveStart) / 0.2, 0, 1)
		local curPos = startPos:Lerp(targetPos, alpha)
		local rotOffset
		if alpha < 0.35 then
			local backA = alpha / 0.35
			rotOffset = CFrame.Angles(math.rad(28 * backA), math.rad(-14 * backA), 0)
		else
			local fwdA = (alpha - 0.35) / 0.65
			rotOffset = CFrame.Angles(math.rad(28 - 54 * fwdA), math.rad(-14 + 34 * fwdA), math.rad(10 * fwdA))
		end
		r.CFrame = CFrame.new(curPos) * baseYaw * rotOffset
		RunService.Heartbeat:Wait()
	end

	local cBite, hBite, rBite = body()
	if cBite and hBite and rBite then
		local biteCf = rBite.CFrame * CFrame.new(0, 0, -CHOMP_HITBOX_BITE_OFFSET)
		local biteSize = CHOMP_HITBOX_BITE_SIZE
		local box = updateHitboxBox(nil, biteCf, biteSize)

		for _, model in getAllTargets() do
			if not hitSet[model] then
				local tRoot = getRootPart(model)
				if tRoot and isPointInOrientedBox(tRoot.Position, biteCf, biteSize) then
					hitSet[model] = true
					table.insert(hitModels, model)
				end
			end
		end

		task.delay(0.2, function()
			destroyHitboxBox(box)
		end)
	end

	local bonusPerPlayer = 2.5 * #hitModels
	for _, model in hitModels do
		if model and model.Parent then
			applyBleed(model, 5 + bonusPerPlayer)
			playHitSound(SOUNDS.SwingHit, 2.3)
			local curCf = (body() and select(3, body()).CFrame) or rBite.CFrame
			task.spawn(function()
				teleportFling(model, curCf, 1.2)
			end)
		end
	end

	local cStop, hStop, rStop = body()
	if cStop and hStop and rStop then
		local stopCf = rStop.CFrame
		local stopStart = os.clock()
		while (os.clock() - stopStart) < 0.4 do
			local c, h, r = body()
			if not c or not h or not r then break end
			r.CFrame = stopCf
			r.AssemblyLinearVelocity = Vector3.zero
			RunService.Heartbeat:Wait()
		end

		local cChomp, hChomp, rChomp = body()
		if cChomp and hChomp and rChomp then
			local chompCf = rChomp.CFrame * CFrame.new(0, 0, -CHOMP_HITBOX_FOLLOW_OFFSET)
			local chompSize = CHOMP_HITBOX_FOLLOW_SIZE
			local chompBox = updateHitboxBox(nil, chompCf, chompSize)

			for _, model in getAllTargets() do
				local tRoot = getRootPart(model)
				if tRoot and isPointInOrientedBox(tRoot.Position, chompCf, chompSize) then
					applyBleed(model, 4)
					playHitSound(SOUNDS.SwingHit, 2.3)
					local curCf = rChomp.CFrame
					task.spawn(function()
						teleportFling(model, curCf, 1.3)
					end)
				end
			end

			task.delay(0.2, function()
				destroyHitboxBox(chompBox)
			end)
		end
	end

	task.wait(1.0)
	flatSpeedDelta = 0
	speedMultiplier = 1
	isBusy = false
end

---------------- MOVEMENT, STALK GROUND-CLIPPING & BLEED TICK LOOP
RunService.Heartbeat:Connect(function(dt)
	local char, hum, root = body()
	if not char or not hum or not root then
		destroyStalkArrow()
		return
	end

	local now = os.clock()
	for model, entry in pairs(bleedTargets) do
		if entry and now < entry.expiresAt and model and model.Parent then
			if (now - entry.lastTickAt) >= 1.0 then
				entry.lastTickAt = now
				local tHum = model:FindFirstChildOfClass("Humanoid")
				if tHum and tHum.Health > 0 then
					tHum.Health = math.max(0, tHum.Health - (2 * math.max(1, entry.stacks)))
				end
			end
		else
			bleedTargets[model] = nil
		end
	end

	local bleedBoost = getActiveBleedBonusSpeed()

	if isStalking and not isBusy and activeStrikes == 0 then
		local nearby = hasNearbyPlayerWithin(25)
		local stalkSpeed = math.max(1, ((nearby and STALK_NEARBY_SPEED or STALK_SPEED) + flatSpeedDelta + bleedBoost) * speedMultiplier)
		hum.WalkSpeed = stalkSpeed

		local moveDir = hum.MoveDirection
		local flatMove = Vector3.new(moveDir.X, 0, moveDir.Z)
		local nextPos = root.Position
		if flatMove.Magnitude > 0.01 then
			nextPos = nextPos + flatMove.Unit * stalkSpeed * dt
		end

		local groundY = getGroundYAt(nextPos)
		local desiredY = groundY + STALK_UNDERGROUND_OFFSET
		local lookFlat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
		if flatMove.Magnitude > 0.05 then
			lookFlat = flatMove.Unit
		elseif lookFlat.Magnitude <= 0.05 then
			lookFlat = Vector3.new(0, 0, -1)
		end

		root.Anchored = false
		root.CFrame = CFrame.new(nextPos.X, desiredY, nextPos.Z) * CFrame.lookAt(Vector3.zero, lookFlat.Unit)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		updateStalkArrow(root)
	else
		destroyStalkArrow()
		local canSprint = isSprinting and (now >= sprintLockedUntil)
		local baseSpeed = canSprint and SPRINT_SPEED or WALK_SPEED
		local computedSpeed = (baseSpeed + flatSpeedDelta + bleedBoost) * speedMultiplier
		hum.WalkSpeed = math.max(1, computedSpeed)

		if not isBusy and activeStrikes == 0 then
			safePositionCFrame = root.CFrame
		end
	end
end)

---------------- INPUTS
local function triggerSlot(slot)
	if isBusy then return end
	if slot == "M1" and isStalking then return end

	local name
	if slot == "M1" then
		name = "Swing"
	elseif slot == "Q" then
		name = isStalking and "Lunge" or "Cleave"
	elseif slot == "E" then
		name = isStalking and "Chomp" or "Howl"
	elseif slot == "R" then
		name = "Stalk"
	end
	if not name or not abilities[name] then return end
	local now = os.clock()
	if now < (cooldowns[name] or 0) then return end

	local cd = COOLDOWN[name] or 1
	cooldowns[name] = now + cd
	readyAt[name] = { now + cd, cd }
	task.spawn(abilities[name])
end

ContextActionService:BindAction("PursuerSwing", function(_, state)
	if state == Enum.UserInputState.Begin then triggerSlot("M1") end
	return Enum.ContextActionResult.Pass
end, false, Enum.UserInputType.MouseButton1)

ContextActionService:BindAction("PursuerQ", function(_, state)
	if state == Enum.UserInputState.Begin then triggerSlot("Q") end
	return Enum.ContextActionResult.Sink
end, true, Enum.KeyCode.Q)
ContextActionService:SetTitle("PursuerQ", "Q")

ContextActionService:BindAction("PursuerE", function(_, state)
	if state == Enum.UserInputState.Begin then triggerSlot("E") end
	return Enum.ContextActionResult.Sink
end, true, Enum.KeyCode.E)
ContextActionService:SetTitle("PursuerE", "E")

ContextActionService:BindAction("PursuerR", function(_, state)
	if state == Enum.UserInputState.Begin then triggerSlot("R") end
	return Enum.ContextActionResult.Sink
end, true, Enum.KeyCode.R)
ContextActionService:SetTitle("PursuerR", "R")

ContextActionService:BindAction("PursuerSprint", function(_, state)
	isSprinting = state == Enum.UserInputState.Begin
	return Enum.ContextActionResult.Sink
end, true, Enum.KeyCode.LeftShift)
ContextActionService:SetTitle("PursuerSprint", "Sprint")

---------------- GUI (ABILITY BAR + COLLAPSIBLE OPTIONS, 42, 82, 62 OUTLINE)
local gui = Instance.new("ScreenGui")
gui.Name = "PursuerGui"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local holder = Instance.new("Frame")
holder.AnchorPoint = Vector2.new(0.5, 1)
holder.Position = UDim2.new(0.5, 0, 1, -90)
holder.Size = UDim2.fromOffset(4 * 88 - 8, 80)
holder.BackgroundTransparency = 1
holder.Parent = gui

local slotDefs = {
	{
		key = "M1",
		normal = "swing",
		stalk = "SWING",
		normalIcon = ICONS.Swing,
		stalkIcon = ICONS.Swing,
		normalKey = "Swing",
		stalkKey = "Swing",
	},
	{
		key = "Q",
		normal = "cleave",
		stalk = "LUNGE",
		normalIcon = ICONS.Cleave,
		stalkIcon = ICONS.Lunge,
		normalKey = "Cleave",
		stalkKey = "Lunge",
	},
	{
		key = "E",
		normal = "howl",
		stalk = "CHOMP",
		normalIcon = ICONS.Howl,
		stalkIcon = ICONS.Chomp,
		normalKey = "Howl",
		stalkKey = "Chomp",
	},
	{
		key = "R",
		normal = "stalk",
		stalk = "UNSHROUD",
		normalIcon = ICONS.Stalk,
		stalkIcon = ICONS.Unshroud,
		normalKey = "Stalk",
		stalkKey = "Stalk",
	},
}

local boxes = {}
for i, def in slotDefs do
	local box = Instance.new("Frame")
	box.Size = UDim2.fromOffset(80, 80)
	box.Position = UDim2.fromOffset((i - 1) * 88, 0)
	box.BackgroundColor3 = UI_PANEL_BG
	box.BorderSizePixel = 0
	box.Parent = holder

	local boxStroke = Instance.new("UIStroke")
	boxStroke.Color = UI_OUTLINE_COLOR
	boxStroke.Thickness = 2
	boxStroke.Parent = box

	local icon = Instance.new("ImageLabel")
	icon.Size = UDim2.fromScale(1, 1)
	icon.BackgroundTransparency = 1
	icon.Image = `rbxthumb://type=Asset&id={def.normalIcon}&w=150&h=150`
	icon.Parent = box

	local shade = Instance.new("Frame")
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 0.35
	shade.BorderSizePixel = 0
	shade.AnchorPoint = Vector2.new(0, 1)
	shade.Position = UDim2.fromScale(0, 1)
	shade.Visible = false
	shade.Parent = box

	local stalkLockOverlay = Instance.new("Frame")
	stalkLockOverlay.Size = UDim2.fromScale(1, 1)
	stalkLockOverlay.BackgroundColor3 = Color3.new(0, 0, 0)
	stalkLockOverlay.BackgroundTransparency = 0
	stalkLockOverlay.BorderSizePixel = 0
	stalkLockOverlay.ZIndex = 4
	stalkLockOverlay.Visible = false
	stalkLockOverlay.Parent = box

	local keyLabel = Instance.new("TextLabel")
	keyLabel.BackgroundTransparency = 1
	keyLabel.Size = UDim2.fromOffset(26, 18)
	keyLabel.Position = UDim2.fromOffset(4, 2)
	keyLabel.Font = Enum.Font.GothamBold
	keyLabel.TextSize = 13
	keyLabel.TextColor3 = Color3.new(1, 1, 1)
	keyLabel.TextStrokeTransparency = 0.3
	keyLabel.TextXAlignment = Enum.TextXAlignment.Left
	keyLabel.ZIndex = 5
	keyLabel.Text = def.key
	keyLabel.Parent = box

	local nameLabel = Instance.new("TextLabel")
	nameLabel.BackgroundTransparency = 1
	nameLabel.Size = UDim2.new(1, 0, 0, 18)
	nameLabel.Position = UDim2.new(0, 0, 1, -19)
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 11
	nameLabel.TextColor3 = Color3.new(1, 1, 1)
	nameLabel.TextStrokeTransparency = 0.3
	nameLabel.ZIndex = 5
	nameLabel.Text = def.normal
	nameLabel.Parent = box

	local timer = Instance.new("TextLabel")
	timer.BackgroundTransparency = 1
	timer.Size = UDim2.fromScale(1, 1)
	timer.Font = Enum.Font.GothamBold
	timer.TextSize = 24
	timer.TextColor3 = Color3.new(1, 1, 1)
	timer.TextStrokeTransparency = 0.3
	timer.ZIndex = 5
	timer.Text = ""
	timer.Parent = box

	boxes[i] = {
		def = def,
		icon = icon,
		shade = shade,
		stalkLockOverlay = stalkLockOverlay,
		nameLabel = nameLabel,
		timer = timer,
	}
end

local isMinimized = true
local barWidth = 4 * 88 - 8

local extrasHolder = Instance.new("Frame")
extrasHolder.Name = "PursuerExtrasHolder"
extrasHolder.AnchorPoint = Vector2.new(0.5, 0)
extrasHolder.Position = UDim2.new(0.5, 0, 1, -82)
extrasHolder.Size = UDim2.fromOffset(barWidth, 24)
extrasHolder.BackgroundTransparency = 1
extrasHolder.Parent = gui

local toggleBarButton = Instance.new("TextButton")
toggleBarButton.Name = "ToggleBarButton"
toggleBarButton.Size = UDim2.new(1, 0, 0, 22)
toggleBarButton.Position = UDim2.fromOffset(0, 0)
toggleBarButton.BackgroundColor3 = UI_PANEL_BG
toggleBarButton.BorderSizePixel = 0
toggleBarButton.Font = Enum.Font.GothamMedium
toggleBarButton.TextSize = 11
toggleBarButton.TextColor3 = Color3.fromRGB(220, 228, 224)
toggleBarButton.Text = '(Pursuer script, made by "ilikeruiningevents")'
toggleBarButton.Parent = extrasHolder

local toggleCorner = Instance.new("UICorner")
toggleCorner.CornerRadius = UDim.new(0, 4)
toggleCorner.Parent = toggleBarButton

local toggleStroke = Instance.new("UIStroke")
toggleStroke.Color = UI_OUTLINE_COLOR
toggleStroke.Thickness = 2
toggleStroke.Parent = toggleBarButton

local expandedPanel = Instance.new("Frame")
expandedPanel.Name = "ExpandedPanel"
expandedPanel.Size = UDim2.new(1, 0, 0, 64)
expandedPanel.Position = UDim2.fromOffset(0, 26)
expandedPanel.BackgroundColor3 = UI_PANEL_BG
expandedPanel.BorderSizePixel = 0
expandedPanel.Visible = false
expandedPanel.Parent = extrasHolder

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 4)
panelCorner.Parent = expandedPanel

local panelStroke = Instance.new("UIStroke")
panelStroke.Color = UI_OUTLINE_COLOR
panelStroke.Thickness = 2
panelStroke.Parent = expandedPanel

local muteThemeButton = Instance.new("TextButton")
muteThemeButton.Name = "MuteThemeButton"
muteThemeButton.Size = UDim2.new(1, -12, 0, 24)
muteThemeButton.Position = UDim2.fromOffset(6, 6)
muteThemeButton.BackgroundColor3 = UI_BUTTON_BG
muteThemeButton.BorderSizePixel = 0
muteThemeButton.Font = Enum.Font.GothamBold
muteThemeButton.TextSize = 12
muteThemeButton.TextColor3 = Color3.fromRGB(145, 225, 180)
muteThemeButton.Text = "Theme Music: ON (Click to Mute)"
muteThemeButton.Parent = expandedPanel

local muteCorner = Instance.new("UICorner")
muteCorner.CornerRadius = UDim.new(0, 4)
muteCorner.Parent = muteThemeButton

local muteStroke = Instance.new("UIStroke")
muteStroke.Color = UI_OUTLINE_COLOR
muteStroke.Thickness = 1.5
muteStroke.Parent = muteThemeButton

local hitboxToggleButton = Instance.new("TextButton")
hitboxToggleButton.Name = "HitboxToggleButton"
hitboxToggleButton.Size = UDim2.new(1, -12, 0, 24)
hitboxToggleButton.Position = UDim2.fromOffset(6, 34)
hitboxToggleButton.BackgroundColor3 = UI_BUTTON_BG
hitboxToggleButton.BorderSizePixel = 0
hitboxToggleButton.Font = Enum.Font.GothamBold
hitboxToggleButton.TextSize = 12
hitboxToggleButton.TextColor3 = HITBOX_RED
hitboxToggleButton.Text = "Show Hitboxes: OFF"
hitboxToggleButton.Parent = expandedPanel

local hitboxCorner = Instance.new("UICorner")
hitboxCorner.CornerRadius = UDim.new(0, 4)
hitboxCorner.Parent = hitboxToggleButton

local hitboxStroke = Instance.new("UIStroke")
hitboxStroke.Color = UI_OUTLINE_COLOR
hitboxStroke.Thickness = 1.5
hitboxStroke.Parent = hitboxToggleButton

local function refreshExtrasUi()
	expandedPanel.Visible = not isMinimized
	extrasHolder.Size = UDim2.fromOffset(barWidth, isMinimized and 24 or 92)
	muteThemeButton.Text = themeMuted and "Theme Music: MUTED (Click to Unmute)" or "Theme Music: ON (Click to Mute)"
	hitboxToggleButton.Text = showHitboxes and "Show Hitboxes: ON" or "Show Hitboxes: OFF"
end

toggleBarButton.MouseButton1Click:Connect(function()
	isMinimized = not isMinimized
	refreshExtrasUi()
end)

muteThemeButton.MouseButton1Click:Connect(function()
	themeMuted = not themeMuted
	syncThemePlayback()
	refreshExtrasUi()
end)

hitboxToggleButton.MouseButton1Click:Connect(function()
	showHitboxes = not showHitboxes
	refreshExtrasUi()
end)

refreshExtrasUi()

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	for _, b in boxes do
		local def = b.def
		local activeKey = isStalking and def.stalkKey or def.normalKey
		local iconId = isStalking and def.stalkIcon or def.normalIcon
		b.icon.Image = `rbxthumb://type=Asset&id={iconId}&w=150&h=150`
		b.nameLabel.Text = isStalking and def.stalk or def.normal
		b.stalkLockOverlay.Visible = (def.key == "M1" and isStalking)

		local state = readyAt[activeKey]
		local left = state and (state[1] - now) or 0
		b.shade.Visible = left > 0
		b.shade.Size = UDim2.fromScale(1, state and math.clamp(left / state[2], 0, 1) or 0)
		b.timer.Text = left > 0 and string.format("%.1f", left) or ""
	end
end)

---------------- CHARACTER RESPAWN
local function setupPursuerCharacter(char)
	isBusy = false
	isStalking = false
	syncThemePlayback()
	activeStrikes = 0
	flatSpeedDelta = 0
	speedMultiplier = 1
	destroyStalkArrow()
	table.clear(disabledMotor6Ds)
	table.clear(hiddenPartsCache)
	task.wait(0.2)
	equipSwordToBack(char)
	setStalkCooldown(hasUsedStalkOnce)
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if hum and root then
		recoverCharacterState(char, hum, root, root.CFrame)
		safePositionCFrame = root.CFrame
	end
end

player.CharacterAdded:Connect(setupPursuerCharacter)

if player.Character then
	setupPursuerCharacter(player.Character)
end