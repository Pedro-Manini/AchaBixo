local LOGGER_VERSAO = 190   -- manter na 1a linha: o logger le so o comeco do arquivo do site para saber se saiu versao nova
-- =============================================================================
--  AchaBixoLogger_v2  (script by Cadela do Sio)
--  Baseado no FiendFinder: faz a rota de barco (e tapete, v181) a partir de Ankrahmun e lanca
--  exiva moe res em cada parada. Cada resposta vira uma linha no formato do
--  site AchaBixo, com a posicao de onde a magia foi lancada, data e hora:
--
--    33194,32853,6 2026-12-11 14:30:05 The monster is very far to the north. ... | Ankrahmun
--
--  v177: SEM PONTE. O logger manda tudo direto para o site (bloco REDE, bibliotecas em
--  Scripts\AchaBixoLibs) e se atualiza sozinho. O que nao deu para mandar fica em
--  AchaBixoLibs\fila-<Personagem>.txt ate a internet voltar. Nao gera mais os arquivos de texto
--  por personagem (-log, -pos, -abates, -combate): eram so para a ponte.
--  Diferente do FiendFinder, NAO repete a linha de Roshamuul no fim do log.
--  Exivas soltos: qualquer exiva moe res lancado na mao, com o script ligado
--  e fora da rota, tambem vai para o site.
--  Posicao: manda onde voce esta (boneco no mapa do site).
--  Cacada: manda os endemoniados que aparecem na
--  sua tela (avistado), os que voce ajudou a matar (abate, conta no ranking) e os
--  que morreram sem voce participar (morte, nao conta para ninguem).
--  Combate ao vivo: com endemoniado na tela, manda o encontro
--  (sua vida e a dele, posicao e direcao) para quem assiste no site; se voce morrer
--  no encontro, manda uma linha "rip" (historico de mortes).
--  Spawns (v173): anota onde cada tipo de monstro aparece na tela (em blocos de 4x4 sqm)
--  e manda uma linha "spawn" por minuto. O site monta o mapa de spawns.
--  v174: so criatura do tipo monstro entra no mapa de spawns (NPC vira "npc:<nome>" e o banco o apaga).
--  v176: Echo Raid (item 54133 no chao): linha "echo <unix> x,y,z vista|raiox|fim".
--  O sonar (raio-X, outro andar) mostra uma mensagem no jogo com o bicho e o andar.
--  O botao da HUD agora se chama "Rodada de Exivas".
--  v181: rota nova. Entram Cormaya, Podzilla, Goroma, Gray Island, Quirefang (a pe, pelo vortex) e os tapetes
--  (Farmine, Femor Hills, Kazordoon e Marapur), no fim. Parada nova sem acesso e pulada, a rota continua.
--  v182: entra Krailos, depois de Issavi.
--  v183: Oramond agora e feito saindo de Thais (os outros barcos exigem a quest de Oramond). Se um barco nao levar,
--  a rota tenta chegar por outra cidade em vez de parar.
--  v184: combate do Echo Warden. O ZeroBot 1.9.0.3 conta quem e o chefe e quem sao os guardas (brilho do nome):
--  quando o chefe aparece, ele e todos os guardas vao para o combate ao vivo do site, cada um com a sua cor.
--  v190: passos reais. Anota cada quadrado que voce pisa com a hora (Rede.passos) e manda a lista junto com a
--  posicao, no mesmo envio de antes; o site repete os passos no ritmo certo. Manda tambem a montaria.
--  v189: a echo sem po aparece no site assim que os bichos nascem, como "possivel Warden" (k = 3, e 4 para os outros).
--  Vira vermelho quando a vida confirma, ou some se for echo comum. O diario anota tambem os efeitos do nascimento.
--  v188: conta o dano de todos os bichos da raid (nao so do primeiro), tambem quando estao empilhados no mesmo
--  quadrado ou morrem em poucos golpes; o diario guarda cada golpe na raid e a vida total de quem morreu.
--  v187: a procura do chefe ficou mais leve (so consulta os bichos da raid) e grava menos no diario.
--  v186: no Taleon o ZeroBot nao diz quem e o chefe (devolve sempre 0, conferido em jogo). Agora o logger reconhece
--  sozinho: o chefe e o primeiro bicho que nasce em cima da echo e tem 4x a vida normal. O dano que aparece nas
--  mensagens, comparado com a vida que caiu, mostra isso nos primeiros golpes.
--  v185: o diario das echos guarda o valor cru do brilho, a ficha de cada bicho e as mensagens de dano, e a versao do
--  ZeroBot de cada um vai junto com a posicao (para descobrir por que o chefe nao foi detectado).
--  Sem as DLLs da AchaBixoLibs (ou se elas nao carregarem), usa o HTTP do proprio ZeroBot.
-- =============================================================================

local CFG = {
    TAPETES          = true,   -- v181: no fim da rota, vai ate o tapete de Darashia e faz as 4 paradas de tapete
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
    MAX_DESVIOS      = 2,      -- barco que nao leva: tenta ate 2 caminhos diferentes saindo do mesmo porto
    TENTATIVAS_OPCIONAL = 3,   -- parada nova: depois de 3 pedidos sem viajar, pula e segue a rota
    PULAR_DEPOIS_DE  = 2,      -- a mesma parada falhou em 2 rodadas: nem tenta mais ate recarregar o script
    NPC_RANGE        = 3,
    CHEGADA_RANGE    = 7,
    CHEGADA_SEM_NPC_MS = 3500,
    REPETIR_ACAO_MS  = 600,
    PASSO_TIMEOUT_MS = 6000,
    MOSTRAR_CIDADE   = true,   -- acrescenta ' | Cidade' no fim da linha (o site ignora)
    GRAVAR_SOLTOS    = true,   -- manda tambem os exivas que voce lanca na mao (fora da rota)
    SOLTO_IGNORA_MS  = 4000,   -- ignora respostas que chegam ate 4s depois de um exiva da rota
    MANDAR_POSICAO   = true,   -- manda a posicao do personagem (boneco no site)
    CACAR            = true,   -- olha os endemoniados na tela: avistados, abates e mortes (ranking)
    HP_MORTE         = 35,     -- sumiu da tela com ate 35% de vida (e nao na borda): morreu
    PARTICIPOU_MS    = 60000,  -- atacou ou apanhou do bicho no ultimo minuto: participou do abate
    AVISTADO_MS      = 30000,  -- repete o "avistado" a cada 30 s enquanto o bicho esta na tela
    MANDAR_COMBATE   = true,   -- combate ao vivo: sua vida e a dos endemoniados na tela vao para o site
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
    ECHO_MS          = 500,    -- seu andar a cada 0,5 s; os outros andares, um por vez (medido no jogo: ~1 ms por volta)
    ECHO_REPETE_MS   = 60000,  -- enquanto a echo continua la, avisa o site de novo a cada 1 min
    WARDEN           = true,   -- v184: combate ao vivo do Echo Warden e dos guardas dele (precisa do ZeroBot 1.9.0.3)
    WARDEN_VIDA      = 2.3,    -- v186: vida a partir de 2,3x a do bestiario = chefe (ele tem 4x; os guardas menos de 2x)
    ECHO_POSSIVEL    = true,   -- v189: mostra a echo no site desde o nascimento, antes de saber se tem chefe
    WARDEN_MAX       = 16,     -- quantos bichos do Echo Warden vao para o site (o banco aceita ate 3000 letras)
    WARDEN_LOG       = true,   -- anota em AchaBixoLibs\\echo_log.txt o que o jogo contou de cada Echo Raid (para conferir)
    HUD_X = 65, HUD_Y = 650,
    AVISO_Y = 40,              -- avisos: distancia do topo da tela do jogo
    AVISO_MS = 6000,           -- quanto tempo cada aviso fica na tela
    ECHO_AVISO_MS = 9000,      -- os avisos de Echo Raid ficam mais tempo
    AVISO_FUNDO = 0.35,        -- fundo preto dos avisos: 0 = invisivel, 1 = preto cheio
}

local NPCS = {
    -- v183: de e para Oramond so por Thais; os outros barcos de la exigem a quest
    ['Captain Bluebear']={cidade='Thais',destinos={"Ab'Dendriel",'Carlin','Edron','Liberty Bay','Oramond','Port Hope','Roshamuul','Venore','Yalahar','Svargrond','Krailos'}},
    ['Captain Fearless']={cidade='Venore',destinos={'Thais','Carlin',"Ab'Dendriel",'Port Hope','Edron','Darashia','Liberty Bay','Svargrond','Yalahar','Gray Island','Krailos','Ankrahmun','Issavi'}},
    ['Captain Greyhound']={cidade='Carlin',destinos={'Thais',"Ab'Dendriel",'Venore','Svargrond','Yalahar','Edron'}},
    ['Captain Seagull']={cidade="Ab'Dendriel",destinos={'Thais','Carlin','Venore','Yalahar','Edron','Gray Island'}},
    ['Captain Seahorse']={cidade='Edron',destinos={'Thais','Carlin',"Ab'Dendriel",'Venore','Port Hope','Ankrahmun','Liberty Bay','Cormaya','Gray Island','Krailos','Podzilla'}},
    ['Captain Sinbeard']={cidade='Ankrahmun',destinos={'Darashia','Venore','Liberty Bay','Port Hope','Yalahar','Edron'}},
    ['Petros']={cidade='Darashia',destinos={'Venore','Port Hope','Liberty Bay','Ankrahmun','Yalahar','Krailos','Gray Island','Issavi'}},
    ['Charles']={cidade='Port Hope',destinos={'Thais','Darashia','Venore','Liberty Bay','Ankrahmun','Yalahar','Edron'}},
    ['Jack Fate']={cidade='Liberty Bay',destinos={'Edron','Thais','Venore','Darashia','Ankrahmun','Yalahar','Port Hope','Goroma'}},
    ['Captain Breezelda']={cidade='Svargrond',destinos={'Carlin','Venore','Thais'}},
    ['Captain Harava']={cidade='Issavi',destinos={'Darashia','Krailos','Venore'}},
    ['Captain Pelagia']={cidade='Krailos',destinos={'Venore','Edron','Darashia','Issavi'}},
    ['Captain Chelop']={cidade='Roshamuul',destinos={'Thais'}},
    ['Pemaret']={cidade='Cormaya',destinos={'Edron'}},
    ['Scrutinon']={cidade='Gray Island',destinos={"Ab'Dendriel",'Darashia','Edron','Venore'}},
    ['Captain Gulliver']={cidade='Oramond',destinos={'Thais'}},
    ['Karith']={cidade='Yalahar',destinos={'Thais','Carlin',"Ab'Dendriel",'Ankrahmun','Darashia','Venore','Port Hope','Liberty Bay'}},
    ['Jack Fate - Goroma']={cidade='Goroma',destinos={'Liberty Bay'}},
    -- tapetes: todos vao para todos (so entram aqui os que a rota usa e os que servem para voltar a Ankrahmun)
    ['Chemar']={cidade='Tapete Darashia',destinos={'Farmine','Femor Hills','Kazordoon','Marapur'}},
    ['Melian']={cidade='Farmine',destinos={'Tapete Darashia','Femor Hills','Kazordoon','Marapur'}},
    ['Uzon']={cidade='Femor Hills',destinos={'Tapete Darashia','Farmine','Kazordoon','Marapur'}},
    ['Gewen']={cidade='Kazordoon',destinos={'Tapete Darashia','Farmine','Femor Hills','Marapur'}},
    ['Ziyad']={cidade='Marapur',destinos={'Tapete Darashia','Farmine','Femor Hills','Kazordoon'}},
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
    ['Yalahar']='Karith', ['Goroma']='Jack Fate',
    ['Tapete Darashia']='Chemar', ['Farmine']='Melian', ['Femor Hills']='Uzon',
    ['Kazordoon']='Gewen', ['Marapur']='Ziyad'
}

-- v181: lugares sem capitao. Sai deles a pe (TRECHOS_A_PE).
local SEM_CAPITAO = { ['Podzilla']=true, ['Quirefang']=true }

-- Posicao de chegada (a mesma do servidor). Onde existe, vale ela: o Jack Fate de Goroma e o de
-- Liberty Bay tem o mesmo nome, em Podzilla nao ha capitao e o Scrutinon fica a 7 sqm de onde se chega.
local CHEGADA_POS = {
    ['Yalahar']={x=32816,y=31272,z=6},     ['Goroma']={x=32161,y=32558,z=6},
    ['Liberty Bay']={x=32285,y=32892,z=6}, ['Podzilla']={x=33853,y=32011,z=6},
    ['Gray Island']={x=33196,y=31984,z=7},
}
local SO_POSICAO = { ['Goroma']=true, ['Liberty Bay']=true, ['Podzilla']=true, ['Gray Island']=true }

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
    ['Edron>Podzilla'] = {'hi','gunther','yes'},
}
local PALAVRA = { ['Tapete Darashia']='darashia' }   -- o que se fala para o NPC, quando nao e o nome da cidade

local CAMINHOS = {
    Yalahar = {
        {tipo='porta',  pos={x=32817, y=31275, z=6}, aberta=4911, fechada=4912, lado={x=32817, y=31274, z=6}},
        {tipo='andar',  pos={x=32816, y=31276, z=6}},
        {tipo='escada', pos={x=32815, y=31277, z=6}, id=1968, andar=5},
        {tipo='andar',  pos={x=32816, y=31278, z=5}},
    },
}

-- v181: trechos feitos a pe, de uma parada para outra. Tipos novos:
--   troca = pisa em algo que muda de lugar (escada, buraco, vortex); 'chega' e onde sai
--   corda = sobe pelo buraco com a corda (sem corda na mochila: exani tera)
--   npc   = anda ate ficar perto do NPC
local TRECHOS_A_PE = {
    ['Podzilla>Edron'] = {
        {tipo='escada', pos={x=33863, y=32009, z=6}, id=1948, andar=5, lado={x=33863, y=32010, z=6}},
        {tipo='andar',  pos={x=33861, y=32011, z=5}},
        {tipo='leme',   pos={x=33860, y=32011, z=5}, outra={x=33860, y=32012, z=5}, chega={x=33173, y=31764, z=6}},
    },
    ['Gray Island>Quirefang'] = {
        {tipo='troca',  pos={x=33188, y=31988, z=7}, chega={x=33188, y=31988, z=8}},
        {tipo='troca',  pos={x=33201, y=31977, z=8}, chega={x=33456, y=31346, z=8}, max=12000},
    },
    ['Quirefang>Gray Island'] = {
        {tipo='troca',  pos={x=33457, y=31348, z=8}, chega={x=33199, y=31978, z=8}},
        {tipo='andar',  pos={x=33188, y=31988, z=8}, max=12000},
        {tipo='corda',  pos={x=33188, y=31988, z=8}, andar=7},
        {tipo='npc',    nome='Scrutinon', pos={x=33190, y=31985, z=7}},
    },
    ['Darashia>Tapete Darashia'] = {
        {tipo='troca',  pos={x=33293, y=32473, z=6}, chega={x=33293, y=32473, z=7}},
        {tipo='andar',  pos={x=33265, y=32442, z=7}, max=20000},
        {tipo='troca',  pos={x=33265, y=32441, z=7}, chega={x=33265, y=32440, z=6}},
        {tipo='npc',    nome='Chemar', pos={x=33268, y=32441, z=6}},
    },
    ['Tapete Darashia>Darashia'] = {
        {tipo='troca',  pos={x=33265, y=32441, z=6}, chega={x=33265, y=32442, z=7}},
        {tipo='andar',  pos={x=33293, y=32474, z=7}, max=20000},
        {tipo='escada', pos={x=33293, y=32473, z=7}, id=1948, andar=6},
        {tipo='npc',    nome='Petros', pos={x=33289, y=32480, z=6}},
    },
}
local CORDAS = {3003, 646}   -- rope, elvenhair rope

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

