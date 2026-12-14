-- DataService (ModuleScript)
-- Location: ServerScriptService > Server > Services > DataService
-- Saves and loads each player's progress with DataStoreService (no libraries).
--   * One key per player ("Player_<UserId>") in the "MergeABlob_v1" store.
--   * Load on join: 3 tries with backoff. If it fails the player's session is
--     marked NOT saveable, so a bad load can never overwrite a good save.
--   * Saving uses UpdateAsync plus a simple session lock (SessionJobId +
--     LockTime). A lock older than 30 minutes counts as stale.
--   * Autosave every 120 s, save on leaving, and in game:BindToClose save
--     everyone in parallel and wait.
--   * In Studio with API access off, DataStore calls error. We warn once and
--     play without saving.
-- Saved: cash, plot blobs, discoveries, upgrades, backpack, biomes, nursery
-- (optional), TotalPlayTime and FirstJoin.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyConfig = require(Shared:WaitForChild("EconomyConfig"))
local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local Services = script.Parent
local BlobService = require(Services:WaitForChild("BlobService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))
local DiscoveryService = require(Services:WaitForChild("DiscoveryService"))
local UpgradeService = require(Services:WaitForChild("UpgradeService"))
local BackpackService = require(Services:WaitForChild("BackpackService"))
local BiomeService = require(Services:WaitForChild("BiomeService"))
local FusionService = require(Services:WaitForChild("FusionService"))
local FastTravelService = require(Services:WaitForChild("FastTravelService"))
local RanchService = require(Services:WaitForChild("RanchService"))
local FeedingService = require(Services:WaitForChild("FeedingService"))
local GemService = require(Services:WaitForChild("GemService"))
local ResearchService = require(Services:WaitForChild("ResearchService"))
local EcosystemService = require(Services:WaitForChild("EcosystemService"))
local IndexService = require(Services:WaitForChild("IndexService"))
local ExplorationService = require(Services:WaitForChild("ExplorationService"))
local WorkshopService = require(Services:WaitForChild("WorkshopService"))
-- Optional: written by another worker, only used if it exists
local NurseryModule = Services:FindFirstChild("NurseryService")
local NurseryService = if NurseryModule then require(NurseryModule) else nil

local DataService = {}

local TAG = "[DataService]"
local STORE_NAME = "MergeABlob_v1"
local CURRENT_VERSION = 2
local LOAD_TRIES = 3
local SAVE_TRIES = 3
local LOCK_STALE_SECONDS = 30 * 60
local LOCKED_RETRY_DELAY = 6 -- seconds between tries while another server holds the lock
local AUTOSAVE_INTERVAL = 120
local SHUTDOWN_WAIT = 25 -- BindToClose gets 30 s in total

local JOB_ID = if game.JobId ~= "" then game.JobId else "Studio"

type Session = {
	Data: any, -- last loaded or saved record (used for FirstJoin / play time)
	Saveable: boolean,
	JoinClock: number,
	BasePlayTime: number,
	Writing: boolean,
	Closing: boolean, -- final save already started
	IsNew: boolean,
}

local store: DataStore? = nil
local storeDisabled = false -- API access off (Studio): play without saving
local warnedDisabled = false
local sessions: { [Player]: Session } = {}
local pendingWrites = 0
local started = false

----------------------------------------------------------------------
-- Pure data helpers (no Roblox calls, unit tested)
----------------------------------------------------------------------

local function isNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function cleanBlobList(list: any): { { Species: string, Mutation: string, SlotIndex: number } }
	local out = {}
	if type(list) == "table" then
		for _, item in list do
			if type(item) == "table" and type(item.Species) == "string" then
				table.insert(out, {
					Species = item.Species,
					Mutation = if type(item.Mutation) == "string" then item.Mutation else "Normal",
					SlotIndex = if isNumber(item.SlotIndex) then math.floor(item.SlotIndex) else 0,
					Locked = if item.Locked == true then true else nil,
					Care = if type(item.Care) == "table" then item.Care else nil, -- Ranch v2
				})
			end
		end
	end
	return out
end

-- Brings any saved record (nil, old version, missing fields) up to the
-- current shape. Never errors. Returns a new table; unknown fields are kept.
function DataService.Migrate(raw: any): any
	local data: any = {}
	if type(raw) == "table" then
		for k, v in raw do
			data[k] = v
		end
	end
	local version = if isNumber(data.Version) then data.Version else 0

	-- v0 -> v1: the first real layout. Fill every field with a safe default.
	if version < 1 then
		-- (nothing to convert yet; missing fields are filled below)
		version = 1
	end
	-- v1 -> v2: the ranch. Blobs get care stats (filled in by BlobService
	-- defaults when missing) and the player gets a ranch with one Standard pen.
	if version < 2 then
		if type(data.Ranch) ~= "table" then
			data.Ranch = { Pens = { "Standard" } }
		end
		version = 2
	end
	-- Future versions: add `if version < 3 then ... version = 3 end` here.

	data.Version = version
	data.Cash = if isNumber(data.Cash) then math.max(data.Cash, 0) else EconomyConfig.StartingCash
	data.Blobs = cleanBlobList(data.Blobs)
	data.Discoveries = if type(data.Discoveries) == "table" then data.Discoveries else {}
	data.Upgrades = if type(data.Upgrades) == "table" then data.Upgrades else {}
	data.Backpack = cleanBlobList(data.Backpack)
	data.Biomes = if type(data.Biomes) == "table" then data.Biomes else {}
	data.TotalPlayTime = if isNumber(data.TotalPlayTime) then math.max(data.TotalPlayTime, 0) else 0
	data.FirstJoin = if isNumber(data.FirstJoin) then data.FirstJoin else os.time()
	-- Nursery stays whatever it was (nil is fine): NurseryService validates it
	if type(data.SessionJobId) ~= "string" then
		data.SessionJobId = nil
	end
	if not isNumber(data.LockTime) then
		data.LockTime = nil
	end
	return data
end

-- True if another server holds a fresh lock on this record
function DataService.IsLockedByOther(record: any, now: number): boolean
	if type(record) ~= "table" or type(record.SessionJobId) ~= "string" or record.SessionJobId == JOB_ID then
		return false
	end
	local lockTime = if isNumber(record.LockTime) then record.LockTime else 0
	return now - lockTime < LOCK_STALE_SECONDS
end

local function looksLikeStudioApiError(message: string): boolean
	local lower = string.lower(message)
	return string.find(lower, "studio", 1, true) ~= nil and string.find(lower, "api", 1, true) ~= nil
end

----------------------------------------------------------------------
-- DataStore access
----------------------------------------------------------------------

local function keyFor(player: Player): string
	return "Player_" .. tostring(player.UserId)
end

local function getStore(): DataStore?
	if storeDisabled then
		return nil
	end
	if store then
		return store
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
		return store
	end
	return nil
end

local function disableSaving(message: string)
	storeDisabled = true
	if not warnedDisabled then
		warnedDisabled = true
		warn(TAG, "DataStore access is off, so progress will NOT be saved this session. In Studio enable Game Settings > Security > 'Enable Studio Access to API Services'. (" .. message .. ")")
	end
end

local function notifyLater(player: Player, text: string, color: Color3)
	task.delay(4, function() -- give the client time to build its UI
		if player.Parent then
			NotifyRemote:FireClient(player, text, color)
		end
	end)
end

----------------------------------------------------------------------
-- Load
----------------------------------------------------------------------

-- Loads (and locks) a player's record. Yields.
-- Returns data, status:
--   "ok"       data is the migrated record (data.IsNewPlayer tells if brand new)
--   "disabled" saving is unavailable here (Studio without API access): data nil
--   "failed"   loading failed after all tries: data nil, session NOT saveable
function DataService.Load(player: Player): (any?, string)
	local ds = getStore()
	if not ds then
		sessions[player] = nil
		return nil, "disabled"
	end
	local key = keyFor(player)
	local lastError = "unknown error"

	for attempt = 1, LOAD_TRIES do
		local lockedByOther = false
		local corrupt = false
		local isNew = false
		local ok, result = pcall(function()
			return ds:UpdateAsync(key, function(old)
				lockedByOther, corrupt, isNew = false, false, false -- the function may run more than once
				local now = os.time()
				if old ~= nil and type(old) ~= "table" then
					corrupt = true
					return nil -- do not overwrite something we do not understand
				end
				if DataService.IsLockedByOther(old, now) then
					lockedByOther = true
					return nil
				end
				isNew = old == nil
				local data = DataService.Migrate(old)
				data.SessionJobId = JOB_ID
				data.LockTime = now
				return data
			end)
		end)

		if not player.Parent then
			-- Left while loading. If we took the lock, give it back.
			if ok and result ~= nil then
				DataService.ReleaseLockOnly(player)
			end
			return nil, "failed"
		end

		if ok and result ~= nil then
			local data = result
			data.IsNewPlayer = isNew -- runtime flag, stripped before saving
			local session: Session = {
				Data = data,
				Saveable = true,
				JoinClock = os.clock(),
				BasePlayTime = data.TotalPlayTime,
				Writing = false,
				Closing = false,
				IsNew = isNew,
			}
			sessions[player] = session
			return data, "ok"
		end

		if not ok then
			lastError = tostring(result)
			if RunService:IsStudio() and looksLikeStudioApiError(lastError) then
				disableSaving(lastError)
				return nil, "disabled"
			end
		elseif lockedByOther then
			lastError = "record is locked by another server"
		elseif corrupt then
			lastError = "saved data is not a table"
			break -- retrying cannot help
		else
			lastError = "update was cancelled"
		end
		warn(TAG, string.format("Load attempt %d/%d for %s failed: %s", attempt, LOAD_TRIES, player.Name, lastError))
		if attempt < LOAD_TRIES then
			task.wait(if lockedByOther then LOCKED_RETRY_DELAY else 2 ^ attempt) -- 2 s, 4 s
		end
	end

	if not player.Parent then
		return nil, "failed" -- left during the backoff wait: nothing to keep
	end
	-- Failed: keep a not-saveable session marker so nothing ever gets written
	sessions[player] = {
		Data = nil,
		Saveable = false,
		JoinClock = os.clock(),
		BasePlayTime = 0,
		Writing = false,
		Closing = false,
		IsNew = false,
	}
	warn(TAG, "Could not load data for", player.Name, "- their progress will NOT be saved this session.")
	notifyLater(player, "Your saved data could not be loaded, so progress won't be saved this session. Rejoin to try again.", Color3.fromRGB(255, 120, 120))
	return nil, "failed"
end

-- True if this player's progress will be written back
function DataService.IsSaveable(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and session.Saveable and not session.Closing
end

----------------------------------------------------------------------
-- Save
----------------------------------------------------------------------

local function safeSerialize<T>(label: string, fn: () -> T, fallback: T): T
	local ok, result = pcall(fn)
	if ok then
		return result
	end
	warn(TAG, "Could not serialize", label, result)
	return fallback
end

-- Collects the player's current state into a plain table. Runs synchronously
-- (no yielding), so it is safe to call right before the services are cleared.
local function snapshot(player: Player, session: Session): any
	local playTime = session.BasePlayTime + (os.clock() - session.JoinClock)
	local data: any = {
		Version = CURRENT_VERSION,
		Cash = CurrencyService.Get(player),
		Blobs = safeSerialize("blobs", function() return BlobService.Serialize(player) end, nil),
		Discoveries = safeSerialize("discoveries", function() return DiscoveryService.Serialize(player) end, nil),
		Upgrades = safeSerialize("upgrades", function() return UpgradeService.Serialize(player) end, nil),
		Backpack = safeSerialize("backpack", function() return BackpackService.Serialize(player) end, nil),
		Biomes = safeSerialize("biomes", function() return BiomeService.Serialize(player) end, nil),
		FusionHistory = safeSerialize("fusion history", function() return FusionService.Serialize(player) end, nil),
		MapDiscovery = safeSerialize("map discovery", function() return FastTravelService.Serialize(player) end, nil),
		Ranch = safeSerialize("ranch", function() return RanchService.Serialize(player) end, nil),
		Feeding = safeSerialize("feeding", function() return FeedingService.Serialize(player) end, nil),
		Gems = safeSerialize("gems", function() return GemService.Serialize(player) end, nil),
		Research = safeSerialize("research", function() return ResearchService.Serialize(player) end, nil),
		Ecosystem = safeSerialize("ecosystem", function() return EcosystemService.Serialize(player) end, nil),
		Index = safeSerialize("index", function() return IndexService.Serialize(player) end, nil),
		Exploration = safeSerialize("exploration", function() return ExplorationService.Serialize(player) end, nil),
		Workshop = safeSerialize("workshop", function() return WorkshopService.Serialize(player) end, nil),
		TotalPlayTime = math.floor(playTime),
		FirstJoin = if session.Data and isNumber(session.Data.FirstJoin) then session.Data.FirstJoin else os.time(),
	}
	if NurseryService then
		data.Nursery = safeSerialize("nursery", function() return NurseryService.Serialize(player) end, nil)
	end
	return data
end
DataService._snapshot = snapshot

-- Writes a snapshot. Yields. release = also drop the session lock.
-- Returns true on success.
local function writeSnapshot(player: Player, session: Session, snap: any, release: boolean): boolean
	local ds = getStore()
	if not ds then
		return false
	end
	-- One write at a time per player
	while session.Writing do
		task.wait(0.1)
	end
	session.Writing = true
	pendingWrites += 1

	local success = false
	local lostLock = false
	local lastError = ""
	for attempt = 1, SAVE_TRIES do
		lostLock = false
		local ok, err = pcall(function()
			ds:UpdateAsync(keyFor(player), function(old)
				lostLock = false
				local now = os.time()
				if old ~= nil and type(old) ~= "table" then
					lostLock = true
					return nil
				end
				if DataService.IsLockedByOther(old, now) then
					lostLock = true -- another server owns this player now: do not overwrite
					return nil
				end
				local record = DataService.Migrate(old) -- keeps unknown fields too
				for k, v in snap do
					record[k] = v
				end
				record.IsNewPlayer = nil
				record.SessionJobId = if release then nil else JOB_ID
				record.LockTime = if release then nil else now
				return record
			end)
		end)
		if ok and not lostLock then
			success = true
			break
		end
		if ok and lostLock then
			lastError = "session lock lost"
			session.Saveable = false
			warn(TAG, "Not saving", player.Name, "- another server holds their data now.")
			break
		end
		lastError = tostring(err)
		if RunService:IsStudio() and looksLikeStudioApiError(lastError) then
			disableSaving(lastError)
			break
		end
		warn(TAG, string.format("Save attempt %d/%d for %s failed: %s", attempt, SAVE_TRIES, player.Name, lastError))
		if attempt < SAVE_TRIES then
			task.wait(2 ^ (attempt - 1)) -- 1 s, 2 s
		end
	end

	if success then
		session.Data = snap
	end
	session.Writing = false
	pendingWrites -= 1
	return success
end

-- Autosave style save. Yields. Safe to call any time for a loaded player.
function DataService.Save(player: Player): boolean
	local session = sessions[player]
	if not session or not session.Saveable or session.Closing or session.Writing or not player.Parent then
		return false
	end
	return writeSnapshot(player, session, snapshot(player, session), false)
end

-- Call from PlayerRemoving BEFORE any service ClearPlayer. The snapshot is
-- taken immediately (no yield), then the write runs in the background and is
-- awaited by BindToClose. Only call this from one place per player.
function DataService.SaveOnLeave(player: Player)
	local session = sessions[player]
	if not session or session.Closing then
		return
	end
	session.Closing = true
	if not session.Saveable then
		sessions[player] = nil -- load failed or lock lost: nothing to write
		return
	end
	local snap = snapshot(player, session) -- taken NOW, before state is cleared
	pendingWrites += 1 -- hold BindToClose open from this very moment
	task.spawn(function()
		writeSnapshot(player, session, snap, true)
		pendingWrites -= 1
		if sessions[player] == session then
			sessions[player] = nil
		end
	end)
end

-- Gives the lock back without writing game data (player left while loading).
function DataService.ReleaseLockOnly(player: Player)
	local ds = getStore()
	sessions[player] = nil
	if not ds then
		return
	end
	pendingWrites += 1
	task.spawn(function()
		pcall(function()
			ds:UpdateAsync(keyFor(player), function(old)
				if type(old) == "table" and old.SessionJobId == JOB_ID then
					old.SessionJobId = nil
					old.LockTime = nil
					return old
				end
				return nil
			end)
		end)
		pendingWrites -= 1
	end)
end

----------------------------------------------------------------------
-- Restoring saved blobs
----------------------------------------------------------------------

-- Re-creates a player's saved plot blobs (and anything that no longer fits
-- goes to the backpack). Call after the plot and every InitPlayer. Returns
-- the number restored.
function DataService.RestoreBlobs(player: Player, saved: any): number
	local restored = 0
	if type(saved) ~= "table" then
		return 0
	end
	for _, item in saved do
		local record, problem = BlobService.SpawnBlob(player, item.Species, item.Mutation, if item.SlotIndex > 0 then item.SlotIndex else nil)
		if not record and problem ~= "Unknown species" then
			record, problem = BlobService.SpawnBlob(player, item.Species, item.Mutation) -- slot clash: any free slot
		end
		if not record and problem ~= "Unknown species" then
			if not BackpackService.Add(player, item.Species, item.Mutation) then
				warn(TAG, "Lost a saved blob for", player.Name, item.Species, problem)
			end
		elseif not record then
			warn(TAG, "Dropped a saved blob with an unknown species:", item.Species)
		end
		if record then
			restored += 1
			if item.Locked then
				BlobService.SetLocked(player, record.SlotIndex, true)
			end
			if item.Care then
				BlobService.SetCare(player, record.SlotIndex, item.Care)
			end
		end
	end
	return restored
end

----------------------------------------------------------------------
-- Autosave and shutdown
----------------------------------------------------------------------

function DataService.Start()
	if started then
		return
	end
	started = true

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			if storeDisabled then
				continue
			end
			for _, player in Players:GetPlayers() do
				task.spawn(DataService.Save, player) -- in parallel, so one slow save can't hold up the rest
			end
		end
	end)

	game:BindToClose(function()
		if RunService:IsStudio() and storeDisabled then
			return
		end
		for _, player in Players:GetPlayers() do
			-- Same path as leaving: snapshot now, write in parallel
			DataService.SaveOnLeave(player)
		end
		local deadline = os.clock() + SHUTDOWN_WAIT
		while pendingWrites > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
		if pendingWrites > 0 then
			warn(TAG, pendingWrites, "save(s) did not finish before shutdown.")
		end
	end)
end

return DataService
