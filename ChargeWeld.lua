-- ChargerWeld: Server Script in ServerScriptService
-- Welds the car AND drives it. The server owns the physics, so nothing the client does can freeze it.
-- No VectorForce: the speed is written straight onto the car every physics step.
-- Needs the ChargerDrive LocalScript for controls, camera and HUD.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CONFIG = {
	debug = true,              -- status line in Output while driving, set false once you're happy
	solidWhileDriving = true,  -- body hits walls while someone is in the driver seat
	hullClearance = 0.28,      -- meters from the ground to the bottom of the collision box
	drivePrompt = true,        -- "Drive" prompt (E) next to the car
	defaultEngine = 4,         -- 1 SXT, 2 Rallye, 3 R/T, 4 Scat Pack, 5 Hellcat
	floorCatchHeight = 0.6,    -- meters above center of mass to look for ground
	floorCatchClearance = 0.3, -- meters the center of mass stays above ground
	floorCatchSpeed = 1,       -- only catch when falling faster than this (m/s)
}

local GRAVITY = 9.81
local AIR_DENSITY = 1.225
local NEWTON_METERS_PER_POUND_FOOT = 1.35582
local MPH_PER_METER_PER_SECOND = 2.23694
local CHARGER_LENGTH = 5.04
local CHARGER_WHEELBASE = 3.052
local CHARGER_TRACK = 1.612
local CHARGER_TIRE_RADIUS = 0.353
local SPRING_LENGTH = 0.22
local BUMP_TRAVEL = 0.09
local HANDLING = {
	frontFrequency = 1.32,
	rearFrequency = 1.46,
	bumpDamping = 0.36,
	reboundDamping = 0.52,
	frontAntiRoll = 9000,
	rearAntiRoll = 5500,
	centerOfMassHeight = 0.58,
	rollCenterHeight = 0.08,
	maximumSteer = math.rad(33),
	steerTurnRate = 2.4,
	steerReturnRate = 4.2,
	slipStiffness = 13,
	slipShape = 1.4,
	loadSensitivity = 0.1,
	yawResponse = 2.4,
	counterSteerAssist = 0.55,
	yawInertia = 1.95,
	pitchInertia = 1.85,
	rollInertia = 0.55,
	brakeForce = 1.25,
	frontBrakeBias = 0.66,
	drivetrainEfficiency = 0.85,
	reverseSpeedLimit = 13,
}

local V6_GEARS = { 4.71, 3.14, 2.10, 1.67, 1.29, 1.00, 0.84, 0.67 }
local HEMI_GEARS = { 4.70, 3.13, 2.10, 1.67, 1.28, 1.00, 0.84, 0.67 }

local ENGINES = {
	{
		name = "SXT  3.6L Pentastar V6  292 HP",
		mass = 1897, frontWeight = 0.52,
		torqueCurve = { { 700, 170 }, { 1600, 222 }, { 2400, 238 }, { 3200, 243 }, { 4000, 252 }, { 4800, 260 }, { 5600, 254 }, { 6350, 241.5 }, { 6400, 238 } },
		idle = 700, redline = 6400, powerPeak = 6350,
		gears = V6_GEARS, reverseGear = 3.30, finalDrive = 2.62,
		tireRadius = 0.344, dragCoefficient = 0.304, frontalArea = 2.39, topSpeed = 135,
		lateralGrip = 0.93, tractionGrip = 1.08, brakeGrip = 1.05, stallSpeed = 2300, stallRatio = 1.9, shiftTime = 0.24,
	},
	{
		name = "SXT Rallye  3.6L V6  300 HP",
		mass = 1905, frontWeight = 0.52,
		torqueCurve = { { 700, 173 }, { 1600, 226 }, { 2400, 242 }, { 3200, 247 }, { 4000, 256 }, { 4800, 264 }, { 5600, 259 }, { 6350, 248.1 }, { 6400, 244 } },
		idle = 700, redline = 6400, powerPeak = 6350,
		gears = V6_GEARS, reverseGear = 3.30, finalDrive = 2.62,
		tireRadius = 0.353, dragCoefficient = 0.304, frontalArea = 2.39, topSpeed = 135,
		lateralGrip = 0.95, tractionGrip = 1.1, brakeGrip = 1.07, stallSpeed = 2350, stallRatio = 1.9, shiftTime = 0.22,
	},
	{
		name = "R/T  5.7L HEMI V8  370 HP",
		mass = 2016, frontWeight = 0.53,
		torqueCurve = { { 700, 260 }, { 1600, 335 }, { 2400, 362 }, { 3200, 376 }, { 4200, 395 }, { 4800, 388 }, { 5250, 370 }, { 5800, 325 } },
		idle = 650, redline = 5800, powerPeak = 5250,
		gears = HEMI_GEARS, reverseGear = 3.53, finalDrive = 2.62,
		tireRadius = 0.353, dragCoefficient = 0.304, frontalArea = 2.39, topSpeed = 145,
		lateralGrip = 0.95, tractionGrip = 1.15, brakeGrip = 1.1, stallSpeed = 2350, stallRatio = 1.9, shiftTime = 0.2,
	},
	{
		name = "SCAT PACK  6.4L 392 HEMI  485 HP",
		mass = 2069, frontWeight = 0.55,
		torqueCurve = { { 700, 300 }, { 1600, 385 }, { 2400, 420 }, { 3200, 446 }, { 4200, 475 }, { 5000, 466 }, { 5600, 448 }, { 6000, 424.5 }, { 6400, 392 } },
		idle = 700, redline = 6400, powerPeak = 6000,
		gears = HEMI_GEARS, reverseGear = 3.53, finalDrive = 3.09,
		tireRadius = 0.353, dragCoefficient = 0.335, frontalArea = 2.4, topSpeed = 175,
		lateralGrip = 0.99, tractionGrip = 1.22, brakeGrip = 1.18, stallSpeed = 2400, stallRatio = 1.85, shiftTime = 0.18,
	},
	{
		name = "HELLCAT  6.2L SUPERCHARGED  707 HP",
		mass = 2148, frontWeight = 0.56,
		torqueCurve = { { 700, 390 }, { 1600, 520 }, { 2400, 590 }, { 3200, 626 }, { 4000, 645 }, { 4800, 650 }, { 5400, 640 }, { 6000, 619 }, { 6200, 590 } },
		idle = 750, redline = 6200, powerPeak = 6000,
		gears = V6_GEARS, reverseGear = 3.30, finalDrive = 2.62,
		tireRadius = 0.355, dragCoefficient = 0.335, frontalArea = 2.4, topSpeed = 204,
		lateralGrip = 1.02, tractionGrip = 1.34, brakeGrip = 1.2, stallSpeed = 2500, stallRatio = 1.85, shiftTime = 0.16,
	},
}
local CORNER_NAMES = {
	fl = "front", fr = "front", frontleft = "front", frontright = "front", flwheel = "front", frwheel = "front", wheelfl = "front", wheelfr = "front",
	rl = "rear", rr = "rear", rearleft = "rear", rearright = "rear", rlwheel = "rear", rrwheel = "rear", wheelrl = "rear", wheelrr = "rear",
}
local cars = {} -- [DriveSeat] = car

