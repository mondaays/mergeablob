-- MutationConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > MutationConfig
-- Mutations are separate from species: any blob can carry any mutation.
-- Chances are percentages and should add up to 100. Rolls happen on the
-- server only, after a successful fusion.

export type Mutation = {
	Name: string,
	Chance: number, -- percent
	Multiplier: number, -- income multiplier
	Color: Color3, -- tint for effects and UI labels
}

local MutationConfig = {}

MutationConfig.Default = "Normal"

-- Mutated blobs are skipped by Merge All / Auto Merge unless the player opts in.
MutationConfig.ExcludeMutatedFromAutoMerge = true

MutationConfig.List = {
	{ Name = "Normal", Chance = 80, Multiplier = 1, Color = Color3.fromRGB(255, 255, 255) },
	{ Name = "Shiny", Chance = 10, Multiplier = 2, Color = Color3.fromRGB(180, 240, 255) },
	{ Name = "Golden", Chance = 5, Multiplier = 3, Color = Color3.fromRGB(255, 205, 50) },
	{ Name = "Frozen", Chance = 2, Multiplier = 5, Color = Color3.fromRGB(160, 230, 255) },
	{ Name = "Rainbow", Chance = 1.5, Multiplier = 8, Color = Color3.fromRGB(255, 120, 220) },
	{ Name = "Glitched", Chance = 0.8, Multiplier = 12, Color = Color3.fromRGB(0, 255, 140) },
	{ Name = "Radioactive", Chance = 0.4, Multiplier = 20, Color = Color3.fromRGB(150, 255, 50) },
	{ Name = "Corrupted", Chance = 0.2, Multiplier = 35, Color = Color3.fromRGB(130, 40, 200) },
	{ Name = "Celestial", Chance = 0.09, Multiplier = 50, Color = Color3.fromRGB(255, 220, 110) },
	{ Name = "Divine", Chance = 0.01, Multiplier = 100, Color = Color3.fromRGB(255, 255, 255) },
} :: { Mutation }

local byName: { [string]: Mutation } = {}
for _, mutation in MutationConfig.List do
	byName[mutation.Name] = mutation
end

-- Returns the mutation with this name, or nil.
function MutationConfig.Get(name: string): Mutation?
	return byName[name]
end

-- Income multiplier for a mutation name (1 if unknown).
function MutationConfig.GetMultiplier(name: string?): number
	local mutation = if name then byName[name] else nil
	return if mutation then mutation.Multiplier else 1
end

-- True when the name is a known mutation.
function MutationConfig.IsValid(name: any): boolean
	return type(name) == "string" and byName[name] ~= nil
end

-- Picks a random mutation name using the chances above. Call on the server only.
function MutationConfig.Roll(rng: Random?): string
	local random = rng or Random.new()
	local total = 0
	for _, mutation in MutationConfig.List do
		total += mutation.Chance
	end
	local roll = random:NextNumber() * total
	local running = 0
	for _, mutation in MutationConfig.List do
		running += mutation.Chance
		if roll < running then
			return mutation.Name
		end
	end
	return MutationConfig.Default
end

return MutationConfig
