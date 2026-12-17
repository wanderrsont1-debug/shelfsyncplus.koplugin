local http = require("socket.http")
local socketutil = require("socketutil")

local VERSION = require("shelfsync_version")

-- ShelfSync Plus: this fork's own _meta.lua, not the original's. The version
-- checked is what's installed, so the original's would offer releases this
-- fork doesn't have yet (and installing the original alongside syncs every
-- book twice). Its api_version would also pause syncing for a mandatory update
-- that only exists there. sync-upstream.yml brings the original's changes,
-- _meta.lua's version and api_version included, into `plus` once they merge
-- and pass the tests, so this follows the original as soon as the fork does.
local META_URL = "https://raw.githubusercontent.com/wanderrsont1-debug/shelfsyncplus.koplugin/plus/_meta.lua"

-- The check runs on the UI thread every time a book is opened, so keep it
-- short: without this it falls back to KOReader's defaults (60s per blocking
-- call, no overall limit) and a flaky network freezes the reader that long.
local BLOCK_TIMEOUT = 5
local TOTAL_TIMEOUT = 10

local Github = {}

-- For the tests.
Github.META_URL = META_URL

-- Pulls a single "key = value" field out of a fetched _meta.lua by line,
-- anchored to the start of the (trimmed) line so e.g. a "version" lookup
-- can't accidentally match inside "api_version". Deliberately not `load()`-ed
-- as code: this is untrusted content fetched over the network, and executing
-- it would hand code execution to whoever can push to that file.
local function extractField(source, key)
  for line in source:gmatch("[^\r\n]+") do
    local str_val = line:match('^%s*' .. key .. '%s*=%s*"(.-)"%s*,?%s*$')
    if str_val then return str_val end

    local num_val = line:match('^%s*' .. key .. '%s*=%s*(%d+)%s*,?%s*$')
    if num_val then return tonumber(num_val) end
  end
end

function Github:fetchVersionInfo()
  local responseBody = {}
  socketutil:set_timeout(BLOCK_TIMEOUT, TOTAL_TIMEOUT)
  local res, code, responseHeaders = http.request {
    url = Github.META_URL,
    sink = socketutil.table_sink(responseBody),
  }
  socketutil:reset_timeout()

  if code == 200 then
    local source = table.concat(responseBody)
    local plugin_version = extractField(source, "version")
    if not plugin_version then return nil end

    return {
      plugin_version = plugin_version,
      api_version = extractField(source, "api_version"),
    }
  end
end

function Github:isNewer(version_str)
  local index = 1
  for str in string.gmatch(version_str, "([^.]+)") do
    local part = tonumber(str)
    if not part or not VERSION[index] then break end

    if part < VERSION[index] then
      return false
    elseif part > VERSION[index] then
      return true
    end
    index = index + 1
  end
  return false
end

return Github