local function sign(value)
	if value > 0 then
		return 1
	elseif value < 0 then
		return -1
	end
	return 0
end
local function approach(current, target, step)
	if current < target then
		return math.min(current + step, target)
	end
	return math.max(current - step, target)
end
local function torqueAt(curve, rpm)
	if rpm <= curve[1][1] then
		return curve[1][2]
	end
	for index = 2, #curve do
		local high = curve[index]
		if rpm <= high[1] then
			local low = curve[index - 1]
			return low[2] + (high[2] - low[2]) * (rpm - low[1]) / (high[1] - low[1])
		end
	end
	return curve[#curve][2]
end

local function normalizedName(instance)
	return (string.gsub(string.lower(instance.Name), "[%s_%-%.]", ""))
end

local function isWheelName(instance)
	local name = normalizedName(instance)
	if CORNER_NAMES[name] then
		return true
	end
	if string.find(name, "steering") or string.find(name, "well") or string.find(name, "arch") or string.find(name, "spare") then
		return false
	end
	return string.find(name, "wheel") ~= nil or string.find(name, "tire") ~= nil or string.find(name, "tyre") ~= nil or string.find(name, "^rim") ~= nil
end

local function partsOf(instance)
	local parts = {}
	if instance:IsA("BasePart") then
		table.insert(parts, instance)
	end
	for _, descendant in instance:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
		end
	end
	return parts
end

local function boundsIn(frame, parts)
	local minimum = Vector3.new(math.huge, math.huge, math.huge)
	local maximum = Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, part in parts do
		local relative = frame:ToObjectSpace(part.CFrame)
		local half = part.Size / 2
		local right, up, look = relative.RightVector, relative.UpVector, relative.LookVector
		local extent = Vector3.new(
			math.abs(right.X) * half.X + math.abs(up.X) * half.Y + math.abs(look.X) * half.Z,
			math.abs(right.Y) * half.X + math.abs(up.Y) * half.Y + math.abs(look.Y) * half.Z,
			math.abs(right.Z) * half.X + math.abs(up.Z) * half.Y + math.abs(look.Z) * half.Z
		)
		minimum = minimum:Min(relative.Position - extent)
		maximum = maximum:Max(relative.Position + extent)
	end
	return minimum, maximum
end
--------------------------------------------------------------------------------
-- setup
--------------------------------------------------------------------------------

local oldRemotes = ReplicatedStorage:FindFirstChild("ChargerRemotes")
if oldRemotes then
	oldRemotes:Destroy()
end
local remotes = Instance.new("Folder")
remotes.Name = "ChargerRemotes"
local inputRemote = Instance.new("UnreliableRemoteEvent")
inputRemote.Name = "Input"
inputRemote.Parent = remotes
local actionRemote = Instance.new("RemoteEvent")
actionRemote.Name = "Action"
actionRemote.Parent = remotes
remotes.Parent = ReplicatedStorage

-- remove whatever could hold the car in place (never the driver's seat weld)
local function clearHolds(model, parts, character)
	local function remove(item)
		print("Charger: removed " .. item.ClassName .. " " .. item:GetFullName())
		item:Destroy()
	end
	for _, item in model:GetDescendants() do
		if item:IsA("BodyMover") or item:IsA("Constraint") then
			remove(item)
		end
	end
	for _, part in parts do
		for _, joint in part:GetJoints() do
			if joint:IsA("Constraint") then
				remove(joint)
			elseif joint:IsA("JointInstance") or joint:IsA("WeldConstraint") then
				local a, b = joint.Part0, joint.Part1
				if a and b and not (a:IsDescendantOf(model) and b:IsDescendantOf(model)) then
					if not (character and (a:IsDescendantOf(character) or b:IsDescendantOf(character))) then
						remove(joint)
					end
				end
			end
		end
	end
end

local function buildRig(model, seat)
	local probe = RaycastParams.new()
	probe.FilterType = Enum.RaycastFilterType.Exclude
	probe.FilterDescendantsInstances = { model }
	probe.RespectCanCollide = true
	local groundHit = workspace:Raycast(seat.Position + Vector3.yAxis * 2, Vector3.yAxis * -40, probe)
	local up = if groundHit then groundHit.Normal else Vector3.yAxis

	local visibleParts = {}
	local wheelParts = {}
	local claimed = {}
	local frontTotal, frontCount = Vector3.zero, 0
	local rearTotal, rearCount = Vector3.zero, 0

	for _, instance in model:GetDescendants() do
		if instance:IsA("BasePart") and instance.Transparency < 0.95 then
			table.insert(visibleParts, instance)
		end
		if isWheelName(instance) then
			for _, part in partsOf(instance) do
				if not claimed[part] and not part:IsA("Seat") and not part:IsA("VehicleSeat") then
					claimed[part] = true
					table.insert(wheelParts, part)
				end
			end
		end
		local axle = CORNER_NAMES[normalizedName(instance)]
		if axle then
			for _, part in partsOf(instance) do
				if axle == "front" then
					frontTotal += part.Position
					frontCount += 1
				else
					rearTotal += part.Position
					rearCount += 1
				end
			end
		end
	end
	if #visibleParts == 0 then
		visibleParts = { seat }
	end

	local forward = seat.CFrame.LookVector
	if frontCount > 0 and rearCount > 0 then
		forward = frontTotal / frontCount - rearTotal / rearCount
	end
	forward -= up * forward:Dot(up)
	if forward.Magnitude < 0.05 then
		-- seat tipped on end: don't let this turn into NaN
		forward = seat.CFrame.UpVector - up * seat.CFrame.UpVector:Dot(up)
	end
	forward = forward.Unit
	local offsetDegrees = model:GetAttribute("ForwardOffset")
	if offsetDegrees then
		forward = CFrame.fromAxisAngle(up, math.rad(offsetDegrees)):VectorToWorldSpace(forward)
	end

	local heading = CFrame.lookAt(seat.Position, seat.Position + forward, up)
	local minimum, maximum = boundsIn(heading, visibleParts)
	-- the ground line is the bottom of the tires, not whatever part happens to hang lowest
	local floor = minimum.Y
	if #wheelParts > 0 then
		floor = boundsIn(heading, wheelParts).Y
	end
	local length = maximum.Z - minimum.Z
	local width = maximum.X - minimum.X
	local studsPerMeter = math.clamp(length / CHARGER_LENGTH, 2.5, 4.6)
	local chassis = heading * CFrame.new((minimum.X + maximum.X) / 2, floor, (minimum.Z + maximum.Z) / 2)
	local expectedRadius = CHARGER_TIRE_RADIUS * studsPerMeter

	local groups = { {}, {}, {}, {} }
	for _, part in wheelParts do
		local position = chassis:PointToObjectSpace(part.Position)
		if position.Y < expectedRadius * 2.4 and math.abs(position.X) > width * 0.22 and math.abs(position.Z) > length * 0.18 then
			local index = (if position.Z < 0 then 1 else 3) + (if position.X < 0 then 0 else 1)
			table.insert(groups[index], part)
		end
	end

	local wheels = {}
	for index = 1, 4 do
		local front = index <= 2
		local side = if index % 2 == 1 then -1 else 1
		local wheel = {
			front = front,
			radius = expectedRadius,
			center = Vector3.new(side * CHARGER_TRACK / 2 * studsPerMeter, expectedRadius, (if front then -1 else 1) * CHARGER_WHEELBASE / 2 * studsPerMeter),
		}
		if #groups[index] > 0 then
			local low, high = boundsIn(chassis, groups[index])
			local radius = (high.Y - low.Y) / 2
			if radius > 0.26 * studsPerMeter and radius < 0.52 * studsPerMeter then
				wheel.radius = radius
				wheel.center = (low + high) / 2
				wheel.parts = groups[index]
			end
		end
		wheels[index] = wheel
	end
	return {
		seatToChassis = seat.CFrame:ToObjectSpace(chassis),
		studsPerMeter = studsPerMeter,
		wheels = wheels,
		wheelbase = ((wheels[3].center.Z + wheels[4].center.Z) - (wheels[1].center.Z + wheels[2].center.Z)) / 2 / studsPerMeter,
		frontAxle = (wheels[1].center.Z + wheels[2].center.Z) / 2,
		width = width,
		length = length,
		height = maximum.Y - floor,
	}
end

-- the server owns the car, always
local function keepOnServer(seat)
	pcall(function()
		if seat:CanSetNetworkOwnership() and (seat:GetNetworkOwnershipAuto() or seat:GetNetworkOwner() ~= nil) then
			seat:SetNetworkOwner(nil)
		end
	end)
end

local function carModelOf(seat)
	local ancestor = seat.Parent
	while ancestor and ancestor ~= workspace do
		if ancestor:FindFirstChild("Wheels") then
			return ancestor
		end
		ancestor = ancestor.Parent
	end
	local model = seat:FindFirstAncestorOfClass("Model")
	if model and model ~= workspace then
		return model
	end
	return nil
end

local function refreshRayFilter(car)
	local exclude = { car.model }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	car.rayParameters.FilterDescendantsInstances = exclude
end

-- parked: the car keeps its normal collision. driven: only the hull collides
local function setDriving(car, driving)
	for part, canCollide in car.collision do
		part.CanCollide = canCollide and not driving
	end
	car.hull.CanCollide = driving and CONFIG.solidWhileDriving
end

local function resetDrivetrain(car)
	car.direction = 1
	car.gear = 1
	car.rpm = 700
	car.shiftTimer = 0
	car.shiftCooldown = 0
	car.steer = 0
	car.wheelSlip = 0
	car.stuckTime = 0
	car.input = { forward = 0, reverse = 0, steer = 0, handbrake = false, time = os.clock() }
end

local function eject(car)
	local seat, rig = car.seat, car.rig
	local humanoid = seat.Occupant
	if not humanoid then
		return
	end
	local character = humanoid.Parent
	local chassis = seat.CFrame * rig.seatToChassis
	local spot = chassis:PointToWorldSpace(Vector3.new(-(rig.width / 2 + 3), 4, 0))
	local facing = Vector3.new(chassis.LookVector.X, 0, chassis.LookVector.Z)
	if facing.Magnitude < 0.1 then
		facing = Vector3.new(0, 0, -1)
	end
	local seatWeld = seat:FindFirstChild("SeatWeld")
	if seatWeld then
		seatWeld:Destroy()
	end
	humanoid.Sit = false
	task.defer(function()
		if character.Parent then
			character:PivotTo(CFrame.lookAt(spot, spot + facing.Unit))
		end
	end)
end

local function flip(car)
	if car.speed > 8 then
		return
	end
	local seat, rig = car.seat, car.rig
	local chassis = seat.CFrame * rig.seatToChassis
	local look = Vector3.new(chassis.LookVector.X, 0, chassis.LookVector.Z)
	if look.Magnitude < 0.1 then
		look = Vector3.new(0, 0, -1)
	end
	local center = chassis:PointToWorldSpace(Vector3.new(0, HANDLING.centerOfMassHeight * rig.studsPerMeter, 0))
	local ground = workspace:Raycast(center + Vector3.yAxis * 3, Vector3.yAxis * -60, car.rayParameters)
	local floor = if ground then ground.Position else center
	local position = floor + Vector3.yAxis * (0.25 * rig.studsPerMeter)
	seat.CFrame = CFrame.lookAt(position, position + look.Unit) * rig.seatToChassis:Inverse()
	seat.AssemblyLinearVelocity = Vector3.zero
	seat.AssemblyAngularVelocity = Vector3.zero
	car.lastCenter = nil
end

local function occupantChanged(car)
	local seat = car.seat
	local humanoid = seat.Occupant
	local player = humanoid and Players:GetPlayerFromCharacter(humanoid.Parent)

	-- the last driver got out: give their character its normal settings back
	local last = car.driverCharacter
	if last and (not humanoid or humanoid.Parent ~= last) then
		for part, massless in car.bodyParts do
			part.Massless = massless
		end
		table.clear(car.bodyParts)
		car.driverCharacter = nil
		car.driver = nil
		resetDrivetrain(car)
		setDriving(car, false)
		task.defer(function()
			local root = last.Parent and last:FindFirstChild("HumanoidRootPart")
			if root then
				pcall(function()
					root:SetNetworkOwnershipAuto()
				end)
			end
		end)
	end
	car.prompt.Enabled = CONFIG.drivePrompt and humanoid == nil

	if player and car.driver ~= player then
		resetDrivetrain(car)
		car.driver = player
		car.driverCharacter = humanoid.Parent
		for _, part in humanoid.Parent:GetDescendants() do
			if part:IsA("BasePart") then
				car.bodyParts[part] = part.Massless
				part.Massless = true
			end
		end
		clearHolds(car.model, car.parts, humanoid.Parent)
		setDriving(car, true)
		refreshRayFilter(car)
		keepOnServer(seat)
		print("Charger: " .. player.Name .. " is driving " .. car.model.Name)
	end
end

local function prepareCar(seat)
	if cars[seat] then
		return
	end
	local model = carModelOf(seat)
	if not model then
		warn("Charger: " .. seat:GetFullName() .. " isn't inside a car model")
		return
	end

	local parts = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true -- hold everything still while measuring and welding
			table.insert(parts, item)
		end
	end
	clearHolds(model, parts)
	for _, item in model:GetDescendants() do
		if item:IsA("BaseScript") and item.Enabled then
			warn("Charger: the car has its own script, it may interfere: " .. item:GetFullName())
		end
	end

	local rig = buildRig(model, seat)
	local spm = rig.studsPerMeter
	local chassis = seat.CFrame * rig.seatToChassis

	local wheelPartCount = 0
	for index, wheel in rig.wheels do
		for _, part in wheel.parts or {} do
			part:SetAttribute("ChargerWheel", index)
			part.CanCollide = false
			wheelPartCount += 1
		end
	end
	local collision = {}
	for _, part in parts do
		if not part:GetAttribute("ChargerWheel") then
			collision[part] = part.CanCollide
		end
	end

	for _, part in parts do
		if part ~= seat then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = seat
			weld.Part1 = part
			weld.Parent = part
		end
	end

	-- one invisible box does the colliding while driving, raised off the ground
	local bottom = CONFIG.hullClearance * spm
	local top = math.max(math.min(rig.height, 1.4 * spm), bottom + 1)
	local hull = Instance.new("Part")
	hull.Name = "ChargerHull"
	hull.Size = Vector3.new(rig.width * 0.9, top - bottom, rig.length * 0.94)
	hull.CFrame = chassis * CFrame.new(0, (top + bottom) / 2, 0)
	hull.Transparency = 1
	hull.Anchored = true
	hull.CanCollide = false
	hull.CanTouch = false
	hull.CanQuery = false
	hull.Massless = true
	hull.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.2, 0.05, 100, 100)
	hull.Parent = model
	local hullWeld = Instance.new("WeldConstraint")
	hullWeld.Part0 = seat
	hullWeld.Part1 = hull
	hullWeld.Parent = hull

	seat.Massless = false
	seat.RootPriority = 127 -- the seat is always the root of the car
	seat.HeadsUpDisplay = false
	seat.MaxSpeed = 0
	seat.Torque = 0
	seat.TurnSpeed = 0
	for _, part in parts do
		part.Anchored = false
	end
	hull.Anchored = false
	keepOnServer(seat)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Drive"
	prompt.ObjectText = model.Name
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 14
	prompt.Enabled = CONFIG.drivePrompt
	prompt.Parent = seat
	prompt.Triggered:Connect(function(player)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 and not humanoid.SeatPart and not seat.Occupant then
			seat:Sit(humanoid)
		end
	end)

	local car = {
		seat = seat,
		model = model,
		parts = parts,
		rig = rig,
		hull = hull,
		prompt = prompt,
		collision = collision,
		bodyParts = {},
		travel = { 0, 0, 0, 0 },
		tractionControl = true,
		engineIndex = math.clamp(math.floor(tonumber(model:GetAttribute("Engine")) or CONFIG.defaultEngine), 1, #ENGINES),
		speed = 0,
		publishTimer = 0,
		debugTimer = 0,
		filterTimer = 0,
		inputWarning = 0,
		rayParameters = RaycastParams.new(),
	}
	car.rayParameters.FilterType = Enum.RaycastFilterType.Exclude
	car.rayParameters.RespectCanCollide = true
	refreshRayFilter(car)
	resetDrivetrain(car)
	cars[seat] = car

	-- what the LocalScript needs for the camera and the spinning wheels
	seat:SetAttribute("ChassisPosition", rig.seatToChassis.Position)
	seat:SetAttribute("ChassisRight", rig.seatToChassis.RightVector)
	seat:SetAttribute("ChassisUp", rig.seatToChassis.UpVector)
	seat:SetAttribute("StudsPerMeter", spm)
	for index, wheel in rig.wheels do
		seat:SetAttribute("Wheel" .. index, wheel.center)
		seat:SetAttribute("Radius" .. index, wheel.radius)
	end
	seat:SetAttribute("CarReady", true)

	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		occupantChanged(car)
	end)
	occupantChanged(car)

	print(string.format("Charger ready: %s, %d parts, %d wheel parts, %.2f studs per meter", model.Name, #parts, wheelPartCount, spm))
	if wheelPartCount == 0 then
		warn("Charger: no wheel parts were matched, so wheels won't spin (the car still drives)")
	end
end

--------------------------------------------------------------------------------
-- physics
--------------------------------------------------------------------------------

local function updateTransmission(car, spec, forwardSpeed, throttle, deltaTime)
	local wheelSpeed = math.abs(forwardSpeed) + car.wheelSlip
	local gearRatio = if car.direction < 0 then spec.reverseGear else spec.gears[car.gear]
	local rpmPerSpeed = gearRatio * spec.finalDrive * 60 / (2 * math.pi * spec.tireRadius)
	local coupledRpm = wheelSpeed * rpmPerSpeed

	car.shiftTimer = math.max(0, car.shiftTimer - deltaTime)
	car.shiftCooldown = math.max(0, car.shiftCooldown - deltaTime)

	if car.direction > 0 and car.shiftCooldown == 0 then
		local upshiftRpm = math.min(spec.redline - 150, 1900 + (spec.powerPeak + 150 - 1900) * throttle ^ 1.6)
		if coupledRpm > upshiftRpm and car.gear < #spec.gears then
			car.gear += 1
			car.shiftTimer = spec.shiftTime
			car.shiftCooldown = 0.4
		elseif car.gear > 1 then
			local lowerRpm = coupledRpm * spec.gears[car.gear - 1] / spec.gears[car.gear]
			local downshiftRpm = 1050 + 1800 * math.clamp((throttle - 0.5) * 2, 0, 1)
			local kickdown = throttle > 0.85 and lowerRpm < upshiftRpm * 0.9
			if (coupledRpm < downshiftRpm and lowerRpm < upshiftRpm - 400) or kickdown then
				car.gear -= 1
				car.shiftTimer = spec.shiftTime * 0.7
				car.shiftCooldown = 0.3
			end
		end
	end

	gearRatio = if car.direction < 0 then spec.reverseGear else spec.gears[car.gear]
	local overallRatio = gearRatio * spec.finalDrive
	coupledRpm = wheelSpeed * overallRatio * 60 / (2 * math.pi * spec.tireRadius)

	local targetRpm = math.max(coupledRpm, spec.idle)
	local multiplier = 1
	if coupledRpm < spec.stallSpeed then
		targetRpm = math.max(targetRpm, spec.idle + (spec.stallSpeed - spec.idle) * throttle)
		multiplier = 1 + (spec.stallRatio - 1) * math.clamp(1 - coupledRpm / spec.stallSpeed, 0, 1)
	end
	car.rpm = approach(car.rpm, math.min(targetRpm, spec.redline), 12000 * deltaTime)

	local torque = torqueAt(spec.torqueCurve, car.rpm) * NEWTON_METERS_PER_POUND_FOOT * throttle * multiplier
	if car.shiftTimer > 0 then
		torque *= 0.3
	end
	if coupledRpm >= spec.redline then
		torque = 0
	end
	if math.abs(forwardSpeed) * MPH_PER_METER_PER_SECOND >= spec.topSpeed then
		torque = 0
	end
	if car.direction < 0 and math.abs(forwardSpeed) >= HANDLING.reverseSpeedLimit then
		torque = 0
	end

	local driveForce = torque * overallRatio * HANDLING.drivetrainEfficiency / spec.tireRadius
	local engineBrake = 0
	if throttle < 0.05 and math.abs(forwardSpeed) > 1 then
		local peak = spec.torqueCurve[5][2] * NEWTON_METERS_PER_POUND_FOOT
		engineBrake = peak * 0.11 * (car.rpm / spec.redline) * overallRatio / spec.tireRadius
	end
	local slipCeiling = math.max(0, spec.redline / (overallRatio * 60 / (2 * math.pi * spec.tireRadius)) - math.abs(forwardSpeed))
	return driveForce, engineBrake, slipCeiling
end

local function reportStuck(car, grounded)
	local root = car.seat.AssemblyRootPart
	warn(string.format("Charger STUCK: gas held but not moving. Wheels on ground %d/4, gear %d, root %s, anchored %s",
		grounded, car.gear, root:GetFullName(), tostring(root.Anchored)))
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = car.rayParameters.FilterDescendantsInstances
	for _, part in workspace:GetPartsInPart(car.hull, overlap) do
		if part.CanCollide then
			warn("Charger STUCK: the car body is inside " .. part:GetFullName())
		end
	end
end

local function stepCar(car, deltaTime)
	local seat, rig = car.seat, car.rig
	local spec = ENGINES[car.engineIndex]
	local spm = rig.studsPerMeter
	local step = math.min(deltaTime, 1 / 20)

	local root = seat.AssemblyRootPart
	if root and root.Anchored then
		for _, part in car.parts do
			if part.Anchored then
				warn("Charger: something anchored " .. part:GetFullName() .. " again, unanchoring")
				part.Anchored = false
			end
		end
		car.lastCenter = nil
		return
	end

	car.filterTimer -= deltaTime
	if car.filterTimer <= 0 then
		car.filterTimer = 0.5
		refreshRayFilter(car)
		keepOnServer(seat)
	end

	local chassis = seat.CFrame * rig.seatToChassis
	local up, right, forward = chassis.UpVector, chassis.RightVector, chassis.LookVector
	local centerZ = rig.frontAxle + rig.wheelbase * (1 - spec.frontWeight) * spm
	local centerOfMass = chassis:PointToWorldSpace(Vector3.new(0, HANDLING.centerOfMassHeight * spm, centerZ))
	local assemblyCenter = seat.AssemblyCenterOfMass
	local offset = centerOfMass - assemblyCenter
	local angularVelocity = seat.AssemblyAngularVelocity
	local engineVelocity = seat.AssemblyLinearVelocity

	-- Roblox adds gravity inside the physics step, so read the real fall speed from how far the car moved
	local fallSpeed = engineVelocity.Y
	if car.lastCenter then
		fallSpeed = (assemblyCenter.Y - car.lastCenter.Y) / car.lastDelta
	end
	car.lastCenter = assemblyCenter
	car.lastDelta = math.max(deltaTime, 1 / 1000)

	local velocity = (Vector3.new(engineVelocity.X, fallSpeed, engineVelocity.Z) + angularVelocity:Cross(offset)) / spm
	local forwardSpeed = velocity:Dot(forward)
	local sideSpeed = velocity:Dot(right)
	local speed = velocity.Magnitude
	local rearOffset = chassis:PointToWorldSpace(Vector3.new(0, HANDLING.centerOfMassHeight * spm, rig.frontAxle + rig.wheelbase * spm)) - centerOfMass
	local rearSideSpeed = sideSpeed + angularVelocity:Cross(rearOffset / spm):Dot(right)
	local slideAngle = math.atan2(rearSideSpeed, math.max(math.abs(forwardSpeed), 4))

	local forwardInput, reverseInput, steerInput, handbrake = 0, 0, 0, false
	local input = car.input
	if car.driver and os.clock() - input.time < 0.5 then
		forwardInput, reverseInput, steerInput, handbrake = input.forward, input.reverse, input.steer, input.handbrake
	end
	local throttle, brake = 0, 0
	if car.direction > 0 then
		throttle = forwardInput
		if reverseInput > 0 then
			if forwardSpeed > 0.8 or forwardInput > 0 then
				brake = reverseInput
			else
				car.direction = -1
				car.gear = 1
			end
		end
	else
		throttle = reverseInput
		if forwardInput > 0 then
			if forwardSpeed < -0.8 or reverseInput > 0 then
				brake = forwardInput
			else
				car.direction = 1
				car.gear = 1
				throttle = forwardInput
			end
		end
	end
	if not car.driver then
		throttle, brake = 0, 1 -- parked: hold still
	end

	local lockLimit = math.min(HANDLING.maximumSteer, math.atan(rig.wheelbase * 9.5 / math.max(speed * speed, 1)) + math.rad(7))
	if sign(steerInput) == sign(slideAngle) and math.abs(slideAngle) > math.rad(8) then
		lockLimit = math.min(HANDLING.maximumSteer, math.max(lockLimit, math.abs(slideAngle) + math.rad(6)))
	end
	local targetSteer = steerInput * lockLimit
	if forwardSpeed > 5 then
		local excessSlip = sign(slideAngle) * math.max(0, math.abs(slideAngle) - math.rad(5))
		targetSteer += excessSlip * HANDLING.counterSteerAssist
	end
	targetSteer = math.clamp(targetSteer, -HANDLING.maximumSteer, HANDLING.maximumSteer)
	local steerRate = if math.abs(targetSteer) > math.abs(car.steer) and sign(targetSteer) == sign(car.steer) then HANDLING.steerTurnRate else HANDLING.steerReturnRate
	car.steer = approach(car.steer, targetSteer, steerRate * step)

	local driveForce, engineBrake, slipCeiling = updateTransmission(car, spec, forwardSpeed, throttle, step)
	if car.tractionControl and not handbrake then
		local stabilityCut = math.clamp(1 - (math.abs(slideAngle) - math.rad(4)) / math.rad(8), 0.1, 1)
		driveForce *= stabilityCut
	end

	local contacts = {}
	for index, wheel in rig.wheels do
		local axleShare = if wheel.front then spec.frontWeight else 1 - spec.frontWeight
		local cornerMass = spec.mass * axleShare / 2
		local frequency = if wheel.front then HANDLING.frontFrequency else HANDLING.rearFrequency
		local stiffness = cornerMass * (2 * math.pi * frequency) ^ 2
		local staticCompression = cornerMass * GRAVITY / stiffness
		local freeLength = SPRING_LENGTH + staticCompression
		local anchor = chassis:PointToWorldSpace(wheel.center + Vector3.new(0, SPRING_LENGTH * spm, 0))
		local hit = workspace:Raycast(anchor, -up * (freeLength * spm + wheel.radius), car.rayParameters)
		local contact = { load = 0, compression = 0, staticLoad = cornerMass * GRAVITY, static = staticCompression }
		if hit and up.Y > 0.2 then
			local compression = math.clamp(freeLength - (hit.Distance - wheel.radius) / spm, 0, freeLength)
			local pointVelocity = velocity + angularVelocity:Cross((hit.Position - centerOfMass) / spm)
			if hit.Instance then
				pointVelocity -= hit.Instance:GetVelocityAtPosition(hit.Position) / spm
			end
			local compressionSpeed = -pointVelocity:Dot(up)
			local ratio = if compressionSpeed > 0 then HANDLING.bumpDamping else HANDLING.reboundDamping
			local load = stiffness * compression + 2 * ratio * math.sqrt(stiffness * cornerMass) * compressionSpeed
			local excess = compression - (staticCompression + BUMP_TRAVEL)
			if excess > 0 then
				load += stiffness * 5 * excess
			end
			contact.load = load
			contact.compression = compression
			contact.position = hit.Position
			contact.ground = hit.Instance
			contact.normal = hit.Normal
			contact.velocity = pointVelocity
		end
		contacts[index] = contact
	end

	for first = 1, 3, 2 do
		local left, rightSide = contacts[first], contacts[first + 1]
		local barStiffness = if first == 1 then HANDLING.frontAntiRoll else HANDLING.rearAntiRoll
		local transfer = barStiffness * (left.compression - rightSide.compression)
		left.load += transfer
		rightSide.load -= transfer
	end
	local totalForce = Vector3.zero
	local totalTorque = Vector3.zero
	local function applyForce(force, point)
		totalForce += force
		totalTorque += ((point - centerOfMass) / spm):Cross(force)
	end

	local grounded = 0
	local spinning = false
	for index, wheel in rig.wheels do
		local contact = contacts[index]
		local load = math.clamp(contact.load, 0, contact.staticLoad * 5)
		if contact.position and load > 0 then
			grounded += 1
			local normal = contact.normal
			local angle = if wheel.front then car.steer else 0
			local wheelForward = forward * math.cos(angle) + right * math.sin(angle)
			wheelForward = (wheelForward - normal * wheelForward:Dot(normal)).Unit
			local wheelRight = wheelForward:Cross(normal)
			local longitudinalSpeed = contact.velocity:Dot(wheelForward)
			local lateralSpeed = contact.velocity:Dot(wheelRight)

			local sensitivity = math.clamp(1 - HANDLING.loadSensitivity * (load / contact.staticLoad - 1), 0.75, 1.1)
			local lateralLimit = spec.lateralGrip * sensitivity * load
			local slipAngle = math.atan2(lateralSpeed, math.max(math.abs(longitudinalSpeed), 2.5))
			local lateral = -lateralLimit * math.sin(HANDLING.slipShape * math.atan(HANDLING.slipStiffness * slipAngle))
			local lateralStop = math.abs(lateralSpeed) * spec.mass * 0.15 / step
			lateral = math.clamp(lateral, -lateralStop, lateralStop)

			local resistance = load * 0.013
			if brake > 0 then
				local bias = if wheel.front then HANDLING.frontBrakeBias else 1 - HANDLING.frontBrakeBias
				resistance += brake * spec.mass * GRAVITY * HANDLING.brakeForce * bias / 2
			end
			if not wheel.front then
				resistance += engineBrake / 2
			end
			if throttle == 0 and speed < 0.6 then
				resistance += spec.mass * 2
			end
			local longitudinalStop = math.abs(longitudinalSpeed) * spec.mass * 0.15 / step
			resistance = math.min(resistance, load * spec.brakeGrip * sensitivity * 0.98, longitudinalStop)
			local longitudinal = -sign(longitudinalSpeed) * resistance

			local wheelSpinning = false
			local burnout = brake > 0 and throttle > 0.5 and speed < 3 and not car.tractionControl
			if not wheel.front and not handbrake then
				local drive = driveForce / 2
				local driveLimit = load * spec.tractionGrip * sensitivity
				if car.tractionControl then
					local corneringUse = math.min(math.abs(lateral) / math.max(lateralLimit, 1), 0.92)
					drive = math.min(drive, driveLimit * 0.97 * math.sqrt(1 - corneringUse * corneringUse))
				elseif drive > driveLimit then
					drive = driveLimit * 0.84
					wheelSpinning = true
					spinning = true
				end
				if burnout then
					longitudinal = drive * 0.12
					wheelSpinning = true
					spinning = true
				else
					longitudinal += drive * car.direction
				end
			end

			local usage = math.min(math.abs(longitudinal) / math.max(load * spec.tractionGrip * sensitivity, 1), 1)
			local lateralScale = math.max(math.sqrt(1 - usage * usage * 0.75), if car.tractionControl and brake == 0 then 0.85 else 0.55)
			if wheelSpinning then
				lateralScale = 0.45
			end
			lateral *= lateralScale

			local lateralPoint = contact.position + up * (HANDLING.rollCenterHeight * spm)
			applyForce(normal * load, contact.position)
			if handbrake and not wheel.front then
				local slide = contact.velocity - normal * contact.velocity:Dot(normal)
				local slideSpeed = slide.Magnitude
				if slideSpeed > 0.01 then
					local magnitude = math.min(load * spec.lateralGrip * 0.82, slideSpeed * spec.mass * 0.15 / step)
					applyForce(slide.Unit * -magnitude, contact.position)
				end
			else
				applyForce(wheelRight * lateral, lateralPoint)
				applyForce(wheelForward * longitudinal, contact.position)
			end
		end
		local travel = if contact.position then contact.compression - contact.static else -contact.static
		car.travel[index] = math.clamp(travel, -contact.static, BUMP_TRAVEL) * spm
	end

	if spinning then
		car.wheelSlip = math.min(car.wheelSlip + 22 * throttle * step, slipCeiling)
	else
		car.wheelSlip = math.max(0, car.wheelSlip - 30 * step)
	end

	totalForce -= velocity * (0.5 * AIR_DENSITY * spec.dragCoefficient * spec.frontalArea * speed)

	local localTorque = chassis:VectorToObjectSpace(totalTorque)
	local angularAcceleration = chassis:VectorToWorldSpace(Vector3.new(
		localTorque.X / (spec.mass * HANDLING.pitchInertia),
		localTorque.Y / (spec.mass * HANDLING.yawInertia),
		localTorque.Z / (spec.mass * HANDLING.rollInertia)
	))

	if grounded >= 3 and speed > 2 then
		local yawRate = -angularVelocity:Dot(up)
		if not handbrake and (car.tractionControl or math.abs(slideAngle) < 0.35) then
			local gripYawRate = spec.lateralGrip * GRAVITY / math.max(math.abs(forwardSpeed), 4)
			local targetYawRate = math.clamp(forwardSpeed * math.tan(car.steer) / rig.wheelbase, -gripYawRate, gripYawRate)
			angularAcceleration -= up * ((targetYawRate - yawRate) * HANDLING.yawResponse)
		elseif math.abs(yawRate) > 1.5 then
			angularAcceleration += up * ((yawRate - sign(yawRate) * 1.5) * 3)
		end
	end

	local linearAcceleration = totalForce / spec.mass * spm
		- angularAcceleration:Cross(offset)
		- angularVelocity:Cross(angularVelocity:Cross(offset))

	local check = linearAcceleration.Magnitude + angularAcceleration.Magnitude
	if check ~= check then
		warn("Charger: physics produced NaN, check the car for zero-size or broken parts")
		car.lastCenter = nil
		return
	end

	-- drive the car: no VectorForce, no mass math, just set its speed
	local gravity = Vector3.yAxis * (workspace.Gravity * deltaTime - GRAVITY * spm * step)
	seat.AssemblyLinearVelocity = engineVelocity + linearAcceleration * step + gravity
	seat.AssemblyAngularVelocity = angularVelocity + angularAcceleration * step

	-- catch hard landings before the car goes through the floor
	if velocity.Y < -CONFIG.floorCatchSpeed then
		local above = math.max(CONFIG.floorCatchHeight * spm, -velocity.Y * spm * step * 2)
		local clearance = CONFIG.floorCatchClearance * spm
		local ground = workspace:Raycast(centerOfMass + Vector3.yAxis * above, Vector3.yAxis * -(above + clearance), car.rayParameters)
		if ground then
			seat.CFrame += Vector3.yAxis * (ground.Position.Y + clearance - centerOfMass.Y)
			local current = seat.AssemblyLinearVelocity
			seat.AssemblyLinearVelocity = Vector3.new(current.X, 0, current.Z)
			car.lastCenter = nil
		end
	end

	car.speed = speed
	if not car.driver then
		return
	end

	car.publishTimer -= deltaTime
	if car.publishTimer <= 0 then
		car.publishTimer = 1 / 30
		seat:SetAttribute("Speed", speed)
		seat:SetAttribute("ForwardSpeed", forwardSpeed)
		seat:SetAttribute("Steer", car.steer)
		seat:SetAttribute("Slip", car.wheelSlip)
		seat:SetAttribute("Handbrake", handbrake)
		seat:SetAttribute("RPM", math.floor(car.rpm))
		seat:SetAttribute("Redline", spec.redline)
		seat:SetAttribute("Gear", car.gear)
		seat:SetAttribute("Direction", car.direction)
		seat:SetAttribute("EngineName", spec.name)
		seat:SetAttribute("Traction", car.tractionControl)
		seat:SetAttribute("Gas", forwardInput)
		seat:SetAttribute("Brake", reverseInput)
		seat:SetAttribute("Grounded", grounded)
		for index = 1, 4 do
			seat:SetAttribute("Travel" .. index, car.travel[index])
		end
	end

	-- say what is wrong instead of failing silently
	if os.clock() - input.time > 3 and os.clock() > car.inputWarning then
		car.inputWarning = os.clock() + 10
		warn("Charger: no input from " .. car.driver.Name .. ". Is the ChargerDrive LocalScript in StarterPlayerScripts and error free?")
	end
	if throttle > 0.5 and not handbrake and brake == 0 and speed < 0.5 then
		car.stuckTime += deltaTime
		if car.stuckTime > 2 then
			car.stuckTime = -8
			reportStuck(car, grounded)
		end
	else
		car.stuckTime = 0
	end
	car.debugTimer -= deltaTime
	if CONFIG.debug and car.debugTimer <= 0 then
		car.debugTimer = 1
		print(string.format("Charger: %d mph | wheels on ground %d/4 | gas %.1f brake %.1f | %s",
			math.floor(speed * MPH_PER_METER_PER_SECOND + 0.5), grounded, throttle, brake,
			if car.direction < 0 then "reverse" else "gear " .. car.gear))
	end
end

--------------------------------------------------------------------------------
-- connections
--------------------------------------------------------------------------------

local function number(value, low, high)
	if type(value) ~= "number" or value ~= value then
		return 0
	end
	return math.clamp(value, low, high)
end

local function carDrivenBy(player, seat)
	local car = typeof(seat) == "Instance" and cars[seat]
	if car and car.driver == player then
		return car
	end
	return nil
end

inputRemote.OnServerEvent:Connect(function(player, seat, forward, reverse, steer, handbrake)
	local car = carDrivenBy(player, seat)
	if car then
		local input = car.input
		input.forward = number(forward, 0, 1)
		input.reverse = number(reverse, 0, 1)
		input.steer = number(steer, -1, 1)
		input.handbrake = handbrake == true
		input.time = os.clock()
	end
end)

actionRemote.OnServerEvent:Connect(function(player, seat, action)
	local car = carDrivenBy(player, seat)
	if not car then
		return
	end
	if action == "exit" then
		eject(car)
	elseif action == "flip" then
		flip(car)
	elseif action == "traction" then
		car.tractionControl = not car.tractionControl
	elseif action == "engine" then
		car.engineIndex = car.engineIndex % #ENGINES + 1
		car.model:SetAttribute("Engine", car.engineIndex)
		car.gear = 1
		car.wheelSlip = 0
	end
end)

local function isDriveSeat(item)
	return item.Name == "DriveSeat" and item:IsA("VehicleSeat")
end

for _, item in workspace:GetDescendants() do
	if isDriveSeat(item) then
		prepareCar(item)
	end
end
workspace.DescendantAdded:Connect(function(item)
	if isDriveSeat(item) then
		task.wait(1) -- let the rest of a spawned car arrive
		if item:IsDescendantOf(workspace) then
			prepareCar(item)
		end
	end
end)
if next(cars) == nil then
	warn("Charger: no VehicleSeat named DriveSeat in Workspace yet")
end

RunService.PreSimulation:Connect(function(deltaTime)
	for seat, car in cars do
		if seat:IsDescendantOf(workspace) then
			stepCar(car, deltaTime)
		else
			cars[seat] = nil
		end
	end
end)
