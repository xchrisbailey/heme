-- Shell history straight from Atuin's database. It is opened read-only, and nothing here runs a command
-- from the history.

local LIMIT = 200
local TITLE_LIMIT = 200
-- A pasted script can be megabytes long, and one reply holds 4 MiB. Longer commands are read when copied.
local COMMAND_LIMIT = 4000

local function database()
  local set = heme.settings.db_path or heme.env("ATUIN_DB_PATH")
  local home = heme.env("HOME") or ""
  if set and set ~= "" then return (set:gsub("^~", function() return home end)) end
  local data = heme.env("XDG_DATA_HOME")
  if not data or data == "" then data = home .. "/.local/share" end
  return data .. "/atuin/history.db"
end

local function quote(text)
  return "'" .. text:gsub("%z", ""):gsub("'", "''") .. "'"
end

local function like(word)
  return quote("%" .. word:gsub("[\\%%_]", "\\%0") .. "%") .. " escape '\\'"
end

local function setup_page()
  return { view = {
    type = "detail",
    markdown = "# No Atuin history found\n\nInstall Atuin and run `atuin import auto` in a terminal to bring in your existing history.\n\nIf your database is somewhere else, set its path in Heme's config:\n\n```toml\n[extensions.atuin]\ndb_path = \"~/path/to/history.db\"\n```",
    actions = { { id = "site", title = "Open atuin.sh", effects = { { type = "open", target = "https://atuin.sh" } } } },
  } }
end

-- Runs one query. Returns nil when there is no database.
local function read(sql)
  -- The database is in WAL mode, so `-readonly` still sees the newest commands.
  local run, err = heme.run({
    cmd = "/usr/bin/sqlite3",
    args = { "-init", "/dev/null", "-readonly", "-json", "-cmd", ".timeout 2000", database(), sql },
    timeout = 4,
  })
  if not run then error("Could not read Atuin's history: " .. err) end
  if run.status ~= 0 then
    if run.stderr:find("unable to open", 1, true) then return nil end
    error("Could not read Atuin's history: " .. run.stderr)
  end
  if run.stdout:match("^%s*$") then return {} end
  return heme.json_decode(run.stdout) or error("Atuin's history could not be read")
end

-- Older versions of Atuin have fewer columns.
local known
local function columns()
  if known then return known end
  local rows = read("pragma table_info(history)")
  if not rows or #rows == 0 then return nil end
  known = {}
  for _, row in ipairs(rows) do known[row.name] = true end
  return known
end

-- SQLite fills in the other columns from the row that has max(timestamp), so each command shows its
-- latest run. Every word has to appear somewhere in the command.
local function history(words, failed, cwd)
  local has = columns()
  if not has then return nil end
  local sql = "select id, substr(command, 1, " .. COMMAND_LIMIT .. ") as command, length(command) as size, cwd, exit,"
    .. " duration / 1000000 as ms, max(timestamp) / 1000000000 as at, count(*) as runs from history where 1"
  if has.deleted_at then sql = sql .. " and deleted_at is null" end
  -- Atuin also records what coding agents run, marked with author_kind 2. Those would bury the user's own
  -- commands, so they are left out unless `show_agents` is set.
  if has.author_kind and not heme.settings.show_agents then sql = sql .. " and coalesce(author_kind, 0) <> 2" end
  if failed then sql = sql .. " and exit > 0 and exit <> 130" end
  if cwd then sql = sql .. " and cwd = " .. quote(cwd) end
  for word in words:gmatch("%S+") do sql = sql .. " and history.command like " .. like(word) end
  return read(sql .. " group by history.command order by at desc limit " .. LIMIT)
end

local function age(at)
  local past = heme.now() - at
  if past < 60 then return "now" end
  if past < 3600 then return math.floor(past / 60) .. "m ago" end
  if past < 86400 then return math.floor(past / 3600) .. "h ago" end
  if past < 86400 * 60 then return math.floor(past / 86400) .. "d ago" end
  return math.floor(past / (86400 * 30)) .. "mo ago"
end

local function took(ms)
  if ms < 0 then return nil end
  if ms < 1000 then return ms .. " ms" end
  if ms < 60000 then return string.format("%.1f s", ms / 1000) end
  return math.floor(ms / 60000) .. " min"
end

local function short_home(path)
  local home = heme.env("HOME") or ""
  if home ~= "" and (path == home or path:sub(1, #home + 1) == home .. "/") then return "~" .. path:sub(#home + 1) end
  return path
end

-- One line for the list, cut between characters.
local function one_line(text)
  local line = text:gsub("%s+", " ")
  if #line <= TITLE_LIMIT then return line end
  local cut = TITLE_LIMIT
  while cut > 0 and line:byte(cut + 1) >= 128 and line:byte(cut + 1) < 192 do cut = cut - 1 end
  return line:sub(1, cut) .. "…"
end

local function view(rows, in_folder)
  local items = {}
  for i, row in ipairs(rows) do
    local facts = { short_home(row.cwd) }
    if row.exit > 0 then facts[#facts + 1] = "Failed (" .. row.exit .. ")" end
    facts[#facts + 1] = took(row.ms)
    if row.runs > 1 then facts[#facts + 1] = row.runs .. " runs" end
    local actions = {
      { id = "copy", title = "Copy Command", effects = row.size <= COMMAND_LIMIT and { { type = "copy", text = row.command }, { type = "close" } } or nil },
      { id = "terminal", title = "Open Folder in Terminal" },
      { id = "copy_folder", title = "Copy Folder Path", effects = { { type = "copy", text = row.cwd } } },
    }
    if not in_folder then actions[#actions + 1] = { id = "folder", title = "Show Commands from This Folder" } end
    items[i] = {
      id = row.id .. "|" .. row.cwd,
      title = one_line(row.command),
      subtitle = table.concat(facts, " · "),
      accessory = age(row.at),
      icon = row.exit > 0 and "exclamationmark.triangle" or "terminal",
      actions = actions,
    }
  end
  return { type = "list", placeholder = in_folder and "Search " .. in_folder or "Search shell history", empty = "No matching commands", items = items }
end

local function show(command, text)
  local rows = history(text, command == "failed")
  if not rows then return setup_page() end
  return { view = view(rows) }
end

function open(command, text) return show(command, text or "") end
function query(command, text) return show(command, text) end

function action(command, name, item)
  local id, cwd = (item or ""):match("^([^|]+)|(.*)$")
  if name == "copy" and id then
    local rows = read("select command from history where id = " .. quote(id))
    if not rows or not rows[1] then error("That command is no longer in the history") end
    return { effects = { { type = "copy", text = rows[1].command }, { type = "close" } } }
  end
  if not cwd or cwd:sub(1, 1) ~= "/" then error("That command has no folder") end
  if name == "folder" then
    return { effects = { { type = "push", view = view(history("", command == "failed", cwd) or {}, short_home(cwd)) } } }
  end
  local terminal = heme.settings.terminal or "Terminal"
  local run = heme.run({ cmd = "/usr/bin/open", args = { "-a", terminal, cwd }, timeout = 10 })
  if not run or run.status ~= 0 then
    return { effects = { { type = "toast", tone = "error", message = "Could not open " .. short_home(cwd) .. " in " .. terminal } } }
  end
  return { effects = { { type = "close" } } }
end
