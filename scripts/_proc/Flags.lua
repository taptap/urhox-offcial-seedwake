-- Command line flags of a developer run: -vh-route=express becomes {route="express"}.
---@type table<string, any>
local opt = {}
for _, arg in ipairs(GetArguments()) do
    local key, value = string.match(arg, "^%-vh%-([%w_-]+)=?(.*)$")
    if key then opt[key] = value ~= "" and value or true end
end
return opt
