# =============================================================================
#  AchaBixo Ponte - le os arquivos do AchaBixoLogger e manda tudo para o site
#  (Supabase). Deixe esta janela aberta enquanto joga.
#  Configuracao: config.txt (na mesma pasta).
#
#  v1.11: cada personagem tem os SEUS arquivos (AchaBixo-<Personagem>-log.txt, -pos,
#  -abates, -combate). Uma ponte so atende todos os clientes abertos no PC, e cada
#  exiva, loot e morte vai com o nome do personagem certo.
#  Pareamento: na primeira vez a ponte mostra um codigo de 6 digitos. Digite no site
#  (menu da sua conta > Personagens e pontes) e os personagens desta ponte passam a
#  ser seus. A chave pessoal fica guardada no config.txt (TOKEN=).
#  v1.15: baixada pelo site (menu da conta > Baixar a ponte) ja vem pareada. Manda a
#  propria versao e a do logger em cada envio e se atualiza sozinha (ATUALIZAR=nao desliga).
# =============================================================================
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Host.UI.RawUI.WindowTitle = 'AchaBixo Ponte'
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$PONTE_VERSAO = 173   # o site avisa quem esta com a ponte desatualizada

function Escrever($cor, $txt) { Write-Host ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $txt) -ForegroundColor $cor }
function Parar($txt) { Escrever 'Red' $txt; Read-Host 'Aperte Enter para fechar'; exit 1 }

# ---------- configuracao ----------
$cfgFile = Join-Path $dir 'config.txt'
if (-not (Test-Path $cfgFile)) { Parar "Nao achei o config.txt em $dir" }
$cfg = @{}
foreach ($l in Get-Content $cfgFile) {
  if ($l -match '^\s*([A-Z_]+)\s*=\s*(.*?)\s*$') { $cfg[$matches[1]] = $matches[2] }
}
$url   = ("" + $cfg['SUPABASE_URL']).TrimEnd('/')
$key   = "" + $cfg['SUPABASE_KEY']
$chave = "" + $cfg['CHAVE']
$token = ("" + $cfg['TOKEN']).Trim()
$janela = 90; if ($cfg['JANELA_MIN'] -match '^\d+$') { $janela = [int]$cfg['JANELA_MIN'] }
# pasta onde o AchaBixoLogger grava (LOG= pode ser a pasta ou um arquivo dentro dela)
$pasta = "" + $cfg['LOG']
if ($pasta -and (Test-Path -LiteralPath $pasta -PathType Leaf)) { $pasta = Split-Path -Parent $pasta }
elseif ($pasta -and $pasta -match '\.txt$') { $pasta = Split-Path -Parent $pasta }
if (-not $pasta) { $pasta = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'ZeroBot\Scripts' }
if ($url -notmatch '^https://') { Parar 'SUPABASE_URL vazio ou errado no config.txt' }
if (-not $key) { Parar 'SUPABASE_KEY vazio no config.txt' }
if (-not $chave) { Parar 'CHAVE vazia no config.txt' }
# site (de onde a ponte se atualiza) e se ela pode se atualizar sozinha
$SITE = ("" + $cfg['SITE']).Trim(); if ($SITE -notmatch '^https://') { $SITE = 'https://pedro-manini.github.io/AchaBixo/' }
if (-not $SITE.EndsWith('/')) { $SITE += '/' }
$autoAtualiza = ("" + $cfg['ATUALIZAR']).Trim() -notmatch '^(nao|n|no|0|off|false)$'

$estadoFile = Join-Path $dir 'ponte_estado.txt'   # ate onde cada arquivo ja foi mandado
Escrever 'Cyan' "AchaBixo Ponte v$PONTE_VERSAO ligada. Lendo a pasta: $pasta"
Escrever 'Cyan' "Mandando exivas dos ultimos $janela minutos. Feche esta janela para parar."
if (("" + $cfg['NOME']).Trim()) { Escrever 'DarkGray' 'O NOME do config.txt nao e mais usado: cada personagem vai com o proprio nome.' }
if ($token) { Escrever 'Green' 'Ponte pareada: os personagens desta ponte ficam na sua conta do site.' }
$enviados = 0