-- =====================================================================
--  Avisos na tela (v178): verde, no topo e no meio da tela do jogo, com um fundo preto transparente.
--  O ZeroBot so deixa item ficar transparente (texto nao): o fundo e uma fileira do item 10802, que e um
--  quadrado preto liso. Tudo aqui deixa o clique passar para o jogo (setPhantom).
-- =====================================================================
local avisoTela
do
    local FUNDO_ID, LADO, ALTURA, MAX, COLUNAS = 10802, 24, 24, 3, 72
    local faixas, ativos = {}, {}
    local function alinha(h, x, y, z)
        h:setPhantom(true); h:setZIndex(z)
        h:setHorizontalAlignment(Enums.HorizontalAlign.Center); h:setVerticalAlignment(Enums.VerticalAlign.Top)
        h:setPos(x, y)
    end
    local function faixa(i)
        local F = faixas[i]; if F then return F end
        local h = HUD.new(0, 0, '', true); h:hide()
        h:setFontSize(10); h:setColor(110, 235, 130)
        alinha(h, 0, CFG.AVISO_Y + (i - 1) * ALTURA + 4, 11)
        F = {h = h, q = {}, y = CFG.AVISO_Y + (i - 1) * ALTURA}; faixas[i] = F
        return F
    end
    local function fundo(F, n)
        for k = 1, math.max(n, #F.q) do
            local q = F.q[k]
            if k > n then q:hide() else
                if not q then
                    q = HUD.new(0, 0, FUNDO_ID, true); F.q[k] = q
                    q:setScale(LADO / 32); q:setOpacity(CFG.AVISO_FUNDO)
                end
                alinha(q, (k - (n + 1) / 2) * LADO, F.y, 10); q:show()
            end
        end
    end
    local function desenha()
        for i = 1, math.max(#ativos, #faixas) do
            local a = ativos[i]
            if a then
                local F = faixa(i)
                if F.txt ~= a.txt then
                    F.txt = a.txt; F.h:setText(a.txt)
                    pcall(fundo, F, math.ceil((#a.txt * 7 + 16) / LADO))     -- sem o fundo o aviso aparece do mesmo jeito
                    F.h:show()
                end
            elseif faixas[i].txt then
                faixas[i].txt = nil; faixas[i].h:hide(); fundo(faixas[i], 0)
            end
        end
    end
    avisoTela = function(msg, dur)
        local ate, linha = now() + (dur or CFG.AVISO_MS), ''
        local function por(l)
            for i, a in ipairs(ativos) do if a.txt == l then table.remove(ativos, i); break end end
            ativos[#ativos + 1] = {txt = l, ate = ate}
        end
        for p in tostring(msg):gmatch('%S+') do                              -- aviso comprido: quebra em linhas
            if linha ~= '' and #linha + #p + 1 > COLUNAS then por(linha); linha = p
            else linha = linha == '' and p or linha..' '..p end
        end
        if linha ~= '' then por(linha) end
        while #ativos > MAX do table.remove(ativos, 1) end
        if not pcall(desenha) and Client and Client.showMessage then pcall(Client.showMessage, msg) end
    end
    Timer('AchaBixoLoggerAvisos', function()
        local t, n = now(), #ativos
        if n == 0 then return end
        for i = n, 1, -1 do if t >= ativos[i].ate then table.remove(ativos, i) end end
        if #ativos ~= n then pcall(desenha) end
    end, 250, true)
end

local function notify(msg)
    print(msg)
    avisoTela((msg:gsub('^AchaBixoLogger: ', 'AchaBixo: ')))
end

local function falasPara(origem, destino)
    return FALAS_ESPECIAIS[origem.cidade..'>'..destino.cidade]
        or {'hi', PALAVRA[destino.cidade] or destino.cidade:lower(), 'yes'}
end

local function construirGrafo()
    local grafo = {}
    for cidade in pairs(ARRIVAL) do grafo[cidade] = {} end
    for cidade in pairs(SEM_CAPITAO) do grafo[cidade] = {} end
    for npc, dados in pairs(NPCS) do
        local origem = dados.cidade
        if grafo[origem] then
            for _, destino in ipairs(dados.destinos) do
                local bloqueada = (FORBIDDEN_ROUTES[origem] or {})[destino]
                if grafo[destino] and not bloqueada then
                    grafo[origem][#grafo[origem]+1] = {cidade=destino,npc=ARRIVAL[destino],origemNpc=npc}
                end
            end
        end
    end
    for trecho in pairs(TRECHOS_A_PE) do
        local de, ate = trecho:match('^(.-)>(.+)$')
        grafo[de][#grafo[de]+1] = {cidade=ate, npc=ARRIVAL[ate]}
    end
    for _, saidas in pairs(grafo) do table.sort(saidas,function(a,b) return a.cidade < b.cidade end) end
    return grafo
end
local GRAFO = construirGrafo()

local personagemAtual   -- definida mais abaixo
local bloqueios = {}   -- v183: bloqueios['Personagem|Krailos>Edron'] = o NPC nao levou; usa outro caminho ate recarregar

local function caminhoAte(origem, destino)
    if origem == destino then return {} end
    local quem = (personagemAtual() or '?')..'|'
    local fila = {{cidade=origem,caminho={}}}
    local vistos = {[origem]=true}
    local indice = 1
    while indice <= #fila do
        local no = fila[indice]; indice = indice + 1
        for _, aresta in ipairs(GRAFO[no.cidade] or {}) do
            if not vistos[aresta.cidade] and not bloqueios[quem..no.cidade..'>'..aresta.cidade] then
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

-- v181: ordem calculada (todas as combinacoes) para o menor tempo: entre dois exivas ha no maximo 2 viagens, o que
-- cabe nos 2 s de espera da magia. Sobra so o tempo das caminhadas. Os tapetes ficam no fim porque ir do barco ao
-- tapete e andar (Darashia e o caminho mais curto), e assim se anda uma vez so.
--   opcional = parada nova: se o NPC nao levar (falta de acesso), pula. exige = so existe se a outra parada foi feita
local PARADAS_FIEND = {
    {cidade='Ankrahmun', exiva=true},
    {cidade='Cormaya', exiva=true, opcional=true},
    {cidade='Podzilla', exiva=true, opcional=true},
    {cidade='Edron', exiva=true},
    {cidade='Gray Island', exiva=true, opcional=true},
    {cidade='Quirefang', exiva=true, opcional=true, exige='Gray Island'},
    {cidade="Ab'Dendriel", exiva=true},
    {cidade='Carlin', exiva=true},
    {cidade='Svargrond', exiva=true},
    {cidade='Venore', exiva=true},
    {cidade='Issavi', exiva=true},
    {cidade='Krailos', exiva=true, opcional=true},
    {cidade='Thais', exiva=true},
    {cidade='Oramond', exiva=true, opcional=true},   -- so o barco de Thais leva quem nao tem a quest de Oramond
    {cidade='Roshamuul', exiva=true},
    {cidade='Yalahar', exiva=true},
    {cidade='Liberty Bay', exiva=true},
    {cidade='Goroma', exiva=true, opcional=true},
    {cidade='Port Hope', exiva=true},
    {cidade='Darashia', exiva=true},
    {cidade='Farmine', exiva=true, opcional=true, tapete=true},
    {cidade='Femor Hills', exiva=true, opcional=true, tapete=true},
    {cidade='Kazordoon', exiva=true, opcional=true, tapete=true},
    {cidade='Marapur', exiva=true, opcional=true, tapete=true},
    {cidade='Tapete Darashia', exiva=false, tapete=true},   -- fim: do lado do barco, pronto para a proxima rodada
}

local falhas = {}   -- falhas['Personagem|Goroma'] = rodadas em que o NPC nao levou

local function trecho(rota, destino, exivaNoDestino, k)
    local caminho = caminhoAte(rota[#rota].cidade, destino)
    if not caminho then return false end
    if #caminho == 0 and exivaNoDestino then rota[#rota].exiva = true end   -- ja esta la (parada anterior pulada)
    for i, passo in ipairs(caminho) do
        rota[#rota+1] = {
            cidade=passo.cidade,
            npc=ARRIVAL[passo.cidade],
            exiva=(i == #caminho and exivaNoDestino or false),
            parada=k,
            chegadaPos=CHEGADA_POS[passo.cidade],
            caminho=(passo.cidade == 'Yalahar' and 'Yalahar' or nil)
        }
    end
    return true
end

-- acrescenta a 'rota' as paradas de 'de' em diante; 'pulada' e a que acabou de falhar
local function completarRota(rota, de, pulada)
    local quem, fora = (personagemAtual() or '?')..'|', {}
    if pulada then fora[pulada] = true end
    for k = de, #PARADAS_FIEND do
        local parada = PARADAS_FIEND[k]
        if parada.opcional and (falhas[quem..parada.cidade] or 0) >= CFG.PULAR_DEPOIS_DE then fora[parada.cidade] = true end
        if parada.exige and fora[parada.exige] then fora[parada.cidade] = true end
        if parada.tapete and not CFG.TAPETES then fora[parada.cidade] = true end
        if not fora[parada.cidade] and not trecho(rota, parada.cidade, parada.exiva, k) then
            return nil, 'nao existe rota de '..rota[#rota].cidade..' ate '..parada.cidade
        end
    end
    return rota
end

local function montarRota(inicio, somenteAteAnk)
    if not ARRIVAL[inicio] then return nil end
    local rota = {{cidade=inicio,npc=ARRIVAL[inicio],exiva=false}}
    if somenteAteAnk then
        if not trecho(rota, 'Ankrahmun', false) then
            return nil, 'nao existe rota de '..inicio..' ate Ankrahmun'
        end
        return rota
    end
    if inicio ~= 'Ankrahmun' then return nil, 'o roteiro oficial precisa comecar em Ankrahmun' end
    rota[1].exiva = true
    return completarRota(rota, 2)
end

local CAPITAO = {}
for _, porto in ipairs(PORT_LIST) do CAPITAO[porto.npc:lower()] = true end
local function detectarPorto()
    local p = playerPos()
    if not p then return nil end
    local perto = {}
    for _, id in ipairs(Map.getCreatureIds(true, false) or {}) do
        local c = Creature.new(id); local n = (c:getName() or ''):lower()
        if CAPITAO[n] and dist(p, c:getPosition()) <= CFG.NPC_RANGE then perto[n] = true end
    end
    for _, porto in ipairs(PORT_LIST) do
        if perto[porto.npc:lower()] then

            local lugar = porto.npc == 'Jack Fate' and CHEGADA_POS[porto.cidade]   -- dois Jack Fate: vale o lugar
            if not lugar or dist(p,lugar) <= 12 then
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
    arquivoResultado = 'log'
end

-- Cada linha vai para o site com o personagem certo: com varios clientes abertos, cada
-- linha vai com o nome certo. O nome e relido a cada
-- 3 s (trocou de personagem no mesmo cliente: passa a mandar com o novo).
local nomeChar, nomeCharEm = nil, -1e9
personagemAtual = function()
    local t = now()
    if nomeChar and t - nomeCharEm < 3000 then return nomeChar end
    nomeCharEm = t
    local ok, nome = pcall(function() local c = Creature.new(Player.getId()); return c and c:getName() end)
    if ok and type(nome) == 'string' and nome ~= '' then nomeChar = nome end
    return nomeChar
end
local TIPOS_ARQ = { log = true, pos = true, abates = true, combate = true }   -- o que vai para o site

local rodada = 0
local resultados = {}

-- formato do site: "x,y,z AAAA-MM-DD HH:MM:SS mensagem"
local function formatarLinha(r)
    local p = r.pos or {x=0, y=0, z=0}
    local linha = string.format('%d,%d,%d %s %s', p.x, p.y, p.z, r.hora, r.texto)
    if CFG.MOSTRAR_CIDADE then linha = linha..' | '..r.cidade end
    return linha
end

local function totalLinhas()
    local n = 0
    for _, r in ipairs(resultados) do
        if r.rodada == rodada and not r.semResposta then n = n + 1 end
    end
    return n
end

-- =====================================================================
--  REDE (v177): o logger manda tudo direto para o site, sem ponte.
--  Usa as bibliotecas de Scripts\AchaBixoLibs (luasocket + luasec, HTTPS). Nada aqui espera parado:
--  cada volta do Timer faz um pedacinho da conversa. O que ainda nao foi mandado (sem internet)
--  fica em AchaBixoLibs\fila-<Personagem>.txt e vai quando a conexao voltar, mesmo reabrindo o jogo.
--  Configuracao: Scripts\AchaBixoLibs\config.txt (vem no zip do site, ja ligada a sua conta).
-- =====================================================================
local Rede = {versao = LOGGER_VERSAO, avisoHud = nil}
do
    local socket, ssl, ctx
    local pastaA = scriptsDir        -- o Windows carrega DLL pelo nome antigo (ANSI) da pasta
    pcall(function() pastaA = Engine.getScriptsDirectory() end)
    if type(pastaA) ~= 'string' or pastaA == '' then pastaA = scriptsDir or '' end
    if pastaA ~= '' and not pastaA:match('[\\/]$') then pastaA = pastaA..'\\' end
    local LIBS = pastaA..'AchaBixoLibs\\'
    local cfg = {}
    local SITE_HOST, SITE_LUA = 'pedro-manini.github.io', '/AchaBixo/logger/AchaBixoLogger_v2.lua'

    local function lerArquivo(cam)
        local ok, f = pcall(io.open, cam, 'rb'); if not ok or not f then return nil end
        local s = f:read('*a'); f:close(); return s
    end
    local function escrever(cam, txt, modo)
        local ok, f = pcall(io.open, cam, modo or 'wb'); if not ok or not f then return false end
        local w = f:write(txt); f:close(); return w and true or false
    end

    -- avisos: na tela do jogo (no maximo 1 igual a cada 5 min) e na janela de Debug
    local avisou = {}
    local function avisar(txt, naTela)
        local t = now()
        if avisou[txt] and t - avisou[txt] < 300000 then return end
        avisou[txt] = t
        print('AchaBixoLogger [site] '..txt)
        if naTela then avisoTela('AchaBixo: '..txt) end
    end
    local function problema(txt) Rede.avisoHud = txt; if txt then avisar(txt, true) end end

    -- ---------- texto -> JSON (so UTF-8 valido; byte solto vira a letra latina dele) ----------
    local function utf8ok(s)
        if not s:find('[\128-\255]') then return s end
        local out, i, n = {}, 1, #s
        while i <= n do
            local b = s:byte(i)
            local tam = b < 128 and 1 or (b >= 194 and b < 224) and 2 or (b >= 224 and b < 240) and 3 or (b >= 240 and b < 245) and 4 or 0
            local pedaco = tam > 0 and s:sub(i, i + tam - 1) or ''
            if tam == 1 or (tam > 1 and #pedaco == tam and not pedaco:sub(2):find('[^\128-\191]')) then
                out[#out + 1] = pedaco; i = i + tam
            else
                if b >= 160 then out[#out + 1] = string.char(192 + math.floor(b / 64), 128 + b % 64) end
                i = i + 1
            end
        end
        return table.concat(out)
    end
    local function J(v)
        return '"'..(utf8ok(tostring(v)):gsub('[%c"\\]', function(c)
            if c == '"' then return '\\"' elseif c == '\\' then return '\\\\' end
            return ' '
        end))..'"'
    end
    local function iso(unix) return '"'..os.date('!%Y-%m-%dT%H:%M:%SZ', tonumber(unix))..'"' end

    -- ---------- conexao HTTPS que nunca espera ----------
    local function esperando(e) return e == 'wantread' or e == 'wantwrite' or e == 'timeout' end
    -- resposta inteira? devolve codigo, corpo, cabecalho
    local function resposta(b, fechou)
        local fim = select(2, b:find('\r\n\r\n', 1, true)); if not fim then return nil end
        local cab = b:sub(1, fim):lower()
        local cod = tonumber(cab:match('^http/%d%.%d (%d+)')); if not cod then return 0, '', 'connection: close' end
        if cod == 204 or cod == 304 then return cod, '', cab end
        local tam = tonumber(cab:match('\r\ncontent%-length:%s*(%d+)'))
        if tam then if #b >= fim + tam then return cod, b:sub(fim + 1, fim + tam), cab end return nil end
        if cab:find('\r\ntransfer%-encoding:%s*chunked') then
            local p, partes = fim + 1, {}
            while true do
                local a, z, hex = b:find('^(%x+)[^\r\n]*\r\n', p); if not a then return nil end
                local n = tonumber(hex, 16)
                if n == 0 then if b:find('\r\n\r\n', z - 1, true) then return cod, table.concat(partes), cab end return nil end
                if #b < z + n + 2 then return nil end
                partes[#partes + 1] = b:sub(z + 1, z + n); p = z + n + 3
            end
        end
        if fechou then return cod, b:sub(fim + 1), cab..'\r\nconnection: close' end
        return nil
    end
    -- o certificado (ja conferido com a lista da Mozilla) e mesmo deste endereco?
    local function certificadoDe(s, host)
        if not s:getpeerverification() then return false end
        local cert = s:getpeercertificate(); if not cert then return false end
        for _, e in pairs(cert:extensions() or {}) do
            if type(e) == 'table' and type(e.dNSName) == 'table' then
                for _, n in ipairs(e.dNSName) do
                    n = n:lower()
                    if n == host or (n:sub(1, 2) == '*.' and host:match('^[^.]+(%..+)$') == n:sub(2)) then return true end
                end
            end
        end
        return false
    end
    -- ---------- endereco do site sem esperar (v180) ----------
    -- O socket.dns.toip para o script inteiro (ate 10 s por endereco) quando a internet esta ruim. Aqui a pergunta
    -- vai por UDP e a resposta e olhada nas voltas seguintes. Ninguem respondeu: usa o ultimo endereco que
    -- funcionou (AchaBixoLibs\\ip.txt). O certificado e conferido depois, entao endereco falso nao passa.
    local DNS_SERV, DNS_MS = {'1.1.1.1', '8.8.8.8', '9.9.9.9'}, 1500
    local ARQ_IP = LIBS..'ip.txt'
    local function ipGuardado(host)
        for h, ip in (lerArquivo(ARQ_IP) or ''):gmatch('([%w%.%-]+)=([%d%.]+)') do if h == host then return ip end end
    end
    local function guardaIp(host, ip)
        if ipGuardado(host) == ip then return end
        local linhas = {}
        for h, v in (lerArquivo(ARQ_IP) or ''):gmatch('([%w%.%-]+)=([%d%.]+)') do if h ~= host then linhas[#linhas + 1] = h..'='..v end end
        linhas[#linhas + 1] = host..'='..ip
        escrever(ARQ_IP, table.concat(linhas, '\r\n')..'\r\n')
    end
    local function dnsPergunta(host, id)
        return string.char(math.floor(id / 256), id % 256, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0)
            ..host:gsub('([^.]+)%.?', function(p) return string.char(#p)..p end)..'\0\0\1\0\1'
    end
    -- nil = resposta que nao serve; senao a lista de enderecos
    local function dnsResposta(d, id)
        local function n16(p) local a, b = d:byte(p, p + 1); return b and a * 256 + b or nil end
        if #d < 12 or n16(1) ~= id or d:byte(3) < 128 or d:byte(4) % 16 ~= 0 then return nil end
        local function pulaNome(p)
            while true do
                local n = d:byte(p); if not n then return nil end
                if n == 0 then return p + 1 elseif n >= 192 then return p + 2 end
                p = p + n + 1
            end
        end
        local p, ips = 13, {}
        for _ = 1, n16(5) do p = pulaNome(p); if not p then return nil end p = p + 4 end
        for _ = 1, n16(7) do
            p = pulaNome(p); local tam = p and n16(p + 8); if not tam then break end
            if n16(p) == 1 and tam == 4 and #d >= p + 13 then ips[#ips + 1] = table.concat({d:byte(p + 10, p + 13)}, '.') end
            p = p + 10 + tam
        end
        return #ips > 0 and ips or nil
    end
    local function Conexao(host, porta)
        local C = {fase = 'fechado', livreDesde = 0, proximo = 0, falhas = 0, ips = nil, vez = 0}
        local s, desde, env, buf, pedido, usada, dnsId, dnsVez, dnsEm
        local function fechar() if s then pcall(function() s:close() end) end s, C.fase = nil, 'fechado' end
        -- caiu: a conexao velha pode ter sido fechada pelo site entre dois pedidos (normal). Nesse caso
        -- tenta de novo na hora; se nao, espera cada vez mais (ate 30 s).
        local function caiu(erro)
            local reaproveitada = usada and pedido and pedido.tentou == 0 and buf == ''
            fechar()
            if reaproveitada then pedido.tentou = 1; C.proximo = 0; return end
            C.falhas = C.falhas + 1; C.erro = tostring(erro)
            C.proximo = now() + math.min(30000, 1000 * 2 ^ math.min(5, C.falhas))
            if C.falhas % 4 == 0 then C.ips = nil end       -- procura o endereco de novo
            local p = pedido; pedido = nil
            if p then pcall(p.cb, nil, C.erro) end
        end
        C.fechar = fechar
        function C.ocupada() return pedido ~= nil end
        function C.pronta() return not pedido and now() >= C.proximo end
        function C.pedir(txt, cb, prazo) pedido = {txt = txt, cb = cb, prazo = prazo or 15000, tentou = 0} end
        local function passo()
            local t = now()
            if C.fase ~= 'fechado' and C.fase ~= 'livre' and t - desde > (pedido and pedido.prazo or 15000) then return caiu('demorou demais') end
            if C.fase == 'fechado' then
                if not pedido or t < C.proximo then return end
                if not C.ips then
                    desde, buf, usada, dnsVez, C.fase = t, '', false, 0, 'dns'
                    return
                end
                C.vez = C.vez % #C.ips + 1
                local e; s, e = socket.tcp(); if not s then return caiu(e) end
                s:settimeout(0); pcall(s.setoption, s, 'tcp-nodelay', true)
                desde, buf, env, usada = t, '', 0, false
                local ok, er = s:connect(C.ips[C.vez], porta or 443)
                if not ok and er ~= 'timeout' and er ~= 'Operation already in progress' then return caiu(er) end
                C.fase = 'conectando'
            elseif C.fase == 'dns' then
                if s then
                    local d = s:receive()
                    local lista = d and dnsResposta(d, dnsId)
                    if lista then
                        s:close(); s, C.ips, C.vez, C.fase = nil, lista, 0, 'fechado'
                        return
                    end
                    if t - dnsEm < DNS_MS then return end
                    s:close(); s = nil
                end
                dnsVez = dnsVez + 1
                if dnsVez > #DNS_SERV then
                    local ip = ipGuardado(host)
                    if ip then C.ips, C.vez, C.fase = {ip}, 0, 'fechado'; return end
                    -- rede que barra a pergunta e PC sem endereco guardado: so aqui usa o jeito do Windows,
                    -- que pode esperar, e so em area protegida
                    if not (Rede.naPZ and Rede.naPZ()) then return caiu('sem internet') end
                    local _, info = socket.dns.toip(host)
                    local lista = type(info) == 'table' and info.ip or nil
                    if type(lista) ~= 'table' or #lista == 0 then return caiu('sem internet') end
                    C.ips, C.vez, C.fase = lista, 0, 'fechado'; return
                end
                dnsId, dnsEm = math.random(0, 65535), t
                s = (socket.udp4 or socket.udp)(); if not s then return end
                s:settimeout(0)
                if s:setpeername(DNS_SERV[dnsVez], 53) then s:send((dnsPergunta(host, dnsId))) else dnsEm = -1e9 end
            elseif C.fase == 'conectando' then
                local _, w = socket.select(nil, {s}, 0)
                if not w or not w[1] then if t - desde > 8000 then caiu('o site nao respondeu') end return end
                if not s:getpeername() then return caiu('nao conectou') end
                local n, e = ssl.wrap(s, ctx); if not n then return caiu(e) end
                s = n; s:settimeout(0); s:sni(host); C.fase = 'tls'
            elseif C.fase == 'tls' then
                local ok, e = s:dohandshake()
                if ok then
                    if not certificadoDe(s, host) then return caiu('certificado de outro site') end
                    C.fase = 'livre'; pcall(guardaIp, host, C.ips[C.vez])
                elseif not esperando(e) then return caiu(e) end
            elseif C.fase == 'livre' then
                if not pedido then return end
                desde, env, buf, C.fase = t, 0, '', 'enviando'
            elseif C.fase == 'enviando' then
                local n, e, parcial = s:send(pedido.txt, env + 1)
                if n then C.fase = 'lendo' elseif esperando(e) then env = math.max(env, parcial or 0) else return caiu(e) end
            elseif C.fase == 'lendo' then
                local d, e, parcial = s:receive(16384)
                local novo = d or parcial or ''
                if novo ~= '' then buf = buf..novo end
                local fechou = not d and not esperando(e)
                local cod, corpo, cab
                if novo ~= '' or fechou then cod, corpo, cab = resposta(buf, fechou) end
                if cod then
                    local p = pedido; pedido = nil
                    usada, C.falhas, C.proximo, C.fase = true, 0, 0, 'livre'
                    if fechou or cab:find('\r\nconnection:%s*close') then fechar() end
                    p.cb(cod, corpo, cab)
                elseif fechou then return caiu(e) end
            end
        end
        function C.passo()
            for _ = 1, 4 do                          -- varios pedacinhos por volta, enquanto anda
                local f = C.fase
                local ok, e = pcall(passo)
                if not ok then caiu(e) end
                if C.fase == f then return end
            end
        end
        return C
    end

    -- ---------- HTTP do proprio ZeroBot (v184, 1.9.0.3 em diante): so quando nao ha DLL ----------
    -- HTTP.post para o script ate a resposta chegar (ate 8 s com a internet ruim; o jogo continua). Por isso as DLLs
    -- seguem na frente. Aqui os pedidos sao mais espacados e, com a internet ruim, nada e mandado no meio da rota.
    local function temNativo() return type(HTTP) == 'table' and type(HTTP.get) == 'function' and type(HTTP.post) == 'function' end
    local function ConexaoNativa(host)
        local C = {fase = 'livre', proximo = 0, falhas = 0}
        local pedido
        function C.fechar() end
        function C.ocupada() return pedido ~= nil end
        function C.pronta() return not pedido and now() >= C.proximo end
        function C.pedir(txt, cb) pedido = {txt = txt, cb = cb} end
        function C.passo()
            if not pedido or now() < C.proximo then return end
            if C.falhas > 0 and Rede.naRota and Rede.naRota() then return end
            local p = pedido; pedido = nil
            local fim = select(2, p.txt:find('\r\n\r\n', 1, true))
            local metodo, cam = p.txt:match('^(%u+) (%S+)')
            local cabs = {}
            for k, v in p.txt:sub(1, fim):gmatch('\r\n([%w%-]+): ([^\r\n]*)') do
                local b = k:lower()
                if b ~= 'host' and b ~= 'content-length' and b ~= 'connection' then cabs[k] = v end
            end
            local url = 'https://'..host..cam
            local ok, R
            if metodo == 'POST' then ok, R = pcall(HTTP.post, url, p.txt:sub(fim + 1), cabs) else ok, R = pcall(HTTP.get, url, cabs) end
            local cod = ok and type(R) == 'table' and tonumber(R.status) or 0
            if cod > 0 then
                C.falhas, C.proximo = 0, 0
                p.cb(cod, tostring(R.body or ''), '')
            else
                C.falhas = C.falhas + 1
                C.erro = tostring(ok and type(R) == 'table' and R.error or R)
                C.proximo = now() + math.min(60000, 2500 * 2 ^ math.min(5, C.falhas))
                pcall(p.cb, nil, C.erro)
            end
        end
        return C
    end
    local function abreConexao(host) return socket and Conexao(host) or ConexaoNativa(host) end

    -- v184: diario das Echo Raids, para conferir o que o ZeroBot conta do chefe e dos guardas
    function Rede.anotaEcho(txt)
        local arq = LIBS..'echo_log.txt'
        local ok, f = pcall(io.open, arq, 'ab'); if not ok or not f then return end
        if (f:seek('end') or 0) < 1500000 then f:write(os.date('%d/%m %H:%M:%S')..' '..txt..'\r\n') end
        f:close()
    end

    -- ---------- filas: uma por personagem ----------
    local sets, atual = {}, nil
    local MAX_FILA = 3000
    local function arqFila(k) return LIBS..'fila-'..k..'.txt' end
    local function setDe(nome)
        local k = nome:gsub('[^%w]', '_')
        local S = sets[k]
        if not S then
            S = {k = k, nome = nome, ex = {}, caca = {}, velhas = {}, exEspera = 0, cacaEspera = 0, noDisco = 0, novas = {}, tirou = false, salvouEm = 0,
                 posEnvEm = -1e9, posEspera = 0, cmb = '', cmbEm = -1e9, cmbEnvEm = -1e9, cmbEspera = 0}
            sets[k] = S
            -- o que sobrou da ultima vez (fechou o jogo sem internet)
            local txt = lerArquivo(arqFila(k))
            if txt and #txt < 4 * 1024 * 1024 then
                for l in txt:gmatch('[^\r\n]+') do
                    local q = l:match('^exiva ') and S.ex or S.velhas
                    q[#q + 1] = {l = l, disco = true}; S.noDisco = S.noDisco + 1
                end
                if S.noDisco > 0 then avisar(S.noDisco..' envios guardados de antes: mandando agora.') end
            end
        end
        S.nome = nome; atual = S
        return S
    end
    local function salvar(S, ja)
        local t = now()
        if not ja and t - S.salvouEm < 2000 then return end
        if S.tirou and (ja or #S.ex + #S.caca + #S.velhas == 0 or t - S.salvouEm >= 10000) then
            if S.noDisco > 0 or #S.novas > 0 then
                local linhas = {}
                for _, q in ipairs({S.velhas, S.caca, S.ex}) do for _, it in ipairs(q) do linhas[#linhas + 1] = it.l; it.disco = true end end
                if S.noDisco > 0 or #linhas > 0 then
                    if escrever(arqFila(S.k), #linhas > 0 and table.concat(linhas, '\n')..'\n' or '') then S.noDisco = #linhas end
                end
            end
            S.tirou, S.novas, S.salvouEm = false, {}, t
        elseif #S.novas > 0 then
            local linhas = {}
            for _, it in ipairs(S.novas) do if not it.foi then linhas[#linhas + 1] = it.l end end
            if #linhas > 0 and escrever(arqFila(S.k), table.concat(linhas, '\n')..'\n', 'ab') then
                S.noDisco = S.noDisco + #linhas
                for _, it in ipairs(S.novas) do it.disco = true end
            end
            S.novas, S.salvouEm = {}, t
        end
    end
    local function por(S, q, linha)
        local it = {l = linha}
        q[#q + 1] = it; S.novas[#S.novas + 1] = it
        if #q > MAX_FILA then table.remove(q, 1).foi = true; S.tirou = true end
    end
    local function tirar(S, q)
        local it = table.remove(q, 1); it.foi = true
        if it.disco then S.tirou = true end
    end

    -- ---------- cada linha vira uma chamada do banco: nome, json, validade em segundos ----------
    local LIXO = false
    local function traduz(S, l, chave)
        local cab = '{"p_chave":'..J(chave)
        local quem = ',"p_nome":'..J(S.nome)
        local tipo, u, resto = l:match('^(%a+) (%d+) (.*)$')
        if not tipo then return LIXO end
        local function xyz(s) return s:match('^(%d+),(%d+),(%d+)%s*(.*)$') end
        if tipo == 'exiva' then
            local x, y, z, msg = xyz(resto); if not x then return LIXO end
            msg = msg:gsub('^%d%d%d%d%-%d%d%-%d%d %d%d:%d%d:%d%d%s+', ''):gsub('%s+|%s+[^|]*$', '')
            return 'enviar_exiva', cab..',"p_x":'..x..',"p_y":'..y..',"p_z":'..z..',"p_mensagem":'..J(msg)..',"p_jogo_em":'..iso(u)..quem..'}', 90 * 60, u
        elseif tipo == 'varre' then
            local z, pts = resto:match('^(%d+)%s+(.+)$'); if not z then return LIXO end
            local v = {}; for x, y in pts:gmatch('(%d+),(%d+)') do v[#v + 1] = x; v[#v + 1] = y end
            if #v < 2 then return LIXO end
            return 'registrar_varredura', cab..quem..',"p_z":'..z..',"p_pontos":['..table.concat(v, ',')..'],"p_quando":'..iso(u)..'}', 20 * 60, u
        elseif tipo == 'spawn' then
            local z, pts, m = resto:match('^(%d+)%s+(.-)%s+|%s*(.-)%s*$'); if not z or m == '' then return LIXO end
            local v = {}; for a, b, c in pts:gmatch('(%d+),(%d+),(%d+)') do v[#v + 1] = a; v[#v + 1] = b; v[#v + 1] = c end
            if #v < 3 then return LIXO end
            return 'registrar_spawns', cab..',"p_monstro":'..J(m)..',"p_z":'..z..',"p_pontos":['..table.concat(v, ',')..']}', 6 * 86400, u
        elseif tipo == 'aparencia' then
            local a, b, c, d, e, f, m = resto:match('^%d+%s+(%d+),(%d+),(%d+),(%d+),(%d+),(%d+)%s+(.-)%s*$'); if not a then return LIXO end
            return 'registrar_aparencia', cab..',"p_monstro":'..J(m)..',"p_aparencia":{"type":'..a..',"head":'..b..',"body":'..c..',"legs":'..d..',"feet":'..e..',"addons":'..f..'}}', 6 * 86400, u
        elseif tipo == 'echo' then
            local x, y, z, como = xyz(resto); if not x then return LIXO end
            return 'registrar_echo', cab..quem..',"p_x":'..x..',"p_y":'..y..',"p_z":'..z..',"p_raiox":'..tostring(como == 'raiox')..',"p_fim":'..tostring(como == 'fim')..',"p_quando":'..iso(u)..'}', 30 * 60, u
        end
        local id, onde = resto:match('^(%d+)%s+(.*)$'); if not id then return LIXO end
        local x, y, z, m = xyz(onde); if not x then return LIXO end
        if tipo == 'rip' then
            return 'registrar_rip', cab..quem..',"p_monstro":'..J(m)..',"p_criatura":'..id..',"p_x":'..x..',"p_y":'..y..',"p_z":'..z..',"p_quando":'..iso(u)..'}', 6 * 86400, u
        end
        if tipo ~= 'avistado' and tipo ~= 'detectado' and tipo ~= 'abate' and tipo ~= 'morte' then return LIXO end
        local papel = m:match('^(loot)%s') or m:match('^(ajudou)%s')
        if papel then m = m:gsub('^%a+%s+', '', 1) end
        local loot; local a, b = m:match('^(.-)%s+|%s*(.-)%s*$'); if a then m, loot = a, b end
        local val = 6 * 86400
        if tipo == 'avistado' or tipo == 'detectado' then val = 20 * 60 end
        if tipo == 'detectado' then tipo, papel = 'avistado', 'raiox' end
        return 'registrar_cacada', cab..quem..',"p_tipo":'..J(tipo)..',"p_criatura":'..id..',"p_monstro":'..J(m)..',"p_x":'..x..',"p_y":'..y..',"p_z":'..z
            ..',"p_papel":'..(papel and J(papel) or 'null')..',"p_quando":'..iso(u)..',"p_loot":'..(loot and J(loot) or 'null')..'}', val, u
    end

    -- ---------- envio ----------
    local api, chave, bloqueadoAte, olhando, conectou
    local atu = {em = now() + 15000, con = nil}
    local function rpc(nome, json, cb)
        api.pedir('POST /rest/v1/rpc/'..nome..' HTTP/1.1\r\nHost: '..cfg.host..'\r\napikey: '..cfg.SUPABASE_KEY
            ..'\r\nx-logger-versao: '..LOGGER_VERSAO..'\r\nContent-Type: application/json; charset=utf-8\r\nAccept: application/json\r\nConnection: keep-alive\r\nContent-Length: '
            ..#json..'\r\n\r\n'..json, function(cod, corpo)
            if not cod then
                if api.falhas >= 3 then problema('sem conexao com o site ('..tostring(corpo)..'). Nada se perde: mando quando voltar.') end
                return cb('rede')
            end
            if cod >= 200 and cod < 300 then
                if not conectou then conectou = true; avisar('conectado, mandando direto (logger v'..LOGGER_VERSAO..').', not atu.anunciou) end
                Rede.avisoHud, atu.pedidoEm = nil, nil
                return cb('ok', corpo)
            end
            corpo = tostring(corpo)
            local low = corpo:lower()
            if low:find('ponte bloqueada', 1, true) or low:find('chave invalida', 1, true) or low:find('ponte nao pareada', 1, true) then
                bloqueadoAte = now() + 30000
                if low:find('desatualizad', 1, true) then
                    -- procura a versao nova calado; so avisa se em 10 min ela nao entrou
                    atu.pedidoEm = atu.pedidoEm or now(); avisar('o site pede o logger novo, procurando.')
                    if now() - atu.pedidoEm > 600000 then problema('o site pede o logger novo. Entre em area protegida para ele se atualizar, ou baixe o zip no site.') end
                    if atu.em - now() > 60000 then atu.em = now() end
                elseif low:find('ponte bloqueada', 1, true) then problema('sua conta no site esta bloqueada ou ainda nao foi aprovada.')
                else problema('o site nao reconheceu este PC. Baixe o zip de novo no site (menu da conta).') end
                return cb('rede')
            end
            if cod >= 500 or cod == 408 or cod == 429 or cod == 0 then bloqueadoAte = now() + 3000; return cb('rede') end
            if low:find('muitos envios', 1, true) then return cb('calma') end
            avisar(nome..' recusado pelo site ('..cod..'): '..corpo:sub(1, 160))
            cb('nao')
        end)
    end
    local function contaOlhando(corpo) olhando = tonumber((tostring(corpo):match('^%s*(%d+)%s*$'))) or 1 end

    local function mandaFila(S, q, campo, espera)
        while q[1] do
            local nome, json, validade, u = traduz(S, q[1].l, chave)
            if not nome or os.time() - tonumber(u) > validade then tirar(S, q)     -- lixo ou velho demais: pula
            else
                rpc(nome, json, function(r)
                    if r == 'ok' or r == 'nao' then tirar(S, q) elseif r == 'calma' then S[campo] = now() + espera end
                end)
                return true
            end
        end
    end
    -- ---------- passos (v190): cada quadrado pisado, com a hora em centesimos de segundo ----------
    -- Texto: "agora;x,y,z;quanto tempo atras foi o 1o passo;passos". x,y,z = onde estava antes do 1o passo da lista.
    -- Passo = letra da direcao (a = norte, no sentido do relogio, ate h) + tempo desde o passo anterior.
    -- Pulo (escada, barco, teleporte) = jx,y,z. + tempo. O site descarta os passos que ja recebeu.
    local P = {id = nil, l = {}, cam = true, ruim = 0}
    local LETRA = {['0,-1']='a', ['1,-1']='b', ['1,0']='c', ['1,1']='d', ['0,1']='e', ['-1,1']='f', ['-1,0']='g', ['-1,-1']='h'}
    function Rede.olhaPasso()
        local id = Player.getId(); if not id or id == 0 then P.id = nil; return end
        local t = math.floor(now() / 10)
        local p = P.cam and Map.getCameraPosition and Map.getCameraPosition()
        if type(p) ~= 'table' or not p.x or p.x == 0 then p = playerPos() end
        if not p or not p.x or p.x == 0 then return end
        if id ~= P.id then P.id, P.l = id, {{t = t, x = p.x, y = p.y, z = p.z}}; return end
        local u = P.l[#P.l]
        if p.x == u.x and p.y == u.y and p.z == u.z then return end
        P.l[#P.l + 1] = {t = math.max(t, u.t + 1), x = p.x, y = p.y, z = p.z}
        if #P.l > 80 then table.remove(P.l, 1) end
    end
    -- a cada 0,5 s: parado ha 1 s e a camera diz outro lugar que o personagem = camera nao serve, usa o personagem
    function Rede.confereCamera(p)
        local u = P.l[#P.l]
        if not P.cam or not u or not p or now() / 10 - u.t < 100 then return end
        if p.x == u.x and p.y == u.y and p.z == u.z then P.ruim = 0; return end
        P.ruim = P.ruim + 1
        if P.ruim >= 3 then P.cam = false end
    end
    function Rede.cameraOk() return P.cam and Map.getCameraPosition and 1 or 0 end
    local function textoPassos(S)
        local n = #P.l; if n == 0 then return nil end
        local t = math.floor(now() / 10)
        local desde, i = math.min(t - 350, S.psOk or t), n + 1
        while i > 2 and P.l[i - 1].t > desde and n - i < 40 do i = i - 1 end
        while true do
            local b, partes = P.l[math.min(i - 1, n)], {}
            for k = i, n do
                local a, q = P.l[k - 1], P.l[k]
                local d = k > i and q.t - a.t or ''
                local l = a.z == q.z and LETRA[(q.x - a.x)..','..(q.y - a.y)]
                partes[#partes + 1] = l and l..d or 'j'..q.x..','..q.y..','..q.z..'.'..d
            end
            local txt = t..';'..b.x..','..b.y..','..b.z..';'..(i <= n and t - P.l[i].t or '')..';'..table.concat(partes)
            if #txt <= 230 or i > n then return txt, P.l[n].t end      -- o banco aceita 600 letras na ficha inteira
            i = i + 5
        end
    end
    local function mandaCombate(S, t)
        if t < S.cmbEspera then return end
        local j = (t - S.cmbEm <= 6000) and S.cmb or ''             -- 6 s sem novidade: acabou
        local desde = t - S.cmbEnvEm
        if j == (S.cmbUlt or '') then if j == '' or desde < 4000 then return end
        elseif j ~= '' and desde < (olhando > 0 and (socket and 450 or 1500) or 5000) then return end
        S.cmbEnvEm = t
        local ps, psT = textoPassos(S)
        local manda = (ps and j:sub(1, 1) == '{') and '{"ps":"'..ps..'",'..j:sub(2) or j
        rpc('atualizar_combate', '{"p_chave":'..J(chave)..',"p_nome":'..J(S.nome)..',"p_estado":'..(j ~= '' and utf8ok(manda) or 'null')..'}', function(r, corpo)
            if r == 'ok' then S.cmbUlt = j; if manda ~= j then S.psOk = psT end contaOlhando(corpo) else S.cmbEspera = now() + (r == 'nao' and 60000 or 3000) end
        end)
        return true
    end
    local function mandaPosicao(S, t)
        local p = S.pos; if not p or t - p.em > 15000 or t < S.posEspera then return end
        local desde = t - S.posEnvEm
        if not (desde >= 10000 or ((p.txt ~= S.posUlt or (S.psOk and P.l[#P.l] and P.l[#P.l].t > S.psOk)) and olhando > 0 and desde >= (socket and 1500 or 3000))) then return end
        S.posEnvEm = t
        local ps, psT = textoPassos(S)
        local json = (ps and p.json:sub(-1) == '}') and p.json:sub(1, -2)..',"ps":"'..ps..'"}' or p.json
        rpc('atualizar_jogador', '{"p_chave":'..J(chave)..',"p_nome":'..J(S.nome)..json..'}', function(r, corpo)
            if r == 'ok' then S.posUlt = p.txt; if json ~= p.json then S.psOk = psT end contaOlhando(corpo) else S.posEspera = now() + 5000 end
        end)
        return true
    end
    local function escolhe()
        local t = now()
        if not api.pronta() or t < bloqueadoAte then return end
        if atual and (mandaCombate(atual, t) or mandaPosicao(atual, t)) then return end
        for _, S in pairs(sets) do if t >= S.exEspera and mandaFila(S, S.ex, 'exEspera', 5000) then return end end
        for _, S in pairs(sets) do
            if t >= S.cacaEspera and (mandaFila(S, S.caca, 'cacaEspera', 20000) or mandaFila(S, S.velhas, 'cacaEspera', 20000)) then return end
        end
    end

    -- ---------- atualizacao: o logger se troca sozinho ----------
    -- A cada 30 min olha o comeco do arquivo publicado no site (200 bytes). Versao maior: baixa inteiro, confere
    -- e troca o arquivo da pasta Scripts. Depois recarrega sozinho, so com a rota parada e sem endemoniado na tela.
    local NOME_LUA = 'AchaBixoLogger_v2.lua'
    local function versaoDe(txt) return tonumber((txt or ''):match('LOGGER_VERSAO%s*=%s*(%d+)')) or 0 end
    local function pegaLua(faixa, cb)
        atu.con = atu.con or abreConexao(SITE_HOST)
        atu.con.pedir('GET '..SITE_LUA..'?v='..os.time()..' HTTP/1.1\r\nHost: '..SITE_HOST..'\r\nUser-Agent: AchaBixoLogger\r\nAccept-Encoding: identity\r\n'
            ..(faixa and 'Range: bytes=0-199\r\n' or '')..'Connection: close\r\n\r\n', cb, 60000)
    end
    local function trocaArquivo(novo, v)
        local cam = scriptsDir..NOME_LUA
        local velho = lerArquivo(cam)
        if not velho or versaoDe(velho) == 0 then return false end          -- o script esta com outro nome: nao mexe
        if versaoDe(velho) < v then
            escrever(LIBS..'logger_anterior.lua', velho)
            if not escrever(cam, novo) or lerArquivo(cam) ~= novo then escrever(cam, velho); return false end
        end
        return true
    end
    local function procuraAtualizacao()
        atu.em = now() + 30 * 60000 + math.random(0, 120000)
        pegaLua(true, function(cod, corpo)
            if cod ~= 200 and cod ~= 206 then return end
            local v = versaoDe(corpo); if v <= LOGGER_VERSAO then return end
            avisar('saiu o logger v'..v..', baixando...')
            atu.baixar = v
        end)
    end
    local function baixaAtualizacao()
        atu.baixar = nil
        pegaLua(false, function(cod, corpo)
            local v = versaoDe(corpo)
            if cod ~= 200 or v <= LOGGER_VERSAO or not corpo:find('%-%- FIM DO ARQUIVO%s*$') or not loadstring(corpo) then
                atu.em = math.min(atu.em, now() + 5 * 60000); return
            end
            if trocaArquivo(corpo, v) then atu.nova = v
            else problema('saiu o logger v'..v..', mas nao consegui trocar o arquivo. Baixe o zip no site.') end
        end)
    end
    local function recarrega()
        if atu.recarregou or not Rede.podeRecarregar or not Rede.podeRecarregar() then return end
        atu.recarregou = true
        for _, S in pairs(sets) do salvar(S, true) end
        local pedir = 'logger v'..atu.nova..' instalado! Recarregue o script no ZeroBot.'
        if cfg.RECARREGAR == 'nao' or not Engine.reloadScript or not Engine.isScriptLoaded then return problema(pedir) end
        -- so tenta uma vez cada versao em cada personagem (se o ZeroBot carregar outra copia, nao fica recarregando
        -- sem parar). Uma linha por personagem: com varios clientes na mesma pasta, cada um recarrega o seu.
        local marca, eu, linhas = LIBS..'recarregou.txt', atual and atual.k or '-', {}
        for k, v in (lerArquivo(marca) or ''):gmatch('([%w_%-]+)=(%d+)') do
            if k ~= eu then linhas[#linhas + 1] = k..'='..v elseif tonumber(v) == atu.nova then return problema(pedir) end
        end
        linhas[#linhas + 1] = eu..'='..atu.nova
        if not escrever(marca, table.concat(linhas, '\r\n')..'\r\n') then return problema(pedir) end
        avisar('logger v'..atu.nova..' instalado, recarregando.')
        atu.pedirEm, atu.pedir = now() + 15000, pedir          -- continua vivo depois disso: nao recarregou, pede na tela
        for _, n in ipairs({'AchaBixoLogger_v2', NOME_LUA}) do
            local ok, carregado = pcall(Engine.isScriptLoaded, n)
            if ok and carregado then pcall(Engine.reloadScript, n); return end
        end
    end

    -- ja com a versao nova rodando: avisa uma vez por personagem (e o unico aviso de atualizacao na tela)
    local function anuncia()
        local arq, eu, linhas, antes = LIBS..'versao.txt', atual.k, {}, nil
        for k, v in (lerArquivo(arq) or ''):gmatch('([%w_%-]+)=(%d+)') do
            if k == eu then antes = tonumber(v) else linhas[#linhas + 1] = k..'='..v end
        end
        atu.viu = true
        if antes == LOGGER_VERSAO then return end
        linhas[#linhas + 1] = eu..'='..LOGGER_VERSAO
        if not escrever(arq, table.concat(linhas, '\r\n')..'\r\n') then return end
        if (antes and antes < LOGGER_VERSAO) or (not antes and lerArquivo(LIBS..'logger_anterior.lua')) then
            atu.anunciou = true; avisar('logger atualizado para a v'..LOGGER_VERSAO..'!', true)
        end
    end

    -- lugar do botao "Rodada de Exivas" (v179): AchaBixoLibs\hud.txt, uma linha por personagem.
    -- '-' = o ultimo lugar usado, para o personagem que nunca arrastou. Apagar o arquivo volta ao lugar padrao.
    local ARQ_HUD = LIBS..'hud.txt'
    local function chaveHud(nome) return (nome:gsub('[^%w]', '_')) end
    function Rede.lerHud(nome)
        local eu, ult = chaveHud(nome), nil
        for k, x, y in (lerArquivo(ARQ_HUD) or ''):gmatch('([%w_%-]+)=(%-?%d+),(%-?%d+)') do
            if k == eu then return tonumber(x), tonumber(y) elseif k == '-' then ult = {tonumber(x), tonumber(y)} end
        end
        if ult then return ult[1], ult[2] end
    end
    function Rede.salvarHud(nome, x, y)
        local eu, onde, linhas = chaveHud(nome), string.format('=%d,%d', x, y), {}
        for k, v in (lerArquivo(ARQ_HUD) or ''):gmatch('([%w_%-]+)(=%-?%d+,%-?%d+)') do
            if k ~= eu and k ~= '-' then linhas[#linhas + 1] = k..v end
        end
        linhas[#linhas + 1] = eu..onde; linhas[#linhas + 1] = '-'..onde
        return escrever(ARQ_HUD, table.concat(linhas, '\r\n')..'\r\n')
    end

    -- ---------- o que o resto do script usa (mesmos textos que antes iam para os arquivos da ponte) ----------
    function Rede.receber(arq, txt)
        local nome = personagemAtual(); if not nome then return false end
        local S = setDe(nome)
        if arq == 'log' then if txt ~= '' then por(S, S.ex, 'exiva '..os.time()..' '..txt:gsub('%s+$', '')) end
        elseif arq == 'abates' then for l in txt:gmatch('[^\r\n]+') do por(S, S.caca, l) end
        elseif arq == 'combate' then S.cmb, S.cmbEm = txt:match('^%d+\n([^\n]*)') or '', now()
        elseif arq == 'pos' then
            local x, y, z, info = txt:match('^(%d+),(%d+),(%d+) [^\n]*\n([^\n]*)')
            if x then
                local pares = {}
                for k, v in info:gmatch('(%a+)=(%-?%d+)') do pares[#pares + 1] = '"'..k..'":'..v end
                S.pos = {em = now(), txt = x..','..y..','..z..' '..info,
                    json = ',"p_x":'..x..',"p_y":'..y..',"p_z":'..z..(#pares > 0 and ',"p_info":{'..table.concat(pares, ',')..'}' or '')}
            end
        end
        return true
    end

    -- ---------- liga ----------
    local function liga()
        if type(scriptsDir) ~= 'string' or scriptsDir == '' then return 'nao achei a pasta Scripts' end
        local txt = lerArquivo(LIBS..'config.txt') or lerArquivo(pastaA..'AchaBixoPonte\\config.txt')   -- quem vem da ponte ja tem a chave
        if not txt then return 'falta o AchaBixoLibs\\config.txt. Baixe o zip no site (menu da conta) e extraia na pasta Scripts.' end
        for l in txt:gmatch('[^\r\n]+') do local k, v = l:match('^%s*([A-Z_]+)%s*=%s*(.-)%s*$'); if k then cfg[k] = v end end
        cfg.host = (cfg.SUPABASE_URL or ''):match('^https://([%w%.%-]+)')
        chave = (cfg.TOKEN and cfg.TOKEN ~= '') and cfg.TOKEN or cfg.CHAVE
        if not cfg.host or not cfg.SUPABASE_KEY or cfg.SUPABASE_KEY == '' or not chave or chave == '' then return 'o config.txt esta incompleto. Baixe o zip de novo no site.' end
        local function carregaDlls()
            if cfg.REDE == 'zerobot' and temNativo() then return 'REDE=zerobot no config.txt' end      -- para testar
            if not lerArquivo(LIBS..'lua\\ssl.lua') then return 'falta a pasta AchaBixoLibs. Baixe o zip no site (menu da conta) e extraia na pasta Scripts.' end
            package.path = LIBS..'lua\\?.lua;'..package.path
            package.cpath = LIBS..'?.dll;'..package.cpath
            local ok, e
            ok, socket = pcall(require, 'socket'); if not ok then return 'nao consegui carregar a AchaBixoLibs: '..tostring(socket):sub(1, 200) end
            ok, ssl = pcall(require, 'ssl'); if not ok then return 'nao consegui carregar a AchaBixoLibs: '..tostring(ssl):sub(1, 200) end
            ctx, e = ssl.newcontext({mode = 'client', protocol = 'any', verify = 'peer', cafile = LIBS..'cacert.pem',
                options = {'all', 'no_sslv2', 'no_sslv3', 'no_tlsv1', 'no_tlsv1_1'}})
            if not ctx then return 'AchaBixoLibs: '..tostring(e) end
        end
        local erroDll = carregaDlls()
        if erroDll then
            socket = nil
            if not temNativo() then return erroDll end
            print('AchaBixoLogger [site] sem as DLLs ('..erroDll..'): usando o HTTP do ZeroBot.')
        end
        api, bloqueadoAte, olhando = abreConexao(cfg.host), 0, 1
        return nil
    end
    local ok, erro = pcall(liga)
    if not ok or erro then problema(tostring(erro)); api = nil end

    Timer('AchaBixoLoggerRede', function()
        for _, S in pairs(sets) do salvar(S) end
        if not api then return end
        pcall(escolhe)
        if atual and not atu.viu then pcall(anuncia) end
        api.passo()
        if cfg.ATUALIZAR ~= 'nao' then
            if not atu.con or not atu.con.ocupada() then
                if atu.baixar then
                    if Rede.naPZ and Rede.naPZ() then baixaAtualizacao() end      -- baixar e trocar o arquivo: so em area protegida
                elseif not atu.nova and now() >= atu.em then procuraAtualizacao() end
            end
            if atu.con and atu.con.ocupada() then atu.con.passo() end
            if atu.nova then recarrega() end
            if atu.pedirEm and now() >= atu.pedirEm then atu.pedirEm = nil; problema(atu.pedir) end
        end
    end, 20, true)
end

local function gravar(caminho, txt, modo)
    if caminho and TIPOS_ARQ[caminho] then return Rede.receber(caminho, txt) end   -- vai para o site
    if not caminho or not io or not io.open then return false end
    local ok, f = pcall(io.open, caminho, modo or 'w')
    if not ok or not f then return false end
    local w = pcall(function() f:write(txt) end)
    pcall(function() f:close() end)
    return w
end

local function limparRoundAnterior()
    resultados = {}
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
    local n = totalLinhas()
    terminar('AchaBixo: rota parada, '..motivo..(n > 0 and ' ('..n..' exivas no site)' or ''))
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
    local aPe = TRECHOS_A_PE[origem.cidade..'>'..destino.cidade]
    if aPe then
        st.caminho, st.passo, st.proximoPasso = aPe, 0, true
        st.caminhoViaja = true               -- no fim do caminho chegou na proxima parada
        st.fase = 'caminho'
        if refreshHud then refreshHud() end
        return
    end
    st.falas      = falasPara(origem, destino)
    st.startPos   = copy(playerPos())
    st.tentativas = 1
    st.ultimoEnvio = now()
    st.deslocadoEm = nil
    st.fase = 'waitArrive'
    enviar(st.falas)
    if refreshHud then refreshHud() end
end

-- quantos exivas a rota de agora tem (muda se uma parada for pulada)
local function exivasEsperados()
    local n = 0
    for _, parada in ipairs(ROTA) do if parada.exiva then n = n + 1 end end
    return n
end

local function registrar(texto, semResposta)
    local capturadas = 0
    for _, r in ipairs(resultados) do
        if r.rodada == rodada and not r.semResposta then capturadas = capturadas + 1 end
    end
    if capturadas >= exivasEsperados() then
        print('AchaBixoLogger: resposta extra ignorada em '..tostring(ROTA[st.i] and ROTA[st.i].cidade or '?')..' (todas as respostas da rota ja chegaram).')
        return false
    end
    local r = {rodada=rodada, cidade=ROTA[st.i].cidade, hora=os.date('%Y-%m-%d %H:%M:%S'),
               texto=texto, semResposta=semResposta, pos=st.castPos or copy(playerPos())}
    resultados[#resultados+1] = r
    if not semResposta then
        if not gravar(arquivoResultado, formatarLinha(r)..'\n', 'a') then
            notify('AchaBixoLogger: nao consegui mandar o exiva')
        end
    end
    print(string.format('AchaBixoLogger [%02d/%02d] %s: %s', capturadas+1, exivasEsperados(), ROTA[st.i].cidade, texto))
    return true
end

local function posMagia()
    if st.i >= #ROTA then
        local seg = (now() - st.inicio) / 1000

        local n, total = totalLinhas(), exivasEsperados()
        terminar(string.format('AchaBixo: rota concluida em %.1fs, ', seg)..(n == total and n..' exivas no site' or 'so '..n..' de '..total..' exivas sairam'))
        return
    end
    viajar()
end

local function conjurar()
    print(string.format('AchaBixoLogger: conjurando Exiva %02d/%02d em %s',
        totalLinhas() + 1, exivasEsperados(), ROTA[st.i].cidade))
    st.castPos = copy(playerPos())   -- posicao exata de onde a magia saiu
    Game.talk(CFG.SPELL_WORDS, SAY)
    ultimoCast = now()
    st.castEm = ultimoCast
    st.fase = 'waitFiend'
end

local function chegou()
    st.i = st.i + 1
    st.desvios = 0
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
        print('AchaBixoLogger: proxima acao = primeiro EXIVA, em Ankrahmun.')
        if refreshHud then refreshHud() end
        return
    end

    local parada = ROTA[st.i]
    print(string.format('AchaBixoLogger: parada %02d/%02d - %s | %s',
        st.i, #ROTA, parada.cidade, parada.exiva and 'EXIVA' or 'TRANSITO (sem Exiva)'))
    local nome = parada.caminho
    if nome and CAMINHOS[nome] then
        st.caminho, st.passo, st.caminhoViaja = CAMINHOS[nome], 0, false
        st.fase = 'caminho'
        st.proximoPasso = true
    else
        st.fase = 'cast'
    end
    if refreshHud then refreshHud() end
end

local DIRECAO = {
    ['0,-1']=Enums.Directions.NORTH, ['1,0']=Enums.Directions.EAST, ['0,1']=Enums.Directions.SOUTH, ['-1,0']=Enums.Directions.WEST,
    ['1,-1']=Enums.Directions.NORTHEAST, ['1,1']=Enums.Directions.SOUTHEAST,
    ['-1,1']=Enums.Directions.SOUTHWEST, ['-1,-1']=Enums.Directions.NORTHWEST,
}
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
        if e.lado and dist(p, e.pos) > 1 then
            repetir(function() Map.goTo(e.lado.x, e.lado.y, e.lado.z) end)
        else
            repetir(function() Game.useItemFromGround(e.pos.x, e.pos.y, e.pos.z) end)
        end

    elseif e.tipo == 'troca' then
        if dist(p, e.chega) <= 2 and (p.z ~= e.pos.z or dist(e.pos, e.chega) > 2) then return true end
        -- o clique no mapa ja costuma pisar; se ele parar do lado, da o passo que falta
        repetir(function()
            st.nAcao = (st.nAcao or 0) + 1
            if dist(p, e.pos) == 1 and st.nAcao % 2 == 0 then Game.walk(DIRECAO[(e.pos.x-p.x)..','..(e.pos.y-p.y)])
            else Map.goTo(e.pos.x, e.pos.y, e.pos.z) end
        end)

    elseif e.tipo == 'leme' then
        if dist(p, e.chega) <= 4 then return true end
        repetir(function()      -- o leme ocupa 2 sqm: alterna entre os dois
            st.nAcao = (st.nAcao or 0) + 1
            local q = st.nAcao % 2 == 1 and e.pos or e.outra
            Game.useItemFromGround(q.x, q.y, q.z)
        end)

    elseif e.tipo == 'corda' then
        if p.z == e.andar then return true end
        repetir(function()
            st.nAcao = (st.nAcao or 0) + 1
            local corda
            for _, id in ipairs(CORDAS) do
                local ok, n = pcall(Game.getItemCount, id)
                if ok and (tonumber(n) or 0) > 0 then corda = id; break end
            end
            -- uma vez a corda, outra a magia: se uma nao der, a outra resolve
            if corda and st.nAcao % 2 == 1 then Game.useItemOnGround(corda, e.pos.x, e.pos.y, e.pos.z)
            else Game.talk('exani tera', SAY) end
        end)

    elseif e.tipo == 'npc' then
        if p.z == e.pos.z and npcPerto(e.nome, CFG.NPC_RANGE) then return true end
        repetir(function() Map.goTo(e.pos.x, e.pos.y, e.pos.z) end)
    end
    return false
end

-- v181: o NPC nao levou para uma parada nova (sem acesso, por exemplo): tira ela da rota e segue daqui
local function pular(k)
    local nome = PARADAS_FIEND[k].cidade
    local dono = (personagemAtual() or '?')..'|'..nome
    falhas[dono] = (falhas[dono] or 0) + 1
    notify('AchaBixo: '..nome..' pulada, o NPC nao levou voce ate la')
    local nova, jaFez = {}, ROTA[st.i].exiva
    for i = 1, st.i do nova[i] = ROTA[i] end
    local ok, erro = completarRota(nova, k + 1, nome)
    if not ok then abortar(tostring(erro)); return end
    ROTA = nova
    if ROTA[st.i].exiva and not jaFez then st.fase = 'cast' else posMagia() end   -- Edron vira exiva se Podzilla foi pulada
    if refreshHud then refreshHud() end
end

-- v183: o barco nao levou (falta de quest, por exemplo): refaz o caminho ate a mesma parada por outra cidade
local function desviar(destino)
    local de = ROTA[st.i].cidade
    local quem = (personagemAtual() or '?')..'|'
    st.desvios = (st.desvios or 0) + 1
    if st.desvios <= CFG.MAX_DESVIOS then
        bloqueios[quem..de..'>'..destino.cidade] = true
        local nova, ok = {}, nil
        for i = 1, st.i do nova[i] = ROTA[i] end
        if st.preparandoAnk then ok = trecho(nova, 'Ankrahmun', false)
        elseif destino.parada then ok = completarRota(nova, destino.parada) end
        if ok then
            notify('AchaBixo: o barco de '..de..' nao levou para '..destino.cidade..', indo por '..nova[st.i+1].cidade)
            ROTA = nova
            viajar()
            return
        end
    end
    -- nenhum barco sai daqui: o motivo e outro (pz lock, dinheiro), entao nao guarda como falta de acesso
    for chave in pairs(bloqueios) do
        if chave:sub(1, #quem + #de + 1) == quem..de..'>' then bloqueios[chave] = nil end
    end
    abortar('nao consegui viajar de '..de..' para '..destino.cidade)
end

local function tick()
    if st.fase == 'idle' then return end
    local t = now()

    if st.fase == 'caminho' then
        local p = playerPos(); if not p then return end
        if not mesmaPos(p, st.ultimaPos) then st.ultimaPos, st.ultimoMov = copy(p), t end
        if st.proximoPasso then
            st.passo = st.passo + 1
            st.proximoPasso, st.ultimaAcao, st.inicioPasso, st.nAcao = false, nil, t, 0
            st.ultimoMov = t
            if st.passo > #st.caminho then
                st.caminho = nil
                if st.caminhoViaja then st.caminhoViaja = false; chegou(); return end
                st.fase = 'cast'
                if refreshHud then refreshHud() end
                return
            end
        end
        local e = st.caminho[st.passo]
        if etapaCaminho(e, p, t) then
            st.proximoPasso = true
            return tick()
        end
        if t - st.inicioPasso > (e.max or CFG.PASSO_TIMEOUT_MS) then
            abortar('travei no caminho de '..ROTA[st.i].cidade..' (etapa '..st.passo..': '..e.tipo..')')
        end

    elseif st.fase == 'cast' then

        if st.preparandoAnk then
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
                abortar('Find Fiend sem resposta em '..ROTA[st.i].cidade..', rodada cancelada')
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
            local confirmou = naChegada
                or (not SO_POSICAO[destino.cidade] and npcPerto(destino.npc, CFG.CHEGADA_RANGE))
            if confirmou then
                print('AchaBixoLogger: chegada confirmada em '..destino.cidade)
                chegou()
            end
            return
        end

        if t - st.ultimoEnvio >= CFG.RETRY_TRAVEL_MS then
            local opcional = PARADAS_FIEND[destino.parada or 0] and PARADAS_FIEND[destino.parada].opcional
            opcional = opcional and PARADAS_FIEND[destino.parada].cidade == destino.cidade
            if opcional and st.tentativas >= CFG.TENTATIVAS_OPCIONAL then return pular(destino.parada) end
            if st.tentativas >= CFG.MAX_TENTATIVAS then
                return desviar(destino)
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
    st.desvios = 0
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
        notify('AchaBixoLogger: nao consegui mandar o exiva')
    end
end

local Eco           -- Echo Warden: definida mais abaixo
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
local arquivoAbates = (type(scriptsDir) == 'string' and scriptsDir ~= '') and 'abates' or nil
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
local function msgSonar(oque, z, meuZ, dur)
    if not CFG.MSG_SONAR then return end
    local dz = (meuZ or z) - z
    local rel = dz > 0 and (' ('..dz..' acima de voce)') or dz < 0 and (' ('..(-dz)..' abaixo de voce)') or ''
    local m = 'Sonar: '..oque..' no andar '..andarTxt(z)..rel
    print('AchaBixoLogger '..m)
    avisoTela(m, dur)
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
    if next(fiends) == nil then return end
    local me = playerPos(); if not me or nome == '' then return end
    local t = now()
    for _, f in pairs(fiends) do
        if semArtigo(f.nome) == nome and f.pos and dist(me, f.pos) <= 12 then f.engajou = t end
    end
end
cacadaTexto = function(data)
    if not CFG.CACAR then return end
    if Eco and Eco.raids[1] then pcall(Eco.mensagem, data) end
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

-- =====================================================================
--  Echo Warden (v184). Creature:getLeaderMinionState (ZeroBot 1.9.0.3): 0 nada, 1 chefe, 2 guarda, 3 os dois,
--  nil = a criatura nao existe. O combate comeca quando um CHEFE aparece no seu andar; a partir dai os guardas
--  entram tambem, inclusive os que ele invocar depois. Nada disto conta no ranking de endemoniados.
-- =====================================================================
Eco = {bichos = {}, raids = {}, vivoEm = -1e9, fimEm = -1e9, anotados = {},
             ativou = 0, chefes = 0, guardas = 0, vazios = 0, erros = 0}     -- contadores desta sessao (vao com a posicao)
-- devolve o estado (0 a 3) e o valor cru, para o diario
function Eco.estado(c)
    if not CFG.WARDEN or not c.getLeaderMinionState then return 0, 'sem a funcao' end
    local ok, e = pcall(c.getLeaderMinionState, c)
    if not ok then Eco.erros = math.min(9999, Eco.erros + 1); return 0, 'erro: '..tostring(e):sub(1, 120) end
    if e == nil then Eco.vazios = math.min(9999, Eco.vazios + 1) end
    return tonumber(e) or 0, tostring(e)
end
function Eco.ficha(c)
    local function txt(v)
        if type(v) ~= 'table' then return tostring(v) end
        local ks, p = {}, {}
        for k in pairs(v) do ks[#ks + 1] = k end
        table.sort(ks, function(a, b) return tostring(a) < tostring(b) end)
        for _, k in ipairs(ks) do p[#p + 1] = tostring(k)..'='..txt(v[k]) end
        return '{'..table.concat(p, ',')..'}'
    end
    local p = {}
    for _, m in ipairs({'getType', 'getSpeed', 'getSkull', 'getPartyIcon', 'getGuildEmblem', 'getIcon', 'getIcons', 'getOutfit'}) do
        if c[m] then local ok, v = pcall(c[m], c); p[#p + 1] = m:sub(4)..'='..(ok and txt(v) or 'erro') end
    end
    return table.concat(p, ' ')
end
local versaoBot, versaoCliente = '?', '?'
pcall(function() versaoBot = tostring(Engine.getBotVersion()) end)
pcall(function() versaoCliente = tostring(Client.getVersion()) end)
Eco.zb = tonumber((versaoBot:gsub('%D', ''):sub(1, 8)))
-- ---------- v186: reconhecer o chefe sem ajuda do ZeroBot ----------
-- raid = {p = onde estava a echo, t = quando ativaram, id/nome/pos = o primeiro que nasceu, dano, conf = e o chefe}
local VIDAS
local VIDAS_TXT = "abyssal calamary=300;acid blob=250;acolyte of darkness=325;acolyte of the cult=390;adept of the cult=430;adult goanna=8300;adventurer=65;afflicted strider=10000;agrestic chicken=15;amazon=110;ancient scarab=1000;angry sugar fairy=3000;animated feather=13000;animated snowman=450;arachnophobica=5000;arctic faun=300;armadile=3800;askarak demon=1500;askarak lord=2100;askarak prince=2600;assassin=175;azure frog=60;badger=23;baleful bunny=500;bandit=245;bane bringer=2500;bane of light=1100;banshee=1000;barbarian bloodwalker=305;barbarian brutetamer=145;barbarian headsplitter=100;barbarian skullhunter=135;barkless devotee=2800;barkless fanatic=3200;bashmu=8200;bat=30;bear=80;behemoth=4000;berserker chicken=465;betrayed wraith=4200;biting book=6500;black sheep=20;black sphinx acolyte=8100;blemished spawn=9000;blightwalker=8100;bloated man-maggot=31700;blood beast=1600;blood crab=290;blood hand=700;blood priest=820;blue butterfly=2;blue djinn=330;bluebeak=2430;boar=198;boar man=9200;bog frog=25;bog raider=1300;bonebeast=515;bonelord=260;bony sea devil=24000;boogy=1300;brachiodemon=25000;brain squid=18000;braindeath=1225;bramble wyrmling=2350;branchy crawler=27000;breach brood=3500;bride of night=275;brimstone bug=1300;brinebrute inferniarch=32000;broken shaper=2200;broodrider inferniarch=9600;brown horse=75;bug=29;bulltaur alchemist=5690;bulltaur brute=6560;bulltaur forgepriest=6840;burning book=18000;burning gladiator=10000;burster spectre=6500;butterfly=2;cake golem=444;calamary=75;candy floss elemental=3700;candy horror=3100;capricious phantom=30000;carniphila=255;carnivostrich=8250;carrion worm=145;cat=20;cave chimera=8000;cave devourer=4500;cave parrot=30;cave rat=30;centipede=70;chakoya toolshaper=80;chakoya tribewarden=68;chakoya windcaller=84;chasm spawn=4500;chicken=15;chocolate blob=70;choking fear=5800;cinder wyrmling=2350;clay guardian=625;cliff strider=9400;cloak of terror=28000;clomp=900;cobra=65;cobra assassin=8200;cobra scout=8500;cobra vizier=8500;converter=29600;coral frog=60;corrupted ghost=30;corrupted skeleton=45;corym charlatan=250;corym skirmisher=450;corym vanguard=700;courage leech=27000;crab=55;crape man=9150;crawler=1450;crazed beggar=100;crazed summer rearguard=5300;crazed summer vanguard=5500;crazed winter rearguard=5200;crazed winter vanguard=5800;cream blob=76;creepy crawler=27000;crimson frog=60;crocodile=105;crusader=3400;crustacea gigantica=1600;crypt construct=25000;crypt defiler=185;crypt fiend=30000;crypt mage=14000;crypt shambler=330;crypt warden=8300;crypt warrior=7800;crystal spider=1250;crystal wolf=750;crystalcrusher=570;cult believer=975;cult enforcer=1150;cult scholar=1650;cunning werepanther=4300;cursed ape=1700;cursed book=20000;cursed prospector=3900;cyclops=260;cyclops drone=325;cyclops smith=435;cyclursus=13500;damaged crystal golem=500;damaged worker golem=260;dark apprentice=225;dark carnisylvan=7500;dark faun=1100;dark magician=325;dark monk=190;dark torturer=7350;darklight construct=32200;darklight emitter=27500;darklight matter=30150;darklight source=31550;darklight striker=29700;dawnfire asura=2900;day night harpy=14000;death blob=320;death priest=800;deathling scout=7200;deathling spellsinger=7200;deepling brawler=380;deepling elite=3200;deepling guard=1900;deepling master librarian=1700;deepling scout=240;deepling spellsinger=850;deepling tyrant=4500;deepling warrior=1600;deepling worker=190;deepsea blood crab=320;deepworm=3500;deer=25;defiler=3650;demon=8200;demon outcast=6900;demon parrot=360;demon skeleton=400;destroyer=3700;devoted radiant acolyte=39790;devoted radiant inquisitor=40020;devoted radiant paragon=41400;devoted radiant templar=42550;devoted radiant warden=44275;devoted radiant zealot=41980;devourer=1900;diabolic imp=1950;diamond servant=1000;diamond servant replica=2000;dire penguin=173;diremaw=3600;distorted phantom=26000;dog=20;doom deer=405;doomsday cultist=125;dragolisk=6180;dragon=1000;dragon hatchling=380;dragon lord=1900;dragon lord hatchling=750;dragonling=2600;draken abomination=6250;draken elite=5550;draken spellweaver=5000;draken warmaster=4150;draptor=3000;dread intruder=4500;drillworm=1500;dromedary=45;druid's apparition=25000;dryad=310;duskbringer=3550;dwarf=90;dwarf geomancer=380;dwarf guard=245;dwarf henchman=350;dwarf soldier=135;dworc fleshhunter=85;dworc shadowstalker=8900;dworc venomsniper=80;dworc voodoomaster=80;earth elemental=650;efreet=550;elder bonelord=500;elder mummy=850;elder wyrm=2700;elephant=320;elf=100;elf arcanist=220;elf overseer=220;elf scout=160;emerald damselfly=90;emerald tortoise=22300;energetic book=18500;energuardian of tales=14000;energy elemental=500;enfeebled silencer=1100;enlightened of the cult=700;enraged crystal golem=700;enslaved dwarf=3800;eternal guardian=2500;evil prospector=8500;evil sheep=350;evil sheep lord=400;execowtioner=3500;exotic bat=1500;exotic cave spider=1900;eyeless devourer=10000;falcon knight=9000;falcon paladin=8500;faun=900;feral sphinx=9800;feral werecrocodile=6400;feverish citizen=125;feversleep=5900;filth toad=185;fire devil=200;fire elemental=280;firestarter=180;fish=25;flamingo=25;flimsy lost soul=4000;floating savant=8000;flying book=500;foam stalker=4500;forest fury=480;fox=22;frazzlemaw=4100;freakish lost soul=7000;frost dragon=1800;frost dragon hatchling=800;frost flower asura=3500;frost giant=270;frost giantess=275;frost troll=55;fruit drop=63;furious troll=245;fury=4100;gang member=295;gargoyle=250;gazer=120;gazer spectre=4500;ghastly dragon=7800;ghost=150;ghost wolf=160;ghoul=100;ghoulish hyaena=400;giant spider=1300;gingerbread man=85;girtablilu warrior=8500;gladiator=185;gloom maw=8700;gloom wolf=200;glooth anemone=2400;glooth bandit=2600;glooth blob=750;glooth brigand=2400;glooth golem=2700;gnarlhound=198;goblin=50;goblin assassin=75;goblin leader=50;goblin scavenger=60;goggle cake=2700;golden servant=550;golden servant replica=2000;goldhanded cultist=3000;goldhanded cultist bride=3000;gore horn=20620;gorerilla=16850;gorger inferniarch=9450;gozzler=240;grave guard=720;grave robber=165;gravedigger=1500;green djinn=330;green frog=25;grey horse=75;grim reaper=3900;grimeleech=9500;grynch clan goblin=80;gryphon=3200;guardian of tales=15000;guzzlemaw=6400;hand of cursed fate=6600;harpy=7700;haunted dragon=6500;haunted hunter=23000;haunted treeling=450;hawk hopper=2180;headpecker=16300;headwalker=2460;hellfire fighter=3800;hellflayer=14000;hellhound=7500;hellhunter inferniarch=11300;hellspawn=3500;herald of gloom=340;hero=1400;hibernal moth=850;hideous fungus=4600;high voltage elemental=1500;hive overseer=7500;honey elemental=2560;honour guard=85;horse=75;hot dog=505;hulking carnisylvan=8600;hulking prehemoth=20700;humongous fungus=3400;hunter=150;husky=140;hyaena=60;hydra=2350;ice dragon=2500;ice golem=385;ice witch=650;icecold book=21000;iceplume strider=8500;iks ahpututu=1630;iks aucar=1520;iks chuka=1240;iks churrascan=1520;iks pututu=1310;iks yapunac=3125;imperial=100;infected weeper=3000;infernal demon=32000;infernal frog=655;infernal phantom=26000;infernalist=3650;infernoid blob=85;infernoid hound=86;infernoid soul=95;infernoid spiritual=102;ink blob=9500;ink splash=1950;insane siren=6500;insect swarm=50;insectoid scout=230;insectoid worker=950;instable breach brood=2200;instable sparkion=1900;iron servant=350;iron servant replica=1000;ironblight=6600;island troll=50;jaracal=3200;jellyfish=55;juggernaut=18000;jungle moa=1300;juvenile bashmu=7500;killer caiman=1500;killer rabbit=205;knight's apparition=25000;knowledge elemental=10500;kollos=3800;kongra=340;lacewing moth=900;ladybug=255;lamassu=8700;lancer beetle=400;larva=70;lava golem=9000;lava lurker=5900;lavafungus=7200;lavaworm=7500;leaf golem=90;lich=880;liodile=8600;lion=80;lion hydra=2760;little corym charlatan=90;lizard chosen=3050;lizard commander=160;lizard dragon priest=1450;lizard executioner=74;lizard henchman=58;lizard high guard=1800;lizard legionnaire=1400;lizard magician=62;lizard magistratus=6250;lizard noble=7000;lizard sentinel=265;lizard snakecharmer=325;lizard swordmaster=68;lizard templar=410;lizard zaogun=2955;lost basher=2600;lost berserker=5900;lost exile=1600;lost husher=1600;lost soul=5800;lost thrower=1700;lumbering carnivor=2600;mad scientist=325;magma crawler=4800;makara=5050;mammoth=320;manta ray=680;manticore=6700;mantosaurus=19400;many faces=30000;marid=550;marsh stalker=100;massive earth elemental=1330;massive energy elemental=1100;massive fire elemental=1800;massive water elemental=1250;mean lost soul=5000;meandering mushroom=29100;medusa=4500;mega dragon=7920;menacing carnivor=3500;mercurial menace=18500;mercury blob=150;merlkin=235;metal gargoyle=2100;midnight asura=3100;midnight panther=1200;midnight spawn=2000;midnight warrior=1000;minotaur=100;minotaur amazon=2600;minotaur archer=100;minotaur cult follower=1600;minotaur cult prophet=1700;minotaur cult zealot=1800;minotaur guard=185;minotaur hunter=1400;minotaur invader=1850;minotaur mage=155;misguided bully=2000;misguided thief=1800;mitmah scout=3940;mitmah seer=4620;modified gnarlhound=1500;mole=200;monk=240;monk's apparition=25000;mooh'tah warrior=1200;moohtant=3200;moonsilver custodian=23300;moonsilver guardian=10600;moonsilver protector=22700;moonsilver sentinel=22700;moonspawn blightspitter=8500;moonspawn juggernaut=6000;moonspawn oozecrown=9200;moonstone excavator=5100;moonstone miner=16500;moonstone overseer=5450;mould phantom=28000;mummy=240;mushroom=10000;mushroom sniffer=250;mutated bat=900;mutated human=240;mutated rat=550;mutated tiger=1100;mycobiontic beetle=30200;naga archer=4640;naga warrior=5530;necromancer=580;nibblemaw=2900;night harpy=14000;nightfiend=2700;nighthunter=19200;nightmare=2700;nightmare scion=1400;nightstalker=700;noble lion=1000;nomad=160;nomad blue=160;nomad female=160;norcferatu heartless=5700;norcferatu nightweaver=6100;northern pike=95;novice of the cult=285;noxious ripptor=22700;nymph=900;ogre brute=1000;ogre rowdy=4500;ogre ruffian=5500;ogre sage=4800;ogre savage=1400;ogre shaman=800;omnivora=1200;oozing carcass=27500;oozing corpus=28700;orc=70;orc berserker=210;orc cult fanatic=1300;orc cult inquisitor=1500;orc cult minion=1000;orc cult priest=1300;orc cultist=1350;orc leader=450;orc marauder=235;orc rider=180;orc shaman=115;orc spearman=105;orc warlord=950;orc warrior=125;orchid frog=60;orclops bloodbreaker=10300;orclops doomhauler=1700;orclops ravager=1200;orewalker=7200;paladin's apparition=25000;panda=80;parder=1200;parrot=25;penguin=33;percht=620;phantasm=3950;pig=25;pigeon=30;pillar of dark energy=37500;pirat bombardier=2300;pirat cutthroat=2600;pirat mate=3200;pirat scoundrel=2200;pirate buccaneer=425;pirate cook=90;pirate corsair=675;pirate cutthroat=325;pirate ghost=275;pirate gunner=68;pirate marauder=210;pirate navigator=64;pirate quartermaster=80;pirate skeleton=190;pixie=770;plaguesmith=8250;poacher=90;poison spider=26;poisonous carnisylvan=8000;polar bear=85;pooka=500;priestess=390;priestess of the wild sun=8500;putrid mummy=1500;quara constrictor=450;quara constrictor scout=450;quara hydromancer=1100;quara hydromancer scout=1100;quara looter=11500;quara mantassin=800;quara mantassin scout=220;quara pincher=1800;quara pincher scout=775;quara plunderer=13500;quara predator=2200;quara predator scout=890;quara raider=12500;rabbit=15;radiant acolyte=34600;radiant inquisitor=34800;radiant paragon=36000;radiant templar=37000;radiant warden=38500;radiant zealot=36500;rage squid=17000;raging fire=1800;rat=20;raubritter chastener=10000;raubritter marksman=10500;raubritter skirmisher=11000;ravenous lava lurker=5000;reality reaver=3900;red butterfly=2;redeemed soul=250;renegade knight=1450;renegade quara constrictor=1500;renegade quara hydromancer=2000;renegade quara mantassin=1200;renegade quara pincher=2800;renegade quara predator=3250;retching horror=5300;rhindeer=8650;ripper spectre=3800;roaming dread=14500;roaring lion=1000;rootthing amber shaper=15000;rootthing bug tracker=12500;rootthing nutshell=13500;rorc=260;rot elemental=850;rotten golem=28000;rotten man-maggot=31100;rotworm=65;rustheap golem=2800;sabretooth=17300;sacred spider=550;salamander=70;sandcrawler=30;sandstone scorpion=900;scarab=320;schiach=600;scorpion=45;sea captain=190;sea serpent=1950;seacrest serpent=3000;seagull=25;serpent spawn=3000;shaburak demon=1500;shaburak lord=2100;shaburak prince=2600;shadow hound=555;shadow pupil=450;shaper matriarch=2000;shark=1200;sheep=20;shell drake=2800;shock head=4200;shrieking cry-stal=20650;sibang=225;sight of surrender=28000;silencer=5400;silver rabbit=15;silverfrost sentinel=9500;sineater inferniarch=9150;skeleton=50;skeleton elite warrior=7800;skeleton warrior=65;skunk=20;slime=150;slug=255;smuggler=130;snake=15;son of verminor=8500;sopping carcass=32700;sopping corpus=33400;sorcerer rival=29800;sorcerer's apparition=25000;soul-broken harbinger=6300;souleater=1100;sparkion=2700;spectre=1350;spellreaper inferniarch=11800;sphinx=8500;spider=20;spidris=3700;spidris elite=5000;spiky carnivor=2800;spit nettle=150;spitter=1500;squid warden=16500;squidgy slime=150;squirrel=20;stabilizing dread intruder=2800;stabilizing reality reaver=2500;stag=50;stalker=120;stalking stalk=17100;stampor=1200;starving wolf=85;stone devourer=4200;stone golem=270;stone rhino=3000;stonerefiner=800;streaked devourer=7000;sugar cube=28;sugar cube worker=65;sulphider=21000;sulphur spouter=19000;swamp troll=55;swampling=80;swan maiden=800;swarmer=460;tainted soul=250;tarantula=225;tarnished spirit=150;terramite=365;terrified elephant=320;terror bird=300;terrorsleep=7200;thanatursus=7200;thornback tortoise=300;thornfire wolf=600;tiger=75;toad=135;tomb servant=475;tortoise=185;tremendous tyrant=11500;troll=50;troll champion=75;troll guard=60;troll legionnaire=210;true dawnfire asura=8500;true feverbloom asura=8600;true frost flower asura=4000;true midnight asura=9000;truffle=70;truffle cook=54;tunnel tyrant=5200;turbulent elemental=28000;twisted pooka=700;twisted shaper=2500;two-headed turtle=5010;undead cavebear=450;undead dragon=8350;undead elite gladiator=8000;undead gladiator=1000;undead jester=355;undead mine worker=65;undead prospector=100;undertaker=20100;usurper archer=7300;usurper knight=8200;usurper warlock=7500;valkyrie=190;vampire=475;vampire bride=1200;vampire pig=305;vampire viscount=1200;varg=5400;varnished diremaw=9000;venerable girtablilu=8500;vexclaw=8500;vibrant phantom=27000;vicious manbat=1700;vicious squire=1000;vile grandmaster=1700;vulcongra=1600;wailing widow=850;walker=3000;walking dread=25000;walking pillar=38000;wandering pillar=37000;war golem=4300;war wolf=140;wardragon=6960;warlock=3500;wasp=35;waspoid=1100;water buffalo=390;water elemental=550;weakened frazzlemaw=1200;weeper=6800;werebadger=1700;werebear=2400;wereboar=2200;werecrocodile=5280;werefox=1500;werehyaena=2700;werelion=2800;werelioness=3000;werepanther=4200;weretiger=5000;werewolf=1955;white deer=195;white lion=2700;white shade=260;white tiger=75;white weretiger=6100;wiggler=1200;wild horse=75;wild warrior=135;wilting leaf golem=380;winged jaracal=8200;winter wolf=30;wisp=115;witch=300;wolf=25;worker golem=1470;worm priestess=1100;wyrm=1825;wyvern=795;yeti=950;yielothax=1500;young goanna=6200;young sea serpent=1050;zombie=500"
function Eco.vidaDe(nome)
    if not VIDAS then VIDAS = {}; for n, v in VIDAS_TXT:gmatch('([^;=]+)=(%d+)') do VIDAS[n] = tonumber(v) end; VIDAS_TXT = nil end
    return VIDAS[nome]
end
local function influenciado(c)
    local ok, ics = pcall(c.getIcons, c)
    if ok and type(ics) == 'table' then
        for _, ic in pairs(ics) do if type(ic) == 'table' and tonumber(ic.type) == FIEND_TIPO and (tonumber(ic.id) or 0) > 0 then return true end end
    end
    return false
end
local function pertoDe(a, b, n) return a and b and a.z == b.z and math.abs(a.x - b.x) <= n and math.abs(a.y - b.y) <= n end
-- R.m[id] = bicho da raid: n (ordem em que nasceu), pos/posAnt, dano, golpes
function Eco.nota(R, txt)
    local d = R.diario
    if CFG.WARDEN_LOG and #d < 150 then d[#d + 1] = '   +'..math.floor((now() - R.t) / 100) / 10 ..'s '..txt end
end
function Eco.gravaDiario(R, t)                                     -- uma gravada so, de tempos em tempos
    R.gravouEm = t
    if R.diario[1] then Eco.anota('echo '..R.p.x..','..R.p.y..','..R.p.z..'\r\n'..table.concat(R.diario, '\r\n')); R.diario = {} end
end
local function entraNaRaid(R, id, pos, t)
    R.qtd = R.qtd + 1; R.nasceuEm = t
    local m = {id = id, n = R.qtd, pos = copy(pos), posAnt = copy(pos), hp = 100, visto = t, dano = 0, golpes = 0, danoEm = -1e9}
    R.m[id] = m
    return m
end
-- este bicho e de alguma raid? devolve a raid e a ficha dele nela
function Eco.daRaid(c, id, pos, nome, t)
    for _, R in ipairs(Eco.raids) do
        if R.m[id] then return R, R.m[id] end
        if not R.olhados[id] and id > R.maxId and id < 0x80000000 then
            R.olhados[id] = true                                   -- so decide na primeira vez que ve o bicho
            if not R.id then
                if pertoDe(pos, R.p, 1) and not influenciado(c) then
                    R.id, R.nome, R.vida = id, nome, Eco.vidaDe(nome)
                    Eco.nota(R, '1o a nascer: '..nome..' id '..id..', vida no bestiario '..tostring(R.vida)..' | '..Eco.ficha(c))
                    return R, entraNaRaid(R, id, pos, t)
                elseif pertoDe(pos, R.p, 1) then Eco.nota(R, 'raid de influenciados: '..nome); R.fim = true end  -- nao tem chefe
            elseif id > R.id and nome == R.nome and (pertoDe(pos, R.p, 3) or pertoDe(pos, R.m[R.id].pos, 3)) then
                local m = entraNaRaid(R, id, pos, t)
                Eco.nota(R, 'nasceu #'..m.n..' em '..pos.x..','..pos.y)
                return R, m
            end
        end
    end
end
local function levaDano(m, n, t) m.dano, m.golpes, m.danoEm = m.dano + n, m.golpes + 1, t end
-- dano que apareceu nas mensagens (seu e dos outros), pelo lugar onde o bicho estava
function Eco.mensagem(data)
    local nome, n = data.text:match('^%s*(.-) loses (%d+) hit ?points?')
    local cura = false
    if not nome then nome, n = data.text:match('^%s*(.-) healed %a+ for (%d+) hit ?points?'); cura = true end
    if not nome then return end
    nome, n = semArtigo(nome), tonumber(n)
    local x, y, t = tonumber(data.x), tonumber(data.y), now()
    for _, R in ipairs(Eco.raids) do
        if R.id and nome == R.nome then
            -- quem estava ali: na ultima volta; senao, na anterior; senao, pergunta ao jogo agora
            local S = {}
            for _, m in pairs(R.m) do if not m.morto and t - m.visto < 1500 and m.pos.x == x and m.pos.y == y then S[#S + 1] = m end end
            if not S[1] then
                for _, m in pairs(R.m) do if not m.morto and t - m.visto < 1500 and m.posAnt.x == x and m.posAnt.y == y then S[#S + 1] = m end end
            end
            if not S[1] then
                for id, m in pairs(R.m) do
                    if not m.morto and t - m.visto < 1500 then
                        local q = Creature.new(id):getPosition()
                        if type(q) == 'table' and q.x == x and q.y == y then S[#S + 1] = m end
                    end
                end
            end
            if #S == 1 then
                if cura then S[1].dano = math.max(0, S[1].dano - n) else levaDano(S[1], n, t) end
            elseif not cura and S[1] then                           -- empilhados: resolve daqui a pouco, pela vida que caiu
                local ref = {}; for k, m in ipairs(S) do ref[k] = m.hp end
                R.pilha[#R.pilha + 1] = {n = n, x = x, y = y, t = t, s = S, ref = ref}
            elseif not cura then
                R.soltos[#R.soltos + 1] = {n = n, x = x, y = y, t = t}
                if #R.soltos > 20 then table.remove(R.soltos, 1) end
            end
            local q = {}; for k, m in ipairs(S) do q[k] = '#'..m.n..' '..m.hp..'%' end
            Eco.nota(R, (cura and 'cura ' or 'dano ')..n..' em '..x..','..y..' > '..(S[1] and table.concat(q, ' / ') or 'ninguem'))
        end
    end
end
-- golpes em bichos empilhados: divide entre quem perdeu vida (golpe em area = uma mensagem para cada um da pilha)
function Eco.resolvePilha(R, t)
    for _, g in ipairs(R.pilha) do                                  -- a vida de cada um logo depois do golpe
        if not g.dep and t - g.t >= 200 then g.dep = {}; for i, m in ipairs(g.s) do g.dep[i] = m.hp end end
    end
    while R.pilha[1] and R.pilha[1].dep and t - R.pilha[1].t >= 500 do   -- meio segundo: da para ver quem sumiu (morreu)
        local g = table.remove(R.pilha, 1)
        local ns = {g.n}
        for i = #R.pilha, 1, -1 do
            local o = R.pilha[i]
            if o.x == g.x and o.y == g.y and o.t - g.t <= 120 then ns[#ns + 1] = o.n; table.remove(R.pilha, i) end
        end
        -- area (1 golpe para cada um): quem morreu levou so o resto da vida dele, entao os golpes maiores sao dos que ficaram
        local area, ficou, caiu = #ns >= #g.s, {}, {}
        for i, m in ipairs(g.s) do
            if m.visto - g.t < 100 then caiu[#caiu + 1] = m elseif area or g.dep[i] < g.ref[i] then ficou[#ficou + 1] = m end
        end
        table.sort(ns, function(a, b) return a > b end)
        local function reparte(quem, de, ate)
            local total = 0; for i = de, ate do total = total + ns[i] end
            for _, m in ipairs(quem) do levaDano(m, total / #quem, g.t); m.dividido = true end
        end
        if #ns == #g.s then reparte(ficou, 1, #ficou); reparte(caiu, #ficou + 1, #ns)
        else for _, m in ipairs(caiu) do ficou[#ficou + 1] = m end; reparte(ficou, 1, #ns) end
    end
end
-- vida minima que o bicho tem que ter para o dano visto caber na vida que caiu. Dano que nao apareceu so diminui a conta.
function Eco.decide(R, m, t, morreu)
    if R.conf or not R.vida or m.dano <= 0 or (not morreu and t - m.danoEm < 150) then return end
    if not morreu and m.hp >= 100 then                              -- curou tudo (ou o golpe nao foi nele): recomeca a conta
        if t - m.danoEm > 1000 then m.dano, m.golpes, m.dividido = 0, 0, nil end
        return
    end
    local minimo = morreu and m.dano or math.max(m.dano, m.dano / ((100 - m.hp) / 100 + 0.01))
    -- 2 golpes e 4% de queda no minimo: um golpe so, contado errado, nao pode inventar um chefe
    if minimo < CFG.WARDEN_VIDA * R.vida or (not morreu and (m.golpes < 2 or m.hp > 96)) then
        -- ja perdeu bastante vida e a conta deu a vida de um bicho comum: sai do site (se a conta mudar, ainda pode confirmar)
        if m.id == R.id and m.hp <= 75 and m.golpes >= 2 and minimo >= 0.7 * R.vida and minimo <= 1.3 * R.vida then R.comum = true end
        return
    end
    local c = Creature.new(m.id)
    if not morreu and c:getName() and influenciado(c) then Eco.nota(R, '#'..m.n..' e influenciado'); R.fim = true; return end
    local quem = m
    if m.dividido and m.n > 1 and not R.m[R.id].morto then quem = R.m[R.id] end   -- conta de pilha: o chefe e o 1o que nasceu
    R.conf, R.chefe = true, quem.id; Eco.chefes = Eco.chefes + 1
    Eco.nota(R, '>>> ECHO WARDEN: '..R.nome..' #'..quem.n..' id '..quem.id..'. #'..m.n..' levou '..math.floor(m.dano)..', esta com '..(morreu and 0 or m.hp)..'%: vida de pelo menos '..math.floor(minimo)..' (normal '..R.vida..')')
    for id, b in pairs(Eco.bichos) do if R.m[id] then b.oculto = nil; b.chefe = id == R.chefe end end
end
-- morreu de verdade: o dano somado e a vida inteira dele
function Eco.morreu(R, m, b, t)
    if R.pilha[1] then Eco.resolvePilha(R, t) end
    for i = #R.soltos, 1, -1 do                                     -- golpe final que chegou com o lugar ja mudado
        local o = R.soltos[i]
        if math.abs(o.t - m.visto) <= 500 and math.abs(o.x - m.pos.x) <= 1 and math.abs(o.y - m.pos.y) <= 1 then levaDano(m, o.n, o.t); table.remove(R.soltos, i) end
    end
    m.morto = t
    Eco.nota(R, 'morreu #'..m.n..': dano somado '..math.floor(m.dano)..' em '..m.golpes..' golpes'..(m.dividido and ' (parte dividida na pilha)' or '')..(R.vida and ', '..math.floor(m.dano / R.vida * 100) / 100 ..'x a vida normal' or ''))
    Eco.decide(R, m, t, true)
    if m.id == R.id and not R.conf then R.comum = true end         -- o 1o morreu e nao era: para de mostrar como possivel
    if R.chefe == m.id then
        local q = cmb.bichos[m.id] or {id = m.id, nome = b.nome, pos = copy(b.pos), vistoEm = b.visto}
        q.k, q.hp, q.morto = 1, 0, t; cmb.bichos[m.id] = q
        if not b.avisou then b.avisou = true; avisoTela('Echo Warden: '..b.nome..'!', CFG.ECHO_AVISO_MS) end
    end
end
-- como mostrar no site quem ainda nao se sabe: 3 = possivel chefe (o 1o que nasceu), 4 = os outros; nil = nao mostra
function Eco.possivel(id, t)
    if not CFG.ECHO_POSSIVEL then return end
    for _, R in ipairs(Eco.raids) do
        if R.m[id] then
            if R.conf or R.comum or R.fim or t - R.t > 300000 then return end
            return id == R.id and 3 or 4
        end
    end
end
-- diario: efeitos em cima da echo logo que os bichos nascem (procurando um sinal que so o chefe tenha)
function Eco.efeito(tipo, x, y, z)
    for _, R in ipairs(Eco.raids) do
        if now() - R.t <= 15000 and R.efeitos < 40 and z == R.p.z and math.abs(x - R.p.x) <= 2 and math.abs(y - R.p.y) <= 2 then
            R.efeitos = R.efeitos + 1; Eco.nota(R, 'efeito '..tostring(tipo)..' em '..x..','..y)
        end
    end
end
function Eco.limpaRaids(t)
    for k = #Eco.raids, 1, -1 do
        local R = Eco.raids[k]
        if R.pilha[1] then Eco.resolvePilha(R, t) end
        local vivo = false
        for _, m in pairs(R.m) do if not m.morto and t - m.visto <= 300000 then vivo = true; break end end
        local acabou = R.fim or (not R.id and t - R.t > 9000) or (R.id and not vivo and t - R.nasceuEm > 20000)
        if acabou or t - R.gravouEm > 15000 then Eco.gravaDiario(R, t) end
        if acabou then table.remove(Eco.raids, k) end
    end
end
function Eco.ativo(t) return t - Eco.vivoEm <= CFG.COMBATE_FORA_MS end
function Eco.anota(txt) if CFG.WARDEN_LOG then pcall(Rede.anotaEcho, txt) end end
-- a echo que estava na tela sumiu: alguem ativou
function Eco.ativaram(p)
    Eco.fimEm, Eco.anotados, Eco.ativou = now(), {}, Eco.ativou + 1
    -- as criaturas recebem numeros em ordem: as da raid vem depois de todas as que ja estao na tela
    local maxId, olhados = 0, {}
    for _, id in ipairs(Map.getCreatureIds(false, false) or {}) do
        olhados[id] = true
        if id >= 0x40000000 and id < 0x80000000 and id > maxId then maxId = id end
    end
    Eco.raids[#Eco.raids + 1] = {p = copy(p), t = now(), maxId = maxId, olhados = olhados, m = {}, qtd = 0, pilha = {}, soltos = {}, diario = {}, efeitos = 0, gravouEm = now()}
    if #Eco.raids > 6 then table.remove(Eco.raids, 1) end
Eco.anota('==== echo ativada em '..p.x..','..p.y..','..p.z..' | logger '..LOGGER_VERSAO..' | ZeroBot '..versaoBot..' | cliente '..versaoCliente..' | '..(Creature.getLeaderMinionState and 'tem' or 'NAO TEM')..' a funcao do chefe')
end
-- olha uma criatura; true = e do Echo Warden (chefe ou guarda)
function Eco.olha(c, id, me, t, alvo)
    local b = Eco.bichos[id]
    local e, cru = Eco.estado(c)
    local antes = Eco.anotados[id]
    if antes ~= cru and e > 0 then           -- bicho novo, ou o brilho dele mudou
        Eco.anotados[id] = cru
        if e == 1 or e == 3 then Eco.chefes = Eco.chefes + 1 elseif e == 2 then Eco.guardas = Eco.guardas + 1 end
        if CFG.WARDEN_LOG then
            local p = c:getPosition() or {}
            Eco.anota('   +'..math.floor((t - Eco.fimEm) / 100) / 10 ..'s '..tostring(c:getName())..' id '..tostring(id)..' brilho '..(antes and (antes..' > ') or '')..cru
                ..' vida '..tostring(c:getHealthPercent())..'% em '..tostring(p.x)..','..tostring(p.y)..','..tostring(p.z)..(antes and '' or ' '..Eco.ficha(c)))
        end
    end
    if not b and e <= 0 then                                     -- bicho que ja foi visto e nao e da raid: nem pergunta o nome (e caro)
        local falta = false
        for _, R in ipairs(Eco.raids) do if id > R.maxId and id < 0x80000000 and not R.olhados[id] then falta = true end end
        if not falta then return false end
    end
    local nome = b and b.nome or c:getName(); local pos = nome and c:getPosition(); if not pos then return b ~= nil end
    local R, m
    if Eco.raids[1] and id ~= Player.getId() then R, m = Eco.daRaid(c, id, pos, semArtigo(nome), t) end
    if not b and R then
        b = {nome = nome, chefe = R.chefe == id, oculto = not R.conf or nil}; Eco.bichos[id] = b
    end
    if not b and e <= 0 then return false end
    if not b then
        local chefe = e == 1 or e == 3
        if not Eco.ativo(t) and not (chefe and pos.z == me.z) then return false end
        b = {nome = nome, chefe = chefe}; Eco.bichos[id] = b
        pcall(gravarAparencia, c, id, nome)
    end
    if (e == 1 or e == 3) then b.chefe = true end
    if e > 0 then b.oculto = nil end
    if R then
        if m.pos.x ~= pos.x or m.pos.y ~= pos.y then m.posAnt = m.pos; m.pos = copy(pos) end
        m.hp, m.visto, m.morto = tonumber(c:getHealthPercent()) or m.hp, t, nil
        Eco.decide(R, m, t)
        if CFG.WARDEN_LOG and m.n <= 2 and t - R.t <= 12000 then    -- algo mudou nele depois de nascer?
            local f = Eco.ficha(c)..' brilho '..tostring(cru)
            if f ~= m.ficha then if m.ficha then Eco.nota(R, '#'..m.n..' mudou: '..f) end; m.ficha = f end
        end
    end
    if b.chefe and not b.oculto and not b.avisou then b.avisou = true; avisoTela('Echo Warden: '..nome..'!', CFG.ECHO_AVISO_MS) end
    b.pos, b.hp, b.sumiu, b.visto = copy(pos), tonumber(c:getHealthPercent()) or b.hp or 100, nil, t
    b.tile = idsDoTile(b.pos)
    if id == alvo then b.bateu = t end
    if b.oculto then return true end
    if not b.aparencia then b.aparencia = true; pcall(gravarAparencia, c, id, nome) end
    Eco.vivoEm = t
    return true
end
-- quem sumiu da tela: morreu (mesmos sinais dos endemoniados) ou so saiu de perto
function Eco.sumidos(me, t)
    for id, b in pairs(Eco.bichos) do
        if b.visto ~= t then
            if not b.sumiu then b.sumiu = t
            elseif t - b.sumiu >= 600 then
                local c = Creature.new(id)
                local naBorda = me.z ~= b.pos.z or math.abs(b.pos.x - me.x) >= 7 or math.abs(b.pos.y - me.y) >= 5
                if not (c and c:getName()) and not naBorda then
                    for _, R in ipairs(Eco.raids) do if R.m[id] then Eco.morreu(R, R.m[id], b, t) end end
                    local m = cmb.bichos[id]
                    if (b.hp or 100) <= CFG.HP_MORTE or apareceuItem(b.tile, idsDoTile(b.pos)) or b.sumiu - (b.bateu or -1e9) <= 3000 then
                        if m then m.morto = t; m.hp = 0 end
                        
                    elseif not b.chefe then cmb.bichos[id] = nil end      -- guarda que sumiu do meio da tela sem sinal de morte: so tira
                end
                Eco.bichos[id] = nil
            end
        end
    end
end

local function tickCacada()
    local me = playerPos(); if not me then return end
    local t = now()
    local alvo = (Player.getTargetId and Player.getTargetId()) or 0
    local vistos = {}
    if Eco.raids[1] then Eco.limpaRaids(t) end
    local cacaEcho = Eco.ativo(t) or Eco.raids[1] ~= nil or t - Eco.fimEm <= 15000     -- echo ativada ha pouco: olha todos a cada volta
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
            local ok, doWarden = pcall(Eco.olha, c, id, me, t, alvo)
            if CFG.SPAWNS and not (ok and doWarden) then pcall(anotaSpawn, c, id) end
        end
        elseif cacaEcho or Eco.bichos[id] then
            local c = Creature.new(id); if c then pcall(Eco.olha, c, id, me, t, alvo) end
        end
    end
    if next(Eco.bichos) then pcall(Eco.sumidos, me, t) end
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
--  Echo Raid (v176): item parado no chao. Olha a sua tela (18 x 14) a cada 0,5 s e, a cada volta,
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
    -- O cliente guarda 18 x 14 quadrados por andar, e os outros andares ficam deslocados (1 sqm na diagonal por andar).
    -- Olhar fora dessa janela da a volta na memoria do cliente: o quadrado (x+18, y-1) devolve o que esta em (x, y).
    -- Era isso que criava as Echo Raids fantasmas ao lado das reais, no raio-X (ate o 179 a janela tinha 22 x 18).
    local dz = me.z - z
    for x = me.x - 8 + dz, me.x + 9 + dz do
        for y = me.y - 6 + dz, me.y + 7 + dz do
            local k = x..','..y..','..z
            local tem = temEcho(x, y, z)
            local E = echos[k]
            if tem then
                local como = (z == me.z) and 'vista' or 'raiox'
                if not E then
                    E = {pos = {x = x, y = y, z = z}, gravou = -1e9}; echos[k] = E
                    if como == 'vista' then
                        print('AchaBixoLogger Echo Raid a vista em '..k)
                        avisoTela('Echo Raid a vista!', CFG.ECHO_AVISO_MS)
                    else msgSonar('Echo Raid', z, me.z, CFG.ECHO_AVISO_MS) end
                end
                E.visto = t
                if como == 'vista' and E.como == 'raiox' then avisoTela('Echo Raid a vista!', CFG.ECHO_AVISO_MS) end
                if t - E.gravou >= CFG.ECHO_REPETE_MS or (como == 'vista' and E.como ~= 'vista') then
                    E.gravou, E.como = t, como; gravaEcho(E.pos, como)
                end
            elseif tem == false and E and z == me.z and math.abs(x - me.x) <= 7 and math.abs(y - me.y) <= 5 then
                gravaEcho(E.pos, 'fim'); echos[k] = nil; Eco.ativaram(E.pos)   -- o lugar esta na tela e ela nao esta mais la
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
--      k = 1 Echo Warden, 2 guarda dele, 3 possivel chefe, 4 outro bicho da echo ainda sem confirmar (sem k = endemoniado). Com o Echo Warden vao ate CFG.WARDEN_MAX bichos.
--  Sem encontro a linha 2 fica vazia (a ponte avisa o site que acabou).
--  Voce morreu (vida chegou a 0 depois de apanhar, com endemoniado na tela no ultimo
--  minuto): linha no arquivo de abates
--    rip <unix> <criatura> x,y,z <quem deu o ultimo dano>
-- =====================================================================
local arquivoCombate = (type(scriptsDir) == 'string' and scriptsDir ~= '') and 'combate' or nil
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
local function poeNoCombate(id, f, k, t)
    local b = cmb.bichos[id]
    if not b then b = {id = id}; cmb.bichos[id] = b end
    b.nome, b.pos, b.hp, b.vistoEm, b.k, b.morto = f.nome, copy(f.pos), f.hp, t, k, nil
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
    if (k or 0) < 3 then cmb.ultimoFiendEm = t end
end
local function tickCombate()
    local t = now()
    local me = playerPos()
    if me and me.x and me.x ~= 0 then cmb.ultPos = copy(me) end
    -- endemoniados na tela agora (o tickCacada acha e guarda em "fiends")
    for id, f in pairs(fiends) do
        if f.pos and not f.sumiu then poeNoCombate(id, f, nil, t) end
    end
    for id, f in pairs(Eco.bichos) do                                    -- v184: Echo Warden e guardas
        if f.pos and not f.sumiu then
            local k = f.chefe and 1 or 2
            if f.oculto then k = Eco.possivel(id, t) end
            if k then poeNoCombate(id, f, k, t) end
        end
    end
    for id, b in pairs(cmb.bichos) do                                    -- era so "possivel" e nao e mais: sai na hora
        if (b.k or 0) >= 3 and not ((b.morto or Eco.bichos[id]) and Eco.possivel(id, t)) then cmb.bichos[id] = nil end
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
    local lista, maximo = {}, 4
    for _, b in pairs(cmb.bichos) do lista[#lista + 1] = b; if b.k then maximo = CFG.WARDEN_MAX end end
    local txt = ''
    if #lista > 0 or cmb.rip then
        local base = cmb.ultPos or {x = 0, y = 0, z = 0}
        table.sort(lista, function(a, b)
            local ga, gb = a.k == 2 or a.k == 4, b.k == 2 or b.k == 4
            if ga ~= gb then return gb end          -- chefe e endemoniado antes dos guardas
            if (a.morto ~= nil) ~= (b.morto ~= nil) then return a.morto ~= nil end    -- quem acabou de morrer aparece
            local fa, fb = (t - a.vistoEm > 600) and 1 or 0, (t - b.vistoEm > 600) and 1 or 0
            if fa ~= fb then return fa < fb end
            return dist(base, a.pos) < dist(base, b.pos)
        end)
        local partes, letras = {}, 340             -- 90 do comeco + 250 dos passos (v190)
        for k = 1, math.min(maximo, #lista) do
            local b = lista[k]
            local fora = not b.morto and t - b.vistoEm > 600 and math.max(1, math.floor((t - b.vistoEm) / 1000)) or 0
            local parte = '{"id":'..tostring(b.id)..',"n":'..jsonTexto(semArtigo(b.nome))..',"x":'..b.pos.x..',"y":'..b.pos.y..',"z":'..b.pos.z
                ..',"hp":'..inteiro(b.morto and 0 or b.hp)..',"d":'..inteiro(b.dir)
                ..(b.outfit and (',"o":['..table.concat(b.outfit, ',')..']') or '')
                ..',"f":'..fora..',"m":'..(b.morto and 1 or 0)..(b.k and (',"k":'..b.k) or '')..'}'
            letras = letras + #parte + select(2, parte:gsub('[,:]', ''))    -- o banco conta um espaco depois de cada , e :
            if letras > 2950 then break end
            partes[#partes + 1] = parte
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
local pzEm, pzV = -1e9, false
local function semTreino()
    if treino.estado ~= nil and not CFG.DEBUG_TREINO then return true end
    local t = now(); if t - pzEm > 500 then pzEm, pzV = t, naPZ() end
    return not pzV
end
local function onTiro(tipo, fx, fy, fz, tx, ty, tz)
    if semTreino() then return end
    local me = playerPos(); if not me or fz ~= me.z then return end
    -- so o tiro que sai do SEU quadrado (o vizinho do lado tambem atira no dummy dele)
    if fx ~= me.x or fy ~= me.y then return end
    debugTreino('[tiro '..tostring(tipo)..'] de '..fx..','..fy..' para '..tostring(tx)..','..tostring(ty))
    if naPZ() then batida('t'..tostring(tx)..','..tostring(ty)..','..tostring(tz)) end
end
local function onEfeito(tipo, x, y, z)
    if Eco.raids[1] then pcall(Eco.efeito, tipo, x, y, z) end
    if semTreino() then return end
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
local arquivoPos = (type(scriptsDir) == 'string' and scriptsDir ~= '') and 'pos' or nil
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
            if numero(o.mountId) and numero(o.mountId) > 0 then add('mount', o.mountId) end
        end
    end
    local ok, lvl = pcall(Player.getLevel); if ok then add('level', lvl) end
    add('av', LOGGER_VERSAO)   -- versao do logger: o site avisa quem esta com o zip velho
    -- v185: versao do ZeroBot, se ele tem a funcao do chefe, e quantas echos/chefes/guardas esta sessao viu
    if Eco then add('zb', Eco.zb); add('lm', Creature.getLeaderMinionState and 1 or 0); add('ea', Eco.ativou); add('el', Eco.chefes); add('eg', Eco.guardas); add('en', Eco.vazios); add('ee', Eco.erros) end
    add('cam', Rede.cameraOk())   -- v190: 1 = a hora dos passos vem da camera; 0 = da posicao do personagem
    if CFG.MOSTRAR_TREINO then local okT, tr = pcall(treinando); if okT and tr then add('treino', 1) end end
    if c and c.getVocation then local ok2, v = pcall(c.getVocation, c); if ok2 then add('voc', v) end end
    return table.concat(partes, ';')
end

Timer('AchaBixoLoggerPassos', function()
    if CFG.MANDAR_POSICAO and arquivoPos then pcall(Rede.olhaPasso) end
end, 25, true)

Timer('AchaBixoLoggerPos', function()
    if not CFG.MANDAR_POSICAO or not arquivoPos then return end
    pcall(function()
        local p = playerPos()
        if not p or not p.x or p.x == 0 then return end
        Rede.confereCamera(p)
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
botao:setFontSize(10); botao:setDraggable(true)
local status = HUD.new(hx, hy + 17, '', true)
status:setFontSize(9)
local function cor(h, c) h:setColor(c[1], c[2], c[3]) end
local HUD_GREEN, HUD_RED, HUD_BLUE = {110,235,130},{255,120,120},{160,210,245}

refreshHud = function()
    local porto = detectarPorto()
    local mostrar = (st.fase ~= 'idle') or (porto ~= nil)
    if not mostrar then
        botao:hide(); status:hide(); return
    end
    botao:show()
    if st.fase == 'idle' then
        botao:setText('Rodada de Exivas: iniciar'); cor(botao, HUD_GREEN)
        status:setText('AchaBixo v'..LOGGER_VERSAO); cor(status, HUD_BLUE); status:show()
    else
        botao:setText('Rodada de Exivas: parar'); cor(botao, HUD_RED)
        local fase = (st.fase == 'waitArrive' or st.fase == 'grace') and ('-> '..(ROTA[st.i+1] and ROTA[st.i+1].cidade or 'fim'))
            or (st.fase == 'caminho') and (st.caminhoViaja and 'andando -> '..(ROTA[st.i+1] and ROTA[st.i+1].cidade or 'fim') or 'acessando porto') or 'exiva moe res'
        status:setText((ROTA[st.i] and ROTA[st.i].cidade or '?')..' ['..st.i..'/'..#ROTA..'] '..fase)
        cor(status, HUD_BLUE); status:show()
    end
    status:setPos(hx, hy + 17)
end

botao:setCallback(function()
    if st.fase == 'idle' then iniciar() else abortar('parado pelo usuario') end
end)

-- lugar do botao: cada personagem volta para onde foi deixado; grava 1 s depois de soltar
local hudLugar = {de = nil, gravarEm = nil}
local hudAviso
local function moveHud(x, y)
    hx, hy = x, y
    status:setPos(hx, hy + 17)
    if hudAviso then hudAviso:setPos(hx, hy - 17) end
end
local function cuidaLugarHud()
    if hudLugar.gravarEm then
        if now() < hudLugar.gravarEm then return end
        hudLugar.gravarEm = nil
        if hudLugar.de then Rede.salvarHud(hudLugar.de, math.floor(hx + 0.5), math.floor(hy + 0.5)) end
    end
    local nome = personagemAtual()
    if not nome or nome == hudLugar.de then return end
    hudLugar.de = nome
    local x, y = Rede.lerHud(nome)
    if x then botao:setPos(x, y); moveHud(x, y) end
end

register('HUD_DRAG', function(id)
    if id ~= botao:getId() then return end
    local p = botao:getPos()
    if type(p) == 'table' and p.x and p.y then
        moveHud(p.x, p.y)
        hudLugar.de = hudLugar.de or personagemAtual()
        hudLugar.gravarEm = now() + 1000
    end
end)

Timer('AchaBixoLoggerHudPoll', function()
    pcall(cuidaLugarHud)
    if st.fase == 'idle' then
        local ok, err = pcall(refreshHud)
        if not ok and CFG.DEBUG then print('AchaBixoLogger HUD: '..tostring(err)) end
    end
end, 500, true)

-- aviso de problema com o site (ou de logger novo): texto vermelho acima do botao, so quando precisa
hudAviso = HUD.new(hx, hy - 17, '', true)
hudAviso:setFontSize(9); cor(hudAviso, HUD_RED); hudAviso:hide()
local avisoAnt = nil
Timer('AchaBixoLoggerHudAviso', function()
    if Rede.avisoHud == avisoAnt then return end
    avisoAnt = Rede.avisoHud
    if avisoAnt then hudAviso:setText('AchaBixo: '..avisoAnt); cor(hudAviso, HUD_RED); hudAviso:setPos(hx, hy - 17); hudAviso:show() else hudAviso:hide() end
end, 1000, true)
-- recarregar sozinho (logger novo): so com a rota parada, sem endemoniado e sem abate esperando loot
Rede.naPZ = naPZ
Rede.naRota = function() return st.fase ~= 'idle' end
Rede.podeRecarregar = function() return naPZ() and st.fase == 'idle' and next(fiends) == nil and next(Eco.bichos) == nil and next(cmb.bichos) == nil and #abertos == 0 end

pcall(cuidaLugarHud)
refreshHud()
print('AchaBixoLogger_v2 v'..LOGGER_VERSAO..' carregado. Aproxime-se de qualquer capitao de barco para iniciar.')
-- FIM DO ARQUIVO
