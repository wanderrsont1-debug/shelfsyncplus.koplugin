-- The "Sync status" menu: for each provider that's turned on, whether it can
-- sync right now (and if not, why), when it last sent something, and what's
-- waiting in its queue, with actions to send the queue now or clear it.
--
-- Without it, a lost sign-in or an update stuck in the queue only showed in
-- crash.log, and books silently stopped syncing.
local _ = require("gettext")
local T = require("ffi/util").template
local UIManager = require("ui/uimanager")

local SyncStatus = {}

-- When each provider last sent progress or a status, by label. Kept in
-- memory, and saved in the provider's settings at most every SAVE_INTERVAL,
-- so recording it doesn't add a settings write to every sync.
local LAST_SYNC_KEY = "last_sync_at"
local SAVE_INTERVAL = 3600
local latest = {}

function SyncStatus.record(label, settings)
  local now = os.time()
  latest[label] = now
  local saved = settings:readSetting(LAST_SYNC_KEY)
  if type(saved) ~= "number" or now - saved >= SAVE_INTERVAL or now < saved then
    settings:updateSetting(LAST_SYNC_KEY, now)
  end
end

function SyncStatus.lastSync(label, settings)
  local saved = settings:readSetting(LAST_SYNC_KEY)
  if type(saved) ~= "number" then saved = nil end
  local in_memory = latest[label]
  if saved and in_memory then return math.max(saved, in_memory) end
  return saved or in_memory
end

-- Wraps provider_instance's methods that send progress or a status, so a
-- successful one is recorded for `label`.
function SyncStatus.track(provider_instance, label, settings)
  -- Passes every return value on, trailing nils included.
  local function pass(...)
    if (...) then pcall(SyncStatus.record, label, settings) end
    return ...
  end
  for _, method in ipairs({ "pushProgress", "updateUserBookFor" }) do
    local original = provider_instance[method]
    if original then
      provider_instance[method] = function(...)
        return pass(original(...))
      end
    end
  end
end

-- A progress value as shown: "36%", or "page 120".
function SyncStatus.formatProgress(value, update_type)
  if update_type == "pages" then
    return T(_("page %1"), tostring(value))
  end
  return tostring(value) .. "%"
end

local function ago(when)
  if not when then return _("never") end
  local seconds = os.time() - when
  if seconds < 0 then return os.date("%Y-%m-%d %H:%M", when) end
  if seconds < 90 then return _("just now") end
  if seconds < 90 * 60 then return T(_("%1 min ago"), math.floor(seconds / 60 + 0.5)) end
  if seconds < 36 * 3600 then return T(_("%1 h ago"), math.floor(seconds / 3600 + 0.5)) end
  return T(_("%1 days ago"), math.floor(seconds / 86400 + 0.5))
end

local STATE_TEXT = {
  ["not signed in"] = _("not signed in"),
  ["disabled: credential rejected"] = _("sign-in rejected, sign in again"),
  ["disabled: mandatory update"] = _("paused: mandatory update"),
}

-- Why `engine` can't sync, as shown to the user, or nil when it can. Whether
-- the open document is a Wikipedia page doesn't count here.
local function stateProblem(engine)
  local ok, reason = pcall(engine.inactiveReason, engine)
  if not ok then return _("unknown") end
  if not reason or reason == "wikipedia document" then return nil end
  return STATE_TEXT[reason] or reason
end

local function bookName(filename)
  return filename:match("([^/]+)%.[^./]+$") or filename:match("([^/]+)$") or filename
end

local function describeUpdate(update)
  local parts = {}
  local progress = update.progress
  if progress then
    local value = progress.update_type == "percentage" and (tostring(progress.value) .. "%")
      or T(_("page %1"), tostring(progress.value))
    table.insert(parts, T(_("progress %1"), value))
  end
  if update.finished_at then
    table.insert(parts, T(_("finished %1"), os.date("%Y-%m-%d", update.finished_at)))
  end
  local queued_at = (progress and progress.queued_at) or update.finished_at
  if queued_at then
    table.insert(parts, T(_("queued %1"), ago(queued_at)))
  end
  if progress and progress.unreadable_tries then
    table.insert(parts, T(_("status unreadable %1×"), progress.unreadable_tries))
  end
  return table.concat(parts, ", ")