# ---------- chave: a pessoal (pareada) ou, sem ela, a do grupo ----------
function Auth { if ($script:token) { return $script:token } return $chave }
$recusaAvisou = [datetime]::MinValue
# o site recusou a chave? devolve $true (tentar de novo depois) e explica na janela
function Recusou($det) {
  if ($det -notmatch 'chave invalida|ponte nao pareada|ponte bloqueada') { return $false }
  if ($det -match 'desatualizad') {
    if (((Get-Date) - $script:recusaAvisou).TotalSeconds -ge 60) {
      if ($det -match 'logger') { Escrever 'Red' "O site so aceita o logger atualizado. $(if ($script:autoAtualiza) { 'Vou baixar o novo; depois recarregue o AchaBixoLogger_v2 no ZeroBot.' } else { "Baixe a ponte nova no site: $SITE (menu da conta > Baixar a ponte)" })" }
      else { Escrever 'Red' "O site so aceita a ponte atualizada. $(if ($script:autoAtualiza) { 'Vou me atualizar sozinha...' } else { "Baixe a nova no site: $SITE (menu da conta > Baixar a ponte)" })" }
      $script:recusaAvisou = Get-Date
      $script:checouVersaoEm = [datetime]::MinValue
    }
    return $true
  }
  if ($script:token -and $det -match 'chave invalida') {
    Escrever 'Red' 'A chave pessoal desta ponte foi desconectada no site. Voltando para a chave do grupo; pareie de novo.'
    $script:token = ''; SalvarToken ''
    return $true
  }
  if (((Get-Date) - $script:recusaAvisou).TotalSeconds -ge 60) {
    if ($det -match 'ponte nao pareada') { Escrever 'Red' 'O grupo agora exige ponte pareada: digite no site o codigo que aparece aqui.' }
    elseif ($det -match 'ponte bloqueada') { Escrever 'Red' 'A sua conta no site esta bloqueada ou ainda nao foi aprovada: a ponte espera.' }
    else { Escrever 'Red' 'O site recusou a CHAVE do grupo. Peca o config.txt atualizado.' }
    $script:recusaAvisou = Get-Date
  }
  return $true
}
function Rpc($nome, $json, $tempo) {
  $h = @{ apikey = $key; 'x-ponte-versao' = "$PONTE_VERSAO"; 'x-logger-versao' = "$($script:lvAtual)" }
  return Invoke-RestMethod -Method Post -Uri "$url/rest/v1/rpc/$nome" -Headers $h `
    -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($json)) -TimeoutSec $tempo
}
function Detalhe($err) { return ("" + $err.ErrorDetails.Message) }
function Codigo($err) { $c = 0; try { $c = [int]$err.Exception.Response.StatusCode } catch {}; return $c }

# ---------- pareamento com a conta do site ----------
function SalvarToken($t) {
  try {
    $linhas = @(Get-Content $cfgFile)
    $achou = $false
    $novas = @(foreach ($l in $linhas) { if ($l -match '^\s*TOKEN\s*=') { $achou = $true; "TOKEN=$t" } else { $l } })
    if (-not $achou) { $novas = $novas + @('', '# Chave pessoal desta ponte (pareada com a sua conta do Discord). Nao repasse.', "TOKEN=$t") }
    Set-Content -Path $cfgFile -Value $novas -Encoding ASCII
  } catch { Escrever 'Yellow' "nao consegui guardar a chave no config.txt: $($_.Exception.Message)" }
}
$pareamento = $null; $parEspera = [datetime]::MinValue
function MostrarCodigo {
  Write-Host ''
  Escrever 'Yellow' '=================================================================='
  Escrever 'Yellow' ("  PAREAR ESTA PONTE COM A SUA CONTA:  codigo  {0}" -f $script:pareamento.codigo)
  Escrever 'Yellow' '  No site: menu da sua conta > Personagens e pontes > digite o codigo.'
  Escrever 'Yellow' '=================================================================='
  Write-Host ''
  $script:pareamento.mostrou = Get-Date
}
function Parear {
  if ($script:token -or (Get-Date) -lt $script:parEspera) { return }
  if (-not $script:pareamento -or ((Get-Date) - $script:pareamento.desde).TotalMinutes -ge 9) {
    $cod = '{0:D6}' -f (Get-Random -Minimum 0 -Maximum 1000000)
    $seg = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
    $json = @{ p_chave = $chave; p_codigo = $cod; p_segredo = $seg; p_pc = ("" + $env:COMPUTERNAME) } | ConvertTo-Json -Compress
    try {
      $null = Rpc 'ponte_parear_pedir' $json 10
      $script:pareamento = @{ codigo = $cod; segredo = $seg; desde = Get-Date; consulta = [datetime]::MinValue; mostrou = [datetime]::MinValue }
      MostrarCodigo
    } catch {
      $det = Detalhe $_
      if ($det -match 'ponte_parear_pedir|Could not find') { Escrever 'DarkGray' 'pareamento: o site ainda nao tem o SQL novo (tento de novo em 10 min)'; $script:parEspera = (Get-Date).AddMinutes(10) }
      else { $script:parEspera = (Get-Date).AddSeconds(30) }
    }
    return
  }
  if (((Get-Date) - $script:pareamento.consulta).TotalSeconds -lt 3) { return }
  $script:pareamento.consulta = Get-Date
  $json = @{ p_codigo = $script:pareamento.codigo; p_segredo = $script:pareamento.segredo } | ConvertTo-Json -Compress
  try { $r = Rpc 'ponte_parear_status' $json 10 } catch { return }
  if ($r -and $r.estado -eq 'pareado' -and $r.token) {
    $script:token = "" + $r.token; SalvarToken $script:token; $script:pareamento = $null
    Escrever 'Green' ("Ponte pareada com a conta de " + $r.conta + "! Os personagens desta ponte agora sao seus no site.")
  } elseif ($r -and $r.estado -eq 'expirado') {
    $script:pareamento = $null
  } elseif (((Get-Date) - $script:pareamento.mostrou).TotalMinutes -ge 2) {
    MostrarCodigo
  }
}

# ---------- personagens: um conjunto de arquivos por personagem ----------
$sets = @{}
$estado = @{}
if (Test-Path $estadoFile) {
  foreach ($l in Get-Content $estadoFile) { if ($l -match '^(.+)\|(\d+)\|(\d+)$') { $estado[$matches[1]] = @([long]$matches[2], [long]$matches[3]) } }
}
function SalvarEstado {
  $linhas = @(foreach ($S in $script:sets.Values) { "{0}|{1}|{2}" -f $S.k, $S.off, $S.offCaca })
  try { Set-Content -Path $estadoFile -Value $linhas -Encoding UTF8 } catch {}
}
function NovoSet($k, $legado) {
  if ($legado) {
    $S = @{ log = (Join-Path $pasta 'AchaBixoLogger_v2_log.txt'); pos = (Join-Path $pasta 'AchaBixoLogger_v2_pos.txt')
            caca = (Join-Path $pasta 'AchaBixoLogger_v2_abates.txt'); cmb = (Join-Path $pasta 'AchaBixoLogger_v2_combate.txt') }
  } else {
    $S = @{ log = (Join-Path $pasta "AchaBixo-${k}-log.txt"); pos = (Join-Path $pasta "AchaBixo-${k}-pos.txt")
            caca = (Join-Path $pasta "AchaBixo-${k}-abates.txt"); cmb = (Join-Path $pasta "AchaBixo-${k}-combate.txt") }
  }
  $S.k = $k; $S.legado = [bool]$legado; $S.nome = ''; $S.ativo = $true; $S.off = 0L; $S.offCaca = 0L
  $S.lv = 0; $S.jogUlt = $null; $S.jogEnvEm = [datetime]::MinValue; $S.jogEspera = [datetime]::MinValue
  $S.logEspera = [datetime]::MinValue; $S.cacaEspera = [datetime]::MinValue
  $S.cmbUlt = $null; $S.cmbEnvEm = [datetime]::MinValue; $S.cmbEspera = [datetime]::MinValue; $S.cmbMostrou = $false
  if ($script:estado.ContainsKey($k)) {
    $S.off = $script:estado[$k][0]; $S.offCaca = $script:estado[$k][1]
  } elseif ($legado) {
    # arquivos da versao antiga: continua de onde a ponte antiga parou
    $p1 = Join-Path $dir 'ponte_posicao.txt'; $p2 = Join-Path $dir 'ponte_posicao_abates.txt'
    if (Test-Path $p1) { try { $S.off = [long](Get-Content $p1 -TotalCount 1) } catch {} }
    if (Test-Path $p2) { try { $S.offCaca = [long](Get-Content $p2 -TotalCount 1) } catch {} }
  }
  $script:sets[$k] = $S
  return $S
}
function NomeDe($S) {
  if ($S.nome) { return $S.nome }
  if ($S.legado) { return ("" + $env:USERNAME) }
  return ($S.k -replace '_', ' ')
}
function Tag($S) { if ($script:sets.Count -gt 1) { return "[" + (NomeDe $S) + "] " } return '' }
$procurouEm = [datetime]::MinValue; $avisouVazio = $false
function AcharPersonagens {
  if (((Get-Date) - $script:procurouEm).TotalSeconds -lt 5) { return }
  $script:procurouEm = Get-Date
  if (-not (Test-Path -LiteralPath $pasta)) { return }
  foreach ($f in @(Get-ChildItem -LiteralPath $pasta -Filter 'AchaBixo-*.txt' -ErrorAction SilentlyContinue)) {
    if ($f.Name -match '^AchaBixo-(.+)-(pos|log|abates|combate)\.txt$') {
      $k = $matches[1]
      if (-not $script:sets.ContainsKey($k)) { $null = NovoSet $k $false; Escrever 'Cyan' ("personagem encontrado: " + ($k -replace '_', ' ')) }
    }
  }
  # AchaBixoLogger antigo (antes da v1.11) ainda carregado em algum cliente
  if (-not $script:sets.ContainsKey('(antigo)') -and ((Test-Path (Join-Path $pasta 'AchaBixoLogger_v2_pos.txt')) -or (Test-Path (Join-Path $pasta 'AchaBixoLogger_v2_log.txt')))) {
    $null = NovoSet '(antigo)' $true
  }
  # so olha de perto quem mexeu nos arquivos nos ultimos 15 min (ou ainda tem linha para mandar)
  foreach ($S in @($script:sets.Values)) {
    $ult = [datetime]::MinValue; $falta = $false
    foreach ($q in @(@($S.log, $S.off), @($S.caca, $S.offCaca), @($S.pos, -1L), @($S.cmb, -1L))) {
      if (Test-Path -LiteralPath $q[0]) {
        $it = Get-Item -LiteralPath $q[0]
        if ($it.LastWriteTime -gt $ult) { $ult = $it.LastWriteTime }
        if ($q[1] -ge 0 -and $it.Length -ne $q[1]) { $falta = $true }
      }
    }
    $S.ativo = $falta -or (((Get-Date) - $ult).TotalMinutes -lt 15)
  }
  if ($script:sets.Count -eq 0 -and -not $script:avisouVazio) {
    Escrever 'Yellow' 'Esperando o AchaBixoLogger_v2 (carregue o script no ZeroBot).'
    $script:avisouVazio = $true
  }
}

# ---------- leitor: so o que entrou de novo num arquivo ----------
# chama $fn para cada linha completa; para no primeiro 'tentar' (sem internet etc.)
function LerNovas($arq, $off, $fn) {
  if (-not (Test-Path -LiteralPath $arq)) { return @($off, 'ok') }
  $len = (Get-Item -LiteralPath $arq).Length
  if ($len -lt $off) { $off = 0L }   # o arquivo foi apagado ou limpo
  if ($len -le $off) { return @($off, 'ok') }
  $fs = [IO.File]::Open($arq, 'Open', 'Read', 'ReadWrite')
  try { $null = $fs.Seek($off, 'Begin'); $buf = New-Object byte[] ($len - $off); $n = $fs.Read($buf, 0, $buf.Length) } finally { $fs.Close() }
  $inicio = $off; $pos = 0; $res = 'ok'
  while ($pos -lt $n) {
    $nl = [Array]::IndexOf($buf, [byte]10, $pos)
    if ($nl -lt 0 -or $nl -ge $n) { break }      # linha ainda incompleta: espera
    $line = [Text.Encoding]::UTF8.GetString($buf, $pos, $nl - $pos).TrimEnd("`r")
    $r = if ($line.Trim()) { & $fn $line } else { 'pular' }
    if ($r -eq 'tentar') { $res = 'tentar'; break }
    $pos = $nl + 1
    $off = $inicio + $pos
  }
  return @($off, $res)
}

