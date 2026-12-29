-- In-engine tool, not for players: logs what transports and the constructors they guard do. Run with tests/replay.sh.
function widget:GetInfo()
	return { name = "Transport Replay Log", desc = "", author = "", date = "", license = "GPL", layer = 9999, enabled = true }
end

local out = io.open("LuaUI/Config/replay_log.txt", "w")
local watched = {} ---@type table<integer, boolean> guarded constructors
local isTransport, isBuilder = {}, {}
for id, ud in pairs(UnitDefs) do
	isTransport[id] = ud.isTransport and ud.canFly
	isBuilder[id] = ud.isBuilder and ud.speed > 0
end
local names = {}
for name, id in pairs(CMD) do
	if type(id) == "number" and type(name) == "string" then
		names[id] = name
	end
end

local function commandName(id)
	return id < 0 and UnitDefs[-id].name or names[id] or tostring(id)
end

Spring.SendCommands("setmaxspeed 30", "setminspeed 30", "setspeed 30", "speed 30")

local function log(...)
	out:write("f" .. Spring.GetGameFrame() .. "\t" .. string.format(...), "\n")
	out:flush()
end

local function describe(unitID)
	if not Spring.ValidUnitID(unitID) then
		return "gone"
	end
	local ud = UnitDefs[Spring.GetUnitDefID(unitID)]
	local x, y, z = Spring.GetUnitPosition(unitID)
	local text = string.format("%s %d at %d,%d,%d", ud.name, unitID, x, y, z)
	local target = Spring.GetUnitIsBuilding(unitID)
	if target then
		text = text .. string.format(" BUILDING %s %.0f%%", UnitDefs[Spring.GetUnitDefID(target)].name, 100 * (select(2, Spring.GetUnitIsBeingBuilt(target)) or 1))
	end
	local queue = {}
	for i, c in ipairs(Spring.GetUnitCommands(unitID, 5) or {}) do
		queue[i] = commandName(c.id)
		if c.id < 0 then
			local def = UnitDefs[-c.id]
			queue[i] = queue[i] .. string.format("(%.0f away, height %.0f vs ground %.0f, reach %.0f+%.0f/%.0f)", math.diag(c.params[1] - x, c.params[3] - z), c.params[2], Spring.GetGroundHeight(c.params[1], c.params[3]), ud.buildDistance, def.buildeeBuildRadius or -9, def.radius)
		end
		if c.options.internal then
			queue[i] = queue[i] .. "*"
		end
	end
	return text .. " | " .. table.concat(queue, ", ")
end

function widget:UnitCommand(unitID, unitDefID, _, cmdID, params, options)
	if isTransport[unitDefID] then
		if cmdID == CMD.GUARD and params[1] then
			watched[params[1]] = true
		end
		log("TRANSPORT %d gets %s %s", unitID, commandName(cmdID), cmdID == CMD.INSERT and commandName(params[2]) or table.concat(params, ","))
	elseif watched[unitID] then
		log("CON %d gets %s%s", unitID, options.shift and "shift " or "", commandName(cmdID))
	end
	if isTransport[unitDefID] or cmdID == CMD.WAIT and watched[unitID] then
		for id in pairs(watched) do
			log("   %s", describe(id))
		end
	end
end

function widget:UnitLoaded(unitID)
	if not isBuilder[Spring.GetUnitDefID(unitID)] then
		return
	end
	log("LOADED %s", describe(unitID))
end

function widget:UnitUnloaded(unitID)
	if not isBuilder[Spring.GetUnitDefID(unitID)] then
		return
	end
	log("UNLOADED %s", describe(unitID))
end

function widget:GameFrame(frame)
	if frame % 30 == 0 then
		local _, fullView = Spring.GetSpectatingState()
		if not fullView then
			Spring.SendCommands("specfullview 3")
		end
		for _, id in ipairs(Spring.GetAllUnits()) do
			if isTransport[Spring.GetUnitDefID(id)] then
				log("... %s", describe(id))
				local cmdID, _, _, target = Spring.GetUnitCurrentCommand(id, 1)
				if cmdID == CMD.GUARD then
					watched[target] = true
				end
			end
		end
		for id in pairs(watched) do
			log("... %s", describe(id))
		end
	end
end

function widget:GameOver()
	log("END")
	Spring.SendCommands("quitforce")
end
