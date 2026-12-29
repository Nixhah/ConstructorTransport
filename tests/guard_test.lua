-- In-engine test, not for players. Run with tests/run.sh.
function widget:GetInfo()
	return { name = "Transport Guard Test", desc = "", author = "", date = "", license = "GPL", layer = 9999, enabled = true }
end

local SPEED = 15
local LANE_LENGTH, LANE_WIDTH = 3000, 800
local WIN = UnitDefNames.armwin.id

-- Every scenario runs as its own coroutine in its own strip of the map, all at the same time.
---@class Lane
---@field x number
---@field z number
---@field finished integer
---@field loads integer
---@field unloads integer
---@field orderedAt integer
local lanes, threads = {}, {}
local lane ---@type Lane the one whose coroutine is running
local out, setup
local flights = {}
local finishedAll = false
local pointless = 0 -- lifted and set down in the same place
local cleaning = {} ---@type table<integer, boolean> destroyed on purpose

local function log(...)
	out:write(string.format(...), "\n")
	out:flush()
end

local function wait(frames)
	for _ = 1, frames do
		coroutine.yield()
	end
end

local function waitUntil(check, frames)
	for _ = 1, frames do
		if check() then
			return true
		end
		coroutine.yield()
	end
	return false
end

local function check(name, ok, detail)
	log("%s\t%s\t%s", ok and "PASS" or "FAIL", name, detail or "")
end

local function laneOf(unitID)
	local x, _, z = Spring.GetUnitPosition(unitID)
	for _, l in ipairs(lanes) do
		if x and x > l.x - 250 and x < l.x + LANE_LENGTH and math.abs(z - l.z) < LANE_WIDTH / 2 then
			return l
		end
	end
end

