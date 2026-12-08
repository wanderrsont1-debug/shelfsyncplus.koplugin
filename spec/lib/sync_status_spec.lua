-- ShelfSync Plus's "Sync status" menu: when each provider last sent
-- something, its state, and its queue.
local mocks = require("spec.support.koreader_mocks")
local PendingUpdates = require("shelfsync/lib/common/pending_updates")

describe("Sync status", function()
  local SyncStatus, settings, writes, now

  local function newSettings()
    local data = {}
    return {
      readSetting = function(_, key) return data[key] end,
      updateSetting = function(_, key, value) data[key] = value; writes = writes + 1 end,
      providerEnabled = function() return true end,
      pending_updates = PendingUpdates:new("/settings/test_pending.lua"),
      _data = data,
    }
  end

  local function engine(label, reason)
    return {
      label = label,
      settings = settings,
      inactiveReason = function() return reason end,
    }
  end

  before_each(function()
    mocks.reset()
    -- The shared mock returns templates as they are; these tests check the text.
    stub(package.loaded["ffi/util"], "template", function(text, ...)
      local args = { ... }
      return (text:gsub("%%(%d)", function(i) return tostring(args[tonumber(i)]) end))
    end)
    package.loaded["shelfsync/lib/common/sync_status"] = nil
    SyncStatus = require("shelfsync/lib/common/sync_status")
    writes = 0
    now = 2000000
    stub(os, "time", function() return now end)
    settings = newSettings()
  end)

  it("records a successful send, saving it at most hourly", function()
    local provider = { pushProgress = function() return { status_id = 2 }, "extra" end }
    SyncStatus.track(provider, "StoryGraph", settings)

    local result, extra = provider:pushProgress()
    assert.are.same({ status_id = 2 }, result)
    assert.are.equal("extra", extra)
    assert.are.equal(1, writes)

    now = now + 600
    provider:pushProgress()
    assert.are.equal(1, writes)
    assert.are.equal(now, SyncStatus.lastSync("StoryGraph", settings))

    now = now + 3600
    provider:pushProgress()
    assert.are.equal(2, writes)
  end)

  it("doesn't record a send that failed", function()
    local provider = { updateUserBookFor = function() return nil, "offline" end }
    SyncStatus.track(provider, "Hardcover", settings)
    local result, err = provider:updateUserBookFor()
    assert.is_nil(result)
    assert.are.equal("offline", err)
    assert.is_nil(SyncStatus.lastSync("Hardcover", settings))
  end)

  it("lists a provider with its state and queue", function()
    settings.pending_updates:addProgress("/books/Some Book.epub", { book_id = 1 }, 40, "percentage")
    local items = SyncStatus.menuItems({ hardcover = engine("Hardcover", "not signed in") }, { { key = "hardcover" } })
    assert.are.equal(1, #items)
    assert.are.equal("Hardcover: not signed in · 1 queued", items[1].text_func())

    local sub = items[1].sub_item_table_func()
    assert.are.equal("Send queued updates now (1)", sub[2].text_func())
    assert.is_false(sub[2].enabled_func()) -- can't send while signed out
    assert.is_true(sub[3].enabled_func())
  end)

  it("shows when a working provider last sent something", function()
    SyncStatus.record("StoryGraph", settings)
    now = now + 2 * 3600
    local items = SyncStatus.menuItems({ storygraph = engine("StoryGraph", nil) }, { { key = "storygraph" } })
    assert.are.equal("StoryGraph: last sent 2 h ago", items[1].text_func())
  end)

  it("clears the queue", function()
    settings.pending_updates:addProgress("/books/a.epub", { book_id = 1 }, 40, "percentage")
    settings.pending_updates:addFinished("/books/b.epub", { book_id = 2 })
    assert.are.equal(2, settings.pending_updates:clearAll())
    assert.is_nil(next(settings.pending_updates:all()))
  end)
end)