end

local function queuedUpdates(engine)
  local ok, updates = pcall(function() return engine.settings.pending_updates:all() end)
  local list = {}
  if ok and updates then
    for filename, update in pairs(updates) do
      table.insert(list, { filename = filename, update = update })
    end
    table.sort(list, function(a, b) return a.filename < b.filename end)
  end
  return list
end

-- ShelfSync Plus: the progress the provider has further along than here, for
-- the book open now, with this device's as it is now: { here, there, ahead },
-- texts ready to show. nil when there's none (see SyncEngine:remoteAhead).
local function remoteAhead(engine)
  local ok, ahead = pcall(function() return engine.remoteAhead and engine:remoteAhead() end)
  if not (ok and ahead) then return nil end
  local here = ahead.value
  local cur_ok, value, update_type = pcall(function() return engine:_progressValue(engine.state.page) end)
  if cur_ok and value and update_type == ahead.update_type then here = value end
  return {
    here = SyncStatus.formatProgress(here, ahead.update_type),
    there = SyncStatus.formatProgress(ahead.remote, ahead.update_type),
    ahead = ahead,
  }
end

local function sendAnyway(engine, touchmenu_instance)
  local ahead = remoteAhead(engine)
  if not ahead then return end
  local ConfirmBox = require("ui/widget/confirmbox")
  UIManager:show(ConfirmBox:new {
    text = T(_("Send this book's progress here (%1) to %2? It replaces the %3 there."), ahead.here, engine.label, ahead.there),
    ok_text = _("Send"),
    ok_callback = function()
      engine:onUpdateProgress(function()
        if touchmenu_instance then touchmenu_instance:updateItems() end
      end)
    end,
  })
end

local function summary(engine)
  local problem = stateProblem(engine)
  local text = engine.label .. ": " .. (problem or T(_("last sent %1"), ago(SyncStatus.lastSync(engine.label, engine.settings))))
  local queued = #queuedUpdates(engine)
  if queued > 0 then
    text = text .. " · " .. T(_("%1 queued"), queued)
  end
  local ahead = not problem and remoteAhead(engine)
  if ahead then
    text = text .. " · " .. T(_("%1 there, %2 here"), ahead.there, ahead.here)
  end
  return text
end

