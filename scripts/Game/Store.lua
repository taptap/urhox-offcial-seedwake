-- Small JSON files in the player's own folder. The standalone runtime reports a
-- per-user preferences folder. A hosted game gets an empty path and a working
-- directory that is already private, so the bare file name is enough there.
local Store={}
local folder

local function path(name)
    if not folder then folder=fileSystem:GetAppPreferencesDir("UrhoX","KeepTheLight") or "" end
    return folder..name
end
Store.path=path

---@return table|nil
function Store.read(name)
    local full=path(name)
    if not fileSystem:FileExists(full) then return end
    local file=File(full,FILE_READ)
    if not file or not file:IsOpen() then return end
    local text=file:ReadLine()
    file:Close()
    local ok,data=pcall(cjson.decode,text)
    if ok and type(data)=="table" then return data end
    print("VH/STORE unreadable "..name)
end

-- Finish the new file before touching the old one, so a crash or a full disk
-- cannot leave half a save behind.
function Store.write(name,data)
    local full=path(name)
    local file=File(full..".new",FILE_WRITE)
    if not file or not file:IsOpen() then
        print("VH/STORE cannot write "..name)
        return false
    end
    local done=file:WriteLine(cjson.encode(data))
    file:Close()
    return done and fileSystem:Rename(full..".new",full)
end

function Store.erase(name)
    local full=path(name)
    if fileSystem:FileExists(full) then fileSystem:Delete(full) end
end
return Store
