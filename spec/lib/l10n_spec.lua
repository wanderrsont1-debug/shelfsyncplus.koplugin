-- ShelfSync Plus: the plugin's own translations (l10n/), added to KOReader's.
require("spec.support.koreader_mocks")
local L10n = require("shelfsync/lib/common/l10n")

local function readFile(path)
  local f = assert(io.open(path, "rb"))
  local content = f:read("*a")
  f:close()
  return content
end

describe("ShelfSync Plus translations", function()
  local rules = dofile("l10n/pt_BR.lua")

  it("reads a .po file, skipping fuzzy and untranslated entries", function()
    local entries = L10n.parsePo(table.concat({
      'msgid ""', 'msgstr "Language: pt_BR\\n"', "",
      'msgid "Save"', 'msgstr "Salvar"', "",
      'msgid "Two\\n"', '"lines \\"quoted\\""', 'msgstr "Duas\\n"', '"linhas \\"entre aspas\\""', "",
      "#, fuzzy", 'msgid "Close"', 'msgstr "Fechar"', "",
      'msgid "Untranslated"', 'msgstr ""', "",
    }, "\n"))
    assert.are.same({ Save = "Salvar", ['Two\nlines "quoted"'] = 'Duas\nlinhas "entre aspas"' }, entries)
  end)

  it("has a valid pt_BR.po with the plugin's texts", function()
    local entries = L10n.parsePo(readFile("l10n/pt_BR.po"))
    assert.are.equal("Status da sincronização", entries["Sync status"])
    assert.are.equal("Serviços", entries["Providers"])
    local count = 0
    for _ in pairs(entries) do count = count + 1 end
    assert.is_true(count > 250)
  end)

  it("translates texts built from provider names", function()
    local cases = {
      ["Progress updated on StoryGraph"] = "Progresso atualizado em StoryGraph",
      ["Trying to sync progress to StoryGraph, Hardcover..."] = "Tentando sincronizar o progresso com StoryGraph, Hardcover...",
      ["Unable to update reading progress on Hardcover; Goodreads"] = "Não foi possível atualizar o progresso de leitura em Hardcover; Goodreads",
      ["Hardcover: Link book"] = "Hardcover: vincular livro",
      ["StoryGraph status saved"] = "Status salvo no StoryGraph",
      ['This book is marked "Read" on StoryGraph, so reading progress isn\'t syncing.\n\nMark it as Currently Reading?'] =
        'Este livro está marcado como "Lido" no StoryGraph, então o progresso de leitura não está sincronizando.\n\nMarcar como Lendo?',
      ["Your selection (40%) is behind your current Hardcover progress (55%). Are you sure you want to save?"] =
        "Sua seleção (40%) está atrás do seu progresso atual no Hardcover (55%). Salvar mesmo assim?",
      ["Progress: 45%"] = "Progresso: 45%",
      ["★ Currently Reading"] = "★ Lendo",
      ["Linked to: Read"] = "Vinculado a: Read",
    }
    for msgid, expected in pairs(cases) do
      assert.are.equal(expected, L10n.translateDynamic(msgid, rules))
    end
  end)

  it("leaves texts alone when the name isn't a provider's", function()
    assert.is_nil(L10n.translateDynamic("Progress updated on my notes", rules))
    assert.is_nil(L10n.translateDynamic("Wi-Fi is disabled", rules))
    assert.is_nil(L10n.translateDynamic("Some unrelated text", rules))
  end)

  it("adds its translations to KOReader's without replacing any", function()
    local real = package.loaded["gettext"]
    local GetText = { current_lang = "pt_BR", translation = { Save = "Gravar" } }
    package.loaded["gettext"] = GetText
    package.loaded["shelfsync/lib/common/l10n"] = nil
    local ok, err = pcall(function()
      require("shelfsync/lib/common/l10n").install()
      assert.are.equal("Gravar", GetText.translation["Save"])
      assert.are.equal("Status da sincronização", GetText.translation["Sync status"])
      assert.are.equal("Progresso atualizado em Hardcover", GetText.translation["Progress updated on Hardcover"])
      assert.is_nil(GetText.translation["Not a plugin text"])
    end)
    package.loaded["gettext"] = real
    package.loaded["shelfsync/lib/common/l10n"] = nil
    if not ok then error(err, 0) end
  end)
end)
