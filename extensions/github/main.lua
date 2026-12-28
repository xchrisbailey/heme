-- GitHub through the signed-in `gh` command, so there is no token to create or store.

local CACHE_SECONDS = 60
local cache = {}

local PULL_FIELDS = [[
  number title url isDraft updatedAt reviewDecision
  repository { nameWithOwner }
  author { login }
  commits(last: 1) { nodes { commit { statusCheckRollup { state } } } }
]]

local PULLS_QUERY = "query($q: String!) { search(query: $q, type: ISSUE, first: 50) { nodes { ... on PullRequest {"
  .. PULL_FIELDS .. "} } } }"

local ISSUES_QUERY = [[
query($assigned: String!, $created: String!) {
  assigned: search(query: $assigned, type: ISSUE, first: 50) { nodes { ...issue } }
  created: search(query: $created, type: ISSUE, first: 50) { nodes { ...issue } }
}
fragment issue on Issue {
  number title url updatedAt
  repository { nameWithOwner }
  labels(first: 3) { nodes { name } }
}
]]

local REPO_FIELDS = "nameWithOwner description url stargazerCount isPrivate isFork isArchived sshUrl"

local MY_REPOS_QUERY = "query { viewer { repositories(first: 50, ownerAffiliations: [OWNER, COLLABORATOR, ORGANIZATION_MEMBER],"
  .. " orderBy: { field: PUSHED_AT, direction: DESC }) { nodes {" .. REPO_FIELDS .. "} } } }"

local SEARCH_REPOS_QUERY = "query($q: String!) { search(query: $q, type: REPOSITORY, first: 40) { nodes { ... on Repository {"
  .. REPO_FIELDS .. "} } } }"

-- Failures the user can fix get a page with the next step; everything else is an error with a Retry.
local function setup_page(title, body, actions)
  return { page = { view = { type = "detail", markdown = "# " .. title .. "\n\n" .. body, actions = actions } } }
end

local function gh(args)
  local run, err = heme.run({ cmd = "gh", args = args, timeout = 9 })
  if not run then
    if err:find("could not start", 1, true) then
      error(setup_page("GitHub CLI is not installed", "Heme uses `gh` to talk to GitHub.\n\n1. Run `brew install gh` in Terminal.\n2. Run `gh auth login`.\n3. Come back and open this command again.", {
        { id = "copy", title = "Copy Install Command", effects = { { type = "copy", text = "brew install gh && gh auth login" } } },
        { id = "site", title = "Open cli.github.com", effects = { { type = "open", target = "https://cli.github.com" } } },
      }))
    end
    error("GitHub did not answer: " .. err)
  end
  if run.status ~= 0 then
    if run.stderr:find("gh auth login", 1, true) or run.stderr:find("HTTP 401", 1, true) then
      error(setup_page("Sign in to GitHub", "Run `gh auth login` in Terminal, then open this command again.", {
        { id = "copy", title = "Copy Sign-In Command", effects = { { type = "copy", text = "gh auth login" } } },
      }))
    end
    if run.stderr:find("error connecting", 1, true) then error("Could not reach GitHub. Check your connection") end
    local message = run.stderr:match("[^\n]+") or ("gh stopped with status " .. run.status)
    error("GitHub: " .. message)
  end
  return run.stdout
end

