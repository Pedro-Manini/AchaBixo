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
#  v1.18.5: le os arquivos em pedacos (log velho e grande nao trava mais o boneco no site),
#  pula de uma vez o que passou do prazo, ignora arquivos parados do logger antigo, fecha
#  outra ponte aberta na mesma pasta e avisa quando ha dois loggers no mesmo personagem.
#  v1.19.4: guarda ate onde leu tambem na pasta do logger (zip novo em outra pasta nao relê
#  6 dias de cacada), manda primeiro o que e novo quando tem muita coisa atrasada, nao manda
#  avistado velho e manda a Echo Raid que o logger 176 ve.
# =============================================================================
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Host.UI.RawUI.WindowTitle = 'AchaBixo Ponte'
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$PONTE_VERSAO = 175   # o site avisa quem esta com a ponte desatualizada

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
# v175: copia na pasta do logger. Uma ponte nova numa pasta nova (zip baixado de novo) continua de
# onde a outra parou, em vez de reler e mandar de novo a cacada de 6 dias.
$estadoPasta = Join-Path $pasta 'AchaBixoPonte_estado.txt'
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
foreach ($ef in @($estadoFile, $estadoPasta)) {   # dos dois, o que foi mais longe
  if (-not (Test-Path -LiteralPath $ef)) { continue }
  try {
    foreach ($l in Get-Content -LiteralPath $ef) {
      if ($l -match '^(.+)\|(\d+)\|(\d+)$') {
        $a = [long]$matches[2]; $b = [long]$matches[3]; $k0 = $matches[1]
        if ($estado.ContainsKey($k0)) { $a = [Math]::Max($a, $estado[$k0][0]); $b = [Math]::Max($b, $estado[$k0][1]) }
        $estado[$k0] = @($a, $b)
      }
    }
  } catch {}
}
function SalvarEstado {
  $linhas = @(foreach ($S in $script:sets.Values) { "{0}|{1}|{2}" -f $S.k, $S.off, $S.offCaca })
  try { Set-Content -Path $estadoFile -Value $linhas -Encoding UTF8 } catch {}
  try { Set-Content -LiteralPath $estadoPasta -Value $linhas -Encoding UTF8 } catch {}
}
function NovoSet($k, $legado) {
  if ($legado) {
    $S = @{ log = (Join-Path $pasta 'AchaBixoLogger_v2_log.txt'); pos = (Join-Path $pasta 'AchaBixoLogger_v2_pos.txt')
            caca = (Join-Path $pasta 'AchaBixoLogger_v2_abates.txt'); cmb = (Join-Path $pasta 'AchaBixoLogger_v2_combate.txt') }
  } else {
    $S = @{ log = (Join-Path $pasta "AchaBixo-${k}-log.txt"); pos = (Join-Path $pasta "AchaBixo-${k}-pos.txt")
            caca = (Join-Path $pasta "AchaBixo-${k}-abates.txt"); cmb = (Join-Path $pasta "AchaBixo-${k}-combate.txt") }
  }
  $S.k = $k; $S.legado = [bool]$legado; $S.nome = ''; $S.ativo = $true; $S.off = 0L; $S.offCaca = 0L; $S.vivoIni = $null; $S.vivo = 0L
  $S.lv = 0; $S.frescoEm = [datetime]::MinValue; $S.jogUlt = $null; $S.jogEnvEm = [datetime]::MinValue; $S.jogEspera = [datetime]::MinValue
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
$procurouEm = [datetime]::MinValue; $avisouVazio = $false; $avisouLegado = $false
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
  # AchaBixoLogger antigo (antes da v1.11) ainda carregado em algum cliente. So conta se ele
  # gravou nos ultimos 15 min: arquivo parado dele e lixo (e mandava linhas com nome errado).
  if (-not $script:sets.ContainsKey('(antigo)')) {
    $ultLeg = [datetime]::MinValue
    foreach ($f in @('AchaBixoLogger_v2_pos.txt', 'AchaBixoLogger_v2_log.txt', 'AchaBixoLogger_v2_abates.txt')) {
      $q = Join-Path $pasta $f
      if (Test-Path -LiteralPath $q) { $t = (Get-Item -LiteralPath $q).LastWriteTime; if ($t -gt $ultLeg) { $ultLeg = $t } }
    }
    if ($ultLeg -ne [datetime]::MinValue) {
      if (((Get-Date) - $ultLeg).TotalMinutes -lt 15) {
        $null = NovoSet '(antigo)' $true
        Escrever 'Yellow' 'Tem um AchaBixoLogger MUITO antigo (antes da v1.11) ligado no ZeroBot. Desligue ele e use o AchaBixoLogger_v2 novo.'
      } elseif (-not $script:avisouLegado) {
        Escrever 'DarkGray' ("Arquivos do logger antigo (AchaBixoLogger_v2_*.txt) parados desde " + $ultLeg.ToString('dd/MM') + ": a ponte ignora. Pode apagar.")
        $script:avisouLegado = $true
      }
    }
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
# Chama $fn para cada linha completa; para no primeiro 'tentar' (sem internet etc.).
# Le em pedacos (no maximo 256 KB e ~1 s de envios por volta): com muita coisa atrasada
# (ponte fechada por dias, pasta com log velho) o resto vai nas proximas voltas e o boneco,
# os exivas novos e o combate continuam indo no meio, em vez de a ponte travar por minutos.
$LER_MAX = 256KB; $ENVIOS_MAX = 10; $ENVIOS_SEG = 0.7
function LerNovas($arq, $off, $fn, $ate = -1L) {
  if (-not (Test-Path -LiteralPath $arq)) { return @($off, 'ok') }
  $len = (Get-Item -LiteralPath $arq).Length
  if ($len -lt $off) { $off = 0L }   # o arquivo foi apagado ou limpo
  if ($ate -ge 0 -and $ate -lt $len) { $len = $ate }   # v175: so ate ali (o resto e lido por outro leitor)
  if ($len -le $off) { return @($off, 'ok') }
  $quer = [long][Math]::Min($len - $off, $LER_MAX)
  $fs = [IO.File]::Open($arq, 'Open', 'Read', 'ReadWrite')
  try { $null = $fs.Seek($off, 'Begin'); $buf = New-Object byte[] $quer; $n = $fs.Read($buf, 0, $buf.Length) } finally { $fs.Close() }
  $inicio = $off; $pos = 0; $res = 'ok'; $envios = 0; $t0 = Get-Date
  while ($pos -lt $n) {
    $nl = [Array]::IndexOf($buf, [byte]10, $pos)
    if ($nl -lt 0 -or $nl -ge $n) {
      # pedaco inteiro sem fim de linha: lixo no arquivo (linha gigante), pula para nao travar ali
      if ($pos -eq 0 -and $n -ge $LER_MAX) { $off = $inicio + $n }
      break                                       # senao: linha ainda incompleta, espera
    }
    $line = [Text.Encoding]::UTF8.GetString($buf, $pos, $nl - $pos).TrimEnd("`r")
    $r = if ($line.Trim()) { & $fn $line } else { 'pular' }
    if ($r -eq 'tentar') { $res = 'tentar'; break }
    $pos = $nl + 1
    $off = $inicio + $pos
    if ($r -eq 'ok') { $envios++; if ($envios -ge $ENVIOS_MAX -or ((Get-Date) - $t0).TotalSeconds -ge $ENVIOS_SEG) { break } }
  }
  return @($off, $res)
}
# Horario (unix) de uma linha: exivas "x,y,z 2026-12-20 18:00:00 ..." (hora do PC) ou
# cacada "abate 1797144537 ..." (unix no 2o campo). $null se nao der para ler.
function HoraDaLinha($line) {
  if ($line -match '^\s*\d+,\d+,\d+\s+(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)') {
    try { return ([DateTimeOffset][datetime]::ParseExact($matches[1], 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)).ToUnixTimeSeconds() } catch { return $null }
  }
  if ($line -match '^\s*[a-z]+\s+(\d{9,11})\s') { return [long]$matches[1] }
  return $null
}
# Muita coisa para ler (mais de 512 KB)? Procura (busca binaria, ~20 leituras pequenas) a primeira
# linha que ainda esta no prazo e comeca dali: o que e mais velho a ponte jogaria fora mesmo.
# Assim um log de meses nao e lido linha por linha. O arquivo e gravado em ordem de horario.
$procurouVelhas = @{}
function PularVelhas($arq, $off, $limiteUnix, $rotulo) {
  if (-not (Test-Path -LiteralPath $arq)) { return $off }
  $len = (Get-Item -LiteralPath $arq).Length
  if ($len -lt $off) { $off = 0L }
  if ($len - $off -le 512KB) { return $off }
  if ($script:procurouVelhas.ContainsKey($arq) -and ((Get-Date) - $script:procurouVelhas[$arq]).TotalSeconds -lt 60) { return $off }
  $script:procurouVelhas[$arq] = Get-Date
  $lo = [long]$off; $hi = [long]$len
  try {
    $fs = [IO.File]::Open($arq, 'Open', 'Read', 'ReadWrite')
    try {
      $buf = New-Object byte[] 8192
      while ($hi - $lo -gt 8192) {
        $mid = [long]($lo + [Math]::Floor(($hi - $lo) / 2))
        $null = $fs.Seek($mid, 'Begin'); $n = $fs.Read($buf, 0, $buf.Length)
        $p = [Array]::IndexOf($buf, [byte]10, 0)
        $hora = $null; $ini = -1L
        while ($p -ge 0 -and $p + 1 -lt $n) {         # primeira linha inteira depois do meio que tem horario
          $q = [Array]::IndexOf($buf, [byte]10, $p + 1)
          if ($q -lt 0 -or $q -ge $n) { break }
          $hora = HoraDaLinha ([Text.Encoding]::UTF8.GetString($buf, $p + 1, $q - $p - 1))
          if ($null -ne $hora) { $ini = $mid + $p + 1; break }
          $p = $q
        }
        if ($null -eq $hora) { $hi = $mid; continue }   # sem linha legivel aqui: olha mais para tras
        if ($hora -lt $limiteUnix) { $lo = $ini } else { $hi = $mid }
      }
    } finally { $fs.Close() }
  } catch { return $off }
  if ($lo -gt $off + 512KB) {
    Escrever 'DarkGray' ("{0}: pulei {1:N1} MB de linhas antigas (fora do prazo), sem mandar." -f $rotulo, (($lo - $off) / 1MB))
    return $lo
  }
  return $off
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
  $novo = PularVelhas $S.log $S.off ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - $janela * 60) ((Tag $S) + 'exivas')
  if ($novo -ne $S.off) { $S.off = $novo; SalvarEstado }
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
# Dois loggers no mesmo personagem (o antigo esquecido no ZeroBot + o novo, ou o de antes da
# v1.11): os dois gravam a posicao e a versao ficava trocando no site (aviso piscando) e, com
# "Exigir ponte atualizada", o site recusava metade dos envios (o boneco sumia). Agora vale
# sempre a versao mais nova vista nos ultimos 2 min; a gravacao do antigo e ignorada, o site
# mostra "dois loggers ligados" e a janela avisa qual desligar.
$avNome = @{}; $dupNome = @{}; $lvPC = 0; $lvPCEm = [datetime]::MinValue
function Jogador($S) {
  $p = LerPosicao $S
  # so aceita o nome que bate com o nome do arquivo (na troca de personagem no mesmo cliente o
  # arquivo do anterior podia receber o nome do novo, e os dois personagens se misturavam)
  if ($p -and $p.nome -and -not $S.legado -and (($p.nome -replace '[^A-Za-z0-9]', '_') -ne $S.k)) { $p.nome = '' }
  if ($p -and $p.nome -and $S.nome -ne $p.nome) {
    $S.nome = $p.nome; Escrever 'Cyan' "Personagem: $($p.nome) (e o nome que aparece no site)"
  }
  if (-not $p) { return }
  $kn = (NomeDe $S).ToLower()
  if ($p.fresco) { $S.frescoEm = Get-Date }
  if ($p.info -and $p.info.Contains('av')) {
    $av = [int]$p.info['av']
    $A = $script:avNome[$kn]
    if (-not $p.fresco) {
      if (-not $A) { $S.lv = $av }              # arquivo parado: so lembra a versao
    } elseif (-not $A -or $av -ge $A.max -or ((Get-Date) - $A.em).TotalSeconds -gt 120) {
      $script:avNome[$kn] = @{ max = $av; em = Get-Date }; $S.lv = $av
      if ($av -ge $script:lvPC -or ((Get-Date) - $script:lvPCEm).TotalSeconds -gt 120) { $script:lvPC = $av; $script:lvPCEm = Get-Date }
    } else {
      # gravacao de um logger mais velho no mesmo personagem: a posicao e a mesma, mas a versao
      # que vai e a do novo (o site nao fica piscando nem recusa o envio)
      $D = $script:dupNome[$kn]
      if (-not $D -or ((Get-Date) - $D.avisou).TotalMinutes -ge 5) {
        Escrever 'Red' ("{0}tem DOIS AchaBixoLogger ligados neste personagem (v{1} e v{2}). Desligue o v{1} no ZeroBot (veja a lista de scripts carregados) e deixe so o novo." -f (Tag $S), $av, $A.max)
        $script:dupNome[$kn] = @{ em = Get-Date; velho = $av; avisou = Get-Date }
      } else { $D.em = Get-Date; $D.velho = $av }
      $p.info['av'] = $A.max; $p.infoTxt = $p.infoTxt -replace '(^|;)av=\d+', "`${1}av=$($A.max)"
      $S.lv = $A.max
    }
  }
  if (-not $p.fresco -or (Get-Date) -lt $S.jogEspera) { return }
  $script:lvAtual = $S.lv
  $D = $script:dupNome[$kn]
  if ($p.info -and $D -and ((Get-Date) - $D.em).TotalSeconds -lt 120) { $p.info['dup'] = $D.velho; $p.infoTxt += ';dup' }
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
    if (Recusou $det) { $S.jogEspera = (Get-Date).AddSeconds($(if ($det -match 'logger desatualizad') { 3 } else { 20 })); return }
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
  if ($line -match '^\s*echo\s+(\d+)\s+(\d+),(\d+),(\d+)\s+(vista|raiox|fim)\s*$') { return (EnviarEcho $S $matches) }
  if ($line -notmatch '^\s*(avistado|detectado|abate|morte)\s+(\d+)\s+(\d+)\s+(\d+),(\d+),(\d+)\s+(?:(loot|ajudou)\s+)?(.+?)(?:\s+\|\s*(.*?))?\s*$') { return 'pular' }
  $tipo = $matches[1]; $papel = $matches[7]
  if ($tipo -eq 'detectado') { $tipo = 'avistado'; $papel = 'raiox' }   # outro andar, no raio-X: vai como avistado marcado
  $quando = [DateTimeOffset]::FromUnixTimeSeconds([long]$matches[2]).ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
  $idade = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - [long]$matches[2]
  if ($idade -gt 6 * 86400) { return 'pular' }
  # v175: avistado/detectado velho nao serve para nada no site (o card e o aviso sao do que esta vivo):
  # pula sem mandar. Abate e morte velhos continuam indo (ranking e armazem).
  if ($tipo -eq 'avistado' -and $idade -gt 20 * 60) { return 'pular' }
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
# ---------- echo raid (logger 176): "echo <unix> x,y,z vista|raiox|fim" ----------
$echosAvisados = @{}; $avisouEcho = $false
function EnviarEcho($S, $m) {
  $quando = [long]$m[1]
  if ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - $quando -gt 30 * 60) { return 'pular' }
  $x = [int]$m[2]; $y = [int]$m[3]; $z = [int]$m[4]; $como = $m[5]
  $body = @{ p_chave = (Auth); p_nome = (NomeDe $S); p_x = $x; p_y = $y; p_z = $z; p_raiox = ($como -eq 'raiox'); p_fim = ($como -eq 'fim')
             p_quando = [DateTimeOffset]::FromUnixTimeSeconds($quando).ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture) } | ConvertTo-Json -Compress
  try {
    $null = Rpc 'registrar_echo' $body 10
    $k = "$x,$y,$z"
    if ($como -eq 'fim') { if ($script:echosAvisados.ContainsKey($k)) { Escrever 'DarkGray' ((Tag $S) + "a Echo Raid em $k sumiu (alguem ativou)"); $script:echosAvisados.Remove($k) } }
    elseif (-not $script:echosAvisados.ContainsKey($k)) { $script:echosAvisados[$k] = $true; Escrever 'Magenta' ((Tag $S) + "Echo Raid " + $(if ($como -eq 'raiox') { 'detectada no raio-X' } else { 'achada' }) + " em $k") }
    return 'ok'
  } catch {
    $det = Detalhe $_; $code = Codigo $_
    if (Recusou $det) { return 'tentar' }
    if ($det -match 'muitos envios') { return 'tentar' }
    if ($det -match 'registrar_echo|Could not find') { if (-not $script:avisouEcho) { Escrever 'Yellow' 'a Echo Raid precisa do SQL novo no Supabase (o resto continua)'; $script:avisouEcho = $true }; return 'pular' }
    if ($code -ge 400 -and $code -lt 500) { return 'pular' }
    return 'tentar'
  }
}
# Muita coisa atrasada no arquivo de cacada (ponte ficou fechada, pasta nova): o que chega de novo
# vai na hora (leitor "vivo", do fim do arquivo) e o atrasado vai junto, aos poucos, ate encostar.
function FimDeLinha($arq, $len) {
  # comeco da linha depois do ultimo fim de linha (assim os dois leitores nao cortam uma linha no meio)
  $fs = [IO.File]::Open($arq, 'Open', 'Read', 'ReadWrite')
  try {
    $q = [long][Math]::Min($len, 8192); $null = $fs.Seek($len - $q, 'Begin')
    $buf = New-Object byte[] $q; $n = $fs.Read($buf, 0, $buf.Length)
    $p = [Array]::LastIndexOf($buf, [byte]10, $n - 1)
    if ($p -lt 0) { return -1L }
    return ($len - $q + $p + 1)
  } finally { $fs.Close() }
}
function Caca($S) {
  if ((Get-Date) -lt $S.cacaEspera) { return }
  $novo = PularVelhas $S.caca $S.offCaca ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - 6 * 86400) ((Tag $S) + 'cacada')
  if ($novo -ne $S.offCaca) { $S.offCaca = $novo; SalvarEstado }
  if ($null -eq $S.vivoIni -and (Test-Path -LiteralPath $S.caca)) {
    $len = (Get-Item -LiteralPath $S.caca).Length
    if ($len - $S.offCaca -gt 32KB) {
      $fim = -1L; try { $fim = FimDeLinha $S.caca $len } catch {}
      if ($fim -gt $S.offCaca) {
        $S.vivoIni = $fim; $S.vivo = $fim
        Escrever 'DarkGray' ("{0}cacada: {1:N0} KB atrasados. O que acontecer agora vai primeiro; o atrasado vai junto, aos poucos." -f (Tag $S), (($fim - $S.offCaca) / 1KB))
      }
    }
  }
  if ($null -ne $S.vivoIni) {
    $r = LerNovas $S.caca $S.vivo { param($line) EnviarCaca $S $line }
    if ($r[0] -lt $S.vivoIni) { $S.vivoIni = $null; $S.offCaca = $r[0]; SalvarEstado }   # arquivo limpo: volta a um leitor so
    else { $S.vivo = $r[0] }
    if ($r[1] -eq 'tentar') { $S.cacaEspera = (Get-Date).AddSeconds(20); return }
  }
  $ate = if ($null -ne $S.vivoIni) { [long]$S.vivoIni } else { -1L }
  $r = LerNovas $S.caca $S.offCaca { param($line) EnviarCaca $S $line } $ate
  if ($r[0] -ne $S.offCaca) { $S.offCaca = $r[0]; SalvarEstado }
  if ($null -ne $S.vivoIni -and $S.offCaca -ge $S.vivoIni) {   # o atrasado encostou no vivo
    $S.offCaca = $S.vivo; $S.vivoIni = $null; SalvarEstado
    Escrever 'DarkGray' ((Tag $S) + 'cacada: o atrasado terminou de ir.')
  }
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
# versao do logger que vai no envio: a do personagem, se o script dele esta ligado; para linhas
# que sobraram de um personagem parado (logger antigo, ponte fechada), vale o logger que esta
# rodando neste PC agora (senao o site recusava para sempre as sobras de um logger velho).
function LvEnvio($S) {
  if (((Get-Date) - $S.frescoEm).TotalSeconds -lt 60) { return $S.lv }
  if ($script:lvPC -gt 0 -and ((Get-Date) - $script:lvPCEm).TotalMinutes -lt 10) { return [Math]::Max($S.lv, $script:lvPC) }
  return $S.lv
}
function VersaoDoLua($txt) { if ($txt -match 'LOGGER_VERSAO\s*=\s*(\d+)') { return [int]$matches[1] } return 0 }
function ChecaVersoes {
  if (((Get-Date) - $script:checouVersaoEm).TotalMinutes -lt 30) { return }
  $script:checouVersaoEm = Get-Date
  try {
    $r = Invoke-RestMethod -Uri "$url/rest/v1/ajustes?select=chave,valor&chave=in.(ponte_min,logger_min)" -Headers @{ apikey = $key } -TimeoutSec 10
    foreach ($a in @($r)) { if ("$($a.valor)" -match '^\d+$') { $script:minimos[("" + $a.chave) -replace '_min$', ''] = [int]$a.valor } }
  } catch { return }
  $lvVelho = @($script:sets.Values | Where-Object { ((Get-Date) - $_.frescoEm).TotalMinutes -lt 2 -and $_.lv -gt 0 -and $_.lv -lt $script:minimos.logger }).Count -gt 0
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

# ---------- outra ponte aberta lendo a mesma pasta ----------
# Duas pontes no mesmo PC (a antiga numa pasta, a nova em outra) mandam tudo duas vezes e o
# site fica trocando a versao (aviso piscando). Uma ponte so atende todos os clientes, entao:
# ao abrir, esta fecha qualquer outra que leia a mesma pasta; depois, de 5 em 5 min, fecha
# as mais velhas que aparecerem.
function PastaDaPonte($ps1) {
  $d = Split-Path -Parent $ps1; $lg = ''
  try { foreach ($l in [IO.File]::ReadAllLines((Join-Path $d 'config.txt'))) { if ($l -match '^\s*LOG\s*=\s*(.*?)\s*$') { $lg = $matches[1] } } } catch {}
  if ($lg -and (Test-Path -LiteralPath $lg -PathType Leaf)) { $lg = Split-Path -Parent $lg }
  elseif ($lg -and $lg -match '\.txt$') { $lg = Split-Path -Parent $lg }
  if (-not $lg) { $lg = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'ZeroBot\Scripts' }
  try { return [IO.Path]::GetFullPath($lg).TrimEnd('\', '/') } catch { return $lg }
}
$olhouPontesEm = [datetime]::MinValue
function OutrasPontes($abrindo) {
  if (-not $abrindo -and ((Get-Date) - $script:olhouPontesEm).TotalMinutes -lt 5) { return }
  $script:olhouPontesEm = Get-Date
  try { $procs = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction Stop) } catch { return }
  $minha = $pasta; try { $minha = [IO.Path]::GetFullPath($pasta).TrimEnd('\', '/') } catch {}
  foreach ($pr in $procs) {
    if ($pr.ProcessId -eq $PID -or -not $pr.CommandLine) { continue }
    if ($pr.CommandLine -notmatch '(?i)-File\s+"?([^"]*AchaBixoPonte[^"\\/]*\.ps1)') { continue }
    $ps1 = $matches[1]
    if (-not (Test-Path -LiteralPath $ps1)) { continue }
    if ((PastaDaPonte $ps1) -ne $minha) { continue }       # le outra pasta (outro ZeroBot): deixa
    $v = 0; try { if ([IO.File]::ReadAllText($ps1) -match '\$PONTE_VERSAO = (\d+)') { $v = [int]$matches[1] } } catch {}
    if (-not $abrindo -and $v -ge $PONTE_VERSAO) { continue }
    try {
      Stop-Process -Id $pr.ProcessId -Force -ErrorAction Stop
      Escrever 'Yellow' ("Fechei outra ponte AchaBixo{0} que estava aberta lendo a mesma pasta ({1}). So precisa de uma por PC." -f $(if ($v) { " v$v" } else { '' }), (Split-Path -Parent $ps1))
    } catch {
      Escrever 'Red' ("Tem outra ponte AchaBixo aberta ({0}). Feche aquela janela: duas pontes mandam tudo em dobro." -f (Split-Path -Parent $ps1))
    }
  }
}
OutrasPontes $true

# ---------- loop: 4x por segundo, cada personagem ativo ----------
while ($true) {
  AcharPersonagens
  Parear
  ChecaVersoes
  OutrasPontes $false
  foreach ($S in @($sets.Values)) {
    if (-not $S.ativo) { continue }
    $script:lvAtual = $S.lv
    Jogador $S
    $script:lvAtual = LvEnvio $S
    Exivas $S
    Caca $S
    Combate $S
  }
  Start-Sleep -Milliseconds 250   # exiva chega no site quase na hora
}
