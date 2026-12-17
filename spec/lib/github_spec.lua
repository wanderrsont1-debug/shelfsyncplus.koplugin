-- ShelfSync Plus: the update check reads this fork's _meta.lua. The
-- original's offered releases this fork doesn't have yet, and its
-- api_version could pause syncing for a mandatory update only it had.
require("spec.support.koreader_mocks")

describe("Update check", function()
  local Github, requested, body, saved_http, saved_socketutil

  before_each(function()
    saved_http, saved_socketutil = package.loaded["socket.http"], package.loaded["socketutil"]
    requested, body = nil, nil
    package.loaded["socket.http"] = {
      request = function(req)
        requested = req.url
        if body then req.sink(body) end
        return 1, body and 200 or 404, {}
      end,
    }
    package.loaded["socketutil"] = {
      set_timeout = function() end,
      reset_timeout = function() end,
      table_sink = function(t) return function(chunk) table.insert(t, chunk) end end,
    }
    package.loaded["shelfsync/lib/common/github"] = nil
    Github = require("shelfsync/lib/common/github")
  end)

  after_each(function()
    package.loaded["socket.http"], package.loaded["socketutil"] = saved_http, saved_socketutil
    package.loaded["shelfsync/lib/common/github"] = nil
  end)

  it("reads this fork's _meta.lua, not the original's", function()
    assert.are.equal("https://raw.githubusercontent.com/wanderrsont1-debug/shelfsyncplus.koplugin/plus/_meta.lua", Github.META_URL)
    body = 'return {\n  fullname = "ShelfSync Plus",\n  version = "9.9.9",\n  api_version = 2\n}\n'
    local info = Github:fetchVersionInfo()
    assert.are.equal(Github.META_URL, requested)
    assert.are.same({ plugin_version = "9.9.9", api_version = 2 }, info)
  end)

  it("gives nothing when the file can't be fetched", function()
    assert.is_nil(Github:fetchVersionInfo())
  end)
end)