local function graphql(query, variables)
  local args = { "api", "graphql", "-f", "query=" .. query }
  for name, value in pairs(variables or {}) do
    args[#args + 1] = "-f"
    args[#args + 1] = name .. "=" .. value
  end
  local reply = heme.json_decode(gh(args))
  if type(reply) == "table" and type(reply.data) == "table" then return reply.data end
  local first = type(reply) == "table" and type(reply.errors) == "table" and reply.errors[1]
  if first and first.message then error("GitHub: " .. first.message) end
  error("GitHub sent an unreadable answer")
end

-- GitHub answers null for a part it could not load, so a missing list counts as empty.
local function nodes_of(connection)
  return type(connection) == "table" and connection.nodes or {}
end

-- Days since 1970 for a proleptic Gregorian date.
local function civil_days(y, m, d)
  if m <= 2 then y = y - 1 end
  local era = math.floor(y / 400)
  local yoe = y - era * 400
  local doy = math.floor((153 * (m + (m > 2 and -3 or 9)) + 2) / 5) + d - 1
  return era * 146097 + yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy - 719468
end

local function age(stamp)
  local y, mo, d, h, mi, s = (stamp or ""):match("^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
  if not y then return "" end
  local at = civil_days(tonumber(y), tonumber(mo), tonumber(d)) * 86400 + tonumber(h) * 3600 + tonumber(mi) * 60 + tonumber(s)
  local past = heme.now() - at
  if past < 60 then return "now" end
  if past < 3600 then return math.floor(past / 60) .. "m ago" end
  if past < 86400 then return math.floor(past / 3600) .. "h ago" end
  if past < 86400 * 60 then return math.floor(past / 86400) .. "d ago" end
  return math.floor(past / (86400 * 30)) .. "mo ago"
end

local function join(parts)
  local kept = {}
  for i = 1, #parts do
    if parts[i] ~= "" then kept[#kept + 1] = parts[i] end
  end
  return table.concat(kept, " · ")
end

local function link_actions(url, more)
  local actions = {
    { id = "open", title = "Open in Browser", effects = { { type = "open", target = url } } },
    { id = "copy", title = "Copy Link", effects = { { type = "copy", text = url } } },
  }
  for _, extra in ipairs(more or {}) do actions[#actions + 1] = extra end
  actions[#actions + 1] = { id = "refresh", title = "Refresh" }
  return actions
end

local CHECKS = { SUCCESS = "Checks passed", FAILURE = "Checks failed", ERROR = "Checks failed", PENDING = "Checks running", EXPECTED = "Checks running" }
local REVIEWS = { APPROVED = "Approved", CHANGES_REQUESTED = "Changes requested" }

local function pull_item(pull)
  local repo = pull.repository.nameWithOwner
  local commit = pull.commits and pull.commits.nodes and pull.commits.nodes[1]
  local rollup = commit and commit.commit and commit.commit.statusCheckRollup
  local author = pull.author and pull.author.login or ""
  return {
    id = pull.url,
    title = pull.title,
    subtitle = join({
      repo .. " #" .. pull.number,
      pull.isDraft and "Draft" or "",
      REVIEWS[pull.reviewDecision] or "",
      rollup and CHECKS[rollup.state] or "",
    }),
    accessory = age(pull.updatedAt),
    icon = pull.isDraft and "pencil.circle" or "arrow.triangle.pull",
    keywords = { repo, tostring(pull.number), author },
    actions = link_actions(pull.url, {
      { id = "checkout", title = "Copy Checkout Command", effects = { { type = "copy", text = "gh pr checkout " .. pull.number .. " -R " .. repo } } },
    }),
  }
end

local function pulls(filter)
  local data = graphql(PULLS_QUERY, { q = "is:pr is:open archived:false sort:updated-desc " .. filter })
  local items = {}
  for _, pull in ipairs(nodes_of(data.search)) do
    if pull.url then items[#items + 1] = pull_item(pull) end
  end
  return items
end

local function issues()
  local base = "is:issue is:open archived:false sort:updated-desc "
  local data = graphql(ISSUES_QUERY, { assigned = base .. "assignee:@me", created = base .. "author:@me" })
  local found, seen = {}, {}
  for _, group in ipairs({ nodes_of(data.assigned), nodes_of(data.created) }) do
    for _, issue in ipairs(group) do
      if issue.url and not seen[issue.url] then
        seen[issue.url] = true
        found[#found + 1] = issue
      end
    end
  end
  table.sort(found, function(a, b) return a.updatedAt > b.updatedAt end)
  local items = {}
  for i, issue in ipairs(found) do
    local repo, labels = issue.repository.nameWithOwner, {}
    for _, label in ipairs(nodes_of(issue.labels)) do labels[#labels + 1] = label.name end
    items[i] = {
      id = issue.url,
      title = issue.title,
      subtitle = join({ repo .. " #" .. issue.number, table.concat(labels, ", ") }),
      accessory = age(issue.updatedAt),
      icon = "smallcircle.filled.circle",
      keywords = { repo, tostring(issue.number) },
      actions = link_actions(issue.url),
    }
  end
  return items
end

-- Notifications link to the API, not to the page a person can read.
local function web_url(subject, repo)
  local api = subject.url or ""
  local kind, id = api:match("/repos/[^/]+/[^/]+/(%a+)/([%w]+)$")
  if kind == "pulls" then return repo.html_url .. "/pull/" .. id end
  if kind == "issues" then return repo.html_url .. "/issues/" .. id end
  if kind == "commits" then return repo.html_url .. "/commit/" .. id end
  if subject.type == "Release" then return repo.html_url .. "/releases" end
  if subject.type == "Discussion" then return repo.html_url .. "/discussions" end
  return repo.html_url
end

local NOTIFICATION_ICONS = { PullRequest = "arrow.triangle.pull", Issue = "smallcircle.filled.circle", Release = "tag", Discussion = "bubble.left.and.bubble.right" }

local function notifications()
  local list = heme.json_decode(gh({ "api", "notifications?per_page=50" }))
  if type(list) ~= "table" then error("GitHub sent an unreadable answer") end
  local items = {}
  for i, note in ipairs(list) do
    local repo = note.repository
    items[i] = {
      id = note.id,
      title = note.subject.title,
      subtitle = join({ repo.full_name, (note.reason or ""):gsub("_", " ") .. "" }),
      accessory = age(note.updated_at),
      icon = NOTIFICATION_ICONS[note.subject.type] or "bell",
      keywords = { repo.full_name },
      actions = link_actions(web_url(note.subject, repo), { { id = "read", title = "Mark as Read" } }),
    }
  end
  return items
end

local function repos(text)
  local nodes
  if text == "" then
    local viewer = graphql(MY_REPOS_QUERY).viewer
    nodes = nodes_of(viewer and viewer.repositories)
  else
    nodes = nodes_of(graphql(SEARCH_REPOS_QUERY, { q = text }).search)
  end
  local items = {}
  for _, repo in ipairs(nodes) do
    if repo.url then
      items[#items + 1] = {
        id = repo.url,
        title = repo.nameWithOwner,
        subtitle = repo.description,
        accessory = repo.isArchived and "Archived" or ("★ " .. repo.stargazerCount),
        icon = repo.isPrivate and "lock" or repo.isFork and "tuningfork" or "book.closed",
        actions = link_actions(repo.url, {
          { id = "pulls", title = "Open Pull Requests", effects = { { type = "open", target = repo.url .. "/pulls" } } },
          { id = "issues", title = "Open Issues", effects = { { type = "open", target = repo.url .. "/issues" } } },
          { id = "clone", title = "Copy Clone Command", effects = { { type = "copy", text = "gh repo clone " .. repo.nameWithOwner } } },
        }),
      }
    end
  end
  return items
end

local COMMANDS = {
  pulls = { load = function() return pulls("author:@me") end, placeholder = "Search your pull requests", empty = "No open pull requests" },
  reviews = { load = function() return pulls("review-requested:@me") end, placeholder = "Search review requests", empty = "Nobody is waiting for your review" },
  issues = { load = issues, placeholder = "Search your issues", empty = "No open issues" },
  notifications = { load = notifications, placeholder = "Search notifications", empty = "You're all caught up" },
  repos = { load = repos, placeholder = "Search GitHub repositories", empty = "No repositories found" },
}

local function show(command, text, fresh)
  local spec = COMMANDS[command]
  local key = command .. "|" .. text
  local kept = cache[key]
  if fresh or not kept or heme.now() - kept.at > CACHE_SECONDS then
    local ok, result = pcall(spec.load, text)
    if not ok then
      if type(result) == "table" and result.page then return result.page end
      error(result, 0)
    end
    kept = { at = heme.now(), items = result }
    cache[key] = kept
  end
  return { view = { type = "list", placeholder = spec.placeholder, empty = spec.empty, items = kept.items } }
end

local last_text = ""

function open(command, text)
  -- Only repository search runs on GitHub; Heme filters the other lists itself.
  last_text = command == "repos" and (text or ""):match("^%s*(.-)%s*$") or ""
  return show(command, last_text)
end

function query(command, text)
  last_text = text:match("^%s*(.-)%s*$")
  return show(command, last_text)
end

function action(command, name, item)
  if name == "read" and (item or ""):match("^%d+$") then
    local ok, result = pcall(gh, { "api", "-X", "PATCH", "notifications/threads/" .. item })
    if not ok then
      if type(result) == "table" and result.page then return result.page end
      error(result, 0)
    end
  end
  return show(command, command == "repos" and last_text or "", true)
end
