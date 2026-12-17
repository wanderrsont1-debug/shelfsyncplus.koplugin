-- ShelfSync Plus: progress a provider has further along than this device
-- isn't sent automatically, so it isn't undone. It used to be only logged,
-- and the book silently stopped syncing until the reader caught up. Now it's
-- shown once, and "Sync status" can send it anyway.

local mocks = require("spec.support.koreader_mocks")
local UIManager, NetworkMgr, ReaderUI = mocks.UIManager, mocks.NetworkMgr, mocks.ReaderUI

local DocSettings = require("docsettings")
local SETTING = require("shelfsync/lib/common/constants/settings")
local AutoWifi = require("shelfsync/lib/common/auto_wifi")
local Cache = require("shelfsync/lib/common/cache")
local SyncEngine = require("shelfsync/lib/common/sync_engine")
local GoodreadsProvider = require("shelfsync/lib/goodreads/provider")
local GoodreadsSettings = require("shelfsync/lib/goodreads/settings")
local GOODREADS = require("shelfsync/lib/goodreads/constants")

local SETTINGS_PATH = "/settings/goodreads_remote_ahead.lua"

describe("Progress further along on the provider", function()
  local ui, settings, engine, current_page, sent, remote, shown, file, SyncStatus

  local function newEngine()
    local state = { page = nil, pos = nil, search_results = {}, book_status = {} }
    local api = {
      hasCredential = function() return true end,
      findUserBook = function(_, book_id)
        return { id = book_id, book_id = book_id, status_id = GOODREADS.STATUS.READING }
      end,
      updateProgress = function(_, _book_id, value)
        table.insert(sent, value)
        remote = value
        return { status_id = GOODREADS.STATUS.READING }
      end,
    }
    local wifi = AutoWifi:new { settings = settings, label = "Goodreads" }
    local user = { getId = function() return 1 end }
    local cache = Cache:new { settings = settings, api = api, user = user, state = state, ui = ui }
    local page_mapper = {
      cachePageMap = function() end,
      getRemotePagePercent = function(_, page, document_pages) return page / document_pages, nil end,
    }
    local provider = GoodreadsProvider:new {
      label = "Goodreads",
      api = api, user = user, cache = cache, dialog_manager = {}, page_mapper = page_mapper,
      settings = settings, state = state, ui = ui, wifi = wifi,
    }
    -- What the provider has, e.g. read further on another device.
    provider.getRemoteProgress = function() return remote end
    local new_engine = SyncEngine:new {
      label = "Goodreads", constants = GOODREADS, highlight_menu_name = "hl_Goodreads",
      api = api, user = user, cache = cache, page_mapper = page_mapper,
      wifi = wifi, dialog_manager = {},
      provider = provider,
      settings = settings, plugin_settings = settings,
      ui = ui, view = {}, state = state,
    }
    cache.provider, cache.wifi = provider, wifi
    new_engine:initializePageUpdate()
    return new_engine
  end

  local function openBook(page)
    current_page = page
    ReaderUI.instance = ui
    engine = newEngine()
    engine:onReaderReady()
    UIManager:_runUntil(mocks.Clock.now + 2)
  end

  local function turnTo(page)
    current_page = page
    engine:onPageUpdate(page)
    UIManager:_runUntil(mocks.Clock.now + 2)
  end

  local function notifications()
    local texts = {}
    for _, widget in ipairs(shown) do
      if widget.timeout and widget.text and not widget.ok_callback then table.insert(texts, widget.text) end
    end
    return texts
  end

  -- The Sync status menu's entry for this engine.
  local function statusItem()
    return SyncStatus.menuItems({ goodreads = engine }, { { key = "goodreads" } })[1]
  end

  before_each(function()
    mocks.reset()
    NetworkMgr._wifi_on = true
    NetworkMgr._connected = true
    -- The shared mock returns templates as they are; these tests check the text.
    stub(package.loaded["ffi/util"], "template", function(text, ...)
      local args = { ... }
      return (text:gsub("%%(%d)", function(i) return tostring(args[tonumber(i)]) end))
    end)
    -- Loaded again so it uses the stub (SyncEngine keeps the template it
    -- loaded with, so its notification is checked by its fixed text).
    package.loaded["shelfsync/lib/common/sync_status"] = nil
    SyncStatus = require("shelfsync/lib/common/sync_status")
    shown = {}
    stub(UIManager, "show", function(_, widget) table.insert(shown, widget) end)
    sent = {}
    remote = 50
    -- A file of its own per test: the warning is shown once per book and
    -- KOReader session, and the module lives across tests.
    file = "/books/ahead-" .. tostring(math.random(1e9)) .. ".epub"
    ui = {
      document = {
        file = file,
        getProps = function() return { title = "Test Book", authors = "Test Author" } end,
        getPageCount = function() return 300 end,
        getVisiblePageNumberCount = function() return 1 end,
      },
      highlight = {
        addToHighlightDialog = function() end,
        removeFromHighlightDialog = function() end,
      },
      getCurrentPage = function() return current_page end,
      doc_settings = DocSettings:open(file),
      link = { location_stack = {}, forward_location_stack = {} },
    }
    settings = GoodreadsSettings:new(SETTINGS_PATH, ui, nil)
    settings:updateBookSetting(file, { book_id = "42", pages = 300 })
    settings:updateSetting(SETTING.SHARED.TRACK_METHOD, SETTING.TRACK.PROGRESS)
  end)

  after_each(function()
    UIManager:_runUntilIdle()
    UIManager.show:revert()
  end)

  it("isn't sent, and says so once, with where to send it anyway", function()
    openBook(60) -- 20% here, 50% there
    turnTo(61)
    assert.are.same({}, sent)

    local texts = notifications()
    assert.are.equal(1, #texts)
    assert.truthy(texts[1]:find("has this book further along", 1, true))
    assert.truthy(texts[1]:find("Sync status", 1, true))

    local ahead = engine:remoteAhead()
    assert.are.equal(50, ahead.remote)
    assert.are.equal("percentage", ahead.update_type)

    -- Not again for the same book in this session.
    openBook(62)
    turnTo(63)
    assert.are.equal(1, #notifications())
  end)

  it("shows in Sync status, which sends it anyway after asking", function()
    openBook(60)
    turnTo(61)
    local item = statusItem()
    assert.truthy(item.text_func():find("50% there, 20% here", 1, true))

    local sub = item.sub_item_table_func()
    assert.are.equal("Send this book's progress anyway (20% here, 50% there)", sub[1].text_func())
    assert.is_true(sub[1].enabled_func())
    assert.are.equal("Details", sub[2].text)

    shown = {}
    sub[1].callback()
    local confirm = shown[#shown]
    assert.truthy(confirm.text:find("replaces the 50% there", 1, true))
    assert.are.same({}, sent) -- only once confirmed
    confirm.ok_callback()
    UIManager:_runUntil(mocks.Clock.now + 2)

    assert.are.same({ 20 }, sent)
    assert.is_nil(engine:remoteAhead())
    assert.is_nil(statusItem().text_func():find("there,", 1, true))
    assert.are.equal("Details", statusItem().sub_item_table_func()[1].text)
  end)

  it("goes away once reading here gets past the provider's", function()
    openBook(60)
    turnTo(61)
    assert.is_not_nil(engine:remoteAhead())

    turnTo(160) -- 53%
    assert.are.same({ 53 }, sent)
    assert.is_nil(engine:remoteAhead())
  end)

  it("is only about the book that's open", function()
    openBook(60)
    turnTo(61)
    assert.is_not_nil(engine:remoteAhead())
    ui.document.file = "/books/another.epub"
    assert.is_nil(engine:remoteAhead())
  end)

  it("is noted in time tracking mode too", function()
    settings:updateSetting(SETTING.SHARED.TRACK_METHOD, SETTING.TRACK.TIME)
    openBook(60)
    turnTo(61)
    UIManager:_runUntil(mocks.Clock.now + 3600)
    assert.are.same({}, sent)
    local ahead = engine:remoteAhead()
    assert.is_not_nil(ahead)
    assert.are.equal(50, ahead.remote)
    assert.are.equal(1, #notifications())
  end)

  it("isn't noted when the provider isn't ahead", function()
    remote = 0
    openBook(60)
    turnTo(61)
    assert.are.same({ 20 }, sent)
    assert.is_nil(engine:remoteAhead())
    assert.are.equal(0, #notifications())
  end)
end)
