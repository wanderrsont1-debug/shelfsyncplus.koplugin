-- Portuguese (Brazil): texts the plugin builds before translating them, e.g.
-- _("Progress updated on " .. label), which l10n/pt_BR.po can't hold. See
-- shelfsync/lib/common/l10n.lua.
--
-- Each pattern is { lua_pattern, translation }. %1, %2... in the translation
-- are the pattern's captures. `labels` lists the captures that must be
-- provider names (or a list of them), so a pattern can't match KOReader's own
-- texts. `words = true` also translates captures that are status names.
return {
  labels = {
    StoryGraph = true, Hardcover = true, Goodreads = true,
    Fable = true, Pagebound = true, LibraryThing = true,
  },
  words = {
    ["Want To Read"] = "Quero ler",
    ["Currently Reading"] = "Lendo",
    ["Currently reading"] = "Lendo",
    ["Read"] = "Lido",
    ["Paused"] = "Pausado",
    ["Did Not Finish"] = "Abandonado",
    ["Interested"] = "Interessado",
    ["Finished"] = "Concluído",
    ["To read"] = "Para ler",
  },
  patterns = {
    { "^Trying to sync progress to (.+)%.%.%.$", "Tentando sincronizar o progresso com %1...", labels = { 1 } },
    { "^Progress updated on (.+)$", "Progresso atualizado em %1", labels = { 1 } },
    { "^Unable to update reading progress on (.-): (.*)$", "Não foi possível atualizar o progresso de leitura no %1: %2", labels = { 1 } },
    { "^Unable to update reading progress on (.+)$", "Não foi possível atualizar o progresso de leitura em %1", labels = { 1 } },
    { "^Couldn't search (.-): (.*)$", "Não foi possível pesquisar no %1: %2", labels = { 1 } },
    { "^Linked to: (.*)$", "Vinculado a: %1" },

    -- Gesture actions (main.lua) and the highlight menu
    { "^(.-): Link book$", "%1: vincular livro", labels = { 1 } },
    { "^(.-): Track progress$", "%1: acompanhar progresso", labels = { 1 } },
    { "^(.-): Stop tracking progress$", "%1: parar de acompanhar o progresso", labels = { 1 } },
    { "^(.-): Update progress$", "%1: atualizar progresso", labels = { 1 } },
    { "^(.-): Add note$", "%1: adicionar nota", labels = { 1 } },

    { "^Fetching position from (.+)%.%.%.$", "Buscando a posição no %1...", labels = { 1 } },
    { "^Could not fetch position from (.+)%.$", "Não foi possível buscar a posição no %1.", labels = { 1 } },
    { "^(.+) shows no progress recorded yet%.$", "O %1 ainda não tem progresso registrado.", labels = { 1 } },
    { "^Could not fetch book information from (.+)$", "Não foi possível buscar as informações do livro no %1", labels = { 1 } },
    { "^Failed to fetch book information from (.+)$", "Falha ao buscar as informações do livro no %1", labels = { 1 } },
    { "^(.+) syncing re%-enabled$", "Sincronização com o %1 reativada", labels = { 1 } },

    -- "Not syncing, mark as Currently Reading?" (SyncEngine)
    { '^This book is marked "(.-)" on (.-), so reading progress isn\'t syncing%.\n\nMark it as Currently Reading%?$',
      'Este livro está marcado como "%1" no %2, então o progresso de leitura não está sincronizando.\n\nMarcar como Lendo?',
      labels = { 2 }, words = true },
    { '^This book is on the "(.-)" shelf on (.-), which ShelfSync doesn\'t track, so reading progress isn\'t syncing%.\n\nMark it as Currently Reading%?$',
      'Este livro está na estante "%1" do %2, que o ShelfSync não acompanha, então o progresso de leitura não está sincronizando.\n\nMarcar como Lendo?',
      labels = { 2 } },
    { '^This book has no status on (.-) %(it may have been removed from your shelves%), so reading progress isn\'t syncing%.\n\nMark it as Currently Reading%?$',
      'Este livro não tem status no %1 (talvez tenha sido removido das suas estantes), então o progresso de leitura não está sincronizando.\n\nMarcar como Lendo?',
      labels = { 1 } },

    { "^Failed to update status on (.+)$", "Falha ao atualizar o status no %1", labels = { 1 } },
    { "^Failed to update (.+)$", "Falha ao atualizar o %1", labels = { 1 } },
    { "^Saving progress to (.+)%.%.%.$", "Salvando o progresso no %1...", labels = { 1 } },
    { "^(.+) is disabled$", "%1 está desativado", labels = { 1 } },
    { "^(.+) doesn't keep reading progress$", "O %1 não guarda o progresso de leitura", labels = { 1 } },
    { "^Book is not currently marked as reading on (.+)$", "O livro não está marcado como Lendo no %1", labels = { 1 } },
    { "^No active reading session found on (.+)$", "Nenhuma sessão de leitura ativa encontrada no %1", labels = { 1 } },
    { "^(.+) status saved$", "Status salvo no %1", labels = { 1 } },

    -- Journal / progress dialog
    { "^Your selection %((.-)%%%) is behind your current (.-) progress %((.-)%%%)%. Are you sure you want to save%?$",
      "Sua seleção (%1%) está atrás do seu progresso atual no %2 (%3%). Salvar mesmo assim?", labels = { 2 } },
    { "^Progress: (.-)%%$", "Progresso: %1%" },
    { "^Page: (.-) / (.-)$", "Página: %1 / %2" },

    -- Status menu items: an icon, then the status name
    { "^(%S+) Want To Read$", "%1 Quero ler" },
    { "^(%S+) Currently Reading$", "%1 Lendo" },
    { "^(%S+) Currently reading$", "%1 Lendo" },
    { "^(%S+) Read$", "%1 Lido" },
    { "^(%S+) Paused$", "%1 Pausado" },
    { "^(%S+) Did Not Finish$", "%1 Abandonado" },
    { "^(%S+) Interested$", "%1 Interessado" },
    { "^(%S+) Finished$", "%1 Concluído" },
    { "^(%S+) To read$", "%1 Para ler" },
    { "^(%S+) Remove$", "%1 Remover" },

    -- Accounts
    { "^Logged in as: (.*)$", "Conectado como: %1" },
    { "^Saved account: (.*)$", "Conta salva: %1" },
    { "^Fable login failed: (.*)$", "O login no Fable falhou: %1" },
    { "^Pagebound login failed: (.*)$", "O login no Pagebound falhou: %1" },
    { "^StoryGraph login failed: (.*)$", "O login no StoryGraph falhou: %1" },
    { "^Hardcover sign%-in failed: (.*)$", "O login no Hardcover falhou: %1" },

    -- Edition and rating items (Hardcover, StoryGraph)
    { "^Change edition: physical book$", "Trocar edição: livro físico" },
    { "^Change edition: (.+)$", "Trocar edição: %1" },
    { "^Update rating: (.+)$", "Atualizar nota: %1" },
  },
}