# ---------- exivas ----------
# devolve: 'ok', 'pular' (linha invalida/velha/recusada) ou 'tentar' (sem internet)
function Enviar($S, $line) {
  $re = '^\s*(\d+),(\d+),(\d+)\s+(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\s+(.*?)(\s+\|\s+[^|]*)?\s*$'
  if ($line -notmatch $re) { return 'pular' }
  $x = [int]$matches[1]; $y = [int]$matches[2]; $z = [int]$matches[3]; $msg = $matches[5]
  $cidade = if ($matches[6]) { $matches[6].Trim(' ', '|') } else { '' }
  $t = [datetime]::ParseExact($matches[4], 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
  if (((Get-Date) - $t).TotalMinutes -gt $janela) { return 'pular' }
  $body = @{ p_chave = (Auth); p_x = $x; p_y = $y; p_z = $z; p_mensagem = $msg
             p_jogo_em = $t.ToString('yyyy-MM-ddTHH:mm:sszzz'); p_nome = (NomeDe $S) } | ConvertTo-Json -Compress
  try {
    $null = Rpc 'enviar_exiva' $body 15
    $script:enviados++
    $curta = $msg -replace '\s*Be prepared.*$', ''
    Escrever 'Green' ("{0}enviado #{1}: {2},{3},{4} {5} {6}" -f (Tag $S), $script:enviados, $x, $y, $z, $curta, $cidade)
    return 'ok'
  } catch {
    $det = Detalhe $_; $code = Codigo $_
    if (Recusou $det) { return 'tentar' }
    if ($code -ge 400 -and $code -lt 500) {
      if ($det -match 'muitos envios') { return 'tentar' }
      Escrever 'Yellow' "linha recusada pelo site: $det"
      return 'pular'
    }
    Escrever 'Yellow' "sem conexao com o site, tentando de novo... ($($_.Exception.Message))"
    return 'tentar'
  }
}
function Exivas($S) {
  if ((Get-Date) -lt $S.logEspera) { return }
  $r = LerNovas $S.log $S.off { param($line) Enviar $S $line }
  if ($r[0] -ne $S.off) { $S.off = $r[0]; SalvarEstado }
  if ($r[1] -eq 'tentar') { $S.logEspera = (Get-Date).AddSeconds(5) }
}

# ---------- posicao do personagem (boneco no site) ----------
$olhando = 1   # quantos sites abertos o banco informou (comeca supondo que tem alguem)
function LerPosicao($S) {
  if (-not (Test-Path -LiteralPath $S.pos)) { return $null }
  try {
    $fs = [IO.File]::Open($S.pos, 'Open', 'Read', 'ReadWrite')
    try { $sr = New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8); $l = $sr.ReadLine(); $l2 = $sr.ReadLine() } finally { $fs.Close() }
  } catch { return $null }
  if ($l -notmatch '^\s*(\d+),(\d+),(\d+)\s+(\d+)\s*(.*?)\s*$') { return $null }
  $idade = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - [long]$matches[4]
  $r = @{ x = [int]$matches[1]; y = [int]$matches[2]; z = [int]$matches[3]; nome = $matches[5]
         fresco = ($idade -le 15 -and $idade -ge -60); info = $null; infoTxt = '' }
  # linha 2 (opcional): outfit, direcao, level, vocacao -> "dir=2;type=1385;...;voc=7"
  if ($l2) {
    $info = [ordered]@{}
    foreach ($par in $l2.Split(';')) { if ($par -match '^\s*([A-Za-z]{1,12})=(-?\d{1,9})\s*$') { $info[$matches[1]] = [long]$matches[2] } }
    if ($info.Count -gt 0) { $info['pv'] = $PONTE_VERSAO; $r.info = $info; $r.infoTxt = $l2.Trim() }
  }
  return $r
}
# com alguem olhando o site: manda a posicao quando voce anda (a cada 1,5 s).
# sem ninguem olhando: so o sinal de vida a cada 10 s (ja leva a posicao junto).
# Personagem com o script parado (arquivo velho): nao manda nada, sai da lista de online.
function Jogador($S) {
  $p = LerPosicao $S
  # so aceita o nome que bate com o nome do arquivo (na troca de personagem no mesmo cliente o
  # arquivo do anterior podia receber o nome do novo, e os dois personagens se misturavam)
  if ($p -and $p.nome -and -not $S.legado -and (($p.nome -replace '[^A-Za-z0-9]', '_') -ne $S.k)) { $p.nome = '' }
  if ($p -and $p.info -and $p.info.Contains('av')) { $S.lv = [int]$p.info['av']; $script:lvAtual = $S.lv }
  if ($p -and $p.nome -and $S.nome -ne $p.nome) {
    $S.nome = $p.nome; Escrever 'Cyan' "Personagem: $($p.nome) (e o nome que aparece no site)"
  }
  if (-not $p -or -not $p.fresco -or (Get-Date) -lt $S.jogEspera) { return }
  $txt = "$($p.x),$($p.y),$($p.z) $($p.infoTxt)"
  $desde = ((Get-Date) - $S.jogEnvEm).TotalSeconds
  $mudou = ($txt -ne $S.jogUlt) -and ($script:olhando -gt 0) -and ($desde -ge 1.5)
  if (-not ($mudou -or $desde -ge 10)) { return }
  $body = @{ p_chave = (Auth); p_nome = (NomeDe $S); p_x = $p.x; p_y = $p.y; p_z = $p.z }
  if ($p.info) { $body.p_info = $p.info }
  $json = $body | ConvertTo-Json -Compress
  $S.jogEnvEm = Get-Date
  try {
    $resp = Rpc 'atualizar_jogador' $json 10
    if ("$resp" -match '^\d+$') { $script:olhando = [int]"$resp" } else { $script:olhando = 1 }
    $S.jogUlt = $txt
  } catch {
    $det = Detalhe $_
    if (Recusou $det) { $S.jogEspera = (Get-Date).AddSeconds(20); return }
    $S.jogEspera = (Get-Date).AddSeconds(5)
  }
}

