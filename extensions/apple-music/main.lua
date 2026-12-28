-- Apple Music through its scripting interface. Heme only ever looks at Music while it is running, so
-- opening the list never starts it.

local SCRIPT = [[
function run(argv) {
  const music = Application("Music"), verb = argv[0], arg = argv[1];
  const reply = (o) => JSON.stringify(o);
  const byId = (list, id) => list.whose({ persistentID: { _equals: id } })[0];
  const track = (p) => ({ id: p.persistentID, name: p.name, artist: p.artist, album: p.album, time: p.time });
  // Reading the current track fails when nothing is loaded or a radio stream is playing.
  const attempt = (f, other) => { try { return f(); } catch (e) { if (e.errorNumber === -1743) throw e; return other; } };
  if (!music.running()) {
    if (verb !== "playpause" && verb !== "launch") return reply({ running: false });
    if (verb === "launch") { music.activate(); return reply({ running: true }); }
  }
  const songs = () => music.libraryPlaylists[0];
  if (verb === "playpause") music.playpause();
  else if (verb === "next") music.nextTrack();
  else if (verb === "previous") music.previousTrack();
  else if (verb === "favorite") { const t = music.currentTrack; if (attempt(() => t.name(), null) === null) return reply({ running: true, nothing: true }); t.favorited = !t.favorited(); return reply({ running: true, favorited: t.favorited(), name: t.name() }); }
  else if (verb === "shuffle") music.shuffleEnabled = !music.shuffleEnabled();
  else if (verb === "volume") music.soundVolume = Math.max(0, Math.min(100, music.soundVolume() + Number(arg)));
  else if (verb === "song") music.play(byId(songs().tracks, arg));
  else if (verb === "playlist") music.play(byId(music.userPlaylists, arg));
  else if (verb === "launch") music.activate();
  else if (verb === "search") {
    const found = music.search(songs(), { for: arg }) || [];
    return reply({ running: true, songs: found.slice(0, 40).map((t) => track(t.properties())) });
  }
  const names = attempt(() => music.userPlaylists.name(), []), ids = attempt(() => music.userPlaylists.persistentID(), []);
  return reply({
    running: true,
    state: music.playerState(),
    volume: music.soundVolume(),
    shuffle: music.shuffleEnabled(),
    current: attempt(() => { const p = music.currentTrack.properties(); return Object.assign(track(p), { favorited: p.favorited }); }, null),
    playlists: ids.map((id, i) => ({ id, name: names[i] })),
  });
}
]]

local function permission_page()
  return { view = {
    type = "detail",
    markdown = "# Heme can't control Music yet\n\n1. Press Return to open **Privacy & Security → Automation**.\n2. Turn on **Music** under **Heme**.\n3. Come back and open **Apple Music** again.",
    actions = { { id = "settings", title = "Open Privacy Settings", effects = { { type = "open", target = "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation" } } } },
  } }
end

-- Returns Music's answer, or nil and a reply to show instead.
local function music(verb, arg)
  local run, err = heme.run({ cmd = "osascript", args = { "-l", "JavaScript", "-e", SCRIPT, verb, arg or "" }, timeout = 9 })
  if not run then
    heme.log(err)
    error("Music did not answer. If macOS asked whether Heme may control Music, allow it and try again")
  end
  if run.status ~= 0 then
    if run.stderr:find("-1743", 1, true) then return nil, permission_page() end
    error("Music: " .. (run.stderr:match("Error: ([^\n]+)") or "the request failed"))
  end
  return heme.json_decode(run.stdout) or error("Music sent an unreadable answer")
end

local function toast(message, tone)
  return { type = "toast", message = message, tone = tone or "info" }
end

local function describe(song)
  if (song.artist or "") == "" then return song.album or "" end
  if (song.album or "") == "" then return song.artist end
  return song.artist .. " · " .. song.album
end

local function list(items, empty)
  return { view = { type = "list", placeholder = "Search your music library", empty = empty, items = items } }
end

