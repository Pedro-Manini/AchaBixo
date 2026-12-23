-- =============================================================================
--  AchaBixoLogger_v2  (script by Cadela do Sio)
--  Baseado no FiendFinder: faz a rota de barco a partir de Ankrahmun e lanca
--  exiva moe res nas 14 paradas. Cada resposta vira uma linha no formato do
--  site AchaBixo, com a posicao de onde a magia foi lancada, data e hora:
--
--    33194,32853,6 2026-12-11 14:30:05 The monster is very far to the north. ... | Ankrahmun
--
--  Arquivos (v1.11): cada personagem grava os SEUS arquivos na pasta Scripts,
--  AchaBixo-<Personagem>-log.txt / -pos.txt / -abates.txt / -combate.txt, para dar
--  certo com varios clientes ao mesmo tempo (uma ponte so le todos).
--  Arquivo de exivas: AchaBixo-<Personagem>-log.txt. As linhas sao gravadas
--  na hora, uma por exiva, e o arquivo ACUMULA as rodadas (historico para o
--  site). Para apagar ao iniciar cada rodada, ligue APAGAR_LOG_AO_INICIAR.
--  Diferente do FiendFinder, NAO repete a linha de Roshamuul no fim do log.
--  Exivas soltos: qualquer exiva moe res lancado na mao, com o script ligado
--  e fora da rota, tambem vai para o log (linha termina em ' | solto').
--  Posicao: grava AchaBixoLogger_v2_pos.txt para a ponte mostrar voce no mapa.
--  Cacada: grava em AchaBixoLogger_v2_abates.txt os endemoniados que aparecem na
--  sua tela (avistado), os que voce ajudou a matar (abate, conta no ranking) e os
--  que morreram sem voce participar (morte, nao conta para ninguem).
--  Combate ao vivo: com endemoniado na tela, grava AchaBixoLogger_v2_combate.txt
--  (sua vida e a dele, posicao e direcao) para quem assiste no site; se voce morrer
--  no encontro, grava uma linha "rip" no arquivo de abates (historico de mortes).
--  Spawns (v173): anota onde cada tipo de monstro aparece na tela (em blocos de 4x4 sqm)
--  e grava uma linha "spawn" por minuto no arquivo de abates. O site monta o mapa de spawns.
--  v174: so criatura do tipo monstro entra no mapa de spawns (NPC vira "npc:<nome>" e o banco o apaga).
--  v176: Echo Raid (item 54133 no chao): linha "echo <unix> x,y,z vista|raiox|fim" no arquivo de abates.
--  O sonar (raio-X, outro andar) mostra uma mensagem no jogo com o bicho e o andar.
--  O botao da HUD agora se chama "Rodada de Exivas".
-- =============================================================================
-- versao deste script (o site avisa quem esta com o zip desatualizado)
local LOGGER_VERSAO = 176

local CFG = {
    EXIVAS_REAIS_ESPERADAS = 14,
    SPELL_WORDS      = 'exiva moe res',
    SPELL_CD_MS      = 2000,
    CD_MARGEM_MS     = 60,
    EXHAUST_RETRY_MS = 150,
    FIEND_TIMEOUT_MS = 2500,
    MAX_SEM_RESPOSTA = 2,
    GRACE_MS         = 700,
    RETRY_TRAVEL_MS  = 1200,
    HI_PAUSA_MS      = 350,
    ESPERA_NPC_MS    = 700,
    MAX_TENTATIVAS   = 4,
    NPC_RANGE        = 3,
    CHEGADA_RANGE    = 7,
    CHEGADA_SEM_NPC_MS = 3500,
    REPETIR_ACAO_MS  = 600,
    PASSO_TIMEOUT_MS = 6000,
    MOSTRAR_CIDADE   = true,   -- acrescenta ' | Cidade' no fim da linha (o site ignora)
    ARQUIVO          = 'log',      -- AchaBixo-<Personagem>-log.txt (exivas)
    APAGAR_LOG_AO_INICIAR = false,  -- false = acumula o historico entre rodadas
    GRAVAR_SOLTOS    = true,   -- grava tambem os exivas que voce lanca na mao (fora da rota)
    SOLTO_IGNORA_MS  = 4000,   -- ignora respostas que chegam ate 4s depois de um exiva da rota
    MANDAR_POSICAO   = true,   -- grava a posicao do personagem para a ponte (boneco no site)
    ARQUIVO_POS      = 'pos',      -- AchaBixo-<Personagem>-pos.txt
    CACAR            = true,   -- olha os endemoniados na tela: avistados, abates e mortes (ranking)
    ARQUIVO_ABATES   = 'abates',   -- AchaBixo-<Personagem>-abates.txt
    HP_MORTE         = 35,     -- sumiu da tela com ate 35% de vida (e nao na borda): morreu
    PARTICIPOU_MS    = 60000,  -- atacou ou apanhou do bicho no ultimo minuto: participou do abate
    AVISTADO_MS      = 30000,  -- repete o "avistado" a cada 30 s enquanto o bicho esta na tela
    MANDAR_COMBATE   = true,   -- combate ao vivo: sua vida e a dos endemoniados na tela vao para o site
    ARQUIVO_COMBATE  = 'combate',  -- AchaBixo-<Personagem>-combate.txt
    COMBATE_FORA_MS  = 30000,  -- endemoniado que saiu da tela continua no combate por 30 s (pode voltar)
    TODOS_ANDARES    = true,   -- procura endemoniados em todos os andares que o cliente enxerga (ate 2 acima/abaixo em cave)
    RECHECA_ICONE_MS = 2000,   -- criatura comum: olha o icone de novo so a cada 2 s (o icone chega junto com a criatura)
    VARREDURA        = true,   -- grava por onde voce passou: o site pinta a parte das areas que ja foi olhada
    SPAWNS           = true,   -- mapa de spawns: anota onde cada tipo de monstro aparece (o site usa para achar o bicho)
    SPAWN_GRAVA_MS   = 60000,  -- junta e grava uma vez por minuto
    VARRE_PASSO      = 4,      -- um ponto a cada 4 sqm andados (a tela tem 18 x 14)
    VARRE_GRAVA_MS   = 15000,  -- junta os pontos e grava uma linha a cada 15 s
    DEBUG_CACADA     = false,  -- true: grava TODAS as mensagens do servidor (com milissegundos) e quando cada
                               -- endemoniado some/morre, em AchaBixoLogger_v2_cacada_debug.txt (calibracao)
    MOSTRAR_TREINO   = true,   -- avisa o site quando voce esta treinando (training/exercise weapon no dummy)
    DEBUG_TREINO     = false,  -- calibracao: grava mensagens e efeitos (so em area protegida) em AchaBixoLogger_v2_treino_debug.txt
    DEBUG            = false,
    MSG_SONAR        = true,   -- v176: mensagem na tela do jogo quando o sonar (raio-X) acha algo em outro andar
    ECHO             = true,   -- v176: procura Echo Raid (item no chao) na tela e nos andares que o cliente enxerga
    ECHO_IDS         = {54133},-- ids do item da echo
    ECHO_MS          = 1500,   -- seu andar a cada 1,5 s; os outros andares, um por vez
    ECHO_REPETE_MS   = 60000,  -- enquanto a echo continua la, avisa o site de novo a cada 1 min
    HUD_X = 65, HUD_Y = 650,
}

local NPCS = {
    ['Captain Bluebear']={cidade='Thais',destinos={"Ab'Dendriel",'Carlin','Edron','Liberty Bay','Oramond','Port Hope','Roshamuul','Venore','Yalahar','Svargrond','Krailos'}},
    ['Captain Fearless']={cidade='Venore',destinos={'Thais','Carlin',"Ab'Dendriel",'Port Hope','Edron','Darashia','Liberty Bay','Svargrond','Yalahar','Gray Island','Krailos','Ankrahmun','Issavi'}},
    ['Captain Greyhound']={cidade='Carlin',destinos={'Thais',"Ab'Dendriel",'Venore','Svargrond','Yalahar','Edron'}},
    ['Captain Seagull']={cidade="Ab'Dendriel",destinos={'Thais','Carlin','Venore','Yalahar','Edron','Gray Island'}},
    ['Captain Seahorse']={cidade='Edron',destinos={'Thais','Carlin',"Ab'Dendriel",'Venore','Port Hope','Ankrahmun','Liberty Bay','Cormaya','Gray Island','Oramond','Krailos'}},
    ['Captain Sinbeard']={cidade='Ankrahmun',destinos={'Darashia','Venore','Liberty Bay','Port Hope','Yalahar','Edron'}},
    ['Petros']={cidade='Darashia',destinos={'Venore','Port Hope','Liberty Bay','Ankrahmun','Yalahar','Krailos','Gray Island','Issavi'}},
    ['Charles']={cidade='Port Hope',destinos={'Thais','Darashia','Venore','Liberty Bay','Ankrahmun','Yalahar','Oramond','Edron'}},
    ['Jack Fate']={cidade='Liberty Bay',destinos={'Edron','Thais','Venore','Darashia','Ankrahmun','Yalahar','Port Hope'}},
    ['Captain Breezelda']={cidade='Svargrond',destinos={'Carlin','Venore','Thais'}},
    ['Captain Harava']={cidade='Issavi',destinos={'Darashia','Krailos','Oramond','Venore'}},
    ['Captain Pelagia']={cidade='Krailos',destinos={'Venore','Edron','Darashia','Oramond','Issavi'}},
    ['Captain Chelop']={cidade='Roshamuul',destinos={'Thais'}},
    ['Pemaret']={cidade='Cormaya',destinos={'Edron'}},
    ['Scrutinon']={cidade='Gray Island',destinos={"Ab'Dendriel",'Darashia','Edron','Venore'}},
    ['Captain Gulliver']={cidade='Oramond',destinos={'Thais','Edron','Venore','Port Hope'}},
    ['Karith']={cidade='Yalahar',destinos={'Thais','Carlin',"Ab'Dendriel",'Ankrahmun','Darashia','Venore','Port Hope','Liberty Bay'}}
}

local ARRIVAL = {
    ['Thais']='Captain Bluebear', ['Venore']='Captain Fearless',
    ['Carlin']='Captain Greyhound', ["Ab'Dendriel"]='Captain Seagull',
    ['Edron']='Captain Seahorse', ['Ankrahmun']='Captain Sinbeard',
    ['Darashia']='Petros', ['Port Hope']='Charles',
    ['Liberty Bay']='Jack Fate', ['Svargrond']='Captain Breezelda',
    ['Issavi']='Captain Harava', ['Krailos']='Captain Pelagia',
    ['Roshamuul']='Captain Chelop', ['Cormaya']='Pemaret',
    ['Gray Island']='Scrutinon', ['Oramond']='Captain Gulliver',
    ['Yalahar']='Karith'
}

local FORBIDDEN_ROUTES = {
    ['Venore']={['Darashia']=true},
    ['Liberty Bay']={['Thais']=true}
}

