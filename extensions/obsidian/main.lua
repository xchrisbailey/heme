-- Obsidian vaults are folders of Markdown files, so notes are read from disk and Obsidian does not have
-- to be running. Opening and creating go through obsidian:// links.

local MAX_NOTES = 200
local MAX_MATCHES = 100

local function encode(text)
  return (text:gsub("[^%w%-_%.~]", function(c) return string.format("%%%02X", c:byte()) end))
end

local function basename(path) return path:match("^.*/([^/]*)$") or path end

local function vaults()
  local text = heme.read_file((heme.env("HOME") or "") .. "/Library/Application Support/obsidian/obsidian.json")
  local config = text and heme.json_decode(text)
  local found = {}
  for id, vault in pairs(type(config) == "table" and config.vaults or {}) do
    if type(vault.path) == "string" and vault.path:sub(1, 1) == "/" then
      found[#found + 1] = { id = id, path = vault.path:gsub("/+$", ""), used = vault.ts or 0 }
      found[#found].name = basename(found[#found].path)
    end
  end
  table.sort(found, function(a, b) return a.used > b.used end)
  return found
end

local function no_vaults()
  return { view = {
    type = "detail",
    markdown = "# No Obsidian vaults found\n\nInstall Obsidian and open a vault in it once. Heme then finds it here.",
    actions = { { id = "site", title = "Open obsidian.md", effects = { { type = "open", target = "https://obsidian.md" } } } },
  } }
end

local function age(at)
  local past = heme.now() - at
  if past < 60 then return "now" end
  if past < 3600 then return math.floor(past / 60) .. "m ago" end
  if past < 86400 then return math.floor(past / 3600) .. "h ago" end
  if past < 86400 * 60 then return math.floor(past / 86400) .. "d ago" end
  return math.floor(past / (86400 * 30)) .. "mo ago"
end

local function note_item(vault, path, accessory, subtitle, many)
  local inside = path:sub(#vault.path + 2)
  local folder = inside:match("^(.*)/[^/]+$") or ""
  local title = basename(path):gsub("%.md$", "")
  local place = folder
  if many then place = folder == "" and vault.name or vault.name .. " / " .. folder end
  return {
    id = path,
    title = title,
    subtitle = subtitle or place,
    accessory = accessory,
    icon = "doc.text",
    keywords = { folder, vault.name },
    actions = {
      { id = "open", title = "Open in Obsidian", effects = { { type = "open", target = "obsidian://open?path=" .. encode(path) }, { type = "close" } } },
      { id = "reveal", title = "Show in Finder", effects = { { type = "reveal", path = path } } },
      { id = "link", title = "Copy Wiki Link", effects = { { type = "copy", text = "[[" .. title .. "]]" } } },
      { id = "path", title = "Copy Path", effects = { { type = "copy", text = path } } },
    },
  }
end

-- macOS protects Documents, Desktop and iCloud Drive, and asks the user the first time.
local function check_access(run, vault)
  if run.stderr:find("Operation not permitted", 1, true) and run.stdout == "" then
    error("macOS did not let Heme read " .. vault.name .. ". Allow it in Privacy & Security > Files & Folders")
  end
end

-- `find` reads * ? [ ] and \ in a name as a pattern.
local function literal(text) return (text:gsub("[%*%?%[%]\\]", "\\%0")) end

-- Newest first and cut before Lua sees it, because a vault can hold tens of thousands of notes.
local NEWEST = [==[
root=$1; limit=$2; shift 2
/usr/bin/find "$root/" -name '.?*' -prune -o -type f -name '*.md' "$@" -exec /usr/bin/stat -f '%m %N' {} + | /usr/bin/sort -rn | /usr/bin/head -n "$limit"
]==]

-- Every word has to appear in the note's name or in a folder above it inside the vault.
local function notes(text)
  local all, found = {}, vaults()
  if #found == 0 then return no_vaults() end
  for _, vault in ipairs(found) do
    local args = { "-c", NEWEST, "sh", vault.path, tostring(MAX_NOTES) }
    for word in text:gmatch("%S+") do
      args[#args + 1] = "-ipath"
      args[#args + 1] = literal(vault.path) .. "/*" .. literal(word) .. "*"
    end
    local run, err = heme.run({ cmd = "/bin/sh", args = args, timeout = 8 })
    if not run then error("Could not list the notes in " .. vault.name .. ": " .. err) end
    check_access(run, vault)
    for line in run.stdout:gmatch("[^\n]+") do
      local at, path = line:match("^(%d+) (/.*%.md)$")
      if at then all[#all + 1] = { at = tonumber(at), path = path:gsub("//", "/"), vault = vault } end
    end
  end
  table.sort(all, function(a, b)
    if a.at ~= b.at then return a.at > b.at end
    return a.path < b.path
  end)
  local items = {}
  for i = 1, math.min(#all, MAX_NOTES) do
    items[i] = note_item(all[i].vault, all[i].path, age(all[i].at), nil, #found > 1)
  end
  return { view = { type = "list", placeholder = "Search notes by name", empty = "No notes found", items = items } }
end

-- The part of a line around the match. A paragraph is one long line in Markdown, so the match can be far
-- from the start.
local function excerpt(line, text)
  local at = line:lower():find(text:lower(), 1, true) or 1
  local first, last = math.max(1, at - 60), math.min(#line, at + 160)
  -- Move both ends off the middle of a character.
  while first > 1 and line:byte(first) >= 128 and line:byte(first) < 192 do first = first - 1 end
  while last < #line and line:byte(last + 1) >= 128 and line:byte(last + 1) < 192 do last = last + 1 end
  local part = line:sub(first, last):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  return (first > 1 and "…" or "") .. part .. (last < #line and "…" or "")
end

local function contents(text)
  local found = vaults()
  if #found == 0 then return no_vaults() end
  local items = {}
  local function list(empty)
    return { view = { type = "list", placeholder = "Search inside notes", empty = empty, items = items } }
  end
  -- One letter matches nearly every note.
  if #text < 2 then return list("Type at least two letters") end
  for _, vault in ipairs(found) do
    local run, err = heme.run({
      cmd = "/usr/bin/grep",
      args = { "-rIiF", "-m", "1", "--null", "--include=*.md", "--exclude-dir=.?*", "-e", text, vault.path .. "/" },
      timeout = 8,
    })
    if not run then error("Could not search " .. vault.name .. ": " .. err) end
    check_access(run, vault)
    for path, line in run.stdout:gmatch("([^%z\n]+)%z([^\n]*)") do
      if #items >= MAX_MATCHES then break end
      items[#items + 1] = note_item(vault, path:gsub("//", "/"), #found > 1 and vault.name or nil, excerpt(line, text), false)
    end
  end
  return list("No notes contain that")
end

local function new_form(values, problem)
  local found = vaults()
  if #found == 0 then return no_vaults() end
  local options = {}
  for i, vault in ipairs(found) do options[i] = { value = vault.id, title = vault.name } end
  return { view = {
    type = "form", id = "new", submit_title = "Create Note",
    fields = {
      { id = "name", label = "Name", type = "text", required = true, value = values.name, placeholder = "Folder/Note name", error = problem },
      { id = "content", label = "Text", type = "multiline", value = values.content },
      { id = "vault", label = "Vault", type = "select", options = options, value = values.vault or found[1].id },
    },
  } }
end

function open(command, text)
  if command == "contents" then return contents(text or "") end
  if command == "new" then return new_form({}) end
  if command == "daily" then
    local found = vaults()
    if #found == 0 then return no_vaults() end
    return { effects = { { type = "open", target = "obsidian://daily?vault=" .. encode(found[1].id) }, { type = "close" } } }
  end
  return notes(text or "")
end

function query(command, text)
  if command == "notes" then return notes(text) end
  return contents(text:match("^%s*(.-)%s*$"))
end

function submit(command, form, values)
  local name = (values.name or ""):match("^%s*(.-)%s*$")
  -- Obsidian refuses these in file names, or uses them in links.
  if name == "" or name:find('[\\:*?"<>|#^%[%]]') then
    return new_form(values, 'Use a name without \\ : * ? " < > | # ^ [ ]')
  end
  if ("/" .. name .. "/"):find("/%.*/") then
    return new_form(values, "Write folders as Folder/Note name")
  end
  local url = "obsidian://new?vault=" .. encode(values.vault) .. "&file=" .. encode(name)
  if (values.content or "") ~= "" then url = url .. "&content=" .. encode(values.content) end
  return { effects = { { type = "open", target = url }, { type = "close" } } }
end