# ---------- cacada: avistados, abates (ranking) e mortes ----------
# linha: "abate 1797144537 101 32003,32001,7 ajudou Dragon Lord"
# linha: "aparencia 1797144537 101 39,0,0,0,0,0 Dragon Lord" (outfit do bicho, para O Armazem)
function EnviarAparencia($m) {
  $ap = @{ type = [int]$m[3]; head = [int]$m[4]; body = [int]$m[5]; legs = [int]$m[6]; feet = [int]$m[7]; addons = [int]$m[8] }
  $body = @{ p_chave = (Auth); p_monstro = $m[9]; p_aparencia = $ap } | ConvertTo-Json -Compress -Depth 3
  try {
    $null = Rpc 'registrar_aparencia' $body 10
    return 'ok'
  } catch {
    if (Recusou (Detalhe $_)) { return 'tentar' }
    $code = Codigo $_
    # sem o SQL novo (ou recusado): pula a aparencia, para nao travar os abates que vem depois
    if ($code -ge 400 -and $code -lt 500) { return 'pular' }
    return 'tentar'
  }
}
# linha: "rip 1797144537 101 32003,32001,7 dragon lord" (voce morreu no encontro: historico de mortes)
function EnviarRip($S, $m) {
  if ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - [long]$m[1] -gt 6 * 86400) { return 'pular' }
  $quando = [DateTimeOffset]::FromUnixTimeSeconds([long]$m[1]).ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
  $body = @{ p_chave = (Auth); p_nome = (NomeDe $S); p_monstro = $m[6]; p_criatura = [long]$m[2]
             p_x = [int]$m[3]; p_y = [int]$m[4]; p_z = [int]$m[5]; p_quando = $quando } | ConvertTo-Json -Compress
  try {
    $null = Rpc 'registrar_rip' $body 10
    Escrever 'Red' ((Tag $S) + "R.I.P.: obliterado por " + $m[6] + " (foi para o historico de mortes do site)")
    return 'ok'
  } catch {
    $code = Codigo $_; $det = Detalhe $_
    if (Recusou $det) { return 'tentar' }
    if ($det -match 'muitos envios') { return 'pular' }
    if ($det -match 'registrar_rip|Could not find') { Escrever 'Yellow' 'o historico de mortes precisa do SQL novo no Supabase'; return 'pular' }
    if ($code -ge 400 -and $code -lt 500) { return 'pular' }
    return 'tentar'
  }
}
# linha: "varre 1797144537 11 32850,31610 32854,31610 ..." (por onde voce passou: o site pinta a parte ja olhada)
$avisouVarre = $false
function EnviarVarredura($S, $m) {
  $quando = [long]$m[1]; $zv = [int]$m[2]; $lista = "" + $m[3]   # copia antes: o -match abaixo troca o $matches
  if ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - $quando -gt 20 * 60) { return 'pular' }   # velha: nao serve mais
  $pts = New-Object System.Collections.Generic.List[int]
  foreach ($par in ($lista -split '\s+')) {
    if ($par -match '^(\d+),(\d+)$') { $pts.Add([int]$matches[1]); $pts.Add([int]$matches[2]) }
  }
  if ($pts.Count -lt 2) { return 'pular' }
  $iso = [DateTimeOffset]::FromUnixTimeSeconds($quando).ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
  $body = '{"p_chave":' + (ConvertTo-Json (Auth) -Compress) + ',"p_nome":' + (ConvertTo-Json (NomeDe $S) -Compress) +
          ',"p_z":' + $zv + ',"p_pontos":[' + ($pts -join ',') + '],"p_quando":"' + $iso + '"}'
  try {
    $null = Rpc 'registrar_varredura' $body 10
    return 'ok'
  } catch {
    $code = Codigo $_; $det = Detalhe $_
    if (Recusou $det) { return 'tentar' }
    if ($det -match 'registrar_varredura|Could not find') {
      if (-not $script:avisouVarre) { Escrever 'Yellow' 'a area varrida precisa do SQL novo no Supabase (o resto continua)'; $script:avisouVarre = $true }
      return 'pular'
    }
    if ($code -ge 400 -and $code -lt 500) { return 'pular' }
    return 'tentar'
  }
}
# linha: "spawn 1797144537 7 8090,7980,12 8091,7980,3 | dragon lord" (onde cada monstro aparece, em blocos de 4x4 sqm)
$avisouSpawn = $false
function EnviarSpawn($S, $m) {
  $quando = [long]$m[1]; $zs = [int]$m[2]; $lista = "" + $m[3]; $monstro = ("" + $m[4]).Trim()   # copia antes: o -match abaixo troca o $matches
  if ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - $quando -gt 6 * 86400) { return 'pular' }
  $pts = New-Object System.Collections.Generic.List[int]
  foreach ($t in ($lista -split '\s+')) {
    if ($t -match '^(\d+),(\d+),(\d+)$') { $pts.Add([int]$matches[1]); $pts.Add([int]$matches[2]); $pts.Add([int]$matches[3]) }
  }
  if ($pts.Count -lt 3 -or -not $monstro) { return 'pular' }
  $body = '{"p_chave":' + (ConvertTo-Json (Auth) -Compress) + ',"p_monstro":' + (ConvertTo-Json $monstro -Compress) +
          ',"p_z":' + $zs + ',"p_pontos":[' + ($pts -join ',') + ']}'
  try {
    $null = Rpc 'registrar_spawns' $body 10
    return 'ok'
  } catch {
    $code = Codigo $_; $det = Detalhe $_
    if (Recusou $det) { return 'tentar' }
    if ($det -match 'registrar_spawns|Could not find') {
      if (-not $script:avisouSpawn) { Escrever 'Yellow' 'o mapa de spawns precisa do SQL novo no Supabase (o resto continua)'; $script:avisouSpawn = $true }
      return 'pular'
    }
    if ($code -ge 400 -and $code -lt 500) { return 'pular' }
    return 'tentar'
  }
}
$avisouCaca = $false
function EnviarCaca($S, $line) {
  if ($line -match '^\s*varre\s+(\d+)\s+(\d+)\s+(.+?)\s*$') { return (EnviarVarredura $S $matches) }
  if ($line -match '^\s*spawn\s+(\d+)\s+(\d+)\s+(.+?)\s+\|\s*(.+?)\s*$') { return (EnviarSpawn $S $matches) }
  if ($line -match '^\s*rip\s+(\d+)\s+(\d+)\s+(\d+),(\d+),(\d+)\s+(.+?)\s*$') { return (EnviarRip $S $matches) }
  if ($line -match '^\s*aparencia\s+(\d+)\s+(\d+)\s+(\d+),(\d+),(\d+),(\d+),(\d+),(\d+)\s+(.+?)\s*$') { return (EnviarAparencia $matches) }
  if ($line -notmatch '^\s*(avistado|detectado|abate|morte)\s+(\d+)\s+(\d+)\s+(\d+),(\d+),(\d+)\s+(?:(loot|ajudou)\s+)?(.+?)(?:\s+\|\s*(.*?))?\s*$') { return 'pular' }
  $tipo = $matches[1]; $papel = $matches[7]
  if ($tipo -eq 'detectado') { $tipo = 'avistado'; $papel = 'raiox' }   # outro andar, no raio-X: vai como avistado marcado
  $quando = [DateTimeOffset]::FromUnixTimeSeconds([long]$matches[2]).ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
  if ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - [long]$matches[2] -gt 6 * 86400) { return 'pular' }
  $m = $matches
  $body = @{ p_chave = (Auth); p_nome = (NomeDe $S); p_tipo = $tipo; p_criatura = [long]$m[3]; p_monstro = $m[8]
             p_x = [int]$m[4]; p_y = [int]$m[5]; p_z = [int]$m[6]; p_papel = $papel; p_quando = $quando; p_loot = $m[9] } | ConvertTo-Json -Compress
  try {
    $null = Rpc 'registrar_cacada' $body 10
    if ($tipo -eq 'abate') { Escrever 'Magenta' ((Tag $S) + "abate de " + $m[8] + " registrado no ranking" + $(if ($m[7] -eq 'loot') { ' (seu loot' + $(if ($m[9]) { ': ' + $m[9] } else { '' }) + ')' } else { ' (participou)' })) }
    elseif ($tipo -eq 'morte') { Escrever 'DarkGray' ((Tag $S) + "viu " + $m[8] + " endemoniado morrer (nao conta no ranking)") }
    return 'ok'
  } catch {
    $code = Codigo $_; $det = Detalhe $_
    if (Recusou $det) { return 'tentar' }
    if ($det -match 'muitos envios') { return 'tentar' }
    if ($det -match 'registrar_cacada|Could not find') { if (-not $script:avisouCaca) { Escrever 'Yellow' 'o ranking precisa do SQL novo no Supabase (os exivas continuam)'; $script:avisouCaca = $true }; return 'tentar' }
    if ($code -ge 400 -and $code -lt 500) { return 'pular' }
    return 'tentar'
  }
}
function Caca($S) {
  if ((Get-Date) -lt $S.cacaEspera) { return }
  $r = LerNovas $S.caca $S.offCaca { param($line) EnviarCaca $S $line }
  if ($r[0] -ne $S.offCaca) { $S.offCaca = $r[0]; SalvarEstado }
  if ($r[1] -eq 'tentar') { $S.cacaEspera = (Get-Date).AddSeconds(20) }
}