local ROTA = {}
local PORT_LIST = {}
for cidade, npc in pairs(ARRIVAL) do
    PORT_LIST[#PORT_LIST+1] = {cidade=cidade,npc=npc}
end
table.sort(PORT_LIST,function(a,b) return a.cidade < b.cidade end)

local ESPERA = {espera=true}

local FALAS_ESPECIAIS = {
    ['Gray Island>Ab\'Dendriel'] = {'hi','travel',"ab'dendriel"},
    ['Gray Island>Darashia'] = {'hi','travel','darashia'},
    ['Gray Island>Edron'] = {'hi','travel','edron'},
    ['Gray Island>Venore'] = {'hi','travel','venore'},
}

local CAMINHOS = {
    Yalahar = {
        {tipo='porta',  pos={x=32817, y=31275, z=6}, aberta=4911, fechada=4912, lado={x=32817, y=31274, z=6}},
        {tipo='andar',  pos={x=32816, y=31276, z=6}},
        {tipo='escada', pos={x=32815, y=31277, z=6}, id=1968, andar=5},
        {tipo='andar',  pos={x=32816, y=31278, z=5}},
    },
}

local BLUE, GREEN, RED, YELLOW = {40,190,255}, {35,255,70}, {255,60,60}, {255,220,60}
local NPC_TALK = Enums.TalkTypes.TALKTYPE_PRIVATE_PN
local SAY      = Enums.TalkTypes.TALKTYPE_SAY

local function now() return os.clock() * 1000 end

local function playerPos()
    local id = Player.getId(); if not id or id == 0 then return nil end
    local c = Creature.new(id); return c and c:getPosition()
end
local function copy(p) return p and {x=p.x, y=p.y, z=p.z} end
local function dist(a, b)
    if not a or not b or a.z ~= b.z then return math.huge end
    return math.max(math.abs(a.x-b.x), math.abs(a.y-b.y))
end
local function deslocado(a, b)
    if not a or not b then return false end
    return a.z ~= b.z or dist(a, b) >= 3
end

local function npcPerto(nome, limite)
    local p = playerPos(); if not p then return false end
    local alvo = nome:lower()
    for _, id in ipairs(Map.getCreatureIds(true, false) or {}) do
        local c = Creature.new(id)
        if c and (c:getName() or ''):lower() == alvo and dist(p, c:getPosition()) <= limite then
            return true
        end
    end
    return false
end

local function tileTem(pos, id)
    for _, thing in ipairs(Map.getThings(pos.x, pos.y, pos.z) or {}) do
        if tonumber(thing.id) == id then return true end
    end
    return false
end

local function mesmaPos(a, b)
    return a and b and a.x == b.x and a.y == b.y and a.z == b.z
end

local function notify(msg)
    print(msg)
    if Client and Client.showMessage then pcall(Client.showMessage, msg) end
end

local function falasPara(origem, destino)
    return FALAS_ESPECIAIS[origem.cidade..'>'..destino.cidade]
        or {'hi', destino.cidade:lower(), 'yes'}
end

local function construirGrafo()
    local grafo = {}
    for cidade in pairs(ARRIVAL) do grafo[cidade] = {} end
    for npc, dados in pairs(NPCS) do
        local origem = dados.cidade
        if grafo[origem] then
            for _, destino in ipairs(dados.destinos) do
                local bloqueada = (FORBIDDEN_ROUTES[origem] or {})[destino]
                if grafo[destino] and not bloqueada and destino ~= 'Goroma' then
                    grafo[origem][#grafo[origem]+1] = {cidade=destino,npc=ARRIVAL[destino],origemNpc=npc}
                end
            end
            table.sort(grafo[origem],function(a,b) return a.cidade < b.cidade end)
        end
    end
    return grafo
end
local GRAFO = construirGrafo()

local function caminhoAte(origem, destino)
    if origem == destino then return {} end
    local fila = {{cidade=origem,caminho={}}}
    local vistos = {[origem]=true}
    local indice = 1
    while indice <= #fila do
        local no = fila[indice]; indice = indice + 1
        for _, aresta in ipairs(GRAFO[no.cidade] or {}) do
            if not vistos[aresta.cidade] then
                local caminho = {}
                for i, passo in ipairs(no.caminho) do caminho[i] = passo end
                caminho[#caminho+1] = aresta
                if aresta.cidade == destino then return caminho end
                vistos[aresta.cidade] = true
                fila[#fila+1] = {cidade=aresta.cidade,caminho=caminho}
            end
        end
    end
    return nil
end

local PARADAS_FIEND = {
    {cidade='Ankrahmun', exiva=true},
    {cidade='Darashia', exiva=true},
    {cidade='Port Hope', exiva=true},
    {cidade='Liberty Bay', exiva=true},
    {cidade='Thais', exiva=true},
    {cidade='Roshamuul', exiva=true},
    {cidade='Thais', exiva=false},
    {cidade='Svargrond', exiva=true},
    {cidade='Carlin', exiva=true},
    {cidade='Yalahar', exiva=true},
    {cidade="Ab'Dendriel", exiva=true},
    {cidade='Edron', exiva=true},
    {cidade='Oramond', exiva=true},
    {cidade='Venore', exiva=true},
    {cidade='Issavi', exiva=true},
    {cidade='Venore', exiva=false},
}

local function montarRota(inicio, somenteAteAnk)
    if not ARRIVAL[inicio] then return nil end
    local rota = {{cidade=inicio,npc=ARRIVAL[inicio],exiva=false}}
    local atual = inicio

    local function adicionarTrecho(destino, exivaNoDestino)
        local caminho = caminhoAte(atual, destino)
        if not caminho then return false end
        for i, passo in ipairs(caminho) do
            local ultima = (i == #caminho)
            rota[#rota+1] = {
                cidade=passo.cidade,
                npc=ARRIVAL[passo.cidade],
                exiva=(ultima and exivaNoDestino or false),

                chegadaPos=(passo.cidade == 'Yalahar' and {x=32816,y=31272,z=6} or nil),
                caminho=(passo.cidade == 'Yalahar' and 'Yalahar' or nil)
            }
            atual = passo.cidade
        end
        return true
    end

    if somenteAteAnk then
        if atual ~= 'Ankrahmun' and not adicionarTrecho('Ankrahmun', false) then
            return nil, 'nao existe rota de barco de '..atual..' ate Ankrahmun'
        end
        for _, parada in ipairs(rota) do parada.exiva = false end
        return rota
    end

    if atual == 'Ankrahmun' then
        rota[1].exiva = true
    else
        return nil, 'o roteiro oficial precisa comecar em Ankrahmun'
    end

    for i=2,#PARADAS_FIEND do
        local parada = PARADAS_FIEND[i]
        if not adicionarTrecho(parada.cidade, parada.exiva) then
            return nil, 'nao existe rota de barco de '..atual..' ate '..parada.cidade
        end
    end

    if #rota > 0 then
        rota[#rota].exiva = false
        rota[#rota].finalTransit = true
    end

    local exivasPlanejadas = 0
    for _, parada in ipairs(rota) do
        if parada.exiva == true then exivasPlanejadas = exivasPlanejadas + 1 end
    end
    if exivasPlanejadas ~= CFG.EXIVAS_REAIS_ESPERADAS then
        return nil, 'roteiro inconsistente: esperava 14 Exivas, encontrei '..exivasPlanejadas
    end

    return rota
end

local function detectarPorto()
    local p = playerPos()
    if not p then return nil end
    for _, porto in ipairs(PORT_LIST) do
        if npcPerto(porto.npc, CFG.NPC_RANGE) then

            if porto.cidade ~= 'Liberty Bay' or dist(p,{x=32286,y=32892,z=6}) <= 12 then
                return porto
            end
        end
    end
    return nil
end

local spellId
do
    local ok, id = pcall(Spells.getIdByWords, CFG.SPELL_WORDS)
    if ok and type(id) == 'number' and id > 0 then spellId = id end
end
local function cooldownRestanteServidor()
    if not spellId then return 0 end
    local ok, left = pcall(Spells.getLeftCooldownTime, spellId)
    if ok and type(left) == 'number' and left > 0 then return left end
    return 0
end

local scriptsDir = Engine.getScriptsDirectoryUtf8 and Engine.getScriptsDirectoryUtf8() or Engine.getScriptsDirectory()
local arquivoResultado
if type(scriptsDir) == 'string' and scriptsDir ~= '' then
    local sep = scriptsDir:find('\\', 1, true) and '\\' or '/'
    if scriptsDir:sub(-1) ~= '\\' and scriptsDir:sub(-1) ~= '/' then scriptsDir = scriptsDir..sep end
    arquivoResultado = CFG.ARQUIVO
end

-- Cada personagem grava os seus proprios arquivos: com varios clientes abertos, cada
-- ZeroBot escreve no seu e a ponte sabe de quem e cada linha. O nome e relido a cada
-- 3 s (trocou de personagem no mesmo cliente: passa a gravar nos arquivos do novo).
local nomeChar, nomeCharEm = nil, -1e9
local function personagemAtual()
    local t = now()
    if nomeChar and t - nomeCharEm < 3000 then return nomeChar end
    nomeCharEm = t
    local ok, nome = pcall(function() local c = Creature.new(Player.getId()); return c and c:getName() end)
    if ok and type(nome) == 'string' and nome ~= '' then nomeChar = nome end
    return nomeChar
end
local TIPOS_ARQ = { log = true, pos = true, abates = true, combate = true }
local function caminhoDe(arq)
    if not TIPOS_ARQ[arq] then return arq end          -- caminho completo (arquivos de debug)
    local n = personagemAtual()
    if not n or type(scriptsDir) ~= 'string' or scriptsDir == '' then return nil end
    return scriptsDir..'AchaBixo-'..(n:gsub('[^%w]', '_'))..'-'..arq..'.txt'
end
local function nomeArqLog() local n = personagemAtual(); return 'AchaBixo-'..(n and (n:gsub('[^%w]', '_')) or '<personagem>')..'-log.txt' end

local rodada = 0
local resultados = {}
local rodadaCompleta = false

-- formato do site: "x,y,z AAAA-MM-DD HH:MM:SS mensagem"
local function formatarLinha(r)
    local p = r.pos or {x=0, y=0, z=0}
    local linha = string.format('%d,%d,%d %s %s', p.x, p.y, p.z, r.hora, r.texto)
    if CFG.MOSTRAR_CIDADE then linha = linha..' | '..r.cidade end
    return linha
end

local function textoResultado()
    local linhas = {}
    for _, r in ipairs(resultados) do
        if r.rodada == rodada and not r.semResposta then
            linhas[#linhas+1] = formatarLinha(r)
        end
    end
    return table.concat(linhas, '\n')
end

local function totalLinhas()
    local n = 0
    for _, r in ipairs(resultados) do
        if r.rodada == rodada and not r.semResposta then n = n + 1 end
    end
    return n
end

local function gravar(caminho, txt, modo)
    caminho = caminho and caminhoDe(caminho)
    if not caminho or not io or not io.open then return false end
    local ok, f = pcall(io.open, caminho, modo or 'w')
    if not ok or not f then return false end
    local w = pcall(function() f:write(txt) end)
    pcall(function() f:close() end)
    return w
end

local function limparRoundAnterior()
    resultados = {}
    rodadaCompleta = false
    if CFG.APAGAR_LOG_AO_INICIAR and arquivoResultado then gravar(arquivoResultado, '', 'w') end
end

local function entregarResultado()
    local txt = textoResultado()
    if txt == '' then notify('AchaBixoLogger: nenhuma mensagem capturada.'); return end
    local _, quebras = txt:gsub('\n', '')
    local n = quebras + 1
    print('===== AchaBixoLogger: rodada =====')
    print(txt)
    print('==================================')
    -- as linhas ja foram gravadas uma a uma em registrar(); aqui so avisa
    notify('AchaBixoLogger: '..n..' exivas desta rodada em '..nomeArqLog()..(rodadaCompleta and '' or ' (rodada incompleta)'))
end

local st = {fase='idle', i=0}
local ultimoCast = -1e9
local refreshHud

local function terminar(msg)
    st.fase = 'idle'
    if msg then notify(msg) end
    if refreshHud then refreshHud() end
end

local function abortar(motivo)
    terminar('AchaBixoLogger: parado - '..motivo)
    if #resultados > 0 then entregarResultado() end
end

local function processarFila()
    local fila = st.fila
    while fila and #fila > 0 do
        local item = fila[1]
        if type(item) == 'table' and item.espera then
            if not st.esperaAte then
                st.esperaAte = now() + (item.max or CFG.ESPERA_NPC_MS)
            end
            local respondeu = st.npcMsgs >= st.enviadas
            if not respondeu and now() < st.esperaAte then return end
            if CFG.DEBUG and not respondeu then
                print('AchaBixo debug: NPC nao respondeu a tempo, mandando a proxima fala assim mesmo')
            end
            st.esperaAte = nil
            table.remove(fila, 1)
        else
            Game.talk(item, NPC_TALK)
            st.enviadas = st.enviadas + 1
            table.remove(fila, 1)
        end
    end
end

local function enviar(falas, primeiroEspera)
    st.fila, st.esperaAte = {}, nil
    st.npcMsgs, st.enviadas = 0, 0
    for k, f in ipairs(falas) do
        st.fila[#st.fila+1] = f
        if k == 1 and primeiroEspera then st.fila[#st.fila+1] = {espera=true, max=CFG.HI_PAUSA_MS} end
    end
    processarFila()
end

local function viajar()
    local origem, destino = ROTA[st.i], ROTA[st.i+1]
    st.falas      = falasPara(origem, destino)
    st.startPos   = copy(playerPos())
    st.tentativas = 1
    st.ultimoEnvio = now()
    st.deslocadoEm = nil
    st.fase = 'waitArrive'
    enviar(st.falas)
    if refreshHud then refreshHud() end
end

local function registrar(texto, semResposta)
    local capturadas = 0
    for _, r in ipairs(resultados) do
        if r.rodada == rodada and not r.semResposta then capturadas = capturadas + 1 end
    end
    if capturadas >= CFG.EXIVAS_REAIS_ESPERADAS then
        print('AchaBixoLogger: resposta extra ignorada em '..tostring(ROTA[st.i] and ROTA[st.i].cidade or '?')..' (ja existem 14 respostas validas).')
        return false
    end
    local r = {rodada=rodada, cidade=ROTA[st.i].cidade, hora=os.date('%Y-%m-%d %H:%M:%S'),
               texto=texto, semResposta=semResposta, pos=st.castPos or copy(playerPos())}
    resultados[#resultados+1] = r
    if not semResposta then
        if not gravar(arquivoResultado, formatarLinha(r)..'\n', 'a') then
            notify('AchaBixoLogger: nao consegui gravar '..nomeArqLog())
        end
    end
    print(string.format('AchaBixoLogger [%02d/%02d] %s: %s', capturadas+1, CFG.EXIVAS_REAIS_ESPERADAS, ROTA[st.i].cidade, texto))
    return true
end

local function exivasEsperados()
    return CFG.EXIVAS_REAIS_ESPERADAS
end

local function posMagia()
    if st.i >= #ROTA then
        local seg = (now() - st.inicio) / 1000

        if totalLinhas() ~= exivasEsperados() then
            terminar(string.format('AchaBixo: rota concluida em %.1fs', seg))
            notify('AchaBixoLogger: rodada incompleta ('..totalLinhas()..' de '..exivasEsperados()..' exivas). As que sairam ja estao no log.')
            entregarResultado()
            return
        end
        rodadaCompleta = true
        terminar(string.format('AchaBixo: rota concluida em %.1fs', seg))
        entregarResultado()
        return
    end
    viajar()
end

local function conjurar()
    print(string.format('AchaBixoLogger: conjurando Exiva %02d/%02d em %s',
        totalLinhas() + 1, CFG.EXIVAS_REAIS_ESPERADAS, ROTA[st.i].cidade))
    st.castPos = copy(playerPos())   -- posicao exata de onde a magia saiu
    Game.talk(CFG.SPELL_WORDS, SAY)
    ultimoCast = now()
    st.castEm = ultimoCast
    st.fase = 'waitFiend'
end

local function chegou()
    st.i = st.i + 1
    st.semResposta, st.repetiuExiva = 0, false

    local paradaAlcancada = ROTA[st.i]
    if st.preparandoAnk and paradaAlcancada and paradaAlcancada.cidade == 'Ankrahmun' then
        print('AchaBixoLogger: porto de Ankrahmun alcancado; descartando rota de posicionamento ('..tostring(st.i)..' etapas).')
        local rotaOficial, erro = montarRota('Ankrahmun', false)
        if not rotaOficial then
            abortar('nao consegui carregar o roteiro oficial em Ankrahmun: '..tostring(erro))
            return
        end

        if not rotaOficial[1]
            or rotaOficial[1].cidade ~= 'Ankrahmun'
            or rotaOficial[1].exiva ~= true then
            abortar('roteiro oficial invalido: primeira parada nao e Ankrahmun com Exiva')
            return
        end

        ROTA = rotaOficial
        st.i = 1
        st.preparandoAnk = false
        st.semResposta, st.repetiuExiva = 0, false
        st.fase = 'cast'

        print('AchaBixoLogger: ROTEIRO OFICIAL carregado:')
        for idx, parada in ipairs(ROTA) do
            print(string.format('AchaBixoLogger oficial [%02d] %s | %s',
                idx, parada.cidade, parada.exiva and 'EXIVA' or 'TRANSITO (sem Exiva)'))
        end
        print('AchaBixoLogger: proxima acao = EXIVA 01/14 em Ankrahmun.')
        if refreshHud then refreshHud() end
        return
    end

    local parada = ROTA[st.i]
    print(string.format('AchaBixoLogger: parada %02d/%02d - %s | %s',
        st.i, #ROTA, parada.cidade, parada.exiva and 'EXIVA' or 'TRANSITO (sem Exiva)'))
    local nome = parada.caminho
    if nome and CAMINHOS[nome] then
        st.caminho, st.passo = CAMINHOS[nome], 0
        st.fase = 'caminho'
        st.proximoPasso = true
    else
        st.fase = 'cast'
    end
    if refreshHud then refreshHud() end
end

local function etapaCaminho(e, p, t)
    local function repetir(acao)

        if not st.ultimaAcao or (t - st.ultimaAcao >= CFG.REPETIR_ACAO_MS and t - st.ultimoMov >= CFG.REPETIR_ACAO_MS) then
            acao(); st.ultimaAcao = t
        end
    end

    if e.tipo == 'andar' then
        if mesmaPos(p, e.pos) then return true end
        repetir(function() Map.goTo(e.pos.x, e.pos.y, e.pos.z) end)

    elseif e.tipo == 'porta' then
        if tileTem(e.pos, e.aberta) or not tileTem(e.pos, e.fechada) then return true end
        if dist(p, e.pos) <= 1 then
            repetir(function() Game.useItemFromGround(e.pos.x, e.pos.y, e.pos.z) end)
        else
            repetir(function() Map.goTo(e.lado.x, e.lado.y, e.lado.z) end)
        end

    elseif e.tipo == 'escada' then
        if p.z == e.andar then return true end
        repetir(function() Game.useItemFromGround(e.pos.x, e.pos.y, e.pos.z) end)
    end
    return false
end

local function tick()
    if st.fase == 'idle' then return end
    local t = now()

    if st.fase == 'caminho' then
        local p = playerPos(); if not p then return end
        if not mesmaPos(p, st.ultimaPos) then st.ultimaPos, st.ultimoMov = copy(p), t end
        if st.proximoPasso then
            st.passo = st.passo + 1
            st.proximoPasso, st.ultimaAcao, st.inicioPasso = false, nil, t
            st.ultimoMov = t
            if st.passo > #st.caminho then
                st.fase = 'cast'; st.caminho = nil
                if refreshHud then refreshHud() end
                return
            end
        end
        local e = st.caminho[st.passo]
        if etapaCaminho(e, p, t) then
            st.proximoPasso = true
            return tick()
        end
        if t - st.inicioPasso > CFG.PASSO_TIMEOUT_MS then
            abortar('travei no caminho de '..ROTA[st.i].cidade..' (etapa '..st.passo..': '..e.tipo..')')
        end

    elseif st.fase == 'cast' then

        if st.preparandoAnk then
            posMagia()
            return
        end

        if totalLinhas() >= CFG.EXIVAS_REAIS_ESPERADAS then

            print('AchaBixoLogger: limite de 14 respostas atingido; ignorando qualquer Exiva restante.')
            posMagia()
            return
        end
        if ROTA[st.i].exiva == false then
            posMagia()
            return
        end
        local pronto = math.max(ultimoCast + CFG.SPELL_CD_MS + CFG.CD_MARGEM_MS, st.proximoCast or 0)
        if t < pronto then return end
        if cooldownRestanteServidor() > 0 then return end
        conjurar()

    elseif st.fase == 'waitFiend' then
        if t - st.castEm > CFG.FIEND_TIMEOUT_MS then

            st.semResposta = st.semResposta + 1
            if st.semResposta > CFG.MAX_SEM_RESPOSTA then
                abortar('Find Fiend sem resposta em '..ROTA[st.i].cidade..' - round cancelado para nao dessincronizar o log')
                return
            end
            print('AchaBixoLogger: sem resposta em '..ROTA[st.i].cidade..', repetindo o exiva na mesma cidade')
            st.repetiuExiva = true
            st.fase = 'cast'
        end

    elseif st.fase == 'grace' then
        if t >= st.graceAte then posMagia() end

    elseif st.fase == 'waitArrive' then
        processarFila()

        local destino = ROTA[st.i+1]
        local p = playerPos()
        if deslocado(p, st.startPos) then
            st.deslocadoEm = st.deslocadoEm or t
            local naChegada = destino.chegadaPos and dist(p, destino.chegadaPos) <= 3

            local confirmou = destino.chegadaPos
                and (naChegada or npcPerto(destino.npc, CFG.CHEGADA_RANGE))
                or (not destino.chegadaPos and npcPerto(destino.npc, CFG.CHEGADA_RANGE))
            if confirmou then
                print('AchaBixoLogger: chegada confirmada em '..destino.cidade..' (NPC: '..destino.npc..')')
                chegou()
            end
            return
        end

        if t - st.ultimoEnvio >= CFG.RETRY_TRAVEL_MS then
            if st.tentativas >= CFG.MAX_TENTATIVAS then
                abortar('nao consegui viajar de '..ROTA[st.i].cidade..' para '..destino.cidade)
                return
            end
            st.tentativas = st.tentativas + 1
            st.ultimoEnvio = t
            enviar(st.falas, true)
            print('AchaBixoLogger: repetindo viagem para '..destino.cidade..' (tentativa '..st.tentativas..')')
        end
    end
end

local function iniciar()
    if st.fase ~= 'idle' then return end
    local porto = detectarPorto()
    if not porto then
        notify('AchaBixoLogger: aproxime-se do capitao de um porto para iniciar.')
        return
    end

    local jaEmAnk = (porto.cidade == 'Ankrahmun')
    local novaRota, erroRota
    if jaEmAnk then
        novaRota, erroRota = montarRota('Ankrahmun', false)
    else

        novaRota, erroRota = montarRota(porto.cidade, true)
    end

    if not novaRota or #novaRota < 1 then
        notify('AchaBixoLogger: '..(erroRota or ('nao consegui montar a rota de barcos a partir de '..porto.cidade..'.')))
        return
    end

    ROTA = novaRota
    rodada = rodada + 1
    limparRoundAnterior()
    st.i = 1
    st.inicio = now()
    st.proximoCast = 0
    st.semResposta, st.repetiuExiva = 0, false
    st.preparandoAnk = not jaEmAnk
    st.fase = jaEmAnk and 'cast' or 'idle'

    if jaEmAnk then
        print('AchaBixoLogger: ja esta em Ankrahmun. Primeira Exiva oficial: Ankrahmun.')
    else
        print('AchaBixoLogger: fase de posicionamento iniciada em '..porto.cidade..' -> Ankrahmun. Exivas BLOQUEADAS ate chegar.')
        print('AchaBixoLogger: ao chegar, o roteiro sera reiniciado em Ankrahmun e a primeira Exiva sera em Ankrahmun.')
    end

    for i, parada in ipairs(ROTA) do
        print(string.format('AchaBixoLogger posicionamento [%02d/%02d] %s | TRANSITO (sem Exiva)',
            i, #ROTA, parada.cidade))
    end
    refreshHud()

    if jaEmAnk then
        for i, parada in ipairs(ROTA) do
            print(string.format('AchaBixoLogger roteiro [%02d/%02d] %s%s', i, #ROTA, parada.cidade,
                parada.exiva and ' | EXIVA' or ' | TRANSITO (sem Exiva)'))
        end
        tick()
    else
        if #ROTA == 1 then

            local rotaOficial, erro = montarRota('Ankrahmun', false)
            if not rotaOficial then abortar(tostring(erro)); return end
            ROTA, st.i, st.preparandoAnk = rotaOficial, 1, false
            st.fase = 'cast'
            tick()
        else
            viajar()
            refreshHud()
        end
    end
end

-- Exiva solto: qualquer exiva moe res que voce lance na mao (fora da rota)
-- tambem vai para o log, com a posicao de onde voce esta. Cidade = 'solto'.
local function ehRespostaExiva(low)
    return low:find('^%s*the monster') or low:find('difficulty level', 1, true)
end

local function registrarSolto(txt)
    local p = copy(playerPos())
    if not p then return end
    local r = {cidade='solto', hora=os.date('%Y-%m-%d %H:%M:%S'), texto=txt, pos=p}
    if gravar(arquivoResultado, formatarLinha(r)..'\n', 'a') then
        print('AchaBixoLogger [solto] '..p.x..','..p.y..','..p.z..' '..txt)
    else
        notify('AchaBixoLogger: nao consegui gravar '..nomeArqLog())
    end
end

local cacadaTexto   -- definida mais abaixo (bloco da cacada)
local treinoTexto   -- definida mais abaixo (bloco do treino)
local function onTextMessage(data)
    if type(data) ~= 'table' or type(data.text) ~= 'string' then return end
    if cacadaTexto then pcall(cacadaTexto, data) end
    if treinoTexto then pcall(treinoTexto, data) end
    if st.fase ~= 'waitFiend' then
        -- fora da espera da rota: grava como exiva solto, a menos que seja uma
        -- resposta atrasada de um exiva que a propria rota acabou de lancar
        if CFG.GRAVAR_SOLTOS and ehRespostaExiva(data.text:lower())
           and now() - ultimoCast > CFG.SOLTO_IGNORA_MS then
            registrarSolto(data.text)
        end
        return
    end
    local txt = data.text
    local low = txt:lower()

    if low:find('exhausted', 1, true) then
        st.fase = 'cast'
        st.proximoCast = now() + CFG.EXHAUST_RETRY_MS
        ultimoCast = -1e9
        return
    end
    if low:find('enough mana', 1, true) then abortar('sem mana para exiva moe res'); return end
    if low:find('learn this spell', 1, true) then abortar('voce nao tem a magia Find Fiend'); return end

    if low:find('^%s*the monster') or low:find('difficulty level', 1, true) then
        registrar(txt)
        if st.repetiuExiva then

            st.fase, st.graceAte = 'grace', now() + CFG.GRACE_MS
        else
            posMagia()
        end
        return
    end

    if CFG.DEBUG then
        print('AchaBixo debug: msg tipo '..tostring(data.messageType)..' ignorada: '..txt)
    end
end

local function onTalk(authorName, _, _, _, _, _, text)
    if st.fase ~= 'waitArrive' or type(text) ~= 'string' or type(authorName) ~= 'string' then return end
    if authorName:lower() ~= ROTA[st.i].npc:lower() then return end
    st.npcMsgs = (st.npcMsgs or 0) + 1
    if CFG.DEBUG then print('AchaBixo debug: '..authorName..': '..text) end
    local low = text:lower()
    if low:find('enough', 1, true) and (low:find('gold', 1, true) or low:find('money', 1, true)) then
        abortar('sem gold para a viagem')
        return
    end
    processarFila()
end

-- =====================================================================
--  Cacada de endemoniados (para o ranking "Highscores" e para o site)
--  * Endemoniado: Creature:getIcons() tem um icone type=MODIFIER(1) e id=FIENDISH(5).
--  * Participou: o bicho foi seu alvo (Player.getTargetId), ou voce deu dano nele
--    ("A dragon loses 120 hitpoints due to your attack."), ou ele te deu dano
--    ("You lose 80 hitpoints due to an attack by a dragon."), no ultimo minuto.
--  * Morreu: sumiu da tela (getName() = nil) com pouca vida e longe da borda da tela,
--    ou chegou "Loot of a <nome>" logo depois de sumir (esse e quem levou o loot).
--  * Ver morrer sem participar vira "morte": nao conta no ranking de ninguem.
--  Linhas do arquivo:
--    avistado <unix> <criatura> x,y,z <monstro>
--    abate    <unix> <criatura> x,y,z <loot|ajudou> <monstro> [| <itens do loot>]
--    morte    <unix> <criatura> x,y,z <monstro>
--    aparencia <unix> <criatura> type,head,body,legs,feet,addons <monstro>
--      (outfit do bicho, 1 vez por nome; o site desenha o soul core com o bicho dentro)
-- =====================================================================
local FIEND_TIPO  = (Enums.CreatureIconType and (Enums.CreatureIconType.MODIFIER or Enums.CreatureIconType.CREATURE_ICON_TYPE_MODIFIER)) or 1
local FIEND_ICONE = (Enums.CreatureIcons and Enums.CreatureIcons.CREATURE_ICON_FIENDISH) or 5
local arquivoAbates = (type(scriptsDir) == 'string' and scriptsDir ~= '') and CFG.ARQUIVO_ABATES or nil
local arquivoDebugCacada = arquivoAbates and (scriptsDir..'AchaBixoLogger_v2_cacada_debug.txt') or nil
local fiends, lootsRecentes = {}, {}   -- lootsRecentes[nome] = lista das mensagens de loot dos ultimos segundos
local naoFiend, naoFiendLimpoEm = {}, 0 -- criaturas comuns ja olhadas: naoFiend[id] = quando
-- combate ao vivo (bloco mais abaixo): bichos do encontro e quem te bateu por ultimo
local cmb = {bichos = {}, ultAtacante = nil, ultAtacanteEm = -1e9, apanhouEm = -1e9, ultimoFiendEm = -1e9,
             vidaAnt = nil, rip = nil, ripEm = -1e9, ultTxt = nil, ultGravouEm = -1e9, ultPos = nil}
-- quantos slivers vieram no loot (endemoniado e influenciado costumam dropar; bicho normal nao)
local function contaSlivers(itens)
    local n = 0
    for q in itens:lower():gmatch('(%d+) slivers?') do n = n + tonumber(q) end
    if itens:lower():find('an? sliver') then n = n + 1 end
    return n
end
-- Po da forja (dust): ao matar endemoniado (muito) ou influenciado (pouco) o servidor manda uma
-- mensagem com a quantidade de dust. Ela chega colada na mensagem de loot DAQUELE bicho
-- (mesmo pacote do servidor), entao serve para achar qual "Loot of a mummy" e o do endemoniado.
local poRecentes = {}   -- {t, qtd}
local function lootComPo(l)
    local melhor, dist = nil, 400   -- ate 0,4 s de distancia
    for _, p in ipairs(poRecentes) do
        local d = math.abs(p.t - l.t)
        if d <= dist then melhor, dist = p, d end
    end
    return melhor, dist
end
-- Bomba/magia em area mata varios bichos do mesmo nome juntos e chegam varias mensagens
-- "Loot of a mummy: ..." de uma vez. Evidencias de que o loot e do endemoniado, em ordem:
--   1. soul core no loot      (certeza)
--   2. soul prism no loot     (certeza)
--   3. sliver no loot         (certeza)
--   4. po da forja colado na mensagem: endemoniado da 15 a 45; influenciado da 1 a 15
--      (16+ = certeza; 15 = provavel; ate 14 = era influenciado, nao o endemoniado)
-- Empate entre loots diferentes: "incerto" (melhor nao mostrar do que mostrar errado).
local function nivelPo(qtd)
    if not qtd then return 1 end          -- sem po colado: nao sabemos
    if qtd >= 16 then return 3 end        -- so endemoniado da isso tudo
    if qtd == 15 then return 2 end        -- endemoniado (minimo) ou influenciado (maximo)
    return 0                              -- influenciado
end
local function escolheLoot(nome, quando, t)
    local lista = lootsRecentes[nome]; if not lista then return nil end
    local cand = {}
    for _, l in ipairs(lista) do
        if not l.usado and (t - l.t) <= 5000 and (t - l.t) >= -1000 then cand[#cand + 1] = l end
    end
    if #cand == 0 then return nil end
    for _, l in ipairs(cand) do
        local p, d = lootComPo(l)
        -- o po "pertence" ao loot mais perto dele (se outro loot estiver ainda mais perto, nao conta aqui)
        if p then for _, o in ipairs(cand) do if o ~= l and math.abs(p.t - o.t) < d then p = nil; break end end end
        local low = l.itens:lower()
        l.pontos = (low:find('soul core', 1, true) and 1000 or 0)
                 + (low:find('soul prism', 1, true) and 100 or 0)
                 + (l.slivers > 0 and 10 or 0)
                 + nivelPo(p and p.qtd)
    end    table.sort(cand, function(a, b)
        if a.pontos ~= b.pontos then return a.pontos > b.pontos end
        return math.abs(a.t - quando) < math.abs(b.t - quando)
    end)
    local melhor = cand[1]
    melhor.usado = true
    if #cand > 1 and cand[2].pontos == melhor.pontos and cand[2].itens ~= melhor.itens then
        return {t = melhor.t, itens = '?', slivers = 0, incerto = true}
    end
    return melhor
end

local function semArtigo(n)
    n = tostring(n or ''):lower():gsub('^%s+', ''):gsub('%s+$', '')
    n = n:gsub('^an? ', ''):gsub('^the ', '')
    return n
end
-- itens do chao num quadrado (id -> quantidade). Serve para ver o corpo aparecer quando o bicho morre.
local function idsDoTile(p)
    if not p or not Map.getThings then return nil end
    local ok, things = pcall(Map.getThings, p.x, p.y, p.z)
    if not ok or type(things) ~= 'table' then return nil end
    local s = {}
    for _, th in ipairs(things) do
        local i = tonumber(type(th) == 'table' and th.id or th)
        if i then s[i] = (s[i] or 0) + 1 end
    end
    return s
end
local function apareceuItem(antes, depois)
    if not antes or not depois then return false end
    for i, q in pairs(depois) do if q > (antes[i] or 0) then return true end end
    return false
end
local function ehFiend(c)
    if not c or not c.getIcons then return false end
    local ok, icons = pcall(c.getIcons, c)
    if not ok or type(icons) ~= 'table' then return false end
    for _, ic in ipairs(icons) do
        if type(ic) == 'table' and tonumber(ic.type) == FIEND_TIPO and tonumber(ic.id) == FIEND_ICONE then return true end
    end
    return false
end
-- v176: andar como o site mostra (+1 = 1 acima do chao, -1 = 1 abaixo)
local function andarTxt(z) local d = 7 - z; if d > 0 then return '+'..d elseif d < 0 then return '-'..(-d) end return '0' end
local function msgSonar(oque, z, meuZ)
    if not CFG.MSG_SONAR then return end
    local dz = (meuZ or z) - z
    local rel = dz > 0 and (' ('..dz..' acima de voce)') or dz < 0 and (' ('..(-dz)..' abaixo de voce)') or ''
    local m = 'Sonar: '..oque..' no andar '..andarTxt(z)..rel
    print('AchaBixoLogger '..m)
    if Client and Client.showMessage then pcall(Client.showMessage, m) end
end
local function eventoCacada(tipo, id, pos, extra, nome)
    if not arquivoAbates or not pos then return end
    local linha = tipo..' '..os.time()..' '..tostring(id)..' '..pos.x..','..pos.y..','..pos.z..' '..(extra and (extra..' ') or '')..tostring(nome)
    gravar(arquivoAbates, linha..'\n', 'a')
    if tipo ~= 'avistado' and tipo ~= 'detectado' then print('AchaBixoLogger [cacada] '..linha) end
end
-- outfit de cada monstro (endemoniados e o que voce ataca), uma vez por nome, para O Armazem
local aparenciaGravada = {}
local function gravarAparencia(c, id, nome)
    if not arquivoAbates or not c or not c.getOutfit or not nome or nome == '' then return end
    local k = semArtigo(nome); if aparenciaGravada[k] then return end
    aparenciaGravada[k] = true
    local ok, o = pcall(c.getOutfit, c)
    if not ok or type(o) ~= 'table' then return end
    local function n(v) v = tonumber(v); return v and math.floor(v) or 0 end
    if n(o.type) <= 0 then return end
    gravar(arquivoAbates, 'aparencia '..os.time()..' '..tostring(id)..' '..n(o.type)..','..n(o.head)..','..n(o.body)..','..n(o.legs)..','..n(o.feet)..','..n(o.addons)..' '..nome..'\n', 'a')
end
-- v175: loot que chega atrasado. As vezes a mensagem "Loot of a ..." do endemoniado chega segundos depois
-- de ele sumir, e o logger ja tinha gravado o abate com o loot de outro bicho do mesmo nome (ex.: "nothing"
-- de um green frog comum) ou sem loot. Cada abate fica 15 s "aberto": se chegar um loot desse bicho com
-- mais prova de ser do endemoniado (soul core/prism > sliver > nada), grava o abate de novo com esse loot
-- e o site troca o loot (mesmo id de criatura). Leve: no maximo uns poucos itens na lista.
local abertos = {}   -- {id, nome (sem artigo), pos, t, nivel, dono}
local function nivelLoot(itens)
    local low = tostring(itens or ''):lower()
    if low:find('soul core', 1, true) or low:find('soul prism', 1, true) then return 2 end
    if contaSlivers(low) > 0 then return 1 end
    return 0
end
local function abreAbate(id, nome, pos, nivel, dono)
    local t = now(); local nova = {}
    for _, a in ipairs(abertos) do if t - a.t <= 15000 and a.id ~= id then nova[#nova + 1] = a end end
    if #nova < 20 then nova[#nova + 1] = {id = id, nome = semArtigo(nome), nomeOrig = nome, pos = copy(pos), t = t, nivel = nivel, dono = dono} end
    abertos = nova
end
-- chamado a cada "Loot of a <nome>": devolve true se usou o loot para corrigir um abate ja gravado
local function corrigeAbate(nome, l)
    local n = nivelLoot(l.itens); if n == 0 or #abertos == 0 then return false end
    -- outro endemoniado com esse nome ainda na tela (ou acabou de sumir): o loot deve ser dele
    for _, f in pairs(fiends) do if semArtigo(f.nome) == nome then return false end end
    local t = now()
    -- varios abates abertos com o mesmo nome (dois endemoniados iguais seguidos ou juntos): vai para o que
    -- tem o loot mais fraco; empate, para o que morreu por ultimo (o loot atrasado e mais provavel dele)
    local alvo = nil
    for _, a in ipairs(abertos) do
        if a.nome == nome and t - a.t <= 15000 and n > a.nivel and not (n == 1 and a.nivel >= 1) then
            if not alvo or a.nivel < alvo.nivel or (a.nivel == alvo.nivel and a.t >= alvo.t) then alvo = a end
        end
    end
    if not alvo then return false end
    alvo.nivel, alvo.dono, l.usado = n, true, true
    eventoCacada('abate', alvo.id, alvo.pos, 'loot', alvo.nomeOrig..' | '..l.itens)
    return true
end
-- marca participacao em todo endemoniado com esse nome que esteja perto
local function participou(nome)
    local me = playerPos(); if not me or nome == '' then return end
    local t = now()
    for _, f in pairs(fiends) do
        if semArtigo(f.nome) == nome and f.pos and dist(me, f.pos) <= 12 then f.engajou = t end
    end
end
cacadaTexto = function(data)
    if not CFG.CACAR then return end
    local low = data.text:lower()
    local loot = low:match('^loot of (.-):')
    if loot then
        -- guarda tambem os itens, como vieram na mensagem ("2 gold coins, a scarab coin")
        local itens = data.text:match('^%s*[Ll][Oo][Oo][Tt] [Oo][Ff] .-:%s*(.-)%s*$') or ''
        -- o Taleon manda "{48984|stone devourer soul core}" (codigo|nome): fica so o nome do item
        itens = itens:gsub('{%s*%d+%s*[|:]?%s*([^}]*)}', '%1'):gsub('[{}]', '')
        itens = itens:gsub('[|\r\n]', ' '):sub(1, 300)
        local nome, t = semArtigo(loot), now()
        local lista = lootsRecentes[nome] or {}
        -- joga fora as mensagens velhas (mais de 8 s)
        local nova = {}
        for _, l in ipairs(lista) do if t - l.t <= 8000 then nova[#nova + 1] = l end end
        local l = {t = t, itens = itens, slivers = contaSlivers(itens)}
        nova[#nova + 1] = l
        lootsRecentes[nome] = nova
        pcall(corrigeAbate, nome, l)
    end
    -- po da forja: qualquer mensagem (que nao seja de loot) com "dust" e um numero
    if not loot and low:find('dust', 1, true) then
        local qtd = tonumber(low:match('(%d+)[^%d]-dust') or low:match('dust[^%d]-(%d+)') or '')
        if qtd then
            local t, nova = now(), {}
            for _, p in ipairs(poRecentes) do if t - p.t <= 8000 then nova[#nova + 1] = p end end
            nova[#nova + 1] = {t = t, qtd = qtd}
            poRecentes = nova
        end
    end
    local alvo = low:match('^(.-) loses? %d+ hit ?points? due to your')
    if alvo then participou(semArtigo(alvo)) end
    local atacante = low:match('due to an attack by (.-)%.?$')
    if atacante then participou(semArtigo(atacante)); cmb.ultAtacante = semArtigo(atacante); cmb.ultAtacanteEm = now() end
    if low:find('^%s*you lose %d+ hit ?points?') then cmb.apanhouEm = now() end
    if CFG.DEBUG_CACADA and arquivoDebugCacada then
        local tipo = data.messageType or data.type or data.mode or '?'
        gravar(arquivoDebugCacada, os.date('%H:%M:%S')..string.format(' %.0f', now())..' [tipo '..tostring(tipo)..'] '..data.text..'\n', 'a')
    end
end

-- =====================================================================
--  Mapa de spawns: onde cada tipo de monstro aparece. Aproveita a mesma olhada que ja
--  procura o icone de endemoniado (cada criatura comum e olhada no maximo a cada 2 s),
--  entao quase nao custa nada. Junta em blocos de 4x4 sqm e grava uma vez por minuto:
--    spawn <unix> <andar> <bx>,<by>,<vezes> <bx>,<by>,<vezes> ... | <monstro>
--  So monstros: o tipo da criatura (Creature:getType) diz se e monstro, NPC, player ou summon.
--  (No Taleon os NPCs tem ID na mesma faixa dos monstros, entao so o ID nao basta.)
--  NPC visto vai uma vez por sessao como "| npc:<nome>": o banco apaga esse nome do mapa de spawns.
-- =====================================================================
local spawnAcc, spawnChaves, spawnGravouEm = {}, 0, now()
local TIPO_MONSTRO, TIPO_NPC = 1, 2
if Enums and Enums.CreatureTypes then
    TIPO_MONSTRO = Enums.CreatureTypes.CREATURETYPE_MONSTER or 1
    TIPO_NPC = Enums.CreatureTypes.CREATURETYPE_NPC or 2
end
local npcAvisado, npcNovo, npcNovos = {}, {}, 0
local function anotaSpawn(c, id)
    if not CFG.SPAWNS or type(id) ~= 'number' then return end
    local ok, tipo = pcall(c.getType, c)
    if not ok or type(tipo) ~= 'number' then tipo = nil end
    if tipo == nil and (id < 0x40000000 or id >= 0x80000000) then return end   -- sem tipo: fica so a faixa de ID
    if tipo ~= nil and tipo ~= TIPO_MONSTRO and tipo ~= TIPO_NPC then return end   -- player, summon
    local nome = c:getName(); if type(nome) ~= 'string' or nome == '' then return end
    local pos = c:getPosition(); if not pos or not pos.x or pos.x == 0 then return end
    if tipo == TIPO_NPC then
        local n = string.lower(nome)
        if not npcAvisado[n] and not npcNovo[n] and npcNovos < 50 then
            npcNovo[n] = pos.z..' '..math.floor(pos.x / 4)..','..math.floor(pos.y / 4)..',1'; npcNovos = npcNovos + 1
        end
        return
    end
    local k = string.lower(nome)..'|'..pos.z
    local t = spawnAcc[k]
    if not t then
        if spawnChaves >= 200 then return end
        t = {n = 0, b = {}}; spawnAcc[k] = t; spawnChaves = spawnChaves + 1
    end
    local g = math.floor(pos.x / 4)..','..math.floor(pos.y / 4)
    if not t.b[g] then
        if t.n >= 60 then return end
        t.n = t.n + 1; t.b[g] = 0
    end
    t.b[g] = t.b[g] + 1
end
local function gravaSpawns()
    spawnGravouEm = now()
    if (spawnChaves == 0 and npcNovos == 0) or not arquivoAbates then return end
    local linhas = {}
    for n, onde in pairs(npcNovo) do linhas[#linhas + 1] = 'spawn '..os.time()..' '..onde..' | npc:'..n..'\n'; npcAvisado[n] = true end
    npcNovo, npcNovos = {}, 0
    for k, t in pairs(spawnAcc) do
        local nome, z = k:match('^(.*)|(%d+)$')
        local pts = {}
        for g, q in pairs(t.b) do pts[#pts + 1] = g..','..q end
        if nome and #pts > 0 then linhas[#linhas + 1] = 'spawn '..os.time()..' '..z..' '..table.concat(pts, ' ')..' | '..nome..'\n' end
    end
    if #linhas > 0 then gravar(arquivoAbates, table.concat(linhas), 'a') end
    spawnAcc, spawnChaves = {}, 0
end

local function tickCacada()
    local me = playerPos(); if not me then return end
    local t = now()
    local alvo = (Player.getTargetId and Player.getTargetId()) or 0
    local vistos = {}
    for _, id in ipairs(Map.getCreatureIds(not CFG.TODOS_ANDARES, false) or {}) do
        local f = fiends[id]
        -- criatura comum ja olhada ha pouco: pula (o icone de endemoniado chega junto com ela)
        local olhou = naoFiend[id]
        if f or not olhou or t - olhou >= CFG.RECHECA_ICONE_MS then
        local c = Creature.new(id)
        if c and (f or ehFiend(c)) then
            naoFiend[id] = nil
            local nome = c:getName()
            local pos = nome and c:getPosition()
            if pos then
                if not f then f = {nome = nome, avisado = -1e9, engajou = -1e9}; fiends[id] = f; pcall(gravarAparencia, c, id, nome) end
                f.pos = copy(pos); f.hp = tonumber(c:getHealthPercent()) or f.hp or 100; f.sumiu = nil
                f.tile = idsDoTile(f.pos)   -- o que tem no chao embaixo dele agora (para ver o corpo depois)
                vistos[id] = true
                if id == alvo then f.engajou = t end
                -- no seu andar = na sua tela: "achado". Em outro andar (o cliente enxerga ate 2 acima/abaixo
                -- em cave, sem aparecer na tela) = "detectado", no raio-X
                if f.pos.z == me.z then
                    if t - f.avisado >= CFG.AVISTADO_MS then f.avisado = t; eventoCacada('avistado', id, f.pos, nil, nome) end
                elseif t - f.avisado >= CFG.AVISTADO_MS and t - (f.detectou or -1e9) >= CFG.AVISTADO_MS then
                    f.detectou = t; eventoCacada('detectado', id, f.pos, nil, nome)
                    if not f.sonarMsg then f.sonarMsg = true; msgSonar(nome..' endemoniado', f.pos.z, me.z) end
                end
            end
        elseif c then
            naoFiend[id] = t
            if CFG.SPAWNS then pcall(anotaSpawn, c, id) end
        end
        end
    end
    if CFG.SPAWNS and t - spawnGravouEm >= CFG.SPAWN_GRAVA_MS then pcall(gravaSpawns) end
    -- esquece de vez em quando quem saiu da tela (para a tabela nao crescer sem fim)
    if t - naoFiendLimpoEm > 60000 then
        naoFiendLimpoEm = t
        for id, em in pairs(naoFiend) do if t - em > 60000 then naoFiend[id] = nil end end
    end
    -- o bicho que voce esta atacando (nao precisa ser endemoniado): guarda o outfit dele
    if alvo ~= 0 and not fiends[alvo] then
        local c = Creature.new(alvo)
        local nome = c and c:getName()
        if nome then pcall(gravarAparencia, c, alvo, nome) end
    end
    for id, f in pairs(fiends) do
        if not vistos[id] then
            if not f.sumiu then
                f.sumiu = t   -- espera um pouco: a mensagem de loot chega logo depois
            elseif t - f.sumiu >= 900 then
                local c = Creature.new(id)
                local existe = c and c:getName()
                local naBorda = me.z ~= f.pos.z or math.abs(f.pos.x - me.x) >= 7 or math.abs(f.pos.y - me.y) >= 5
                local lt = escolheLoot(semArtigo(f.nome), f.sumiu, t)
                local loot = lt ~= nil
                if CFG.DEBUG_CACADA and arquivoDebugCacada then
                    gravar(arquivoDebugCacada, os.date('%H:%M:%S')..string.format(' %.0f', t)..' [endemoniado '..f.nome..' sumiu em '..string.format('%.0f', f.sumiu)
                        ..' vida '..tostring(f.hp)..'] loot escolhido: '..(lt and (lt.incerto and 'INCERTO' or lt.itens) or 'nenhum')
                        ..' | borda='..tostring(naBorda)..' corpo='..tostring(apareceuItem(f.tile, idsDoTile(f.pos)))..' atacou_ha='..string.format('%.0f', f.sumiu - f.engajou)..'ms\n', 'a')
                end
                -- sumiu do meio da tela, no seu andar, e a criatura nao existe mais. Conta como morte se:
                --   * estava com pouca vida, ou
                --   * apareceu um item novo no chao onde ele estava (o corpo), ou
                --   * voce estava atacando ele ate 3 s antes de sumir (bicho fraco morre de 100% num golpe so)
                local sumiuNoMeio = not existe and not naBorda
                local corpo = sumiuNoMeio and apareceuItem(f.tile, idsDoTile(f.pos))
                local bateu = sumiuNoMeio and (f.sumiu - f.engajou) <= 3000
                local morreu = loot or (sumiuNoMeio and ((f.hp or 100) <= CFG.HP_MORTE or corpo or bateu))
                if morreu and cmb.bichos[id] then cmb.bichos[id].morto = t; cmb.bichos[id].hp = 0 end
                if morreu then
                    if loot then eventoCacada('abate', id, f.pos, 'loot', f.nome..(lt.itens ~= '' and (' | '..lt.itens) or ''))
                        abreAbate(id, f.nome, f.pos, lt.incerto and 0 or nivelLoot(lt.itens), true)
                    elseif t - f.engajou <= CFG.PARTICIPOU_MS then eventoCacada('abate', id, f.pos, 'ajudou', f.nome); abreAbate(id, f.nome, f.pos, -1, false)
                    else eventoCacada('morte', id, f.pos, nil, f.nome); abreAbate(id, f.nome, f.pos, -1, false) end
                end
                fiends[id] = nil
            end
        end
    end
end
Timer('AchaBixoLoggerCacada', function()
    if CFG.CACAR and arquivoAbates then pcall(tickCacada) end
end, 200, true)

-- =====================================================================
--  Echo Raid (v176): item parado no chao. Olha a sua tela (18 x 14) a cada 1,5 s e, a cada volta,
--  mais UM dos outros andares que o cliente enxerga (ate 2 acima/abaixo, sem misturar superficie
--  e subsolo). ~250 tiles por volta no seu andar: leve. Linhas no arquivo de abates:
--    echo <unix> x,y,z vista   (no seu andar)   |   raiox (em outro andar)   |   fim (sumiu: alguem ativou)
-- =====================================================================
local echoIds = {}
for _, i in ipairs(CFG.ECHO_IDS or {}) do echoIds[tonumber(i)] = true end
local echos, echoAndarVez = {}, 0
local function temEcho(x, y, z)
    local ok, things = pcall(Map.getThings, x, y, z)
    if not ok or type(things) ~= 'table' then return nil end
    if #things == 0 then return nil end   -- tile que o cliente nao conhece: nao da para dizer
    for _, th in ipairs(things) do
        local i = tonumber(type(th) == 'table' and th.id or th)
        if i and echoIds[i] then return true end
    end
    return false
end
local function gravaEcho(p, como)
    if arquivoAbates then gravar(arquivoAbates, 'echo '..os.time()..' '..p.x..','..p.y..','..p.z..' '..como..'\n', 'a') end
end
local function varreEcho(me, z, t)
    local dz = me.z - z             -- andar de cima aparece deslocado na tela: alarga um pouco
    local mx = (dz == 0) and 0 or 2
    for x = me.x - 8 - mx, me.x + 9 + mx do
        for y = me.y - 6 - mx, me.y + 7 + mx do
            local k = x..','..y..','..z
            local tem = temEcho(x, y, z)
            local E = echos[k]
            if tem then
                local como = (z == me.z) and 'vista' or 'raiox'
                if not E then
                    E = {pos = {x = x, y = y, z = z}, gravou = -1e9}; echos[k] = E
                    if como == 'vista' then
                        print('AchaBixoLogger Echo Raid a vista em '..k)
                        if Client and Client.showMessage then pcall(Client.showMessage, 'Echo Raid a vista!') end
                    else msgSonar('Echo Raid', z, me.z) end
                end
                E.visto = t
                if como == 'vista' and E.como == 'raiox' and Client and Client.showMessage then pcall(Client.showMessage, 'Echo Raid a vista!') end
                if t - E.gravou >= CFG.ECHO_REPETE_MS or (como == 'vista' and E.como ~= 'vista') then
                    E.gravou, E.como = t, como; gravaEcho(E.pos, como)
                end
            elseif tem == false and E and z == me.z and math.abs(x - me.x) <= 7 and math.abs(y - me.y) <= 5 then
                gravaEcho(E.pos, 'fim'); echos[k] = nil   -- o lugar esta na tela e ela nao esta mais la
            end
        end
    end
end
local function tickEcho()
    local me = playerPos(); if not me or not Map.getThings then return end
    local t = now()
    varreEcho(me, me.z, t)
    if CFG.TODOS_ANDARES then
        local lo, hi = me.z - 2, me.z + 2
        if me.z <= 7 then lo, hi = math.max(0, lo), math.min(7, hi) else lo, hi = math.max(8, lo), math.min(15, hi) end
        local outros = {}
        for z = lo, hi do if z ~= me.z then outros[#outros + 1] = z end end
        if #outros > 0 then echoAndarVez = echoAndarVez % #outros + 1; varreEcho(me, outros[echoAndarVez], t) end
    end
    for k, E in pairs(echos) do if t - (E.visto or 0) > 120000 then echos[k] = nil end end   -- longe ha 2 min: esquece
end
Timer('AchaBixoLoggerEcho', function()
    if CFG.ECHO and arquivoAbates then pcall(tickEcho) end
end, CFG.ECHO_MS, true)

-- =====================================================================
--  Combate ao vivo (para quem esta so assistindo no site)
--  Enquanto tem endemoniado na sua tela (ou que saiu dela ha menos de 30 s) grava,
--  a cada 0,3 s quando algo muda (e a cada 2 s mesmo parado), o arquivo
--  AchaBixoLogger_v2_combate.txt com 2 linhas:
--    linha 1: <unix>
--    linha 2: {"hp":87,"x":..,"y":..,"z":..,"rip":0,"b":[{"id":..,"n":"dragon lord","x":..,"y":..,"z":..,
--              "hp":54,"d":2,"o":[type,head,body,legs,feet,addons],"f":0,"m":0}]}
--      hp = sua vida (%); b = endemoniados do encontro (ate 4, os da tela e mais perto primeiro);
--      f = segundos fora da sua tela (0 = na tela); m = 1 quando ele morreu
--  Sem encontro a linha 2 fica vazia (a ponte avisa o site que acabou).
--  Voce morreu (vida chegou a 0 depois de apanhar, com endemoniado na tela no ultimo
--  minuto): linha no arquivo de abates
--    rip <unix> <criatura> x,y,z <quem deu o ultimo dano>
-- =====================================================================
local arquivoCombate = (type(scriptsDir) == 'string' and scriptsDir ~= '') and CFG.ARQUIVO_COMBATE or nil
local function jsonTexto(v)
    return '"'..(tostring(v):gsub('[%c"\\]', function(c)
        if c == '"' then return '\\"' elseif c == '\\' then return '\\\\' end
        return ''
    end))..'"'
end
local function inteiro(v) v = tonumber(v); return v and math.floor(v + 0.5) or 0 end
local function voceMorreu(t)
    local me = cmb.ultPos; if not me or not arquivoAbates then return end
    -- quem matou: quem deu o ultimo dano (ate 15 s antes); senao o endemoniado mais perto
    local quem = (t - cmb.ultAtacanteEm <= 15000) and cmb.ultAtacante or nil
    local idQuem, melhor = 0, math.huge
    for id, b in pairs(cmb.bichos) do
        if quem and semArtigo(b.nome) == quem then idQuem = id; break end
        local d = b.pos and dist(me, b.pos) or math.huge
        if not quem and d < melhor then melhor, idQuem = d, id end
    end
    if not quem then quem = cmb.bichos[idQuem] and semArtigo(cmb.bichos[idQuem].nome) or 'desconhecido' end
    gravar(arquivoAbates, 'rip '..os.time()..' '..tostring(idQuem)..' '..me.x..','..me.y..','..me.z..' '..quem..'\n', 'a')
    print('AchaBixoLogger [R.I.P.] morto por '..quem)
    cmb.rip, cmb.ripEm = t, t
end
local function tickCombate()
    local t = now()
    local me = playerPos()
    if me and me.x and me.x ~= 0 then cmb.ultPos = copy(me) end
    -- endemoniados na tela agora (o tickCacada acha e guarda em "fiends")
    for id, f in pairs(fiends) do
        if f.pos and not f.sumiu then
            local b = cmb.bichos[id]
            if not b then b = {id = id}; cmb.bichos[id] = b end
            b.nome, b.pos, b.hp, b.vistoEm = f.nome, copy(f.pos), f.hp, t
            local c = Creature.new(id)
            if c then
                local okD, d = pcall(c.getDirection, c); if okD and tonumber(d) then b.dir = inteiro(d) end
                if not b.outfit then
                    local okO, o = pcall(c.getOutfit, c)
                    if okO and type(o) == 'table' then
                        b.outfit = {inteiro(o.type), inteiro(o.head), inteiro(o.body), inteiro(o.legs), inteiro(o.feet), inteiro(o.addons)}
                    end
                end
            end
            cmb.ultimoFiendEm = t
        end
    end
    for id, b in pairs(cmb.bichos) do
        if (b.morto and t - b.morto > 6000) or (not b.morto and t - b.vistoEm > CFG.COMBATE_FORA_MS) then cmb.bichos[id] = nil end
    end
    -- sua vida: chegou a 0 depois de apanhar, no meio de um encontro = morreu
    local okV, vida = pcall(Player.getHealth); vida = okV and tonumber(vida) or nil
    local okP, pct = pcall(Player.getHealthPercent); pct = okP and tonumber(pct) or nil
    if vida then
        if vida <= 0 and cmb.vidaAnt and cmb.vidaAnt > 0 and t - cmb.apanhouEm <= 10000
           and t - cmb.ultimoFiendEm <= 60000 and t - cmb.ripEm > 60000 then
            pcall(voceMorreu, t)
        end
        cmb.vidaAnt = vida
    end
    -- depois do R.I.P. (8 s mostrando no site) o encontro acaba
    if cmb.rip and t - cmb.rip > 8000 then cmb.rip = nil; cmb.bichos = {} end
    -- monta o texto
    local lista = {}
    for _, b in pairs(cmb.bichos) do lista[#lista + 1] = b end
    local txt = ''
    if #lista > 0 or cmb.rip then
        local base = cmb.ultPos or {x = 0, y = 0, z = 0}
        table.sort(lista, function(a, b)
            local fa, fb = (t - a.vistoEm > 600) and 1 or 0, (t - b.vistoEm > 600) and 1 or 0
            if fa ~= fb then return fa < fb end
            return dist(base, a.pos) < dist(base, b.pos)
        end)
        local partes = {}
        for k = 1, math.min(4, #lista) do
            local b = lista[k]
            local fora = not b.morto and t - b.vistoEm > 600 and math.max(1, math.floor((t - b.vistoEm) / 1000)) or 0
            partes[#partes + 1] = '{"id":'..tostring(b.id)..',"n":'..jsonTexto(semArtigo(b.nome))..',"x":'..b.pos.x..',"y":'..b.pos.y..',"z":'..b.pos.z
                ..',"hp":'..inteiro(b.morto and 0 or b.hp)..',"d":'..inteiro(b.dir)
                ..(b.outfit and (',"o":['..table.concat(b.outfit, ',')..']') or '')
                ..',"f":'..fora..',"m":'..(b.morto and 1 or 0)..'}'
        end
        local hp = pct and inteiro(pct) or (vida and vida <= 0 and 0) or 100
        if cmb.rip then hp = 0 end
        txt = '{"hp":'..hp..',"x":'..base.x..',"y":'..base.y..',"z":'..base.z..',"rip":'..(cmb.rip and 1 or 0)..',"b":['..table.concat(partes, ',')..']}'
    end
    if txt == cmb.ultTxt and (txt == '' or t - cmb.ultGravouEm < 2000) then return end
    if gravar(arquivoCombate, os.time()..'\n'..txt..'\n', 'w') then cmb.ultTxt, cmb.ultGravouEm = txt, t end
end
Timer('AchaBixoLoggerCombate', function()
    if CFG.MANDAR_COMBATE and CFG.CACAR and arquivoCombate then pcall(tickCombate) end
end, 300, true)

-- =====================================================================
--  Varredura: por onde voce passou. O cliente enxerga 18 x 14 sqm em volta de voce
--  (e 2 andares acima/abaixo em cave), entao cada ponto do caminho e um pedaco do mapa
--  onde, se tivesse endemoniado, o logger teria visto. O site pinta essa parte das areas
--  trianguladas, para o grupo ver onde ainda falta procurar.
--  Linha no arquivo de abates, a cada 15 s (ou 30 pontos, ou ao trocar de andar):
--    varre <unix> <andar> x,y x,y x,y ...
-- =====================================================================
local varre = {pts = {}, z = nil, ult = nil, gravouEm = now()}
local function varreGrava()
    if #varre.pts > 0 and varre.z and arquivoAbates then
        gravar(arquivoAbates, 'varre '..os.time()..' '..varre.z..' '..table.concat(varre.pts, ' ')..'\n', 'a')
    end
    varre.pts, varre.gravouEm = {}, now()
end
local function tickVarre()
    local me = playerPos(); if not me or not me.x or me.x == 0 then return end
    local t = now()
    if varre.z and me.z ~= varre.z then varreGrava() end
    local u = varre.ult
    if not u or u.z ~= me.z or dist(u, me) >= CFG.VARRE_PASSO then
        varre.pts[#varre.pts + 1] = me.x..','..me.y
        varre.z, varre.ult = me.z, copy(me)
    end
    if #varre.pts >= 30 or (#varre.pts > 0 and t - varre.gravouEm >= CFG.VARRE_GRAVA_MS) then varreGrava() end
end
Timer('AchaBixoLoggerVarre', function()
    if CFG.VARREDURA and CFG.CACAR and arquivoAbates then pcall(tickVarre) end
end, 500, true)

local function register(name, cb)
    local e = Game.Events and Game.Events[name]
    if e then pcall(Game.registerEvent, e, cb) end
end
register('TEXT_MESSAGE', onTextMessage)
register('TALK', onTalk)

-- =====================================================================
--  Treino (training / exercise weapon no dummy). O ZeroBot nao tem uma funcao
--  "esta treinando", entao juntamos sinais, sempre so em area protegida (PZ):
--  * a arma de treino ataca o dummy a cada ~2 s: a distancia (arco, varinha, rod)
--    sai um tiro do seu quadrado para o mesmo quadrado; de perto (espada, machado,
--    clava) aparece um efeito no quadrado do lado. 2 seguidos no mesmo lugar = treinando,
--    e continua ate 5 s depois do ultimo.
--  * as mensagens do servidor "You started training." / "Your training has been stopped."
--    (confirmadas no Taleon). Elas chegam SO para voce, entao mandam: depois da primeira
--    mensagem, os tiros nao decidem mais nada (o vizinho empilhado no seu quadrado atira
--    do mesmo lugar e confundia). Os tiros so servem quando o script e ligado com voce
--    ja treinando (ai ainda nao chegou mensagem nenhuma).
-- =====================================================================
local treino = {ate = 0, estado = nil, msgPos = nil, linhas = 0, skillsEm = -1e9}   -- estado: nil = sem mensagem ainda
local arquivoDebugTreino = (type(scriptsDir) == 'string' and scriptsDir ~= '') and (scriptsDir..'AchaBixoLogger_v2_treino_debug.txt') or nil
local PZ_STATE = (Enums.States and Enums.States.STATE_PIGEON) or 14
local function naPZ()
    local ok, v = pcall(Player.getState, PZ_STATE)
    return ok and v == true
end
local function serializar(v, n)
    n = n or 0
    if type(v) ~= 'table' then return tostring(v) end
    if n > 2 then return '{...}' end
    local partes = {}
    for k, x in pairs(v) do partes[#partes + 1] = tostring(k)..'='..serializar(x, n + 1) end
    return '{'..table.concat(partes, ',')..'}'
end
local function debugTreino(txt)
    if not CFG.DEBUG_TREINO or not arquivoDebugTreino or treino.linhas >= 800 or not naPZ() then return end
    treino.linhas = treino.linhas + 1
    gravar(arquivoDebugTreino, os.date('%H:%M:%S')..' '..txt..'\n', 'a')
end
treinoTexto = function(data)
    local low = data.text:lower()
    debugTreino('[msg tipo '..tostring(data.messageType)..'] '..data.text)
    if not (low:find('train', 1, true) or low:find('exercis', 1, true) or low:find('trein', 1, true)) then return end
    -- "You should wait 2 seconds to start training again." nao e inicio de treino
    if low:find('wait', 1, true) or low:find('cannot', 1, true) or low:find('espere', 1, true) then return end
    if low:find('stop', 1, true) or low:find('ended', 1, true) or low:find('finish', 1, true) or low:find('disappear', 1, true)
       or low:find('vanish', 1, true) or low:find('parou', 1, true) or low:find('acabou', 1, true) then
        treino.estado = false; treino.ate = 0
    elseif low:find('start', 1, true) or low:find('began', 1, true) or low:find('begin', 1, true) or low:find('comec', 1, true) then
        treino.estado = true; treino.msgPos = copy(playerPos())
    end
end
-- mesmo alvo atingido de novo entre 1,5 s e 4,5 s depois: e o ritmo da arma de treino.
-- Guarda o ultimo horario de CADA alvo: num treinador cheio os tiros dos vizinhos
-- chegam misturados com os seus, e um nao pode apagar o ritmo do outro.
treino.alvos = {}
local function batida(chave)
    local t = now()
    local ult = treino.alvos[chave]
    if ult and t - ult >= 1500 and t - ult <= 4500 then treino.ate = t + 5000 end
    treino.alvos[chave] = t
    treino.nAlvos = (treino.nAlvos or 0) + 1
    if treino.nAlvos > 200 then   -- limpa os velhos de vez em quando
        for k, v in pairs(treino.alvos) do if t - v > 10000 then treino.alvos[k] = nil end end
        treino.nAlvos = 0
    end
end
local function onTiro(tipo, fx, fy, fz, tx, ty, tz)
    local me = playerPos(); if not me or fz ~= me.z then return end
    -- so o tiro que sai do SEU quadrado (o vizinho do lado tambem atira no dummy dele)
    if fx ~= me.x or fy ~= me.y then return end
    debugTreino('[tiro '..tostring(tipo)..'] de '..fx..','..fy..' para '..tostring(tx)..','..tostring(ty))
    if naPZ() then batida('t'..tostring(tx)..','..tostring(ty)..','..tostring(tz)) end
end
local function onEfeito(tipo, x, y, z)
    local me = playerPos(); if not me or z ~= me.z then return end
    local d = math.max(math.abs(x - me.x), math.abs(y - me.y))
    if d > 1 then return end
    debugTreino('[efeito '..tostring(tipo)..'] em '..x..','..y..(d == 0 and ' (no seu quadrado)' or ''))
    if d == 1 and naPZ() then batida('e'..x..','..y..','..z..'#'..tostring(tipo)) end
end
local function treinando()
    local t = now()
    if CFG.DEBUG_TREINO and t - treino.skillsEm >= 30000 and naPZ() then
        treino.skillsEm = t
        local ok, sk = pcall(Player.getSkills)
        if ok then debugTreino('[skills] '..serializar(sk)) end
    end
    if treino.estado ~= nil then
        -- ja chegou mensagem do servidor: ela manda. Andou ou saiu da PZ: parou.
        if treino.estado then
            local me, p = playerPos(), treino.msgPos
            if me and p and me.x == p.x and me.y == p.y and me.z == p.z and naPZ() then return true end
            treino.estado = false
        end
        return false
    end
    -- script ligado no meio do treino (sem mensagem ainda): vale o ritmo dos seus tiros
    return t < treino.ate
end
register('DISTANCE_SHOOT_EFFECT', onTiro)
register('MAGIC_EFFECT', onEfeito)

Timer('AchaBixoLoggerLoop', function()
    local ok, err = pcall(tick)
    if not ok then abortar('erro interno: '..tostring(err)) end
end, 20, true)

-- Posicao do personagem para o site. O arquivo tem 2 linhas:
--   linha 1: "x,y,z horario_unix nome"
--   linha 2: "dir=2;type=1385;head=0;body=9;legs=0;feet=86;addons=3;level=1394;voc=7"
-- A ponte le e manda; o site desenha o outfit andando e virado para o lado certo.
-- Olha a cada 0,5 s: grava quando algo muda (andou, virou, trocou outfit) e a cada
-- 5 s parado (para a ponte saber que o script continua ligado).
local arquivoPos = (type(scriptsDir) == 'string' and scriptsDir ~= '') and CFG.ARQUIVO_POS or nil
local ultPosTxt, ultPosEm = nil, -1e9

local function numero(v) v = tonumber(v); return v and math.floor(v) or nil end

-- outfit, direcao, level e vocacao do proprio personagem (o que nao der para ler fica de fora)
local function infoPersonagem(c)
    local partes = {}
    local function add(k, v) v = numero(v); if v then partes[#partes + 1] = k..'='..v end end
    if c and c.getDirection then local ok, d = pcall(c.getDirection, c); if ok then add('dir', d) end end
    if c and c.getOutfit then
        local ok, o = pcall(c.getOutfit, c)
        if ok and type(o) == 'table' then
            add('type', o.type); add('typeEx', o.typeEx); add('head', o.head); add('body', o.body)
            add('legs', o.legs); add('feet', o.feet); add('addons', o.addons)
        end
    end
    local ok, lvl = pcall(Player.getLevel); if ok then add('level', lvl) end
    add('av', LOGGER_VERSAO)   -- versao do logger: o site avisa quem esta com o zip velho
    if CFG.MOSTRAR_TREINO then local okT, tr = pcall(treinando); if okT and tr then add('treino', 1) end end
    if c and c.getVocation then local ok2, v = pcall(c.getVocation, c); if ok2 then add('voc', v) end end
    return table.concat(partes, ';')
end

Timer('AchaBixoLoggerPos', function()
    if not CFG.MANDAR_POSICAO or not arquivoPos then return end
    pcall(function()
        local p = playerPos()
        if not p or not p.x or p.x == 0 then return end
        local c = Creature.new(Player.getId())
        local nome = ''
        if c and c.getName then nome = c:getName() or '' end
        -- trocou de personagem no mesmo cliente: passa a gravar nos arquivos do novo na hora
        -- (senao o arquivo do personagem anterior recebia o nome do novo e a ponte trocava os dois)
        if nome ~= '' and nome ~= nomeChar then nomeChar, nomeCharEm = nome, now() end
        local base = p.x..','..p.y..','..p.z
        local info = infoPersonagem(c)
        local chave = base..'|'..info..'|'..nome
        local t = now()
        if chave == ultPosTxt and t - ultPosEm < 5000 then return end
        if gravar(arquivoPos, base..' '..os.time()..' '..nome..'\n'..info..'\n', 'w') then
            ultPosTxt, ultPosEm = chave, t
        end
    end)
end, 500, true)

local hx, hy = CFG.HUD_X, CFG.HUD_Y
local botao = HUD.new(hx, hy, 'Rodada de Exivas: iniciar', true)
botao:setFontSize(8); botao:setDraggable(true)
local status = HUD.new(hx, hy + 13, '', true)
status:setFontSize(7)
local function cor(h, c) h:setColor(c[1], c[2], c[3]) end
local HUD_GREEN, HUD_RED, HUD_BLUE, HUD_YELLOW = {105,185,125},{205,105,105},{125,165,195},{185,165,105}

refreshHud = function()
    local porto = detectarPorto()
    local mostrar = (st.fase ~= 'idle') or (porto ~= nil)
    if not mostrar then
        botao:hide(); status:hide(); return
    end
    botao:show()
    if st.fase == 'idle' then
        botao:setText('Rodada de Exivas: iniciar'); cor(botao, HUD_GREEN)
        if #resultados > 0 then
            local _, quebras = textoResultado():gsub('\n', '')
            status:setText('log: '..(quebras + 1)..' linhas'..(rodadaCompleta and ' | completo' or ' | parcial'))
            cor(status, HUD_YELLOW); status:show()
        else
            status:setText('porto: '..porto.cidade..' | pronto')
            cor(status, HUD_BLUE); status:show()
        end
    else
        botao:setText('Rodada de Exivas: parar'); cor(botao, HUD_RED)
        local fase = (st.fase == 'waitArrive' or st.fase == 'grace') and ('-> '..(ROTA[st.i+1] and ROTA[st.i+1].cidade or 'fim'))
            or (st.fase == 'caminho') and 'acessando porto' or 'exiva moe res'
        status:setText((ROTA[st.i] and ROTA[st.i].cidade or '?')..' ['..st.i..'/'..#ROTA..'] '..fase)
        cor(status, HUD_BLUE); status:show()
    end
    status:setPos(hx, hy + 13)
end

botao:setCallback(function()
    if st.fase == 'idle' then iniciar() else abortar('parado pelo usuario') end
end)

register('HUD_DRAG', function(id)
    if id ~= botao:getId() then return end
    local p = botao:getPos()
    if type(p) == 'table' and p.x and p.y then
        hx, hy = p.x, p.y
        status:setPos(hx, hy + 13)
    end
end)

Timer('AchaBixoLoggerHudPoll', function()
    if st.fase == 'idle' then
        local ok, err = pcall(refreshHud)
        if not ok and CFG.DEBUG then print('AchaBixoLogger HUD: '..tostring(err)) end
    end
end, 500, true)

refreshHud()
print('AchaBixoLogger_v2 carregado. Aproxime-se de qualquer capitao de barco para iniciar. Log em '..nomeArqLog())
