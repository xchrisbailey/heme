-- Recent folders, workspaces and files from VS Code and Cursor. Both keep them in a small SQLite
-- database, so this needs neither app to be running.

local EDITORS = {
  code = { name = "VS Code", folder = "Code", bundle = "com.microsoft.VSCode" },
  cursor = { name = "Cursor", folder = "Cursor", bundle = "com.todesktop.230313mzl4w4u92" },
}

local RECENT_SQL = "select value from ItemTable where key = 'history.recentlyOpenedPathsList'"

local function decode_uri(text)
  return (text:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

local function local_path(uri)
  local path = uri:match("^file://(/.*)$")
  return path and decode_uri(path)
end

-- "ssh-remote+host" reads as "SSH: host".
local function remote_name(uri)
  local authority = uri:match("^vscode%-remote://([^/]+)")
  if not authority then return nil end
  authority = decode_uri(authority)
  local kind, host = authority:match("^([^+]+)%+(.+)$")
  if kind == "ssh-remote" then return "SSH: " .. host end
  if kind == "wsl" then return "WSL: " .. host end
  if kind == "dev-container" or kind == "attached-container" then return "Container" end
  return host or authority
end

local function split_path(path)
  local parent, leaf = path:match("^(.*)/([^/]+)/?$")
  return leaf or path, parent or ""
end

local function short_home(path)
  local home = heme.env("HOME") or ""
  if home ~= "" and (path == home or path:sub(1, #home + 1) == home .. "/") then
    return "~" .. path:sub(#home + 1)
  end
  return path
end

local function recent_item(entry)
  local uri, kind
  if type(entry.folderUri) == "string" then
    uri, kind = entry.folderUri, "folder"
  elseif type(entry.workspace) == "table" and type(entry.workspace.configPath) == "string" then
    uri, kind = entry.workspace.configPath, "workspace"
  elseif type(entry.fileUri) == "string" then
    uri, kind = entry.fileUri, "file"
  end
  -- The address goes on a command line, so it has to look like one and not like an option.
  if not uri or not uri:match("^%a[%w+.-]*://") then return nil end

  local path = local_path(uri)
  local shown = path or decode_uri(uri:match("^%a[%w+.-]*://[^/]*(/.*)$") or uri)
  local title, parent = split_path(shown)
  if kind == "workspace" then title = title:gsub("%.code%-workspace$", "") end

  local actions = {
    { id = "open", title = "Open" },
    { id = "open_new", title = "Open in New Window" },
  }
  if path then
    actions[#actions + 1] = { id = "reveal", title = "Show in Finder", effects = { { type = "reveal", path = path } } }
    actions[#actions + 1] = { id = "copy", title = "Copy Path", effects = { { type = "copy", text = path } } }
  end
  local labels = { workspace = "Workspace", file = "File" }
  return {
    id = kind .. "|" .. uri,
    title = title,
    subtitle = short_home(parent),
    accessory = remote_name(uri) or labels[kind],
    icon = kind == "file" and "doc.text" or kind == "workspace" and "square.stack.3d.up" or "folder",
    actions = actions,
  }
end

local function recent_view(editor)
  local empty = editor.name .. " has no recent projects on this Mac"
  local function list(items)
    return { view = { type = "list", placeholder = "Search recent projects", empty = empty, items = items } }
  end
  local db = (heme.env("HOME") or "") .. "/Library/Application Support/" .. editor.folder .. "/User/globalStorage/state.vscdb"
  local run, err = heme.run({
    cmd = "/usr/bin/sqlite3",
    args = { "-init", "/dev/null", "-readonly", db, RECENT_SQL },
    timeout = 8,
  })
  if not run then error("Could not read " .. editor.name .. "'s recent projects: " .. err) end
  if run.status ~= 0 then
    if run.stderr:find("unable to open", 1, true) then return list({}) end
    error("Could not read " .. editor.name .. "'s recent projects: " .. run.stderr)
  end
  local data = heme.json_decode(run.stdout)
  local items, seen = {}, {}
  for _, entry in ipairs(type(data) == "table" and data.entries or {}) do
    local item = recent_item(entry)
    if item and not seen[item.id] then
      seen[item.id] = true
      items[#items + 1] = item
    end
  end
  return list(items)
end

function open(command)
  return recent_view(EDITORS[command])
end

function query(command)
  return recent_view(EDITORS[command])
end

function action(command, name, item)
  local editor = EDITORS[command]
  local kind, uri = (item or ""):match("^(%a+)|(.+)$")
  if not uri then error("Unknown project") end
  local args = { "-nb", editor.bundle, "--args" }
  if name == "open_new" then args[#args + 1] = "--new-window" end
  args[#args + 1] = kind == "folder" and "--folder-uri" or "--file-uri"
  args[#args + 1] = uri
  local run, err = heme.run({ cmd = "/usr/bin/open", args = args, timeout = 10 })
  if not run or run.status ~= 0 then
    return { effects = { { type = "toast", tone = "error", message = "Could not open " .. editor.name .. ". Is it installed?" } } }
  end
  return { effects = { { type = "close" } } }
end
