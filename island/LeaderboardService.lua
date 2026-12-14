-- LeaderboardService (ModuleScript)
-- Location: ServerScriptService > Server > Services > LeaderboardService
-- Fills the TOP COLLECTORS board in the Blob Meadows plaza with the players
-- who have discovered the most species. Uses an OrderedDataStore so the
-- board is global across servers; if DataStores are unavailable (Studio
-- without API access) it ranks the players in this server instead.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local DiscoveryService = require(script.Parent:WaitForChild("DiscoveryService"))

local LeaderboardService = {}

local STORE_NAME = "MAB_TopCollectors_v1"
local REFRESH = 60 -- seconds between board updates
local ROWS = 10

local store: OrderedDataStore? = nil
local lastWritten: { [number]: number } = {}
local names: { [number]: string } = {}
local running = false

local function nameOf(userId: number): string
	if names[userId] then
		return names[userId]
	end
	local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	names[userId] = if ok and name then name else "Player"
	return names[userId]
end

-- The numbered text labels on the board ("1.  ---" ...), in order
local function rowLabels(): { TextLabel }
	local map = workspace:FindFirstChild("Map")
	local center = map and map:FindFirstChild("Center")
	local board = center and center:FindFirstChild("GlobalLeaderboard")
	local rows = {}
	if board then
		for _, d in board:GetDescendants() do
			if d:IsA("TextLabel") then
				local n = tonumber(d:GetAttribute("Row") or d.Text:match("^(%d+)%."))
				if n and n >= 1 and n <= ROWS then
					d:SetAttribute("Row", n)
					rows[n] = d
				end
			end
		end
	end
	return rows
end

local function writeScore(player: Player)
	local count = DiscoveryService.GetCount(player)
	names[player.UserId] = player.DisplayName
	if not store or lastWritten[player.UserId] == count or count <= 0 then
		return
	end
	local ok = pcall(function()
		(store :: OrderedDataStore):SetAsync(tostring(player.UserId), count)
	end)
	if ok then
		lastWritten[player.UserId] = count
	end
end

local function refresh()
	local entries: { { Name: string, Count: number } } = {}
	local fromStore = false
	if store then
		for _, player in Players:GetPlayers() do
			writeScore(player)
		end
		local ok, page = pcall(function()
			return (store :: OrderedDataStore):GetSortedAsync(false, ROWS):GetCurrentPage()
		end)
		if ok and page then
			fromStore = true
			for _, item in page do
				local userId = tonumber(item.key)
				if userId then
					table.insert(entries, { Name = nameOf(userId), Count = item.value })
				end
			end
		end
	end
	if not fromStore then
		for _, player in Players:GetPlayers() do
			table.insert(entries, { Name = player.DisplayName, Count = DiscoveryService.GetCount(player) })
		end
		table.sort(entries, function(a, b)
			return a.Count > b.Count
		end)
	end
	local rows = rowLabels()
	for n = 1, ROWS do
		local label = rows[n]
		if label then
			local entry = entries[n]
			label.Text = if entry then string.format("%d.  %s  ·  %d species", n, entry.Name, entry.Count) else string.format("%d.  ---", n)
		end
	end
end

function LeaderboardService.Start()
	if running then
		return
	end
	running = true
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(STORE_NAME)
	end)
	store = if ok then result else nil
	Players.PlayerRemoving:Connect(function(player)
		task.spawn(writeScore, player)
		lastWritten[player.UserId] = nil
	end)
	task.spawn(function()
		task.wait(8)
		while running do
			pcall(refresh)
			task.wait(REFRESH)
		end
	end)
end

return LeaderboardService