# ---------- combate ao vivo: sua vida e a do endemoniado, para quem assiste no site ----------
# O script grava AchaBixo-<Personagem>-combate.txt (linha 1: horario; linha 2: o estado em
# JSON, vazia quando nao tem endemoniado). Com alguem olhando o site manda a cada ~0,5 s
# quando muda; sem ninguem, a cada 5 s. O fim do encontro vai na hora.
function LerCombate($S) {
  if (-not (Test-Path -LiteralPath $S.cmb)) { return '' }
  try {
    $fs = [IO.File]::Open($S.cmb, 'Open', 'Read', 'ReadWrite')
    try { $sr = New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8); $l1 = $sr.ReadLine(); $l2 = $sr.ReadLine() } finally { $fs.Close() }
  } catch { return $null }                       # sendo gravado agora: le de novo na proxima volta
  if ($l1 -notmatch '^\s*(\d+)\s*$') { return $null }
  $idade = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - [long]$matches[1]
  if ($idade -gt 6 -or $idade -lt -60) { return '' }   # script parado ou fechado: sem combate
  $j = ("" + $l2).Trim()
  if (-not $j) { return '' }
  if ($j.Length -gt 2500 -or -not $j.StartsWith('{')) { return '' }
  try { $null = $j | ConvertFrom-Json } catch { return $null }
  return $j
}
function Combate($S) {
  if ((Get-Date) -lt $S.cmbEspera) { return }
  $j = LerCombate $S
  if ($null -eq $j) { return }
  $desde = ((Get-Date) - $S.cmbEnvEm).TotalSeconds
  if ($j -eq $S.cmbUlt) {
    if (-not $j -or $desde -lt 4) { return }     # parado: repete a cada 4 s (o site sabe que continua)
  } elseif ($j) {
    $min = if ($script:olhando -gt 0) { 0.45 } else { 5 }
    if ($desde -lt $min) { return }
  }
  $estadoJ = if ($j) { $j } else { 'null' }
  $json = '{"p_chave":' + (ConvertTo-Json (Auth) -Compress) + ',"p_nome":' + (ConvertTo-Json (NomeDe $S) -Compress) + ',"p_estado":' + $estadoJ + '}'
  $S.cmbEnvEm = Get-Date
  try {
    $resp = Rpc 'atualizar_combate' $json 5
    if ("$resp" -match '^\d+$') { $script:olhando = [int]"$resp" }
    $S.cmbUlt = $j
    if ($j -and -not $S.cmbMostrou) { Escrever 'Magenta' ((Tag $S) + 'endemoniado na tela: combate ao vivo no site'); $S.cmbMostrou = $true }
    elseif (-not $j -and $S.cmbMostrou) { Escrever 'DarkGray' ((Tag $S) + 'fim do encontro'); $S.cmbMostrou = $false }
  } catch {
    $det = Detalhe $_
    if (Recusou $det) { $S.cmbEspera = (Get-Date).AddSeconds(20); return }
    if ($det -match 'atualizar_combate|Could not find') {
      Escrever 'Yellow' 'o combate ao vivo precisa do SQL novo no Supabase (o resto continua)'
      $S.cmbEspera = (Get-Date).AddMinutes(2); return
    }
    $S.cmbEspera = (Get-Date).AddSeconds(3)
  }
}

