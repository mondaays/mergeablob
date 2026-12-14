-- IndexController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > IndexController
-- Ranch Phase 7: the 📖 Blob Encyclopaedia. Every species in the game, by
-- category, with search. Discovered species show their diet, favourite
-- food, habitat, gem, mutations found and (for hybrids) their recipe.
-- Undiscovered ones stay a mystery. Also: milestone rewards (🏆) and the
-- biome resources you have collected (🌿).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local SpeciesConfig = require(Shared:WaitForChild("SpeciesConfig"))
local FoodConfig = require(Shared:WaitForChild("FoodConfig"))
local EcosystemConfig = require(Shared:WaitForChild("EcosystemConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local Modules = Shared:WaitForChild("Modules")
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local BiomeConfigModule = Shared:FindFirstChild("BiomeConfig")
local BiomeConfig = if BiomeConfigModule then require(BiomeConfigModule) else nil
local IndexRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("IndexAction") :: RemoteFunction

local IndexController = {}

local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local DARK = Color3.fromRGB(25, 25, 35)
local PAGE = 60
local MUTATION_COUNT = #MutationConfig.List

local ui: { [string]: any } = {}
local state: any = nil
local currentTab = "All"
local search = ""
local foundOnly = false
local shown = 0
local matches: { any } = {}

-- Every species, in a stable order: foundations, hybrids, advanced
local allSpecies: { any } = {}
for _, s in RecipeBook.GetFoundations() do
	table.insert(allSpecies, s)
end
for _, s in RecipeBook.GetHybrids() do
	table.insert(allSpecies, s)
end
for _, s in RecipeBook.GetAdvanced() do
	table.insert(allSpecies, s)
end

local function tabOf(species: any): string
	if species.Generation >= 3 then
		return "Advanced"
	elseif species.IsHybrid then
		return "Hybrids"
	end
	return species.Category
end

local TABS = { "All" }
for _, category in BlobConfig.Categories do
	table.insert(TABS, category)
end
for _, extra in { "Hybrids", "Advanced", "🏆 Rewards", "🌿 Resources" } do
	table.insert(TABS, extra)
end

----------------------------------------------------------------------
-- UI helpers
----------------------------------------------------------------------

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = DARK
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = parent
end

local function label(parent: Instance, textValue: string, pos: UDim2, size: UDim2, textSize: number, color: Color3, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Font = FONT
	l.TextSize = textSize
	l.TextColor3 = color
	l.Text = textValue
	l.TextXAlignment = align or Enum.TextXAlignment.Center
	l.TextTruncate = Enum.TextTruncate.AtEnd
	stroke(l, 1.5)
	l.Parent = parent
	return l
end

local function button(parent: Instance, textValue: string, pos: UDim2, size: UDim2, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Position = pos
	b.Size = size
	b.BackgroundColor3 = color
	b.Font = FONT
	b.TextSize = 16
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = textValue
	corner(b, 10)
	stroke(b, 2)
	b.Parent = parent
	return b
end

local function rarityColor(rarity: string): Color3
	local r = BlobConfig.Rarities[rarity]
	return if r then r.Color else Color3.new(1, 1, 1)
end

local function clearList()
	for _, child in ui.List:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function row(height: number, order: number): Frame
	local f = Instance.new("Frame")
	f.Size = UDim2.new(1, -10, 0, height)
	f.BackgroundColor3 = Color3.fromRGB(60, 52, 95)
	f.BackgroundTransparency = 0.25
	f.LayoutOrder = order
	corner(f, 10)
	f.Parent = ui.List
	return f
end

----------------------------------------------------------------------
-- Species list
----------------------------------------------------------------------

local function speciesName(id: string): string
	local s = RecipeBook.GetSpecies(id)
	return if s then s.Name:gsub(" Blob$", "") else id
end

local function detailLine(species: any, mutations: number): string
	local parts = {}
	local traits = SpeciesConfig.Get(species.Id)
	if traits then
		local fav = FoodConfig.Get(traits.FavouriteFood)
		table.insert(parts, string.format("🍽️ %s (loves %s)", tostring(traits.Diet), if fav then fav.Emoji .. " " .. fav.Name else "?"))
		table.insert(parts, "🏠 " .. tostring(traits.Habitat))
		if traits.GemName then
			table.insert(parts, "💎 " .. tostring(traits.GemName))
		end
	end
	table.insert(parts, string.format("✨ %d/%d", mutations, MUTATION_COUNT))
	if species.Parents then
		table.insert(parts, "🧪 " .. speciesName(species.Parents[1]) .. " + " .. speciesName(species.Parents[2]))
	end
	return table.concat(parts, "   ")
end

local function mysteryLine(species: any): string
	if not species.IsHybrid and BiomeConfig and BiomeConfig.GetBiomeOf then
		local ok, biomeId = pcall(BiomeConfig.GetBiomeOf, species.Id)
		local biome = ok and biomeId and BiomeConfig.Get(biomeId)
		if biome then
			return "Not discovered yet. Lives wild in " .. tostring(biome.Name or biomeId) .. "."
		end
	end
	if species.Generation >= 3 then
		return "Not discovered yet. A secret recipe: try hints in the Fusion Lab."
	end
	return "Not discovered yet. Fuse two wild species to find it."
end

local function addSpeciesRows(fromIndex: number, toIndex: number)
	for i = fromIndex, math.min(toIndex, #matches) do
		local species = matches[i]
		local mutations = state and state.Discovered[species.Id]
		local known = mutations ~= nil
		local f = row(50, i)
		local title = if known then species.Emoji .. "  " .. species.Name else "❓  ???"
		label(f, title, UDim2.fromOffset(10, 3), UDim2.new(1, -170, 0, 22), 17, if known then rarityColor(species.Rarity) else Color3.fromRGB(150, 145, 170), Enum.TextXAlignment.Left)
		label(f, string.format("%s · Gen %d", species.Rarity, species.Generation), UDim2.new(1, -160, 0, 3), UDim2.fromOffset(150, 22), 15, rarityColor(species.Rarity), Enum.TextXAlignment.Right)
		local info = if known then detailLine(species, mutations) else mysteryLine(species)
		label(f, info, UDim2.fromOffset(10, 26), UDim2.new(1, -20, 0, 20), 13, Color3.fromRGB(215, 210, 240), Enum.TextXAlignment.Left)
	end
	shown = math.min(toIndex, #matches)
	if shown < #matches then
		local more = button(ui.List, string.format("Show more (%d left)", #matches - shown), UDim2.new(), UDim2.new(1, -10, 0, 36), Color3.fromRGB(110, 90, 170))
		more.LayoutOrder = shown + 1
		more.Activated:Connect(function()
			more:Destroy()
			addSpeciesRows(shown + 1, shown + PAGE)
		end)
	end
end

local function showSpecies()
	clearList()
	matches = {}
	local inTab, foundInTab = 0, 0
	local needle = string.lower(search)
	for _, species in allSpecies do
		if currentTab == "All" or tabOf(species) == currentTab then
			inTab += 1
			local known = state and state.Discovered[species.Id] ~= nil
			if known then
				foundInTab += 1
			end
			local ok = (not foundOnly or known)
			if ok and needle ~= "" then
				-- only discovered names can be searched (no spoilers)
				ok = known and string.find(string.lower(species.Name), needle, 1, true) ~= nil
			end
			if ok then
				table.insert(matches, species)
			end
		end
	end
	ui.TabInfo.Text = string.format("%s: %d / %d (%d%%)", currentTab, foundInTab, inTab, if inTab > 0 then math.floor(foundInTab / inTab * 100) else 0)
	if #matches == 0 then
		label(row(40, 1), if needle ~= "" then "No discovered species match that name." else "Nothing here yet!", UDim2.fromOffset(10, 0), UDim2.new(1, -20, 1, 0), 16, Color3.fromRGB(220, 220, 240))
		return
	end
	addSpeciesRows(1, PAGE)
end

----------------------------------------------------------------------
-- Rewards and resources
----------------------------------------------------------------------

local refresh: () -> ()

local function showRewards()
	clearList()
	ui.TabInfo.Text = string.format("Income bonus from rewards: +%d%%", math.floor((state and state.Boost or 0) * 100 + 0.5))
	if not state then
		return
	end
	for i, m in state.Milestones do
		local f = row(50, i)
		label(f, string.format("🏆 %d species", m.Count), UDim2.fromOffset(10, 3), UDim2.new(1, -150, 0, 22), 17, Color3.fromRGB(255, 225, 110), Enum.TextXAlignment.Left)
		label(f, m.Text, UDim2.fromOffset(10, 26), UDim2.new(1, -150, 0, 20), 14, Color3.fromRGB(215, 210, 240), Enum.TextXAlignment.Left)
		if m.Claimed then
			button(f, "✓ Claimed", UDim2.new(1, -130, 0.5, -16), UDim2.fromOffset(120, 32), Color3.fromRGB(80, 160, 90)).AutoButtonColor = false
		elseif m.Ready then
			local claim = button(f, "CLAIM!", UDim2.new(1, -130, 0.5, -16), UDim2.fromOffset(120, 32), Color3.fromRGB(240, 170, 40))
			claim.Activated:Connect(function()
				local ok, newState = pcall(IndexRemote.InvokeServer, IndexRemote, { Action = "Claim", Count = m.Count })
				if ok and type(newState) == "table" and newState.Ok then
					state = newState
				end
				showRewards()
			end)
		else
			button(f, string.format("🔒 %d / %d", state.Count, m.Count), UDim2.new(1, -130, 0.5, -16), UDim2.fromOffset(120, 32), Color3.fromRGB(100, 100, 115)).AutoButtonColor = false
		end
	end
end

local function showResources()
	clearList()
	ui.TabInfo.Text = "Forage wild plants in each biome (hold E) to find these. Used for crafting later."
	for i, id in EcosystemConfig.ResourceOrder do
		local resource = EcosystemConfig.Resources[id]
		local biomeId = nil
		for b, data in EcosystemConfig.Biomes do
			if data.Resource == id then
				biomeId = b
			end
		end
		local biome = BiomeConfig and biomeId and BiomeConfig.Get(biomeId)
		local count = state and state.Resources and state.Resources[id] or 0
		local f = row(44, i)
		label(f, string.format("%s  %s", resource.Emoji, resource.Name), UDim2.fromOffset(10, 0), UDim2.new(0.5, 0, 1, 0), 18, Color3.new(1, 1, 1), Enum.TextXAlignment.Left)
		label(f, "from " .. tostring(biome and biome.Name or biomeId), UDim2.new(0.45, 0, 0, 0), UDim2.new(0.35, 0, 1, 0), 14, Color3.fromRGB(200, 200, 225), Enum.TextXAlignment.Left)
		label(f, "x" .. count, UDim2.new(1, -90, 0, 0), UDim2.fromOffset(80, 44), 20, if count > 0 then Color3.fromRGB(150, 240, 150) else Color3.fromRGB(150, 150, 165), Enum.TextXAlignment.Right)
	end
end

local function showTab()
	for name, b in ui.TabButtons do
		b.BackgroundColor3 = if name == currentTab then Color3.fromRGB(170, 110, 255) else Color3.fromRGB(80, 65, 125)
	end
	local speciesTab = currentTab ~= "🏆 Rewards" and currentTab ~= "🌿 Resources"
	ui.Search.Visible = speciesTab
	ui.FoundOnly.Visible = speciesTab
	ui.List.CanvasPosition = Vector2.zero
	if currentTab == "🏆 Rewards" then
		showRewards()
	elseif currentTab == "🌿 Resources" then
		showResources()
	else
		showSpecies()
	end
end

refresh = function()
	local ok, newState = pcall(IndexRemote.InvokeServer, IndexRemote, { Action = "GetState" })
	if ok and type(newState) == "table" and newState.Ok then
		state = newState
		ui.Progress.Text = string.format("%d / %d species  (%.1f%%)", state.Count, state.Total, state.Count / math.max(1, state.Total) * 100)
	end
	showTab()
end

----------------------------------------------------------------------
-- Build
----------------------------------------------------------------------

function IndexController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BlobIndex"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	local open = button(gui, "📖", UDim2.new(0, 12, 1, -288), UDim2.fromOffset(60, 60), Color3.fromRGB(140, 90, 220))
	open.Name = "IndexButton"
	open.TextSize = 30
	local badge = label(open, "!", UDim2.new(1, -18, 0, -6), UDim2.fromOffset(24, 24), 18, Color3.new(1, 1, 1))
	badge.BackgroundTransparency = 0
	badge.BackgroundColor3 = Color3.fromRGB(230, 70, 70)
	corner(badge, 12)
	local function updateBadge()
		local n = player:GetAttribute("IndexRewardsReady")
		badge.Visible = type(n) == "number" and n > 0
	end
	updateBadge()
	player:GetAttributeChangedSignal("IndexRewardsReady"):Connect(updateBadge)

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.47)
	panel.Size = UDim2.fromOffset(720, 520)
	panel.BackgroundColor3 = Color3.fromRGB(40, 32, 70)
	panel.BackgroundTransparency = 0.05
	panel.Visible = false
	corner(panel, 18)
	stroke(panel, 3)
	panel.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function rescale()
		local camera = workspace.CurrentCamera
		local size = if camera then camera.ViewportSize else Vector2.new(1000, 800)
		scale.Scale = math.clamp(math.min((size.X - 20) / 720, (size.Y - 40) / 520), 0.5, 1)
	end
	rescale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	label(panel, "📖 BLOB ENCYCLOPAEDIA", UDim2.fromOffset(16, 8), UDim2.new(0.5, 0, 0, 34), 26, Color3.fromRGB(210, 180, 255), Enum.TextXAlignment.Left)
	ui.Progress = label(panel, "", UDim2.new(0.5, -40, 0, 12), UDim2.new(0.5, -20, 0, 28), 17, Color3.fromRGB(255, 230, 120), Enum.TextXAlignment.Right)
	local close = button(panel, "X", UDim2.new(1, -50, 0, 8), UDim2.fromOffset(38, 34), Color3.fromRGB(220, 80, 80))
	close.TextSize = 20

	local tabs = Instance.new("ScrollingFrame")
	tabs.Name = "Tabs"
	tabs.BackgroundTransparency = 1
	tabs.BorderSizePixel = 0
	tabs.Position = UDim2.fromOffset(12, 48)
	tabs.Size = UDim2.new(1, -24, 0, 42)
	tabs.CanvasSize = UDim2.new()
	tabs.AutomaticCanvasSize = Enum.AutomaticSize.X
	tabs.ScrollingDirection = Enum.ScrollingDirection.X
	tabs.ScrollBarThickness = 4
	tabs.Parent = panel
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabs
	ui.TabButtons = {}
	for i, name in TABS do
		local b = button(tabs, name, UDim2.new(), UDim2.fromOffset(0, 32), Color3.fromRGB(80, 65, 125))
		b.AutomaticSize = Enum.AutomaticSize.X
		b.LayoutOrder = i
		b.TextSize = 15
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 10)
		pad.PaddingRight = UDim.new(0, 10)
		pad.Parent = b
		b.Activated:Connect(function()
			currentTab = name
			showTab()
		end)
		ui.TabButtons[name] = b
	end

	local box = Instance.new("TextBox")
	box.Name = "Search"
	box.Position = UDim2.fromOffset(14, 96)
	box.Size = UDim2.fromOffset(230, 32)
	box.BackgroundColor3 = Color3.fromRGB(25, 20, 45)
	box.Font = FONT
	box.TextSize = 16
	box.TextColor3 = Color3.new(1, 1, 1)
	box.PlaceholderText = "🔍 Search discovered..."
	box.PlaceholderColor3 = Color3.fromRGB(150, 140, 180)
	box.Text = ""
	box.ClearTextOnFocus = false
	corner(box, 10)
	box.Parent = panel
	ui.Search = box
	box:GetPropertyChangedSignal("Text"):Connect(function()
		search = box.Text
		if currentTab ~= "🏆 Rewards" and currentTab ~= "🌿 Resources" then
			showSpecies()
		end
	end)
	ui.FoundOnly = button(panel, "Show: all", UDim2.fromOffset(252, 96), UDim2.fromOffset(130, 32), Color3.fromRGB(90, 75, 140))
	ui.FoundOnly.Activated:Connect(function()
		foundOnly = not foundOnly
		ui.FoundOnly.Text = if foundOnly then "Show: found" else "Show: all"
		showSpecies()
	end)
	ui.TabInfo = label(panel, "", UDim2.fromOffset(390, 98), UDim2.new(1, -404, 0, 28), 15, Color3.fromRGB(200, 195, 230), Enum.TextXAlignment.Right)

	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(12, 136)
	list.Size = UDim2.new(1, -20, 1, -146)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 6
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = list
	ui.List = list

	open.Activated:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			refresh()
		end
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
end

-- For tests: opens the panel on a tab
function IndexController.Open(tab: string?)
	local panel = player.PlayerGui:FindFirstChild("BlobIndex") and player.PlayerGui.BlobIndex:FindFirstChild("Panel")
	if panel then
		currentTab = tab or currentTab
		panel.Visible = true
		refresh()
	end
end

return IndexController
