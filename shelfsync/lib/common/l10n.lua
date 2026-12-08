-- ShelfSync Plus: translations of the plugin's own texts.
--
-- The plugin calls KOReader's gettext (`_`) everywhere, but KOReader only has
-- translations for its own texts. install() adds the plugin's, from
-- l10n/<language>.po in the plugin folder, to KOReader's translation table,
-- without replacing any KOReader already has. That way none of the original
-- ShelfSync's files need changing, which keeps merging its updates simple.
--
-- Some texts are built before being translated, e.g. _("Progress updated on "
-- .. label), so they can't be looked up as they are. l10n/<language>.lua
-- lists patterns for those. They're only tried for texts KOReader has no
-- translation for, and a pattern's provider captures must be provider names
-- (or a list of them), so they can't change KOReader's own texts.
local SyncL10n = {}

local function pluginDir()
  local source = debug.getinfo(1, "S").source
  local path = source:sub(1, 1) == "@" and source:sub(2) or source
  return path:match("^(.*/)shelfsync/lib/common/l10n%.lua$") or "./"
end

local ESCAPES = { n = "\n", t = "\t", r = "\r", ['"'] = '"', ["\\"] = "\\" }

local function unescape(s)
  return (s:gsub("\\(.)", function(c) return ESCAPES[c] or ("\\" .. c) end))
end

-- msgid -> msgstr, from a .po file. Fuzzy and untranslated entries are skipped.
function SyncL10n.parsePo(content)
  local entries = {}
  local msgid, msgstr, current, fuzzy
  local function flush()
    if msgid and msgid ~= "" and msgstr and msgstr ~= "" and not fuzzy then
      entries[msgid] = msgstr
    end
    msgid, msgstr, current, fuzzy = nil, nil, nil, false
  end
  for line in (content .. "\n"):gmatch("([^\n]*)\n") do
    if line:match("^#,.*fuzzy") then
      fuzzy = true
    elseif line:match("^msgid ") then
      if msgid then
        local keep_fuzzy = fuzzy
        flush()
        fuzzy = keep_fuzzy
      end
      msgid, current = unescape(line:match('^msgid%s+"(.*)"%s*$') or ""), "msgid"
    elseif line:match("^msgstr ") then
      msgstr, current = unescape(line:match('^msgstr%s+"(.*)"%s*$') or ""), "msgstr"
    elseif line:match('^%s*"') then
      local part = unescape(line:match('^%s*"(.*)"%s*$') or "")
      if current == "msgid" then msgid = msgid .. part
      elseif current == "msgstr" then msgstr = msgstr .. part end
    elseif line:match("^%s*$") then
      flush()
    end
  end
  flush()
  return entries
end

local function readFile(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local content = f:read("*a")
  f:close()
  return content
end

-- The language's files: "pt_BR", then "pt".
local function languageFiles(dir, lang, ext)
  local candidates = { lang }
  local base = lang:match("^(%a+)_")
  if base then table.insert(candidates, base) end
  for _, candidate in ipairs(candidates) do
    local path = dir .. "l10n/" .. candidate .. ext
    local f = io.open(path, "rb")
    if f then
      f:close()
      return path
    end
  end
end

-- Whether `text` is a provider name, or a list of them joined by ", " or "; ".
local function isLabels(text, labels)
  for label in (text .. ", "):gmatch("(.-)[,;] ") do
    if not labels[label] then return false end
  end
  return true
end

function SyncL10n.translateDynamic(msgid, rules)
  for _, rule in ipairs(rules.patterns) do
    local captures = { msgid:match(rule[1]) }
    if captures[1] then
      local ok = true
      for _, index in ipairs(rule.labels or {}) do
        if not (captures[index] and isLabels(captures[index], rules.labels)) then ok = false break end
      end
      if ok then
        return (rule[2]:gsub("%%(%d)", function(i)
          local value = captures[tonumber(i)] or ""
          -- Status names inside a text, only for the rules that ask for it.
          return rule.words and rules.words and rules.words[value] or value
        end))
      end
    end
  end
end

-- KOReader runs the plugin's main.lua again for every reader and file
-- browser, but keeps this module loaded: install once per translation table
-- (a new one only comes with a language change).
local installed_table

function SyncL10n.install()
  local GetText = require("gettext")
  if installed_table == GetText.translation then return end
  installed_table = GetText.translation
  local lang = GetText.current_lang
  if not lang or lang == "C" or lang:match("^en") then return end
  local dir = pluginDir()

  local po = languageFiles(dir, lang, ".po")
  local count = 0
  if po then
    local content = readFile(po)
    for msgid, msgstr in pairs(content and SyncL10n.parsePo(content) or {}) do
      if GetText.translation[msgid] == nil then
        GetText.translation[msgid] = msgstr
        count = count + 1
      end
    end
  end

  local rules_path = languageFiles(dir, lang, ".lua")
  local ok, rules = false, nil
  if rules_path then ok, rules = pcall(dofile, rules_path) end
  if ok and type(rules) == "table" and rules.patterns then
    local translation = GetText.translation
    local mt = getmetatable(translation) or {}
    local previous = mt.__index
    mt.__index = function(t, msgid)
      local found
      if type(previous) == "function" then found = previous(t, msgid)
      elseif type(previous) == "table" then found = previous[msgid] end
      if found ~= nil or type(msgid) ~= "string" then return found end
      return SyncL10n.translateDynamic(msgid, rules)
    end
    setmetatable(translation, mt)
  end

  local logger = require("logger")
  logger.info("ShelfSync Plus: loaded", count, "translations for", lang)
end

return SyncL10n