local function closed_view()
  return list({ {
    id = "launch", title = "Open Music", subtitle = "Music is not running", icon = "music.note",
    actions = { { id = "launch", title = "Open Music" }, { id = "playpause", title = "Play" } },
  } })
end

local function player_view(state)
  if not state.running then return closed_view() end
  local playing = state.state == "playing"
  local items = {}
  local controls = {
    { id = "playpause", title = playing and "Pause" or "Play" },
    { id = "next", title = "Next Track" },
    { id = "previous", title = "Previous Track" },
  }
  local current = state.current
  if current then
    controls[#controls + 1] = { id = "favorite", title = current.favorited and "Remove from Favorites" or "Add to Favorites" }
  end
  controls[#controls + 1] = { id = "louder", title = "Volume Up" }
  controls[#controls + 1] = { id = "quieter", title = "Volume Down" }
  controls[#controls + 1] = { id = "shuffle", title = state.shuffle and "Turn Off Shuffle" or "Turn On Shuffle" }
  items[1] = {
    id = "current",
    title = current and current.name or (playing and "Playing" or "Nothing playing"),
    subtitle = current and describe(current) or "Type to search your library",
    accessory = (playing and "Playing" or "Paused") .. (state.volume and " · Volume " .. state.volume or ""),
    icon = playing and "pause.circle" or "play.circle",
    actions = controls,
  }
  for _, playlist in ipairs(state.playlists or {}) do
    items[#items + 1] = {
      id = "playlist|" .. playlist.id, title = playlist.name, subtitle = "Playlist", icon = "music.note.list",
      actions = { { id = "play", title = "Play Playlist" } },
    }
  end
  return list(items)
end

local function search_view(text)
  local state, page = music("search", text)
  if not state then return page end
  if not state.running then return closed_view() end
  local items = {}
  for _, song in ipairs(state.songs or {}) do
    song.name = song.name or "Untitled"
    -- Without an id there is nothing to play.
    if song.id then items[#items + 1] = {
      id = "song|" .. song.id, title = song.name, subtitle = describe(song), accessory = song.time, icon = "music.note",
      actions = {
        { id = "play", title = "Play Song" },
        { id = "copy", title = "Copy Title and Artist", effects = { { type = "copy", text = song.name .. " – " .. (song.artist or "") } } },
      },
    } end
  end
  return list(items, "Nothing in your library matches")
end

local function show(text)
  if text ~= "" then return search_view(text) end
  local state, page = music("state")
  return state and player_view(state) or page
end

-- One-step commands have no list of their own to refresh.
local function quick(command)
  local state, page = music(command)
  if not state then return page end
  if not state.running then return { effects = { toast("Music is not running") } } end
  if state.nothing then return { effects = { toast("Nothing is playing") } } end
  if command == "favorite" then
    return { effects = { toast((state.favorited and "Added to Favorites: " or "Removed from Favorites: ") .. (state.name or "this track"), "success") } }
  end
  return { effects = { { type = "close" } } }
end

function open(command, text)
  if command ~= "player" then return quick(command) end
  return show((text or ""):match("^%s*(.-)%s*$"))
end

function query(command, text)
  return show(text:match("^%s*(.-)%s*$"))
end

local VERBS = { playpause = "playpause", next = "next", previous = "previous", shuffle = "shuffle", launch = "launch" }

function action(command, name, item)
  local kind, id = (item or ""):match("^(%a+)|(%x+)$")
  if name == "play" and id then
    local state, page = music(kind, id)
    return state and { effects = { { type = "close" } } } or page
  end
  if name == "favorite" then
    local state, page = music("favorite")
    if not state then return page end
    local reply = show("")
    if state.nothing then return reply end
    reply.effects = { toast(state.favorited and "Added to Favorites" or "Removed from Favorites", "success") }
    return reply
  end
  local state, page
  if name == "louder" or name == "quieter" then
    state, page = music("volume", name == "louder" and "10" or "-10")
  elseif VERBS[name] then
    state, page = music(VERBS[name])
  else
    error("Unknown action")
  end
  if not state then return page end
  if name == "launch" then return { effects = { { type = "close" } } } end
  return player_view(state)
end
