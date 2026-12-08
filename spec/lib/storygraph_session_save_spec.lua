-- StoryGraph sends a new session cookie with every response. It's kept in
-- memory and written at most every 30 minutes, or by saveSession() (settings
-- flush, suspend, closing a book), instead of after every request.
require("spec.support.koreader_mocks")
package.loaded.htmlparser = package.loaded.htmlparser or { parse = function() end }

describe("StoryGraph refreshed session", function()
  local Api, api, stored, writes, now

  before_each(function()
    -- A fresh module, so its unsaved session and last save time start over.
    package.loaded["shelfsync/lib/storygraph/api"] = nil
    Api = require("shelfsync/lib/storygraph/api")
    stored = { session_cookie = "s0" }
    writes = 0
    now = 1000000
    stub(os, "time", function() return now end)
    api = setmetatable({
      settings = {
        readSetting = function(_, key) return stored[key] end,
        updateSetting = function(_, key, value) stored[key] = value; writes = writes + 1 end,
        debugLog = function() end,
        debugWarn = function() end,
      },
    }, { __index = Api })
  end)

  it("saves the first refresh, then keeps later ones in memory", function()
    api:_refreshSession("s1")
    assert.are.equal("s1", stored.session_cookie)
    now = now + 60
    api:_refreshSession("s2")
    api:_refreshSession("s3")
    assert.are.equal(1, writes)
    assert.are.equal("s1", stored.session_cookie)
    assert.is_true(api:hasCredential())
  end)

  it("saves again once the interval has passed", function()
    api:_refreshSession("s1")
    now = now + 31 * 60
    api:_refreshSession("s2")
    assert.are.equal(2, writes)
    assert.are.equal("s2", stored.session_cookie)
  end)

  it("writes the newest session on saveSession, once", function()
    api:_refreshSession("s1")
    now = now + 60
    api:_refreshSession("s2")
    api:saveSession()
    api:saveSession()
    assert.are.equal(2, writes)
    assert.are.equal("s2", stored.session_cookie)
  end)

  it("drops the unsaved session when the stored one changes otherwise", function()
    api:_refreshSession("s1")
    now = now + 60
    api:_refreshSession("s2")
    -- e.g. a new login, or a cookie entered in the menu
    stored.session_cookie = "login"
    api:saveSession()
    assert.are.equal("login", stored.session_cookie)
  end)

  it("doesn't write a session that hasn't changed", function()
    api:_refreshSession("s0")
    api:saveSession()
    assert.are.equal(0, writes)
  end)
end)
