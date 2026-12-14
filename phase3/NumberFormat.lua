-- NumberFormat (ModuleScript)
-- Location: ReplicatedStorage > Shared > Modules > NumberFormat
-- Short, readable money numbers: 950 -> "950", 12500 -> "12.5K", 3400000 -> "3.4M".

local NumberFormat = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

function NumberFormat.Short(value: number): string
	if value ~= value then
		return "0" -- NaN
	end
	local negative = value < 0
	value = math.abs(value)
	local index = 1
	while value >= 1000 and index < #SUFFIXES do
		value /= 1000
		index += 1
	end
	local text
	if index == 1 then
		text = tostring(math.floor(value))
	elseif value >= 100 then
		text = string.format("%d", math.floor(value))
	else
		text = string.format("%.1f", math.floor(value * 10) / 10):gsub("%.0$", "")
	end
	return (if negative then "-" else "") .. text .. SUFFIXES[index]
end

-- "$12.5K"
function NumberFormat.Money(value: number): string
	return "$" .. NumberFormat.Short(value)
end

return NumberFormat