# ---------- versoes: confere o minimo no banco e se atualiza sozinha ----------
# De 30 em 30 min (e na hora, se o site recusar por versao) le ponte_min e logger_min. Ponte velha:
# baixa a ponte e o logger novos do site (pasta ponte/), confere, troca e reinicia (o config.txt fica).
# Logger velho: baixa o logger novo para a pasta do ZeroBot; falta so recarregar no ZeroBot.
$lvAtual = 0
$minimos = @{ ponte = 0; logger = 0 }; $checouVersaoEm = [datetime]::MinValue; $luaBaixado = 0
function VersaoDoLua($txt) { if ($txt -match 'LOGGER_VERSAO\s*=\s*(\d+)') { return [int]$matches[1] } return 0 }
function ChecaVersoes {
  if (((Get-Date) - $script:checouVersaoEm).TotalMinutes -lt 30) { return }
  $script:checouVersaoEm = Get-Date
  try {
    $r = Invoke-RestMethod -Uri "$url/rest/v1/ajustes?select=chave,valor&chave=in.(ponte_min,logger_min)" -Headers @{ apikey = $key } -TimeoutSec 10
    foreach ($a in @($r)) { if ("$($a.valor)" -match '^\d+$') { $script:minimos[("" + $a.chave) -replace '_min$', ''] = [int]$a.valor } }
  } catch { return }
  $lvVelho = @($script:sets.Values | Where-Object { $_.ativo -and $_.lv -gt 0 -and $_.lv -lt $script:minimos.logger }).Count -gt 0
  if ($script:minimos.ponte -gt $PONTE_VERSAO) { Atualizar 'ponte' }
  elseif ($lvVelho) {
    if ($script:luaBaixado -ge $script:minimos.logger) { Escrever 'Yellow' 'O logger novo ja esta na pasta: recarregue o AchaBixoLogger_v2 no ZeroBot de cada cliente.' }
    else { Atualizar 'logger' }
  }
}
function Atualizar($qual) {
  if (-not $script:autoAtualiza) {
    Escrever 'Red' "$(if ($qual -eq 'ponte') { 'A ponte esta desatualizada' } else { 'O logger esta desatualizado' }). Baixe a nova no site: $SITE (menu da conta > Baixar a ponte). Extraia por cima da pasta da ponte."
    return
  }
  Escrever 'Yellow' "Atualizando ($(if ($qual -eq 'ponte') { 'ponte desatualizada' } else { 'logger desatualizado' })): baixando do site..."
  $tmp = Join-Path $env:TEMP ('achabixo_' + [guid]::NewGuid().ToString('N'))
  try {
    $null = New-Item -ItemType Directory -Path $tmp
    foreach ($f in @('AchaBixoPonte.ps1', 'AchaBixoLogger_v2.lua', 'LEIA-ME.txt')) {
      Invoke-WebRequest -UseBasicParsing -Uri ("${SITE}ponte/$f" + '?v=' + [DateTime]::UtcNow.Ticks) -OutFile (Join-Path $tmp $f) -TimeoutSec 30
    }
    # confere antes de trocar: arquivo inteiro, versao nova e sem erro de sintaxe
    $novo = [IO.File]::ReadAllText((Join-Path $tmp 'AchaBixoPonte.ps1'))
    if ($novo -notmatch '\$PONTE_VERSAO = (\d+)') { throw 'o arquivo da ponte veio estranho' }
    $pvNova = [int]$matches[1]
    $erros = $null; $null = [System.Management.Automation.Language.Parser]::ParseInput($novo, [ref]$null, [ref]$erros)
    if ($erros -and $erros.Count) { throw 'o arquivo da ponte veio com erro' }
    $lvNova = VersaoDoLua ([IO.File]::ReadAllText((Join-Path $tmp 'AchaBixoLogger_v2.lua')))
    if ($lvNova -le 0) { throw 'o arquivo do logger veio estranho' }
    if ($pvNova -lt $script:minimos.ponte -or $lvNova -lt $script:minimos.logger) { Escrever 'Yellow' 'O site ainda nao tem os arquivos novos. Tento de novo em 30 min.'; return }
    # logger: so troca se o da pasta for mais velho
    $luaPasta = Join-Path $pasta 'AchaBixoLogger_v2.lua'
    $lvPasta = 0; if (Test-Path -LiteralPath $luaPasta) { $lvPasta = VersaoDoLua ([IO.File]::ReadAllText($luaPasta)) }
    if ($lvNova -gt $lvPasta) { Copy-Item -LiteralPath (Join-Path $tmp 'AchaBixoLogger_v2.lua') -Destination $luaPasta -Force; Escrever 'Green' "Logger v$lvNova salvo em $pasta. Recarregue o AchaBixoLogger_v2 no ZeroBot de cada cliente." }
    $script:luaBaixado = [Math]::Max($lvNova, $lvPasta)
    Copy-Item -LiteralPath (Join-Path $tmp 'LEIA-ME.txt') -Destination (Join-Path $dir 'LEIA-ME.txt') -Force
    if ($pvNova -gt $PONTE_VERSAO) {
      Copy-Item -LiteralPath (Join-Path $tmp 'AchaBixoPonte.ps1') -Destination (Join-Path $dir 'AchaBixoPonte.ps1') -Force
      Escrever 'Green' "Ponte atualizada para v$pvNova. Reiniciando..."
      SalvarEstado
      & (Join-Path $dir 'AchaBixoPonte.ps1')
      exit
    }
  } catch {
    Escrever 'Red' "Nao consegui me atualizar sozinha ($($_.Exception.Message)). Baixe no site: $SITE (menu da conta > Baixar a ponte)"
  } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

# ---------- loop: 4x por segundo, cada personagem ativo ----------
while ($true) {
  AcharPersonagens
  Parear
  ChecaVersoes
  foreach ($S in @($sets.Values)) {
    if (-not $S.ativo) { continue }
    $script:lvAtual = $S.lv
    Jogador $S
    Exivas $S
    Caca $S
    Combate $S
  }
  Start-Sleep -Milliseconds 250   # exiva chega no site quase na hora
}
