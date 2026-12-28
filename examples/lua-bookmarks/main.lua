local function data_file()
  return heme.data_dir .. "/bookmarks.json"
end

local function trim(text)
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function load_bookmarks()
  local text, read_err = heme.read_file(data_file())
  if text == nil then
    -- An unreadable file is not an empty one: saving over it would lose the bookmarks.
    for _, entry in ipairs(heme.list_dir(heme.data_dir) or {}) do
      if entry.name == "bookmarks.json" then
        return nil, "Could not read bookmarks: " .. tostring(read_err)
      end
    end
    return {}, nil
  end
  local decoded, decode_err = heme.json_decode(text)
  if decoded == nil then
    return nil, "Could not read bookmarks: " .. tostring(decode_err)
  end
  if type(decoded) ~= "table" then
    return nil, "Bookmarks file is not a list"
  end
  local bookmarks = {}
  for i = 1, #decoded do
    local entry = decoded[i]
    if type(entry) == "table" and type(entry.id) == "string" and type(entry.url) == "string" then
      local title = type(entry.title) == "string" and entry.title or ""
      bookmarks[#bookmarks + 1] = { id = entry.id, title = title, url = entry.url }
    end
  end
  return bookmarks, nil
end

local function save_bookmarks(bookmarks)
  local encoded = heme.json_encode(bookmarks)
  -- heme.write_file writes through a temporary file and rename, so a crash cannot truncate bookmarks.
  local ok, err = heme.write_file(data_file(), encoded)
  if not ok then
    return nil, tostring(err)
  end
  return true, nil
end

local function validate_url(raw)
  local url = trim(raw or "")
  if url == "" then
    return nil, "URL is required"
  end
  if url:find("%s") then
    return nil, "URL must not contain spaces"
  end
  if url:find("[%c]") then
    return nil, "URL must not contain control characters"
  end
  local scheme, rest = url:lower():match("^(https?)://(.+)$")
  if scheme == nil then
    return nil, "Enter a URL starting with http:// or https://"
  end
  local host = rest:match("^([^/?#]+)")
  if host == nil or host == "" then
    return nil, "Enter a URL with a host, like https://example.com"
  end
  return url, nil
end

local function form_reply(url, title, url_error)
  local fields = {
    {
      id = "url",
      label = "URL",
      type = "text",
      value = url or "",
      placeholder = "https://example.com",
      required = true,
      error = url_error,
    },
    {
      id = "title",
      label = "Title",
      type = "text",
      value = title or "",
      placeholder = "Optional title",
    },
  }
  return {
    view = { type = "form", id = "bookmark", submit_title = "Save Bookmark", fields = fields },
  }
end

local function form_with_toast(url, title, message)
  local reply = form_reply(url, title, nil)
  reply.effects = { { type = "toast", message = message, tone = "error" } }
  return reply
end

local function list_reply(bookmarks)
  local items = {}
  for i = 1, #bookmarks do
    local bookmark = bookmarks[i]
    items[#items + 1] = {
      id = bookmark.id,
      title = bookmark.title ~= "" and bookmark.title or bookmark.url,
      subtitle = bookmark.url,
      icon = "bookmark",
      accessory = "Open",
      keywords = { bookmark.title, bookmark.url },
      actions = {
        { id = "open", title = "Open", effects = { { type = "open", target = bookmark.url } } },
        { id = "copy", title = "Copy URL", effects = { { type = "copy", text = bookmark.url } } },
        { id = "delete", title = "Delete" },
      },
    }
  end
  return {
    view = {
      type = "list",
      placeholder = "Search bookmarks",
      empty = "No bookmarks yet. Use Add Bookmark to save one.",
      items = items,
    },
  }
end

local function find_bookmark(bookmarks, id)
  for i = 1, #bookmarks do
    if bookmarks[i].id == id then
      return bookmarks[i]
    end
  end
  return nil
end

local function check_command(command)
  if command ~= "search" and command ~= "add" then
    error("Unknown command: " .. tostring(command))
  end
end

function open(command, query)
  if command == "search" then
    local bookmarks, err = load_bookmarks()
    if bookmarks == nil then
      error(err)
    end
    return list_reply(bookmarks)
  end
  if command == "add" then
    return form_reply("", "", nil)
  end
  error("Unknown command: " .. tostring(command))
end

function query(command, text)
  return open(command, text)
end

function action(command, action, item)
  check_command(command)
  if action == "open" or action == "copy" then
    if type(item) ~= "string" then
      error(action .. " needs a bookmark id")
    end
    local bookmarks, load_err = load_bookmarks()
    if bookmarks == nil then
      error(load_err)
    end
    local bookmark = find_bookmark(bookmarks, item)
    if bookmark == nil then
      error("Bookmark not found: " .. item)
    end
    if action == "open" then
      return { effects = { { type = "open", target = bookmark.url } } }
    end
    return { effects = { { type = "copy", text = bookmark.url } } }
  end
  if action ~= "delete" then
    error("Unknown action: " .. tostring(action))
  end
  if type(item) ~= "string" then
    error("Delete needs a bookmark id")
  end
  local bookmarks, load_err = load_bookmarks()
  if bookmarks == nil then
    error(load_err)
  end
  if find_bookmark(bookmarks, item) == nil then
    error("Bookmark not found: " .. item)
  end
  local kept = {}
  for i = 1, #bookmarks do
    if bookmarks[i].id ~= item then
      kept[#kept + 1] = bookmarks[i]
    end
  end
  local ok, save_err = save_bookmarks(kept)
  if not ok then
    error("Could not delete bookmark: " .. tostring(save_err))
  end
  local reply = list_reply(kept)
  reply.effects = { { type = "toast", message = "Bookmark deleted", tone = "success" } }
  return reply
end

function submit(command, form, values)
  if command ~= "add" or form ~= "bookmark" then
    error("Unknown form: " .. tostring(form))
  end
  values = type(values) == "table" and values or {}
  local raw_url = type(values.url) == "string" and values.url or ""
  local raw_title = type(values.title) == "string" and values.title or ""
  local url, url_error = validate_url(raw_url)
  if url_error ~= nil then
    return form_reply(raw_url, raw_title, url_error)
  end
  local bookmarks, load_err = load_bookmarks()
  if bookmarks == nil then
    return form_with_toast(raw_url, raw_title, load_err)
  end
  for i = 1, #bookmarks do
    if bookmarks[i].url == url then
      return form_reply(raw_url, raw_title, "This URL is already saved")
    end
  end
  local next_id = 1
  for i = 1, #bookmarks do
    local n = tonumber(bookmarks[i].id)
    if n ~= nil and n >= next_id then
      next_id = n + 1
    end
  end
  local title = trim(raw_title)
  if title == "" then
    title = url
  end
  bookmarks[#bookmarks + 1] = { id = tostring(next_id), title = title, url = url }
  local ok, save_err = save_bookmarks(bookmarks)
  if not ok then
    return form_with_toast(raw_url, raw_title, "Could not save bookmark: " .. tostring(save_err))
  end
  local reply = list_reply(bookmarks)
  reply.effects = { { type = "toast", message = "Bookmark saved", tone = "success" } }
  return reply
end
