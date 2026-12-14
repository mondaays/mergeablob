-- BlasterConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > BlasterConfig
-- Ranch Phase 3: Blob Blaster tuning, shared by server and client.

local BlasterConfig = {}

-- Blaster reach = the Blaster Range upgrade value (player attribute
-- CollectRange, 10-25) times this. So 25 studs at first, 62 at max.
BlasterConfig.RangeMultiplier = 2.5
BlasterConfig.ConeAngle = 28 -- degrees either side of where you aim
BlasterConfig.SuckInterval = 0.3 -- seconds between catches while holding
BlasterConfig.PullTime = 0.35 -- how long the suck-in animation takes
BlasterConfig.FireInterval = 0.3 -- seconds between shots while holding Fire
BlasterConfig.FireRange = 90 -- you must aim at a pen within this distance
BlasterConfig.ServerSlack = 10 -- extra studs the server allows for lag

function BlasterConfig.GetRange(collectRange: any): number
	local base = if type(collectRange) == "number" then collectRange else 10
	return base * BlasterConfig.RangeMultiplier
end

return BlasterConfig