local function laneUnits(unitDefID)
	local list = {}
	for _, id in ipairs(Spring.GetTeamUnits(Spring.GetMyTeamID())) do
		if laneOf(id) == lane and (not unitDefID or Spring.GetUnitDefID(id) == unitDefID) then
			list[#list + 1] = id
		end
	end
	return list
end

local function spawn(name, x, z)
	local def, found = UnitDefNames[name].id, nil
	local before = {}
	for _, id in ipairs(laneUnits(def)) do
		before[id] = true
	end
	Spring.SendCommands(string.format("give 1 %s %d @%d,%d,%d", name, Spring.GetMyTeamID(), x, Spring.GetGroundHeight(x, z), z))
	waitUntil(function()
		for _, id in ipairs(laneUnits(def)) do
			if not before[id] then
				found = id
				return true
			end
		end
	end, 600)
	wait(15)
	lane.finished = 0 -- a given building counts as finished too
	return found or error("could not spawn " .. name)
end

local function build(unit, name, x, z, shift)
	local def = UnitDefNames[name].id
	local bx, by, bz = Spring.Pos2BuildPos(def, x, Spring.GetGroundHeight(x, z), z)
	if Spring.TestBuildOrder(def, bx, by, bz, 0) == 0 then
		log("BLOCKED\tcannot build at %d,%d in lane %d,%d", bx, bz, lane.x, lane.z)
	end
	Spring.GiveOrderToUnit(unit, -def, { bx, by, bz, 0 }, shift and { "shift" } or {})
end

local function idle(unit)
	return Spring.ValidUnitID(unit) and #(Spring.GetUnitCommands(unit, 1) or {}) == 0
end

local function cleanUp()
	for _, id in ipairs(laneUnits()) do
		cleaning[id] = true
		Spring.GiveOrderToUnit(id, CMD.SELFD, {}, {})
	end
	waitUntil(function()
		return #laneUnits() == 0
	end, 1200)
	Spring.SendCommands("luarules clearwrecks")
	wait(60)
	lane.finished, lane.loads, lane.unloads = 0, 0, 0
end

local function firstOrder(unit)
	return (Spring.GetUnitCurrentCommand(unit, 1))
end

local function guarded(con)
	local x, _, z = Spring.GetUnitPosition(con)
	local transport = spawn("armatlas", x + 120, z + 40)
	Spring.GiveOrderToUnit(transport, CMD.GUARD, { con }, {})
	wait(20)
	return transport
end

local function row(con, count, gap)
	for i = 1, count do
		build(con, "armwin", lane.x + gap * i, lane.z, i > 1)
	end
end

local function race(conName, count, gap)
	local times, trips = {}, 0
	for turn = 1, 2 do
		local con = spawn(conName, lane.x, lane.z)
		if turn == 2 then
			guarded(con)
		end
		local start = Spring.GetGameFrame()
		row(con, count, gap)
		wait(30)
		waitUntil(function()
			return idle(con)
		end, 30 * 400)
		times[turn] = (Spring.GetGameFrame() - start) / 30
		if turn == 2 then
			trips = lane.unloads
			check(string.format("%s builds everything %d apart", conName, gap), lane.finished == count, lane.finished .. " of " .. count)
		end
		wait(30)
		cleanUp()
	end
	log("RACE\t%s\t%d jobs %d apart\twalking %.1f s\tcarried %.1f s\t%d trips", conName, count, gap, times[1], times[2], trips)
	return times, trips
end

local function mixed(conName, buildings)
	local con = spawn(conName, lane.x, lane.z)
	guarded(con)
	lane.interruptions = 0
	for i, name in ipairs(buildings) do
		local options = UnitDefs[Spring.GetUnitDefID(con)].buildOptions
		local wanted = UnitDefNames[name:gsub("^arm", conName:sub(1, 3))]
		local known = false
		for _, id in ipairs(options) do
			known = known or wanted ~= nil and wanted.id == id
		end
		build(con, known and wanted.name or conName:sub(1, 3) .. "win", lane.x + 550 * i, lane.z + (i % 2) * 150, i > 1)
	end
	wait(30)
	waitUntil(function()
		return idle(con)
	end, 9000)
	check(conName .. " is never interrupted at work", lane.interruptions == 0 and lane.unloads > 0, lane.interruptions .. " times, " .. lane.unloads .. " trips")
end

local function assist(ownTransport)
	local name = ownTransport and "assistant with a transport" or "assistant without a transport"
	local times = {}
	for turn = 1, 2 do
		local leader = spawn("armck", lane.x, lane.z)
		local helper = spawn(ownTransport and "armcv" or "armck", lane.x - 80, lane.z + 60)
		if turn == 2 then
			guarded(leader)
			if ownTransport then
				guarded(helper)
			end
		end
		Spring.GiveOrderToUnit(helper, CMD.GUARD, { leader }, {})
		lane.watch = helper
		lane.watchLoads, lane.helped = 0, 0
		local start = Spring.GetGameFrame()
		row(leader, 3, 900)
		wait(30)
		waitUntil(function()
			return idle(leader)
		end, 9000)
		times[turn] = (Spring.GetGameFrame() - start) / 30
		if turn == 2 then
			if ownTransport then
				check(name .. " is flown along", lane.watchLoads >= 2, lane.watchLoads .. " flights")
				check(name .. " helps", lane.helped >= 2, "with " .. lane.helped .. " of 3")
			else
				check(name .. " is left to walk", lane.watchLoads == 0 and lane.loads > 0, lane.watchLoads .. " of " .. lane.loads .. " flights")
			end
		end
		wait(600)
		local x, _, z = Spring.GetUnitPosition(leader)
		local hx, _, hz = Spring.GetUnitPosition(helper)
		if turn == 2 then
			check(name .. " ends up at its leader", math.diag(x - hx, z - hz) < 350 and firstOrder(helper) == CMD.GUARD, string.format("%d away, order %s", math.diag(x - hx, z - hz), tostring(firstOrder(helper))))
		end
		lane.watch = nil
		cleanUp()
	end
	log("RACE\t%s\t3 jobs 900 apart\twalking %.1f s\tcarried %.1f s", name, times[1], times[2])
end

local scenarios = {
	function()
		local times, trips = race("armck", 4, 700)
		check("carried is faster", times[2] < times[1] and trips >= 3)
	end,
	function()
		race("armcv", 4, 700)
	end,
	function()
		race("armck", 4, 350)
	end,
	function()
		local _, trips = race("armck", 4, 100)
		check("no flights between close jobs", trips == 0, trips .. " trips")
	end,
	-- the last job is flown to as well, and then the constructor is left there to be given more
	function()
		local con = spawn("armck", lane.x, lane.z)
		local transport = guarded(con)
		build(con, "armwin", lane.x + 900, lane.z)
		waitUntil(function()
			return lane.unloads == 1
		end, 1500)
		check("last job is flown to", lane.unloads == 1, lane.loads .. " loads")
		waitUntil(function()
			return idle(con)
		end, 3000)
		wait(300)
		check("stays down after the last job", lane.loads == 1 and lane.finished == 1 and idle(con), string.format("%d loads, %d built", lane.loads, lane.finished))
		build(con, "armwin", lane.x + 2100, lane.z)
		waitUntil(function()
			return lane.unloads == 2
		end, 1500)
		check("picks up again for a new job", lane.unloads == 2, lane.loads .. " loads")

		-- right click: the widget is loaded a second time to ask it directly, as there is no mouse here
		local env = setmetatable({ WG = WG, widgetHandler = {} }, { __index = getfenv(1) })
		env.widget = env
		VFS.Include("LuaUI/Widgets/unit_transport_guard_constructor.lua", env, VFS.RAW)
		env:SelectionChanged({ transport })
		check("right click on a constructor guards", env:DefaultCommand("unit", con) == CMD.GUARD)
		check("right click elsewhere is unchanged", env:DefaultCommand("unit", transport) == nil and env:DefaultCommand("feature", 1) == nil and env:DefaultCommand() == nil)
		env:SelectionChanged({ transport, con })
		check("right click with other units selected is unchanged", env:DefaultCommand("unit", con) == nil)
	end,
	-- an assistant with a transport of its own, then one whose leader has the only transport
	function()
		assist(true)
	end,
	function()
		assist(false)
	end,
	-- a chain, and two that guard each other
	function()
		local leader = spawn("armck", lane.x + 1500, lane.z)
		local second = spawn("armck", lane.x, lane.z)
		local third = spawn("armck", lane.x - 80, lane.z + 80)
		guarded(second)
		guarded(third)
		build(leader, "armwin", lane.x + 1550, lane.z + 100)
		Spring.GiveOrderToUnit(second, CMD.GUARD, { leader }, {})
		Spring.GiveOrderToUnit(third, CMD.GUARD, { second }, {})
		waitUntil(function()
			return lane.unloads == 2
		end, 1500)
		wait(60)
		local x = Spring.GetUnitPosition(second)
		local x3 = Spring.GetUnitPosition(third)
		check("a chain of assistants is flown", math.abs(x - lane.x - 1500) < 300 and math.abs(x3 - lane.x - 1500) < 400, string.format("%d and %d away, %d flights", x - lane.x - 1500, x3 - lane.x - 1500, lane.unloads))
		Spring.GiveOrderToUnit(second, CMD.GUARD, { third }, {})
		wait(300)
		local before = lane.loads
		wait(600)
		check("two guarding each other stay put", lane.loads == before, lane.loads - before .. " flights")
	end,
	-- the job at hand is taken out of the queue
	function()
		local con = spawn("armck", lane.x, lane.z)
		guarded(con)
		build(con, "armwin", lane.x + 100, lane.z)
		build(con, "armwin", lane.x + 1400, lane.z, true)
		build(con, "armwin", lane.x + 2100, lane.z, true)
		waitUntil(function()
			return Spring.GetUnitIsBuilding(con)
		end, 600)
		wait(60)
		local _, _, tag = Spring.GetUnitCurrentCommand(con, 1)
		Spring.GiveOrderToUnit(con, CMD.REMOVE, { tag }, 0)
		waitUntil(function()
			return lane.loads > 0
		end, 600)
		check("picks up after a job was removed", lane.loads > 0, lane.loads .. " loads")
	end,
	-- buildings of all sizes: a constructor at work is left alone
	function()
		mixed("armck", { "armsolar", "armlab", "armllt", "armvp", "armwin" })
	end,
	function()
		mixed("armcv", { "armap", "armestor", "armrad", "armmakr", "armsolar" })
	end,
	-- a job that cannot be reached on foot
	function()
		local con = spawn("armck", lane.x, lane.z)
		local x, y, z = Spring.GetUnitPosition(con)
		local pathType = UnitDefNames.armck.moveDef.id
		local spot
		for px = 300, Game.mapSizeX - 300, 300 do
			for pz = 300, Game.mapSizeZ - 300, 300 do
				local away = math.diag(px - x, pz - z)
				if away > 600 and (not spot or away < spot[3]) then
					local bx, by, bz = Spring.Pos2BuildPos(WIN, px, Spring.GetGroundHeight(px, pz), pz)
					if by > 5 and Spring.TestBuildOrder(WIN, bx, by, bz, 0) ~= 0 and #Spring.GetUnitsInCylinder(bx, bz, 900) == 0 then
						local path = Spring.RequestPath(pathType, x, y, z, bx, by, bz, 100)
						local points = path and path:GetPathWayPoints()
						local last = points and points[#points] or { x, y, z }
						if math.diag(last[1] - bx, last[3] - bz) > 400 then
							spot = { bx, bz, away }
						end
					end
				end
			end
		end
		if not spot then
			log("SKIP\teverything can be reached on foot here")
			return
		end
		guarded(con)
		build(con, "armwin", spot[1], spot[2])
		wait(30)
		waitUntil(function()
			return idle(con)
		end, 4000)
		local built = Spring.GetUnitsInCylinder(spot[1], spot[2], 30)
		local done = false
		for _, id in ipairs(built) do
			done = done or Spring.GetUnitDefID(id) == WIN and not Spring.GetUnitIsBeingBuilt(id)
		end
		check("builds where it cannot walk", done, string.format("at %d,%d, %d away", spot[1], spot[2], math.diag(spot[1] - x, spot[2] - z)))
	end,
	-- orders without a position survive the trip
	function()
		local con = spawn("armck", lane.x, lane.z)
		local target = spawn("armwin", lane.x + 1300, lane.z)
		guarded(con)
		Spring.SelectUnitArray({ con })
		build(con, "armwin", lane.x + 700, lane.z)
		Spring.GiveOrderToUnit(con, CMD.RECLAIM, { target }, { "shift" })
		build(con, "armwin", lane.x + 1400, lane.z + 300, true)
		waitUntil(function()
			return lane.unloads == 1
		end, 1500)
		wait(30)
		local queue = Spring.GetUnitCommands(con, -1) or {}
		check("stays selected", Spring.IsUnitSelected(con))
		check("queue is whole after a trip", #queue == 3 and queue[2].id == CMD.RECLAIM, #queue .. " orders")
		waitUntil(function()
			return idle(con)
		end, 6000)
		check("unit target order is carried out", not Spring.ValidUnitID(target) and lane.finished == 2, lane.finished .. " built")
	end,
	-- the player takes the transport back before pickup
	function()
		local con = spawn("armck", lane.x, lane.z)
		local transport = guarded(con)
		row(con, 1, 900)
		waitUntil(function()
			return firstOrder(con) == CMD.WAIT
		end, 600)
		check("constructor is held for pickup", firstOrder(con) == CMD.WAIT)
		Spring.GiveOrderToUnit(transport, CMD.STOP, {}, {})
		wait(60)
		check("stopped transport stays free", firstOrder(transport) == nil and Spring.GetUnitTransporter(con) == nil or Spring.GetUnitTransporter(con) == transport, tostring(firstOrder(transport)))
		if not Spring.GetUnitTransporter(con) then
			check("constructor walks on", firstOrder(con) == -UnitDefNames.armwin.id, tostring(firstOrder(con)))
		end
	end,
	-- the transport dies on its way to the pickup
	function()
		local con = spawn("armck", lane.x, lane.z)
		local transport = spawn("armatlas", lane.x + 2800, lane.z)
		Spring.GiveOrderToUnit(transport, CMD.GUARD, { con }, {})
		wait(15)
		row(con, 1, 900)
		waitUntil(function()
			return firstOrder(transport) == CMD.LOAD_UNITS or firstOrder(transport) == GameCMD.TRANSPORT_LOAD_UNIT
		end, 300)
		check("comes from afar", firstOrder(transport) ~= CMD.GUARD)
		Spring.GiveOrderToUnit(transport, CMD.SELFD, {}, {})
		waitUntil(function()
			return not Spring.ValidUnitID(transport)
		end, 600)
		wait(60)
		check("constructor goes on without it", firstOrder(con) == -UnitDefNames.armwin.id, tostring(firstOrder(con)))
	end,
	-- new orders for the passenger while in the air
	function()
		local con = spawn("armck", lane.x, lane.z)
		local transport = guarded(con)
		row(con, 1, 1500)
		waitUntil(function()
			return lane.loads == 1
		end, 900)
		wait(15)
		build(con, "armwin", lane.x + 700, lane.z + 300)
		build(con, "armwin", lane.x + 750, lane.z + 200, true)
		waitUntil(function()
			return lane.unloads == 1
		end, 900)
		local x, _, z = Spring.GetUnitPosition(con)
		check("follows new orders in the air", math.diag(x - lane.x - 700, z - lane.z - 300) < 250, string.format("set down %d away", math.diag(x - lane.x - 700, z - lane.z - 300)))
		waitUntil(function()
			return idle(con)
		end, 3000)
		check("and builds them", lane.finished == 2, lane.finished .. " built")
		check("guard is still there", firstOrder(transport) == CMD.GUARD)
	end,
	-- stopped in the air
	function()
		local con = spawn("armck", lane.x, lane.z)
		local transport = guarded(con)
		row(con, 1, 1500)
		waitUntil(function()
			return lane.loads == 1
		end, 900)
		wait(15)
		lane.stopped = true
		Spring.GiveOrderToUnit(con, CMD.STOP, {}, {})
		waitUntil(function()
			return lane.unloads == 1
		end, 900)
		wait(60)
		local x, _, z = Spring.GetUnitPosition(con)
		check("stopped passenger is set down", lane.unloads == 1 and idle(con), string.format("%d loads, %d unloads, order %s, carried by %s, at %d,%d in lane %d,%d", lane.loads, lane.unloads, tostring(firstOrder(con)), tostring((Spring.GetUnitTransporter(con))), x or -1, z or -1, lane.x, lane.z))
	end,
	-- two transports, one constructor
	function()
		local con = spawn("armck", lane.x, lane.z)
		guarded(con)
		guarded(con)
		row(con, 3, 700)
		wait(30)
		waitUntil(function()
			return idle(con)
		end, 9000)
		check("two transports share the work", lane.finished == 3 and lane.loads == lane.unloads, string.format("%d built, %d trips", lane.finished, lane.unloads))
	end,
	-- repeat must not pile up orders
	function()
		local con = spawn("armck", lane.x, lane.z)
		local transport = guarded(con)
		Spring.GiveOrderToUnit(transport, CMD.REPEAT, { 1 }, {})
		row(con, 3, 700)
		wait(30)
		waitUntil(function()
			return idle(con)
		end, 9000)
		wait(60)
		check("no leftovers with repeat on", #Spring.GetUnitCommands(transport, -1) == 1, #Spring.GetUnitCommands(transport, -1) .. " orders")
	end,
}

---Flat, dry and empty strips that do not overlap, the best first.
local function findLanes(count)
	local spots = {}
	for x = 300, Game.mapSizeX - LANE_LENGTH - 100, 200 do
		for z = LANE_WIDTH / 2, Game.mapSizeZ - LANE_WIDTH / 2, 200 do
			local rough, wet = 0, false
			for dx = -150, LANE_LENGTH, 150 do
				for dz = -300, 300, 150 do
					local _, _, _, slope = Spring.GetGroundNormal(x + dx, z + dz)
					rough = rough + slope
					wet = wet or Spring.GetGroundHeight(x + dx, z + dz) < 5
				end
			end
			local usable = not wet and #Spring.GetUnitsInRectangle(x - 900, z - 900, x + LANE_LENGTH + 600, z + 900) == 0
			for _, spot in ipairs({ { 350, 0 }, { 700, 0 }, { 900, 0 }, { 1050, 0 }, { 1300, 0 }, { 1400, 0 }, { 1500, 0 }, { 2100, 0 }, { 2800, 0 }, { 1400, 300 }, { 700, 300 }, { 750, 200 } }) do
				local px, pz = x + spot[1], z + spot[2]
				local bx, by, bz = Spring.Pos2BuildPos(WIN, px, Spring.GetGroundHeight(px, pz), pz)
				usable = usable and Spring.TestBuildOrder(WIN, bx, by, bz, 0) ~= 0
			end
			rough = rough + #Spring.GetFeaturesInRectangle(x - 200, z - 300, x + LANE_LENGTH, z + 300) * 0.1
			if usable then
				spots[#spots + 1] = { x = x, z = z, rough = rough }
			end
		end
	end
	table.sort(spots, function(a, b)
		return a.rough < b.rough
	end)
	for _, spot in ipairs(spots) do
		local free = #lanes < count
		for _, l in ipairs(lanes) do
			free = free and (math.abs(l.z - spot.z) >= LANE_WIDTH or math.abs(l.x - spot.x) >= LANE_LENGTH + 300)
		end
		if free then
			lanes[#lanes + 1] = { x = spot.x, z = spot.z, finished = 0, loads = 0, unloads = 0, orderedAt = 0 }
			log("LANE\t%d,%d\troughness %.2f", spot.x, spot.z, spot.rough)
		end
	end
	if #lanes == 0 then
		error("no room on this map")
	end
end

local function main()
	wait(30)
	Spring.SendCommands("cheat 1", "globallos", "setmaxspeed " .. SPEED, "setminspeed " .. SPEED)
	wait(60)
	findLanes(#scenarios)
	local nextScenario = 1
	for i = 1, #lanes do
		threads[i] = coroutine.create(function()
			while scenarios[nextScenario] do
				nextScenario = nextScenario + 1
				lane.name = "scenario " .. nextScenario - 1
				lane.stopped = nil
				scenarios[nextScenario - 1]()
				cleanUp()
			end
		end)
	end
end

local function finish()
	check("nobody is lifted for nothing", pointless == 0, pointless .. " times")
	table.sort(flights)
	for i = 1, #flights do
		log("FLIGHT\t%s", flights[i])
	end
	log("END")
	finishedAll = true
	out:close()
	Spring.SendCommands("quitforce")
end

function widget:UnitFinished(unitID, unitDefID, unitTeam)
	local l = unitTeam == Spring.GetMyTeamID() and unitDefID == WIN and laneOf(unitID)
	if l then
		l.finished = l.finished + 1
	end
end

---How far it is on foot to the first build order, by the engine's pathfinder.
local function describePath(con)
	local queue = Spring.GetUnitCommands(con, 1)
	local job = queue and queue[1] and queue[1].id < 0 and queue[1].params
	if not job then
		return ""
	end
	local x, y, z = Spring.GetUnitPosition(con)
	local path = Spring.RequestPath(UnitDefs[Spring.GetUnitDefID(con)].moveDef.id, x, y, z, job[1], job[2], job[3], 150)
	local points = path and path:GetPathWayPoints() or {}
	local length, fx, fz = 0, x, z
	for _, p in ipairs(points) do
		length, fx, fz = length + math.diag(p[1] - fx, p[3] - fz), p[1], p[3]
	end
	return string.format("straight %d, path %s of %d points, %d long, ends %d short", math.diag(job[1] - x, job[3] - z), path and "found" or "nil", #points, length, math.diag(job[1] - fx, job[3] - fz))
end

---Reports a constructor that is called away from a building it has started.
local working = {} ---@type table<integer, integer>
local function checkInterruption(unitID, how)
	local target = working[unitID]
	local l = laneOf(unitID)
	if l and target and Spring.ValidUnitID(target) and Spring.GetUnitIsBeingBuilt(target) then
		l.interruptions = (l.interruptions or 0) + 1
		local x, y, z = Spring.GetUnitPosition(unitID)
		local tx, ty, tz = Spring.GetUnitPosition(target)
		local ud = UnitDefs[Spring.GetUnitDefID(target)]
		log("INTERRUPTED\t%s, %s building %s\tdistance %d, height %d, radius def %.0f unit %.0f build %.0f, range %d, progress %.2f", l.name or "?", how, ud.name, math.diag(x - tx, z - tz), y - ty, ud.radius, Spring.GetUnitRadius(target), ud.buildeeBuildRadius or -9, UnitDefs[Spring.GetUnitDefID(unitID)].buildDistance, select(2, Spring.GetUnitIsBeingBuilt(target)))
	end
end

local function trackWork()
	for _, unitID in ipairs(Spring.GetTeamUnits(Spring.GetMyTeamID())) do
		local target = Spring.GetUnitIsBuilding(unitID)
		local l = target and laneOf(unitID)
		if l then
			if l.watch == unitID and working[unitID] ~= target then
				l.helped = l.helped + 1
			end
			working[unitID] = target
		end
	end
end

---Every order of the units in the lane, for finding out what happened: set lane.trace.
local function trace(unitID, what, cmdID, params, tag)
	local l = laneOf(unitID)
	if l and l.trace then
		local queue = {}
		for i, c in ipairs(Spring.GetUnitCommands(unitID, 6) or {}) do
			queue[i] = c.id .. "#" .. c.tag
		end
		log("TRACE\tframe %d %s %s %d(%s)#%s\tqueue %s", Spring.GetGameFrame(), UnitDefs[Spring.GetUnitDefID(unitID)].name, what, cmdID, table.concat(params or {}, ","), tostring(tag), table.concat(queue, " "))
	end
end

function widget:UnitCmdDone(unitID, unitDefID, unitTeam, cmdID, params, options, tag)
	trace(unitID, "done", cmdID, params, tag)
end

function widget:UnitCommand(unitID, unitDefID, unitTeam, cmdID, params, options, tag)
	trace(unitID, "gets", cmdID, params, tag)
	local l = cmdID == CMD.INSERT and laneOf(unitID)
	if cmdID == CMD.WAIT and unitTeam == Spring.GetMyTeamID() then
		checkInterruption(unitID, "held")
	end
	if l and (params[2] == CMD.LOAD_UNITS or params[2] == GameCMD.TRANSPORT_LOAD_UNIT) then
		l.orderedAt = Spring.GetGameFrame()
		l.fromX, _, l.fromZ = Spring.GetUnitPosition(unitID)
		l.path = describePath(params[4])
		checkInterruption(params[4], "called")
	end
end

function widget:UnitDestroyed(unitID, unitDefID, unitTeam, attackerID, attackerDefID)
	local l = unitTeam == Spring.GetMyTeamID() and not cleaning[unitID] and laneOf(unitID)
	if l then
		log("DIED\t%s, frame %d: %s in lane %d,%d by %s", l.name or "?", Spring.GetGameFrame(), UnitDefs[unitDefID].name, l.x, l.z, attackerDefID and UnitDefs[attackerDefID].name or "nobody")
	end
end

function widget:UnitLoaded(unitID)
	checkInterruption(unitID, "lifted")
	local l = laneOf(unitID)
	if l then
		l.loads = l.loads + 1
		trace(unitID, "LOADED", 0)
		l.loadedAt = Spring.GetGameFrame()
		if l.watch == unitID then
			l.watchLoads = l.watchLoads + 1
		end
		l.loadX, _, l.loadZ = Spring.GetUnitPosition(unitID)
	end
end

function widget:UnitUnloaded(unitID)
	local l = laneOf(unitID)
	if l and l.loadedAt then
		l.unloads = l.unloads + 1
		trace(unitID, "UNLOADED", 0)
		local x, _, z = Spring.GetUnitPosition(unitID)
		if math.diag(x - l.loadX, z - l.loadZ) < 80 and not l.stopped then
			pointless = pointless + 1
		end
		flights[#flights + 1] = string.format("%s, frame %d\t", l.name, Spring.GetGameFrame()) .. string.format("ride %4d elmos in %.1f s\tpickup from %d elmos in %.1f s", math.diag(x - l.loadX, z - l.loadZ), (Spring.GetGameFrame() - l.loadedAt) / 30, math.diag(l.loadX - (l.fromX or 0), l.loadZ - (l.fromZ or 0)), (l.loadedAt - l.orderedAt) / 30) .. "\t" .. (l.path or "")
	end
end

local function resume(thread)
	if coroutine.status(thread) == "suspended" then
		local ok, message = coroutine.resume(thread)
		if not ok then
			log("FAIL\tscript error\t%s", tostring(message))
		end
	end
	return coroutine.status(thread) ~= "dead"
end

function widget:GameFrame()
	if finishedAll then
		return
	end
	if not out then
		out = io.open("LuaUI/Config/guard_test.txt", "w")
		setup = coroutine.create(main)
	end
	if resume(setup) then
		return
	end
	trackWork()
	local busy = false
	for i, thread in ipairs(threads) do
		lane = lanes[i]
		busy = resume(thread) or busy
	end
	if not busy then
		finish()
	end
end