local function details(engine)
  local lines = {
    T(_("State: %1"), stateProblem(engine) or _("syncing")),
    T(_("Last sent: %1"), (function()
      local when = SyncStatus.lastSync(engine.label, engine.settings)
      return when and (os.date("%Y-%m-%d %H:%M", when) .. " (" .. ago(when) .. ")") or _("never")
    end)()),
  }
  local ahead = remoteAhead(engine)
  if ahead then
    table.insert(lines, T(_("This book: %1 there, %2 here. Progress isn't sent automatically until it gets past %1 here."), ahead.there, ahead.here))
  end
  local queued = queuedUpdates(engine)
  if #queued == 0 then
    table.insert(lines, _("Queue: empty"))
  else
    table.insert(lines, T(_("Queue (%1):"), #queued))
    for _, item in ipairs(queued) do
      table.insert(lines, "• " .. bookName(item.filename) .. ": " .. describeUpdate(item.update))
    end
  end
  return table.concat(lines, "\n")
end

local function sendNow(engine, touchmenu_instance)
  local Notification = require("ui/widget/notification")
  local before = #queuedUpdates(engine)
  engine:flushPendingUpdates(function()
    local left = #queuedUpdates(engine)
    local text
    if left == 0 then
      text = T(_("%1: queue sent"), engine.label)
    elseif left < before then
      text = T(_("%1: %2 sent, %3 still queued"), engine.label, before - left, left)
    else
      text = T(_("%1: couldn't send the queue now, it'll be tried again later"), engine.label)
    end
    UIManager:show(Notification:new { text = text, timeout = 5 })
    if touchmenu_instance then touchmenu_instance:updateItems() end
  end)
end

local function clearQueue(engine, touchmenu_instance)
  local ConfirmBox = require("ui/widget/confirmbox")
  local count = #queuedUpdates(engine)
  UIManager:show(ConfirmBox:new {
    text = T(_("Drop %1 update(s) waiting to be sent to %2? They won't be sent."), count, engine.label),
    ok_text = _("Drop"),
    ok_callback = function()
      engine.settings.pending_updates:clearAll()
      if touchmenu_instance then touchmenu_instance:updateItems() end
    end,
  })
end

local function providerItem(engine)
  return {
    text_func = function() return summary(engine) end,
    sub_item_table_func = function()
      local items = {}
      if remoteAhead(engine) then
        table.insert(items, {
          text_func = function()
            local ahead = remoteAhead(engine)
            return ahead and T(_("Send this book's progress anyway (%1 here, %2 there)"), ahead.here, ahead.there)
              or _("This book's progress is up to date")
          end,
          keep_menu_open = true,
          enabled_func = function() return remoteAhead(engine) ~= nil and not stateProblem(engine) end,
          callback = function(touchmenu_instance) sendAnyway(engine, touchmenu_instance) end,
        })
      end
      local rest = {
        {
          text = _("Details"),
          keep_menu_open = true,
          callback = function()
            local InfoMessage = require("ui/widget/infomessage")
            UIManager:show(InfoMessage:new { text = engine.label .. "\n\n" .. details(engine), show_icon = false })
          end,
        },
        {
          text_func = function() return T(_("Send queued updates now (%1)"), #queuedUpdates(engine)) end,
          keep_menu_open = true,
          enabled_func = function() return #queuedUpdates(engine) > 0 and not stateProblem(engine) end,
          callback = function(touchmenu_instance) sendNow(engine, touchmenu_instance) end,
        },
        {
          text_func = function() return T(_("Clear queued updates (%1)"), #queuedUpdates(engine)) end,
          keep_menu_open = true,
          enabled_func = function() return #queuedUpdates(engine) > 0 end,
          callback = function(touchmenu_instance) clearQueue(engine, touchmenu_instance) end,
        },
      }
      for _, item in ipairs(rest) do table.insert(items, item) end
      return items
    end,
  }
end

-- Whether a signed-out provider was ever set up: it has something queued, has
-- sent something, or knows the account it was signed in to. Providers are
-- turned on by default, so the ones never set up are only named, together.
local function wasUsed(engine)
  return #queuedUpdates(engine) > 0
    or SyncStatus.lastSync(engine.label, engine.settings) ~= nil
    or engine.settings:readSetting("user_id") ~= nil
end

-- Menu items for the providers in `providers` order (as in PROVIDERS) that
-- are turned on, or have something queued.
function SyncStatus.menuItems(engines, providers)
  local items, not_set_up = {}, {}
  for _, provider in ipairs(providers) do
    local engine = engines[provider.key]
    if engine then
      local ok, enabled = pcall(engine.settings.providerEnabled, engine.settings)
      local queued = #queuedUpdates(engine) > 0
      if (ok and enabled) or queued then
        local reason_ok, reason = pcall(engine.inactiveReason, engine)
        if reason_ok and reason == "not signed in" and not wasUsed(engine) then
          table.insert(not_set_up, engine.label)
        else
          table.insert(items, providerItem(engine))
        end
      end
    end
  end
  if #not_set_up > 0 then
    table.insert(items, { text = T(_("Not signed in: %1"), table.concat(not_set_up, ", ")), enabled = false })
  end
  if #items == 0 then
    table.insert(items, { text = _("No provider is turned on"), enabled = false })
  end
  return items
end

return SyncStatus
