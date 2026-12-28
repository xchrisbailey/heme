-- Small macOS controls. Nothing here needs an administrator password.

-- There is no public way to lock the screen. This is the call behind the Lock Screen menu item.
local LOCK = [==[
ObjC.import("Foundation");
function run() {
  $.NSBundle.bundleWithPath("/System/Library/PrivateFrameworks/login.framework").load;
  ObjC.bindFunction("SACLockScreenImmediate", ["int", []]);
  if ($.SACLockScreenImmediate() !== 0) throw new Error("macOS refused");
}
]==]

local DARK = 'tell application "System Events" to tell appearance preferences to set dark mode to not dark mode'
local COUNT_TRASH = 'tell application "Finder" to count items of trash'
-- Finder does the work and shows its own progress, so there is nothing to wait for. If the user has its
-- "Show warning before emptying the Trash" setting on, Finder asks once more.
local EMPTY_TRASH = 'ignoring application responses\ntell application "Finder" to empty trash\nend ignoring'

local function toast(message, tone)
  return { type = "toast", message = message, tone = tone or "info" }
end

local function run(what, cmd, args, timeout)
  local result, err = heme.run({ cmd = cmd, args = args, timeout = timeout or 9 })
  if not result then error("Could not " .. what .. ": " .. err) end
  return result
end

local function permission_page(app)
  return { view = {
    type = "detail",
    markdown = "# Heme can't control " .. app .. " yet\n\n1. Press Return to open **Privacy & Security → Automation**.\n2. Turn on **" .. app .. "** under **Heme**.\n3. Come back and try again.",
    actions = { { id = "settings", title = "Open Privacy Settings", effects = { { type = "open", target = "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation" } } } },
  } }
end

-- Returns the script's output, or nil and a page to show instead.
local function script(what, app, source, timeout)
  local result = run(what, "osascript", { "-e", source }, timeout)
  if result.status == 0 then return result.stdout:match("^%s*(.-)%s*$") end
  if result.stderr:find("-1743", 1, true) then return nil, permission_page(app) end
  error("Could not " .. what .. ": " .. result.stderr)
end

local function simple(what, cmd, args)
  local result = run(what, cmd, args)
  if result.status ~= 0 then error("Could not " .. what .. ": " .. result.stderr) end
  return { effects = { { type = "close" } } }
end

local function trash_page()
  local count, page = script("look in the Trash", "Finder", COUNT_TRASH)
  if not count then return page end
  if count == "0" then return { view = { type = "detail", markdown = "# The Trash is empty" } } end
  local items = count == "1" and "1 item" or count .. " items"
  return { view = {
    type = "detail",
    markdown = "# Empty the Trash?\n\n" .. items .. " will be deleted for good. This can't be undone.",
    actions = {
      { id = "look", title = "Open Trash", effects = { { type = "open", target = "~/.Trash" }, { type = "close" } } },
      { id = "empty", title = "Empty Trash" },
    },
  } }
end

local function plist(args)
  local result = run("list disks", "diskutil", args)
  if result.status ~= 0 then error("Could not list disks: " .. result.stderr) end
  local json = heme.run({ cmd = "/usr/bin/plutil", args = { "-convert", "json", "-o", "-", "-" }, stdin = result.stdout, timeout = 5 })
  return json and json.status == 0 and heme.json_decode(json.stdout) or error("Could not read the list of disks")
end

local function size(bytes)
  if not bytes then return nil end
  if bytes >= 1e12 then return string.format("%.1f TB", bytes / 1e12) end
  if bytes >= 1e9 then return string.format("%.0f GB", bytes / 1e9) end
  return string.format("%.0f MB", bytes / 1e6)
end

local function disks_view()
  local items = {}
  for _, disk in ipairs(plist({ "list", "-plist", "external" }).AllDisksAndPartitions or {}) do
    local names = {}
    local function add(part)
      -- macOS mounts its own disk images elsewhere, for example for Xcode's simulators.
      if (part.MountPoint or ""):find("^/Volumes/") then names[#names + 1] = part.VolumeName or part.MountPoint end
    end
    add(disk)
    for _, part in ipairs(disk.Partitions or {}) do add(part) end
    for _, part in ipairs(disk.APFSVolumes or {}) do add(part) end
    if #names > 0 then
      items[#items + 1] = {
        id = disk.DeviceIdentifier, title = table.concat(names, ", "), subtitle = disk.DeviceIdentifier, accessory = size(disk.Size),
        icon = "externaldrive", actions = { { id = "eject", title = "Eject" }, { id = "refresh", title = "Refresh" } },
      }
    end
  end
  return { type = "list", placeholder = "Search disks", empty = "No disks to eject", items = items }
end

function open(command)
  if command == "lock" then
    local result = run("lock the screen", "osascript", { "-l", "JavaScript", "-e", LOCK })
    if result.status ~= 0 then error("Could not lock the screen: " .. result.stderr) end
    return { effects = { { type = "close" } } }
  end
  if command == "sleep" then return simple("put the Mac to sleep", "pmset", { "sleepnow" }) end
  if command == "displays" then return simple("turn off the displays", "pmset", { "displaysleepnow" }) end
  if command == "dark" then
    local done, page = script("change the appearance", "System Events", DARK)
    return done and { effects = { { type = "close" } } } or page
  end
  if command == "trash" then return trash_page() end
  return { view = disks_view() }
end

function action(command, name, item)
  if command == "trash" and name == "empty" then
    local done, page = script("empty the Trash", "Finder", EMPTY_TRASH)
    return done and { effects = { { type = "close" } } } or page
  end
  if command == "eject" and name == "eject" then
    -- Disks come and go, so only something the list would show right now may be ejected.
    local listed = false
    for _, disk in ipairs(disks_view().items) do listed = listed or disk.id == item end
    if not listed then return { view = disks_view(), effects = { toast("That disk is already gone") } } end
    local result = run("eject the disk", "diskutil", { "eject", item }, 50)
    local note = result.status == 0 and toast("Ejected. It is safe to unplug", "success")
      or toast("Could not eject it. An app may still be using it", "error")
    return { view = disks_view(), effects = { note } }
  end
  return { view = disks_view() }
end
