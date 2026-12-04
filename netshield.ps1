# =============================================================================
#  NET-SHIELD v3.0  -  MS-DOS TACTICAL SUITE  (C) 1988-2026 CYBER-DEFENSE CORP.
#  Motor en PowerShell 5.1+. Se lanza con netshield.bat (pide admin solo).
# =============================================================================
param([string]$Run = '', [string]$Arg = '', [switch]$Gui)

$ErrorActionPreference = 'Stop'

$Script:Ver        = '4.0'
$Script:Width      = 84
$Script:Dir        = Join-Path $env:ProgramData 'NetShield'
$Script:State      = Join-Path $Script:Dir 'estado.json'
$Script:CutFile    = Join-Path $Script:Dir 'corte.txt'
$Script:Log        = Join-Path $Script:Dir 'netshield.log'
$Script:AdName     = $null
$Script:NeedReboot = $false
$Script:Sound      = $true
$Script:Ok         = 0
$Script:Fail       = 0
$Script:Score      = 0
$Script:Total      = 0

if (-not (Test-Path $Script:Dir)) { New-Item -ItemType Directory -Path $Script:Dir -Force | Out-Null }

# Modo ventana: cuando lo lanza el panel grafico (-Gui) la salida y las preguntas
# viajan por un protocolo de texto y se muestran en una ventana de Windows.
$Script:GuiMode  = [bool]$Gui
$Script:StopFile = Join-Path $Script:Dir 'stop.flag'
$Script:EvFile   = Join-Path $Script:Dir 'eventos.jsonl'
$Script:Ctx      = 'SISTEMA'
$Script:EvOk     = 0
$Script:EvWarn   = 0
$Script:EvFail   = 0
$Script:Utf8     = New-Object System.Text.UTF8Encoding($false)
try {
    $cfgFile = Join-Path $Script:Dir 'ajustes.json'
    if (Test-Path $cfgFile) {
        $cfgObj = Get-Content -Path $cfgFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($null -ne $cfgObj.sonido) { $Script:Sound = [bool]$cfgObj.sonido }
    }
} catch {}

# Grupos de reglas del firewall (valen en cualquier idioma de Windows):
# Descubrimiento de redes  /  Compartir archivos e impresoras
$Script:DiscGroups = @('@FirewallAPI.dll,-32752', '@FirewallAPI.dll,-28502')

# Servicios de descubrimiento / UPnP
$Script:Services = @('SSDPSRV', 'upnphost', 'fdPHost', 'FDResPub')

# Ajustes de registro que aplica el escudo (se guarda el valor original de cada uno)
$Script:RegTweaks = @(
    @{ Group = 'fuga'; Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient';      Name = 'EnableMulticast';   Value = 0 },
    @{ Group = 'fuga'; Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters'; Name = 'EnableMDNS';        Value = 0 },
    @{ Group = 'nav';  Path = 'HKLM:\SOFTWARE\Policies\Google\Chrome';                       Name = 'EnableMediaRouter'; Value = 0 },
    @{ Group = 'nav';  Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge';                      Name = 'EnableMediaRouter'; Value = 0 }
)

# DNS seguras (IPv4 + IPv6 + plantilla DNS-sobre-HTTPS)
$Script:DnsList = @(
    @{ Name = 'Cloudflare Anti-Malware 1.1.1.2';          V4 = @('1.1.1.2', '1.0.0.2');         V6 = @('2606:4700:4700::1112', '2606:4700:4700::1002'); Doh = 'https://security.cloudflare-dns.com/dns-query' },
    @{ Name = 'Cloudflare Familia 1.1.1.3 (malware+adultos)'; V4 = @('1.1.1.3', '1.0.0.3');     V6 = @('2606:4700:4700::1113', '2606:4700:4700::1003'); Doh = 'https://family.cloudflare-dns.com/dns-query' },
    @{ Name = 'Quad9 9.9.9.9 (bloquea malware)';          V4 = @('9.9.9.9', '149.112.112.112'); V6 = @('2620:fe::fe', '2620:fe::9');                    Doh = 'https://dns.quad9.net/dns-query' },
    @{ Name = 'Cloudflare 1.1.1.1 (rapida, sin filtro)';  V4 = @('1.1.1.1', '1.0.0.1');         V6 = @('2606:4700:4700::1111', '2606:4700:4700::1001'); Doh = 'https://cloudflare-dns.com/dns-query' }
)

$Script:Banner = @(
    ' _   _ _____ _____     ____  _   _ ___ _____ _     ____  ',
    '| \ | | ____|_   _|   / ___|| | | |_ _| ____| |   |  _ \ ',
    '|  \| |  _|   | |_____\___ \| |_| || ||  _| | |   | | | |',
    '| |\  | |___  | |_____|___) |  _  || || |___| |___| |_| |',
    '|_| \_|_____| |_|     |____/|_| |_|___|_____|_____|____/ '
)

# ------------------------------- UTILIDADES ----------------------------------
function Write-Log([string]$m) {
    try { Add-Content -Path $Script:Log -Value ('{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m) -Encoding UTF8 } catch {}
}

function To-B64([string]$t) { return [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($t)) }

function Gui-Emit([string]$s) {
    [Console]::Out.WriteLine('@@' + $s)
    [Console]::Out.Flush()
}

# Registro de eventos (una linea JSON por evento): alimenta el INFORME
function Write-Event([string]$level, [string]$msg) {
    try {
        $o = [ordered]@{ t = (Get-Date).ToString('s'); a = $Script:Ctx; l = $level; m = $msg }
        [System.IO.File]::AppendAllText($Script:EvFile, ((ConvertTo-Json -InputObject $o -Compress) + "`r`n"), $Script:Utf8)
    } catch {}
}

if ($Script:GuiMode) {
    function Write-Host {
        [CmdletBinding()]
        param(
            [Parameter(Position = 0, ValueFromRemainingArguments = $true)] $Object,
            [switch]$NoNewline,
            [string]$ForegroundColor = '',
            [string]$BackgroundColor = ''
        )
        $t = ''
        if ($null -ne $Object) { $t = ((@($Object) | ForEach-Object { [string]$_ }) -join ' ') }
        Gui-Emit ('W|{0}|{1}|{2}|{3}' -f $ForegroundColor, $BackgroundColor, [int][bool]$NoNewline, (To-B64 $t))
    }
    function Read-Host {
        param([Parameter(Position = 0)][string]$Prompt = '')
        Gui-Emit ('IN|' + (To-B64 $Prompt))
        $a = [Console]::In.ReadLine()
        if ($null -eq $a) { return '' }
        return [string]$a
    }
}

function Beep([int]$f, [int]$ms) {
    if ($Script:Sound) { try { [Console]::Beep($f, $ms) } catch {} }
}

function Set-Theme([string]$n) {
    if ($Script:GuiMode) { Gui-Emit 'CLS'; return }
    $ui = $Host.UI.RawUI
    switch ($n) {
        'blue'   { $ui.BackgroundColor = 'Black';   $ui.ForegroundColor = 'Green' }
        'green'  { $ui.BackgroundColor = 'Black';   $ui.ForegroundColor = 'Green' }
        'yellow' { $ui.BackgroundColor = 'Black';   $ui.ForegroundColor = 'Gray' }
        'alert'  { $ui.BackgroundColor = 'Black';   $ui.ForegroundColor = 'Gray' }
        'red'    { $ui.BackgroundColor = 'DarkRed'; $ui.ForegroundColor = 'White' }
    }
    Clear-Host
}

function Ui-Line([string]$c = '=') { return ('+' + ($c * ($Script:Width - 2)) + '+') }

function Ui-Row([string]$t = '') {
    $n = $Script:Width - 4
    if ($t.Length -gt $n) { $t = $t.Substring(0, $n) }
    return ('| ' + $t.PadRight($n) + ' |')
}

function Ui-Mid([string]$t) {
    $n = $Script:Width - 4
    if ($t.Length -gt $n) { $t = $t.Substring(0, $n) }
    $l = [int][math]::Floor(($n - $t.Length) / 2)
    return (Ui-Row ((' ' * $l) + $t))
}

function Ui-Title([string]$t) {
    Write-Host (Ui-Line '=')
    Write-Host (Ui-Row $t)
    Write-Host (Ui-Line '=')
}

function Cut-Text([string]$s, [int]$n) {
    if ($s.Length -gt $n) { return $s.Substring(0, $n) }
    return $s
}

function Tag([string]$t, [string]$fg, [string]$bg) {
    Write-Host ('  ' + $t + ' ') -NoNewline -ForegroundColor $fg -BackgroundColor $bg
    Write-Host ' ' -NoNewline
}
function Say-Ok([string]$m)   { $Script:EvOk++;   Tag ' OK ' 'Black' 'Green';   Write-Host $m; Write-Log "OK    $m"; Write-Event 'OK' $m }
function Say-Warn([string]$m) { $Script:EvWarn++; Tag 'WARN' 'Black' 'Yellow';  Write-Host $m; Write-Log "WARN  $m"; Write-Event 'WARN' $m }
function Say-Fail([string]$m) { $Script:EvFail++; Tag 'FAIL' 'White' 'DarkRed'; Write-Host $m; Write-Log "FAIL  $m"; Write-Event 'FAIL' $m }
function Say-Info([string]$m) { Tag 'INFO' 'Black' 'Gray';    Write-Host $m; Write-Log "INFO  $m"; Write-Event 'INFO' $m }

function Pause-Key {
    if ($Script:GuiMode) { return }
    Write-Host ''
    Write-Host '  Pulsa una tecla para volver al menu...'
    [void][Console]::ReadKey($true)
}

# Parada de los modos "en vivo": una tecla en consola, el boton Detener en la ventana
function Test-Stop {
    if ($Script:GuiMode) { return (Test-Path $Script:StopFile) }
    return [Console]::KeyAvailable
}
function Eat-Key { if (-not $Script:GuiMode) { [void][Console]::ReadKey($true) } }
function Ask-Live {
    if ($Script:GuiMode) { return (Ask-YesNo 'Activar el modo EN VIVO? (se para con el boton Detener)' $false) }
    $k = [Console]::ReadKey($true)
    return ($k.Key -eq 'L')
}

function Ask-YesNo([string]$q, [bool]$def) {
    $hint = 's/N'
    if ($def) { $hint = 'S/n' }
    $a = (Read-Host ("  $q [$hint]")).Trim().ToLower()
    if ($a -eq '') { return $def }
    return ($a -in @('s', 'si', 'y', 'yes'))
}

# Ejecuta una accion, la marca OK/FAIL y cuenta resultados
function Step([string]$label, [scriptblock]$action) {
    try {
        $r = @(& $action) | Select-Object -Last 1
        $Script:Ok++
        if (($r -is [string]) -and $r.Length -gt 0) { Say-Ok "$label - $r" } else { Say-Ok $label }
    } catch {
        $Script:Fail++
        Say-Fail ('{0} :: {1}' -f $label, $_.Exception.Message)
    }
}

function Phase([int]$n, [int]$t, [string]$title) {
    Write-Host ''
    Write-Host ('  [TASK {0}/{1}] {2}' -f $n, $t, $title)
    $pct = [int][math]::Floor(100 * $n / $t)
    $f = [int][math]::Floor(30 * $n / $t)
    Write-Host ('  Progress: [{0}{1}] {2}%' -f ('#' * $f), ('.' * (30 - $f)), $pct)
}

function Get-PublicIp {
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        return ([string](Invoke-RestMethod -Uri 'https://api.ipify.org' -TimeoutSec 6)).Trim()
    } catch { return $null }
}

# ------------------------------- ADAPTADORES ---------------------------------
function Get-MainAdapter {
    $all = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue)
    if ($all.Count -eq 0) { return $null }
    $up = @($all | Where-Object { $_.Status -eq 'Up' })
    if ($up.Count -gt 0) {
        $routes = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric)
        foreach ($r in $routes) {
            $hit = $up | Where-Object { $_.ifIndex -eq $r.ifIndex } | Select-Object -First 1
            if ($hit) { return $hit }
        }
        return $up[0]
    }
    return $all[0]
}

function Cur-Ad {
    if ($Script:AdName) { return (Get-NetAdapter -Name $Script:AdName -ErrorAction SilentlyContinue) }
    return $null
}

function Wait-AdapterUp([string]$name, [int]$sec) {
    for ($i = 0; $i -lt $sec; $i++) {
        $a = Get-NetAdapter -Name $name -ErrorAction SilentlyContinue
        if ($a -and $a.Status -eq 'Up') { return $true }
        Start-Sleep -Seconds 1
    }
    return $false
}

# Clave de registro del adaptador (aqui vive la MAC personalizada)
function Get-AdapterRegKey($ad) {
    $base = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
    foreach ($k in (Get-ChildItem $base -ErrorAction SilentlyContinue)) {
        $p = Get-ItemProperty -Path $k.PSPath -ErrorAction SilentlyContinue
        if ($p -and ($p.PSObject.Properties['NetCfgInstanceId']) -and ($p.NetCfgInstanceId -eq $ad.InterfaceGuid)) { return $k.PSPath }
    }
    return $null
}

function New-RandomMac {
    $b = New-Object byte[] 5
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($b)
    $rng.Dispose()
    # 02 = direccion administrada localmente + unicast (valida para casi todos los drivers)
    return ('02' + (($b | ForEach-Object { '{0:X2}' -f $_ }) -join ''))
}

# --------------------------- COPIA DE SEGURIDAD ------------------------------
function Save-State($o) { $o | ConvertTo-Json -Depth 6 | Set-Content -Path $Script:State -Encoding UTF8 }

function Load-State {
    if (Test-Path $Script:State) {
        try { return (Get-Content -Path $Script:State -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
    }
    return $null
}

# Guarda el estado ORIGINAL (solo la primera vez, para no pisarlo con el estado ya blindado)
function New-Backup($ad) {
    $guid = [string]$ad.InterfaceGuid
    $t4 = Get-ItemProperty ('HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\' + $guid) -ErrorAction SilentlyContinue
    $t6 = Get-ItemProperty ('HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters\Interfaces\' + $guid) -ErrorAction SilentlyContinue
    $dns4 = ''; if ($t4 -and $t4.NameServer) { $dns4 = [string]$t4.NameServer }
    $dns6 = ''; if ($t6 -and $t6.NameServer) { $dns6 = [string]$t6.NameServer }

    $macOv = $null
    $key = Get-AdapterRegKey $ad
    if ($key) { $macOv = (Get-ItemProperty -Path $key -Name NetworkAddress -ErrorAction SilentlyContinue).NetworkAddress }

    $fw = @(Get-NetFirewallProfile | ForEach-Object {
        [pscustomobject]@{ Name = [string]$_.Name; Enabled = [string]$_.Enabled; In = [string]$_.DefaultInboundAction; Out = [string]$_.DefaultOutboundAction }
    })
    $cats = @(Get-NetConnectionProfile -ErrorAction SilentlyContinue | ForEach-Object {
        [pscustomobject]@{ Index = [int]$_.InterfaceIndex; Cat = [string]$_.NetworkCategory }
    })
    $rules = @()
    foreach ($g in $Script:DiscGroups) {
        $rules += @(Get-NetFirewallRule -Group $g -ErrorAction SilentlyContinue | Where-Object { [string]$_.Enabled -eq 'True' } | ForEach-Object { [string]$_.Name })
    }
    $svc = @(foreach ($n in $Script:Services) {
        $s = Get-Service -Name $n -ErrorAction SilentlyContinue
        if ($s) { [pscustomobject]@{ Name = $n; Start = [string]$s.StartType; Running = [bool]($s.Status -eq 'Running') } }
    })
    $nb = $null
    $cfg = Get-CimInstance Win32_NetworkAdapterConfiguration -Filter ('InterfaceIndex=' + [int]$ad.ifIndex) -ErrorAction SilentlyContinue
    if ($cfg) { $nb = [int]$cfg.TcpipNetbiosOptions }
    $reg = @(foreach ($t in $Script:RegTweaks) {
        $old = $null
        $p = Get-ItemProperty -Path $t.Path -Name $t.Name -ErrorAction SilentlyContinue
        if ($p) { $old = $p.($t.Name) }
        [pscustomobject]@{ Path = $t.Path; Name = $t.Name; Old = $old }
    })

    $o = [ordered]@{
        version = 3; created = (Get-Date).ToString('s'); adapter = [string]$ad.Name; guid = $guid
        dns4 = $dns4; dns6 = $dns6; macOverride = $macOv; netbios = $nb
        fw = $fw; cats = $cats; discRules = $rules; services = $svc; reg = $reg
    }
    Save-State $o
}

# ------------------------------- RESTAURAR -----------------------------------
function Restore-FromState($s) {
    $ad = Get-NetAdapter -Name ([string]$s.adapter) -ErrorAction SilentlyContinue
    if (-not $ad) { $ad = Cur-Ad }

    Step 'DNS devueltas a su configuracion original' {
        Set-DnsClientServerAddress -InterfaceIndex $ad.ifIndex -ResetServerAddresses
        $list = @()
        foreach ($x in @($s.dns4, $s.dns6)) {
            if ($x) { $list += @(([string]$x) -split '[,\s]+' | Where-Object { $_ }) }
        }
        if ($list.Count -gt 0) {
            Set-DnsClientServerAddress -InterfaceIndex $ad.ifIndex -ServerAddresses $list
            'DNS fijas anteriores restauradas'
        } else { 'DNS automaticas (DHCP)' }
    }

    Step 'MAC original' {
        $key = Get-AdapterRegKey $ad
        if (-not $key) { throw 'clave del adaptador no encontrada' }
        $cur = (Get-ItemProperty -Path $key -Name NetworkAddress -ErrorAction SilentlyContinue).NetworkAddress
        if ($cur -eq $s.macOverride) { return 'sin cambios' }
        if ($s.macOverride) { New-ItemProperty -Path $key -Name NetworkAddress -Value ([string]$s.macOverride) -PropertyType String -Force | Out-Null }
        else { Remove-ItemProperty -Path $key -Name NetworkAddress -ErrorAction SilentlyContinue }
        Restart-NetAdapter -Name $ad.Name -Confirm:$false
        [void](Wait-AdapterUp $ad.Name 30)
    }

    Step 'Firewall: perfiles como estaban' {
        foreach ($p in @($s.fw)) {
            Set-NetFirewallProfile -Name ([string]$p.Name) -Enabled ([string]$p.Enabled) -DefaultInboundAction ([string]$p.In) -DefaultOutboundAction ([string]$p.Out)
        }
    }

    Step 'Tipo de red (Publica/Privada) como estaba' {
        foreach ($c in @($s.cats)) {
            try { Set-NetConnectionProfile -InterfaceIndex ([int]$c.Index) -NetworkCategory ([string]$c.Cat) } catch {}
        }
    }

    Step 'Descubrimiento de red / compartir archivos reactivados' {
        $names = @(@($s.discRules) | Where-Object { $_ })
        foreach ($n in $names) { Enable-NetFirewallRule -Name ([string]$n) -ErrorAction SilentlyContinue }
        ('{0} reglas' -f $names.Count)
    }

    Step 'Servicios SSDP/UPnP/Function Discovery como estaban' {
        foreach ($v in @($s.services)) {
            Set-Service -Name ([string]$v.Name) -StartupType ([string]$v.Start) -ErrorAction SilentlyContinue
            if ($v.Running) { Start-Service -Name ([string]$v.Name) -ErrorAction SilentlyContinue }
        }
    }

    if ($null -ne $s.netbios) {
        Step 'NetBIOS sobre TCP/IP como estaba' {
            $cfg = Get-CimInstance Win32_NetworkAdapterConfiguration -Filter ('InterfaceIndex=' + [int]$ad.ifIndex)
            [void](Invoke-CimMethod -InputObject $cfg -MethodName SetTcpipNetbios -Arguments @{ TcpipNetbiosOptions = [uint32]$s.netbios })
        }
    }

    Step 'Politicas del sistema (LLMNR, mDNS, navegadores) restauradas' {
        foreach ($r in @($s.reg)) {
            if ($null -eq $r.Old) { Remove-ItemProperty -Path ([string]$r.Path) -Name ([string]$r.Name) -ErrorAction SilentlyContinue }
            else { Set-ItemProperty -Path ([string]$r.Path) -Name ([string]$r.Name) -Value ([int]$r.Old) }
        }
    }
}

# Si no hay copia (por ejemplo, vienes de la v2.0): valores de fabrica de Windows
function Restore-Factory {
    Say-Warn 'No hay copia de seguridad: se aplican valores de fabrica de Windows.'
    $ad = Cur-Ad

    Step 'DNS automaticas (DHCP)' {
        Set-DnsClientServerAddress -InterfaceIndex $ad.ifIndex -ResetServerAddresses
    }

    Step 'MAC original (se borra la MAC falsa)' {
        $key = Get-AdapterRegKey $ad
        if (-not $key) { throw 'clave del adaptador no encontrada' }
        $cur = (Get-ItemProperty -Path $key -Name NetworkAddress -ErrorAction SilentlyContinue).NetworkAddress
        if (-not $cur) { return 'ya era la original' }
        Remove-ItemProperty -Path $key -Name NetworkAddress -ErrorAction SilentlyContinue
        Restart-NetAdapter -Name $ad.Name -Confirm:$false
        [void](Wait-AdapterUp $ad.Name 30)
    }

    Step 'Servicios de descubrimiento en modo Manual' {
        foreach ($n in $Script:Services) {
            if (Get-Service -Name $n -ErrorAction SilentlyContinue) { Set-Service -Name $n -StartupType Manual }
        }
    }

    Step 'Descubrimiento de redes reactivado (solo redes privadas/dominio)' {
        Get-NetFirewallRule -Group $Script:DiscGroups[0] -ErrorAction SilentlyContinue |
            Where-Object { [string]$_.Profile -notmatch 'Public|Any' } | Enable-NetFirewallRule
    }

    Step 'NetBIOS sobre TCP/IP en automatico' {
        $cfg = Get-CimInstance Win32_NetworkAdapterConfiguration -Filter ('InterfaceIndex=' + [int]$ad.ifIndex)
        [void](Invoke-CimMethod -InputObject $cfg -MethodName SetTcpipNetbios -Arguments @{ TcpipNetbiosOptions = [uint32]0 })
    }

    Step 'Politicas del sistema (LLMNR, mDNS, navegadores) eliminadas' {
        foreach ($t in $Script:RegTweaks) { Remove-ItemProperty -Path $t.Path -Name $t.Name -ErrorAction SilentlyContinue }
    }
    Say-Info 'Compartir archivos/impresoras y el tipo de red (Publica/Privada) se cambian en Ajustes de Windows si lo necesitas.'
}

function Run-Restore {
    Set-Theme 'blue'
    Ui-Title 'RESTAURAR RED DE FABRICA'
    Write-Host ''
    $ad = Cur-Ad
    if (-not $ad) { Say-Fail 'No hay adaptador de red.'; Pause-Key; return }
    $s = Load-State
    if ($s) { Say-Info ('Copia original encontrada (guardada el {0}).' -f $s.created) }
    if (-not (Ask-YesNo 'Restaurar ahora?' $true)) { return }
    $dropIps = Ask-YesNo 'Eliminar tambien las IPs que bloqueaste?' $false
    $Script:Ok = 0; $Script:Fail = 0
    Write-Host ''
    if ($s) { Restore-FromState $s } else { Restore-Factory }

    Step 'Reglas de ping bloqueado eliminadas' {
        Remove-NetFirewallRule -Name 'NETSHIELD_PING4' -ErrorAction SilentlyContinue
        Remove-NetFirewallRule -Name 'NETSHIELD_PING6' -ErrorAction SilentlyContinue
    }
    if ($dropIps) {
        Step 'IPs bloqueadas eliminadas' {
            Get-NetFirewallRule -Name 'NETSHIELD_IP_*' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
        }
    }
    if ($s -and (Test-Path $Script:State)) {
        if ($Script:Fail -eq 0) { Remove-Item $Script:State -Force -ErrorAction SilentlyContinue }
        else { Say-Warn 'Hubo fallos: se conserva la copia de seguridad para que puedas reintentar.' }
    }
    Beep 600 150; Beep 900 250
    Write-Host ''
    Write-Host (Ui-Line '=')
    Write-Host (Ui-Row ('RESTAURACION TERMINADA: {0} pasos OK / {1} con fallos' -f $Script:Ok, $Script:Fail))
    Write-Host (Ui-Line '=')
    Pause-Key
}

# ---------------------------- 1. ESCUDO TOTAL --------------------------------
function Choose-Dns {
    Write-Host ''
    Write-Host '  DNS seguras (cifran/filtran tus consultas):'
    for ($i = 0; $i -lt $Script:DnsList.Count; $i++) {
        Write-Host ('    [{0}] {1}' -f ($i + 1), $Script:DnsList[$i].Name)
    }
    Write-Host '    [0] No cambiar las DNS'
    $a = (Read-Host '  Elige DNS [1]').Trim()
    if ($a -eq '') { $a = '1' }
    if (($a -match '^[1-9]$') -and ([int]$a -le $Script:DnsList.Count)) { return $Script:DnsList[[int]$a - 1] }
    return $null
}

function Parse-ShieldArg([string]$a) {
    $o = @{ caches = $true; dns = 1; fw = $true; ping = $true; disc = $true; leaks = $true; nav = $true; mac = $true; winsock = $false; rp = $true }
    foreach ($p in @($a -split ';')) {
        $kv = $p -split '=', 2
        if ($kv.Count -eq 2) {
            $k = $kv[0].Trim()
            if ($k -eq 'dns') { try { $o['dns'] = [int]$kv[1].Trim() } catch {} }
            elseif ($o.ContainsKey($k)) { $o[$k] = ($kv[1].Trim() -eq '1') }
        }
    }
    return $o
}

function New-RestorePoint([string]$desc) {
    try {
        Checkpoint-Computer -Description $desc -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
        return 'punto de restauracion creado'
    } catch {
        $m = [string]$_.Exception.Message
        if ($m -match '1440|already|24') { return 'ya hay uno reciente (Windows limita a 1 cada 24 h): se omite' }
        return ('no disponible (' + $m + '): se continua sin el')
    }
}

function Run-Shield {
    Set-Theme 'green'
    Ui-Title 'EXECUTING: FULL_STEALTH_PROTOCOL_V4.EXE'
    Write-Host ''
    $ad = Cur-Ad
    if (-not $ad) { Say-Fail 'No hay adaptador de red fisico.'; Pause-Key; return }
    Write-Host ('  Adaptador objetivo: {0}  ({1})' -f $ad.Name, $ad.InterfaceDescription)
    Write-Host ''
    Write-Host '  Hara: limpiar caches, DNS seguras + cifradas, firewall, ping bloqueado,'
    Write-Host '        aislar descubrimiento LAN/UPnP, cerrar NetBIOS/LLMNR/mDNS/SMBv1,'
    Write-Host '        apagar el escaner multimedia del navegador y (opcional) MAC aleatoria.'
    Write-Host '  Puede afectar: compartir archivos/impresoras, Chromecast/DLNA y juegos en LAN.'
    Write-Host '  Se guarda una copia de tu configuracion: la opcion 5 lo deja como estaba.'
    Write-Host ''
    $opt = Parse-ShieldArg ''
    $dns = $null
    if ($Arg) {
        $opt = Parse-ShieldArg $Arg
        if (($opt.dns -ge 1) -and ($opt.dns -le $Script:DnsList.Count)) { $dns = $Script:DnsList[$opt.dns - 1] }
        Say-Info ('Opciones elegidas en el panel: ' + $Arg)
    } else {
        if (-not (Ask-YesNo 'Continuar?' $true)) { return }
        $opt.mac = Ask-YesNo 'Cambiar la MAC por una aleatoria? (puede desconectarte de redes con filtro MAC)' $true
        $dns = Choose-Dns
        $opt.winsock = Ask-YesNo 'Resetear tambien Winsock/TCP-IP? (requiere reiniciar el PC)' $false
        $opt.rp = Ask-YesNo 'Crear antes un punto de restauracion de Windows?' $true
    }

    Write-Host ''
    if (Test-Path $Script:State) {
        Say-Info 'Ya existia una copia original: se conserva (no se sobrescribe).'
    } else {
        try { New-Backup $ad; Say-Ok 'Copia de seguridad guardada (para RESTAURAR)' }
        catch {
            Say-Fail ('No se pudo guardar la copia: ' + $_.Exception.Message)
            if (-not (Ask-YesNo 'Continuar SIN copia de seguridad?' $false)) { return }
        }
    }
    $Script:Ok = 0; $Script:Fail = 0
    Write-Log 'Escudo total iniciado'

    if ($opt.rp) {
        Write-Host ''
        Step 'Punto de restauracion de Windows' { New-RestorePoint 'NET-SHIELD: antes del escudo total' }
    }
    Phase 1 8 'LIMPIANDO CACHES DNS Y ARP'
    if ($opt.caches) {
        Step 'Caches DNS y ARP limpias' {
            Clear-DnsClientCache
            & netsh interface ip delete arpcache | Out-Null
        }
    } else { Say-Info 'Caches: omitido' }
    if ($opt.winsock) {
        Step 'Pila Winsock reseteada (reinicia el PC al terminar)' {
            & netsh winsock reset | Out-Null
            $Script:NeedReboot = $true
        }
    }

    Phase 2 8 'DNS SEGURAS Y DNS CIFRADO'
    if ($dns) {
        Step ('DNS: ' + $dns.Name) {
            $addrs = @($dns.V4) + @($dns.V6)
            Set-DnsClientServerAddress -InterfaceIndex $ad.ifIndex -ServerAddresses $addrs
            $now = @((Get-DnsClientServerAddress -InterfaceIndex $ad.ifIndex -AddressFamily IPv4).ServerAddresses)
            if ($now -notcontains $dns.V4[0]) { throw 'Windows no aplico las DNS (politica o VPN?)' }
            if (Get-Command Add-DnsClientDohServerAddress -ErrorAction SilentlyContinue) {
                foreach ($ip in $addrs) {
                    try { Add-DnsClientDohServerAddress -ServerAddress $ip -DohTemplate $dns.Doh -AllowFallbackToUdp $true -AutoUpgrade $true | Out-Null } catch {}
                }
                'DNS cifrado (DoH) registrado'
            } else { 'sin DoH en esta version de Windows (DNS normales)' }
        }
    } else { Say-Info 'DNS sin cambios' }

    Phase 3 8 'ACTIVANDO FIREWALL Y BLOQUEANDO PING'
    if ($opt.fw) {
    Step 'Firewall activo en los 3 perfiles con entrada bloqueada' {
        Set-NetFirewallProfile -Profile Domain,Public,Private -Enabled True -DefaultInboundAction Block -DefaultOutboundAction Allow
    }
    } else { Say-Info 'Firewall: omitido' }
    if ($opt.ping) {
    Step 'Ping (ICMP echo) entrante bloqueado en IPv4 e IPv6' {
        if (-not (Get-NetFirewallRule -Name 'NETSHIELD_PING4' -ErrorAction SilentlyContinue)) {
            New-NetFirewallRule -Name 'NETSHIELD_PING4' -DisplayName 'NETSHIELD Bloquear ping IPv4' -Direction Inbound -Protocol ICMPv4 -IcmpType 8 -Action Block -Profile Any | Out-Null
        }
        if (-not (Get-NetFirewallRule -Name 'NETSHIELD_PING6' -ErrorAction SilentlyContinue)) {
            New-NetFirewallRule -Name 'NETSHIELD_PING6' -DisplayName 'NETSHIELD Bloquear ping IPv6' -Direction Inbound -Protocol ICMPv6 -IcmpType 128 -Action Block -Profile Any | Out-Null
        }
    }
    } else { Say-Info 'Bloqueo de ping: omitido' }

    Phase 4 8 'AISLANDO DESCUBRIMIENTO LAN, UPnP Y SSDP'
    if ($opt.disc) {
    Step 'Redes marcadas como Publicas' {
        foreach ($c in @(Get-NetConnectionProfile)) {
            try { Set-NetConnectionProfile -InterfaceIndex $c.InterfaceIndex -NetworkCategory Public } catch {}
        }
    }
    Step 'Reglas de descubrimiento y compartir archivos desactivadas' {
        foreach ($g in $Script:DiscGroups) { Get-NetFirewallRule -Group $g -ErrorAction SilentlyContinue | Disable-NetFirewallRule }
    }
    Step 'Servicios SSDP / UPnP / Function Discovery detenidos y desactivados' {
        foreach ($n in $Script:Services) {
            if (Get-Service -Name $n -ErrorAction SilentlyContinue) {
                Stop-Service -Name $n -Force -ErrorAction SilentlyContinue
                Set-Service -Name $n -StartupType Disabled
            }
        }
    }
    } else { Say-Info 'Aislamiento de la red local: omitido' }

    Phase 5 8 'CERRANDO FUGAS: NetBIOS, LLMNR, mDNS Y SMBv1'
    if ($opt.leaks) {
    Step 'NetBIOS sobre TCP/IP desactivado' {
        $cfg = Get-CimInstance Win32_NetworkAdapterConfiguration -Filter ('InterfaceIndex=' + [int]$ad.ifIndex)
        if (-not $cfg) { throw 'el adaptador no tiene configuracion IP' }
        $res = Invoke-CimMethod -InputObject $cfg -MethodName SetTcpipNetbios -Arguments @{ TcpipNetbiosOptions = [uint32]2 }
        if (@(0, 1) -notcontains [int]$res.ReturnValue) { throw ('codigo ' + $res.ReturnValue) }
    }
    Step 'LLMNR y mDNS desactivados (evitan suplantacion en la LAN)' {
        foreach ($t in @($Script:RegTweaks | Where-Object { $_.Group -eq 'fuga' })) {
            if (-not (Test-Path $t.Path)) { New-Item -Path $t.Path -Force | Out-Null }
            New-ItemProperty -Path $t.Path -Name $t.Name -Value $t.Value -PropertyType DWord -Force | Out-Null
        }
        $Script:NeedReboot = $true
    }
    Step 'SMBv1 (protocolo vulnerable) desactivado' {
        Set-SmbServerConfiguration -EnableSMB1Protocol $false -Force -Confirm:$false
    }
    } else { Say-Info 'Cierre de fugas: omitido' }

    Phase 6 8 'NAVEGADORES: ESCANER MULTIMEDIA LAN OFF'
    if ($opt.nav) {
    Step 'Chrome y Edge: descubrimiento de Chromecast desactivado' {
        foreach ($t in @($Script:RegTweaks | Where-Object { $_.Group -eq 'nav' })) {
            if (-not (Test-Path $t.Path)) { New-Item -Path $t.Path -Force | Out-Null }
            New-ItemProperty -Path $t.Path -Name $t.Name -Value $t.Value -PropertyType DWord -Force | Out-Null
        }
    }
    } else { Say-Info 'Navegadores: omitido' }

    Phase 7 8 'MAC ALEATORIA Y REINICIO DEL ADAPTADOR'
    if ($opt.mac) {
        Step 'MAC aleatoria aplicada' {
            $key = Get-AdapterRegKey $ad
            if (-not $key) { throw 'clave del adaptador no encontrada' }
            $mac = New-RandomMac
            New-ItemProperty -Path $key -Name NetworkAddress -Value $mac -PropertyType String -Force | Out-Null
            Restart-NetAdapter -Name $ad.Name -Confirm:$false
            [void](Wait-AdapterUp $ad.Name 30)
            $now = ([string](Get-NetAdapter -Name $ad.Name).MacAddress) -replace '-', ''
            if ($now -ne $mac) {
                Remove-ItemProperty -Path $key -Name NetworkAddress -ErrorAction SilentlyContinue
                throw ('el driver ignoro el cambio (MAC actual ' + $now + ')')
            }
            ('nueva MAC ' + $mac)
        }
    } else { Say-Info 'MAC sin cambios' }

    Phase 8 8 'VERIFICACION FINAL'
    Write-Host ''
    Beep 800 150; Beep 1200 250
    $ad = Cur-Ad
    if ($ad) {
        Write-Host ('  Adaptador : {0}  [{1}]' -f $ad.Name, $ad.Status)
        Write-Host ('  MAC       : {0}' -f $ad.MacAddress)
        $d = @((Get-DnsClientServerAddress -InterfaceIndex $ad.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses) -join ', '
        Write-Host ('  DNS IPv4  : {0}' -f $d)
    }
    $pub = Get-PublicIp
    if ($pub) { Write-Host ('  IP publica: {0}' -f $pub) } else { Write-Host '  IP publica: [esperando a que el adaptador reconecte...]' }
    Write-Host ''
    Write-Host (Ui-Line '=')
    Write-Host (Ui-Row ('ESCUDO TERMINADO: {0} pasos OK / {1} con fallos' -f $Script:Ok, $Script:Fail))
    Write-Host (Ui-Line '=')
    if ($Script:NeedReboot) { Say-Warn 'Reinicia el PC para que LLMNR/mDNS/Winsock queden aplicados del todo.' }
    Write-Log ('Escudo total terminado: {0} OK, {1} fallos' -f $Script:Ok, $Script:Fail)
    Pause-Key
}

# ----------------------------- 2. RADAR DE RED -------------------------------
function Get-ProcMap {
    $map = @{}
    foreach ($p in @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)) {
        $map[[int]$p.ProcessId] = [pscustomobject]@{ Name = ([string]$p.Name -replace '\.exe$', ''); Path = [string]$p.ExecutablePath }
    }
    return $map
}

function Get-ProcName($map, [int]$id) {
    if ($map.ContainsKey($id)) { return [string]$map[$id].Name }
    return ('PID' + $id)
}

# Pista (no veredicto): ejecutable que corre desde Temp, Descargas o Public
function Test-Susp($map, [int]$id) {
    if (-not $map.ContainsKey($id)) { return $false }
    $p = [string]$map[$id].Path
    if (-not $p) { return $false }
    return [bool](($p -match '\\(Temp|Downloads|Users\\Public)\\') -or ($p -match '\\\$Recycle\.Bin\\'))
}

function Show-Radar {
    $map = Get-ProcMap
    $max = $Script:Width - 1
    $local = @('127.0.0.1', '::1')
    $anySus = $false
    Ui-Title 'ACTIVE TCP & UDP RADAR  (conexiones del sistema y de juegos)'

    Write-Host ''
    Write-Host '  [TCP ESTABLECIDAS - agrupadas por proceso]' -ForegroundColor White
    Write-Host ('  ' + 'PROCESO'.PadRight(22) + 'PID'.PadLeft(6) + 'CONX'.PadLeft(6) + '  DESTINOS (ejemplos)')
    $est = @(Get-NetTCPConnection -State Established -ErrorAction SilentlyContinue | Where-Object { $local -notcontains $_.RemoteAddress })
    $grp = @($est | Group-Object OwningProcess | Sort-Object Count -Descending)
    if ($grp.Count -eq 0) { Write-Host '  (sin conexiones)' }
    $i = 0
    foreach ($g in $grp) {
        if ($i -ge 14) { Write-Host ('  ... y {0} procesos mas' -f ($grp.Count - 14)); break }
        $i++
        $procId = [int]$g.Name
        $dest = (@($g.Group | Select-Object -First 3 | ForEach-Object { '{0}:{1}' -f $_.RemoteAddress, $_.RemotePort }) -join '  ')
        $line = '  ' + (Cut-Text (Get-ProcName $map $procId) 21).PadRight(22) + ([string]$procId).PadLeft(6) + ([string]$g.Count).PadLeft(6) + '  ' + $dest
        $line = Cut-Text $line $max
        if (Test-Susp $map $procId) { $anySus = $true; Write-Host $line -ForegroundColor Red } else { Write-Host $line }
    }

    Write-Host ''
    Write-Host '  [TCP ESCUCHANDO - puertos visibles desde tu red]' -ForegroundColor White
    $lis = @(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Where-Object { $local -notcontains $_.LocalAddress })
    $grp = @($lis | Group-Object OwningProcess | Sort-Object Count -Descending)
    if ($grp.Count -eq 0) { Write-Host '  (ninguno)' }
    $i = 0
    foreach ($g in $grp) {
        if ($i -ge 10) { Write-Host ('  ... y {0} procesos mas' -f ($grp.Count - 10)); break }
        $i++
        $procId = [int]$g.Name
        $ports = (@($g.Group | ForEach-Object { [int]$_.LocalPort } | Sort-Object -Unique) -join ',')
        $line = Cut-Text ('  ' + (Cut-Text (Get-ProcName $map $procId) 21).PadRight(22) + ([string]$procId).PadLeft(6) + '  ' + $ports) $max
        if (Test-Susp $map $procId) { $anySus = $true; Write-Host $line -ForegroundColor Red } else { Write-Host $line }
    }

    Write-Host ''
    Write-Host '  [UDP ABIERTOS - juegos / voz / P2P]' -ForegroundColor White
    $udp = @(Get-NetUDPEndpoint -ErrorAction SilentlyContinue | Where-Object { $local -notcontains $_.LocalAddress })
    $grp = @($udp | Group-Object OwningProcess | Sort-Object Count -Descending)
    if ($grp.Count -eq 0) { Write-Host '  (ninguno)' }
    $i = 0
    foreach ($g in $grp) {
        if ($i -ge 10) { Write-Host ('  ... y {0} procesos mas' -f ($grp.Count - 10)); break }
        $i++
        $procId = [int]$g.Name
        $ports = (@($g.Group | ForEach-Object { [int]$_.LocalPort } | Sort-Object -Unique) -join ',')
        $line = Cut-Text ('  ' + (Cut-Text (Get-ProcName $map $procId) 21).PadRight(22) + ([string]$procId).PadLeft(6) + '  ' + $ports) $max
        if (Test-Susp $map $procId) { $anySus = $true; Write-Host $line -ForegroundColor Red } else { Write-Host $line }
    }
    if ($anySus) {
        Write-Host ''
        Write-Host '  Rojo = el programa corre desde Temp/Descargas/Public. Es una pista, no un veredicto.' -ForegroundColor Red
    }
}

function Run-Radar {
    Set-Theme 'yellow'
    Show-Radar
    Write-Host ''
    Write-Host '  [L] modo EN VIVO (refresca cada 3 s)     [cualquier otra tecla] volver'
    if (-not (Ask-Live)) { return }
    $quit = $false
    while (-not $quit) {
        Set-Theme 'yellow'
        Show-Radar
        Write-Host ''
        Write-Host '  *** EN VIVO - pulsa cualquier tecla para parar ***' -ForegroundColor White
        for ($t = 0; $t -lt 30; $t++) {
            if (Test-Stop) { Eat-Key; $quit = $true; break }
            Start-Sleep -Milliseconds 100
        }
    }
}

# --------------------------- 3. BLOQUEO DE IPs --------------------------------
function Test-AddrValid([string]$s) {
    $s = $s.Trim()
    if (-not ($s -match '^([^/\s]+)(?:/(\d{1,3}))?$')) { return $false }
    $ipStr = $Matches[1]
    $len = $Matches[2]
    if ($ipStr -match '%') { return $false }
    if (($ipStr -notmatch ':') -and ($ipStr -notmatch '^\d{1,3}(\.\d{1,3}){3}$')) { return $false }
    $ip = $null
    if (-not [System.Net.IPAddress]::TryParse($ipStr, [ref]$ip)) { return $false }
    if ($len) {
        $maxLen = 32
        if ($ip.AddressFamily -eq 'InterNetworkV6') { $maxLen = 128 }
        if ([int]$len -gt $maxLen) { return $false }
    }
    return $true
}

function Ip-ToLong([string]$s) {
    $b = ([System.Net.IPAddress]::Parse($s)).GetAddressBytes()
    [Array]::Reverse($b)
    return [long][BitConverter]::ToUInt32($b, 0)
}

# Un IP esta dentro de una IP/rango (CIDR)? (rangos IPv4; IPv6 solo coincidencia exacta)
function In-Range([string]$ip, [string]$cidr) {
    if (($ip -match ':') -or ($cidr -match ':')) { return ($ip -eq ($cidr -split '/')[0]) }
    $parts = $cidr -split '/'
    if ($parts.Count -eq 1) { return ($ip -eq $parts[0]) }
    $len = [int]$parts[1]
    if ($len -eq 0) { return $true }
    $full = [long]4294967295
    $mask = (($full -shl (32 - $len)) -band $full)
    return (((Ip-ToLong $ip) -band $mask) -eq ((Ip-ToLong $parts[0]) -band $mask))
}

# IPs que NO conviene bloquear: tu puerta de enlace y tus DNS
function Get-Critical {
    $out = @()
    $ad = Cur-Ad
    if ($ad) {
        $out += @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -InterfaceIndex $ad.ifIndex -ErrorAction SilentlyContinue | ForEach-Object { [string]$_.NextHop })
        $out += @((Get-DnsClientServerAddress -InterfaceIndex $ad.ifIndex -ErrorAction SilentlyContinue).ServerAddresses)
    }
    return @($out | Where-Object { $_ -and ($_ -ne '0.0.0.0') })
}

function Ip-Tag([string]$a) { return ($a -replace '[^0-9A-Za-z\.]', '_') }

function Verify-Block([string]$addr) {
    $tag = Ip-Tag $addr
    $okAll = $true
    foreach ($d in @('INBOUND', 'OUTBOUND')) {
        $r = Get-NetFirewallRule -Name ('NETSHIELD_IP_{0}_{1}' -f $d, $tag) -ErrorAction SilentlyContinue
        $label = 'ENTRADA'
        if ($d -eq 'OUTBOUND') { $label = 'SALIDA' }
        if ($r -and ([string]$r.Enabled -eq 'True') -and ([string]$r.Action -eq 'Block')) {
            Say-Ok ('VERIFICADO: la regla de {0} esta ACTIVA ({1})' -f $label, $r.Name)
        } else {
            $okAll = $false
            Say-Fail ('NO verificado: falta la regla de {0} para {1}' -f $label, $addr)
        }
    }
    $fwOff = @(Get-NetFirewallProfile -ErrorAction SilentlyContinue | Where-Object { [string]$_.Enabled -ne 'True' } | ForEach-Object { [string]$_.Name })
    if ($fwOff.Count -gt 0) { Say-Warn ('Ojo: el firewall esta APAGADO en ' + ($fwOff -join ', ') + ': alli las reglas no actuan. Usa el ESCUDO TOTAL.') }
    Say-Info ('IPs / rangos bloqueados ahora mismo: {0}' -f @(Get-Blocked).Count)
    return $okAll
}

function Add-Block([string]$addr) {
    $addr = $addr.Trim()
    if (-not (Test-AddrValid $addr)) { Say-Fail ('Direccion no valida: ' + $addr); return $false }
    if ($addr -match '^(127\.|0\.|255\.255\.255\.255)') { Say-Fail 'Direccion reservada: no tiene sentido bloquearla.'; return $false }
    foreach ($c in @(Get-Critical)) {
        if (In-Range $c $addr) {
            Say-Warn ("$addr incluye $c (tu puerta de enlace o tu DNS): bloquearla cortaria tu Internet.")
            if (-not (Ask-YesNo 'Bloquear de todas formas?' $false)) { return $false }
            break
        }
    }
    $tag = Ip-Tag $addr
    foreach ($d in @('Inbound', 'Outbound')) {
        $name = 'NETSHIELD_IP_{0}_{1}' -f $d.ToUpper(), $tag
        if (-not (Get-NetFirewallRule -Name $name -ErrorAction SilentlyContinue)) {
            New-NetFirewallRule -Name $name -DisplayName $name -Description $addr -Direction $d -RemoteAddress $addr -Action Block -Profile Any | Out-Null
        }
    }
    Write-Log ('IP bloqueada: ' + $addr)
    $v = Verify-Block $addr
    return $v
}

function Remove-Block([string]$addr) {
    $tag = Ip-Tag $addr
    foreach ($d in @('INBOUND', 'OUTBOUND')) {
        Remove-NetFirewallRule -Name ('NETSHIELD_IP_{0}_{1}' -f $d, $tag) -ErrorAction SilentlyContinue
    }
    Write-Log ('IP desbloqueada: ' + $addr)
}

function Get-Blocked {
    return @(Get-NetFirewallRule -Name 'NETSHIELD_IP_INBOUND_*' -ErrorAction SilentlyContinue |
        ForEach-Object { [string]$_.Description } | Where-Object { $_ } | Sort-Object -Unique)
}

function Show-BlockedList($l) {
    $n = 1
    foreach ($x in $l) { Write-Host ('   {0,3}. {1}' -f $n, $x); $n++ }
}

function Run-Block {
    while ($true) {
        Set-Theme 'alert'
        Ui-Title 'FIREWALL IP BLACKLISTER'
        Write-Host ''
        Write-Host '   [1] Bloquear una IP o rango   (ej: 185.220.101.4  o  185.220.101.0/24)'
        Write-Host '   [2] Ver IPs bloqueadas'
        Write-Host '   [3] Desbloquear una IP'
        Write-Host '   [4] Importar lista desde un archivo .txt (una IP por linea)'
        Write-Host '   [0] Volver'
        Write-Host ''
        $o = (Read-Host '  C:\NETSHIELD\BLOCK> OPCION').Trim()
        switch ($o) {
            '1' {
                $a = (Read-Host '  IP o rango a bloquear').Trim()
                if ($a) {
                    if (Add-Block $a) { Beep 400 200; Beep 300 300; Say-Ok ("$a bloqueada en entrada y salida") }
                }
                Pause-Key
            }
            '2' {
                $l = @(Get-Blocked)
                if ($l.Count -eq 0) { Write-Host '  (ninguna IP bloqueada)' } else { Show-BlockedList $l }
                Pause-Key
            }
            '3' {
                $l = @(Get-Blocked)
                if ($l.Count -eq 0) { Write-Host '  (ninguna IP bloqueada)' }
                else {
                    Show-BlockedList $l
                    $a = (Read-Host '  Numero a desbloquear').Trim()
                    if (($a -match '^\d+$') -and ([int]$a -ge 1) -and ([int]$a -le $l.Count)) {
                        $target = [string]$l[[int]$a - 1]
                        Remove-Block $target
                        Say-Ok ("Desbloqueada: $target")
                    }
                }
                Pause-Key
            }
            '4' {
                $f = (Read-Host '  Ruta del archivo .txt').Trim().Trim('"')
                if ($f -and (Test-Path $f)) {
                    $okN = 0; $badN = 0
                    foreach ($line in @(Get-Content -Path $f)) {
                        $x = ([string]$line).Trim()
                        if ((-not $x) -or $x.StartsWith('#')) { continue }
                        if (Add-Block $x) { $okN++ } else { $badN++ }
                    }
                    Say-Info ('Importadas: {0}   Rechazadas: {1}' -f $okN, $badN)
                } else { Say-Warn 'No encuentro ese archivo.' }
                Pause-Key
            }
            '0' { return }
            default { }
        }
    }
}

# ------------------------------ 4. KILL-SWITCH --------------------------------
function Load-Cut {
    if (Test-Path $Script:CutFile) { return @(Get-Content -Path $Script:CutFile | Where-Object { $_ }) }
    return @()
}

function Cut-Adapters($list) {
    $names = @()
    foreach ($a in @($list)) {
        try {
            Disable-NetAdapter -Name $a.Name -Confirm:$false
            $names += [string]$a.Name
            Say-Ok ('Cortado: ' + $a.Name)
        } catch { Say-Fail ('No se pudo cortar {0}: {1}' -f $a.Name, $_.Exception.Message) }
    }
    if ($names.Count -gt 0) {
        $all = @((@(Load-Cut) + $names) | Select-Object -Unique)
        Set-Content -Path $Script:CutFile -Value $all
        Write-Log ('KILL-SWITCH: cortados ' + ($names -join ', '))
    }
}

function Reconnect-Adapters {
    $names = @(Load-Cut)
    if ($names.Count -eq 0) {
        $names = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Disabled' } | ForEach-Object { [string]$_.Name })
    }
    if ($names.Count -eq 0) { Say-Info 'No hay adaptadores cortados.'; return }
    foreach ($n in $names) {
        try { Enable-NetAdapter -Name $n -Confirm:$false; Say-Ok ('Reconectando: ' + $n) }
        catch { Say-Fail ('No se pudo reconectar {0}: {1}' -f $n, $_.Exception.Message) }
    }
    Remove-Item $Script:CutFile -Force -ErrorAction SilentlyContinue
    Write-Log ('KILL-SWITCH: reconectados ' + ($names -join ', '))
    Write-Host '  Esperando a que la red vuelva...'
    foreach ($n in $names) { [void](Wait-AdapterUp $n 25) }
    $pub = Get-PublicIp
    if ($pub) { Say-Ok ('Conexion restablecida. IP publica: ' + $pub) } else { Say-Warn 'Adaptador activo, pero aun sin Internet (puede tardar unos segundos).' }
}

function Run-Kill {
    Set-Theme 'alert'
    Ui-Title 'EMERGENCY NETWORK KILL-SWITCH'
    Write-Host ''
    $cut = @(Load-Cut)
    if ($cut.Count -gt 0) { Write-Host ('  ESTADO: RED CORTADA  (' + ($cut -join ', ') + ')') -ForegroundColor White }
    else { Write-Host '  ESTADO: red conectada' }
    Write-Host ''
    Write-Host '   [1] CORTAR el adaptador principal ahora'
    Write-Host '   [2] CORTAR TODOS los adaptadores fisicos (Wi-Fi + Ethernet): aislamiento total'
    Write-Host '   [3] RECONECTAR todo lo que se corto'
    Write-Host '   [0] Volver'
    Write-Host ''
    $o = (Read-Host '  SELECCIONA').Trim()
    Write-Host ''
    switch ($o) {
        '1' {
            $ad = Cur-Ad
            if ($ad) { Cut-Adapters @($ad); Beep 250 500; Write-Host '  [!] TRAFICO CORTADO AL 100% en ese adaptador.' } else { Say-Warn 'No hay adaptador principal.' }
            Pause-Key
        }
        '2' {
            $all = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })
            if ($all.Count -eq 0) { Say-Info 'No hay adaptadores activos que cortar.' } else { Cut-Adapters $all; Beep 250 500; Write-Host '  [!] AISLAMIENTO TOTAL.' }
            Pause-Key
        }
        '3' { Reconnect-Adapters; Beep 700 150; Pause-Key }
        default { }
    }
}

# ------------------------------ 6. AUDITORIA ----------------------------------
function Try-Val([scriptblock]$b, $default) {
    try { return (& $b) } catch { return $default }
}

function Chk([string]$label, [bool]$ok, [string]$hint) {
    $Script:Total++
    if ($ok) { $Script:Score++; Say-Ok $label } else { Say-Warn ('{0}  ->  {1}' -f $label, $hint) }
}

function Run-Audit {
    Set-Theme 'blue'
    Ui-Title 'AUDITORIA DE SEGURIDAD DE RED'
    Write-Host ''
    $Script:Score = 0; $Script:Total = 0
    $ad = Cur-Ad

    $fw = @(Try-Val { Get-NetFirewallProfile } @())
    Chk 'Firewall activo (Dominio, Privado, Publico)' (($fw.Count -gt 0) -and (@($fw | Where-Object { [string]$_.Enabled -ne 'True' }).Count -eq 0)) 'ejecuta el ESCUDO TOTAL'
    Chk 'Entrada bloqueada por defecto en el firewall' (($fw.Count -gt 0) -and (@($fw | Where-Object { [string]$_.DefaultInboundAction -ne 'Block' }).Count -eq 0)) 'ejecuta el ESCUDO TOTAL'

    $smb1 = [bool](Try-Val { (Get-SmbServerConfiguration).EnableSMB1Protocol } $false)
    Chk 'SMBv1 (protocolo vulnerable) desactivado' (-not $smb1) 'ejecuta el ESCUDO TOTAL'

    $llmnr = Try-Val { (Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient' -Name EnableMulticast).EnableMulticast } $null
    Chk 'LLMNR desactivado (evita suplantacion en la LAN)' ($llmnr -eq 0) 'ejecuta el ESCUDO TOTAL'

    $rdp = Try-Val { (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections).fDenyTSConnections } $null
    Chk 'Escritorio remoto (RDP) desactivado' ($rdp -eq 1) 'Ajustes > Sistema > Escritorio remoto'

    $running = @($Script:Services | Where-Object { $sv = Get-Service -Name $_ -ErrorAction SilentlyContinue; $sv -and ($sv.Status -eq 'Running') })
    Chk 'Servicios SSDP/UPnP/Function Discovery detenidos' ($running.Count -eq 0) ('activos: ' + ($running -join ', '))

    if ($ad) {
        $nb = Try-Val { (Get-CimInstance Win32_NetworkAdapterConfiguration -Filter ('InterfaceIndex=' + [int]$ad.ifIndex)).TcpipNetbiosOptions } $null
        Chk 'NetBIOS sobre TCP/IP desactivado' ($nb -eq 2) 'ejecuta el ESCUDO TOTAL'

        $known = @()
        foreach ($p in $Script:DnsList) { $known += $p.V4 }
        $cur = @(Try-Val { (Get-DnsClientServerAddress -InterfaceIndex $ad.ifIndex -AddressFamily IPv4).ServerAddresses } @())
        Chk 'DNS seguras (Cloudflare / Quad9)' (@($cur | Where-Object { $known -contains $_ }).Count -gt 0) ('usas: ' + ($cur -join ', '))
    }

    $prof = @(Try-Val { Get-NetConnectionProfile } @())
    Chk 'Redes marcadas como Publicas (mas seguras fuera de casa)' (($prof.Count -gt 0) -and (@($prof | Where-Object { [string]$_.NetworkCategory -ne 'Public' }).Count -eq 0)) 'ejecuta el ESCUDO TOTAL'

    $rt = Try-Val { (Get-MpComputerStatus).RealTimeProtectionEnabled } $null
    if ($null -eq $rt) { Say-Info 'Antivirus de Windows no disponible (usas otro antivirus?)' }
    else { Chk 'Antivirus en tiempo real (Defender)' ([bool]$rt) 'activalo en Seguridad de Windows' }

    $w = Try-Val { (& netsh wlan show interfaces) -join "`n" } ''
    if (($w -is [string]) -and ($w -match '(?im)^\s*(Authentication|Autenticaci.{1,2}n)\s*:\s*(.+)$')) {
        $auth = $Matches[2].Trim()
        Chk ('Wi-Fi cifrada (' + $auth + ')') (-not ($auth -match 'Open|Abiert|WEP')) 'red abierta o WEP: cambia el router a WPA2/WPA3'
    }

    $risky = @(21, 23, 135, 139, 445, 3389, 5900)
    $lis = @(Try-Val { Get-NetTCPConnection -State Listen | Where-Object { (@('127.0.0.1', '::1') -notcontains $_.LocalAddress) -and ($risky -contains [int]$_.LocalPort) } } @())
    if ($lis.Count -gt 0) {
        $ports = (@($lis | ForEach-Object { [int]$_.LocalPort } | Sort-Object -Unique) -join ',')
        Say-Info ('Puertos sensibles escuchando: ' + $ports + ' (normal en Windows; el firewall los bloquea desde fuera)')
    }
    $pub = Get-PublicIp
    if ($pub) { Say-Info ('IP publica actual: ' + $pub) }

    $pct = 0
    if ($Script:Total -gt 0) { $pct = [int][math]::Round(100 * $Script:Score / $Script:Total) }
    $fill = [int][math]::Floor($pct / 5)
    Write-Host ''
    Write-Host (Ui-Line '=')
    Write-Host (Ui-Row ('PUNTUACION: {0}/{1}   [{2}{3}] {4}%' -f $Script:Score, $Script:Total, ('#' * $fill), ('.' * (20 - $fill)), $pct))
    Write-Host (Ui-Line '=')
    Pause-Key
}

# ---------------------------- 7. DISPOSITIVOS LAN -----------------------------
function Run-Lan {
    Set-Theme 'blue'
    Ui-Title 'DISPOSITIVOS EN TU RED LOCAL'
    Write-Host ''
    $ad = Cur-Ad
    if (-not $ad) { Say-Fail 'No hay adaptador de red.'; Pause-Key; return }
    $a4 = Get-NetIPAddress -InterfaceIndex $ad.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -notlike '169.254.*' } | Select-Object -First 1
    if (-not $a4) { Say-Warn 'El adaptador no tiene IPv4 (esta desconectado?).'; Pause-Key; return }

    $my = [string]$a4.IPAddress
    $o = $my.Split('.')
    $base = '{0}.{1}.{2}' -f $o[0], $o[1], $o[2]
    $gw = [string](Get-NetRoute -DestinationPrefix '0.0.0.0/0' -InterfaceIndex $ad.ifIndex -ErrorAction SilentlyContinue | Select-Object -First 1).NextHop
    Say-Info ('Escaneando {0}.1-254 (unos segundos)...' -f $base)

    $pings = @{}
    $tasks = foreach ($i in 1..254) {
        $addr = '{0}.{1}' -f $base, $i
        $t = (New-Object System.Net.NetworkInformation.Ping).SendPingAsync($addr, 800)
        $pings[$addr] = $t
        $t
    }
    try { [void][System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]$tasks, 8000) } catch {}

    $alive = @{}
    foreach ($k in @($pings.Keys)) {
        $t = $pings[$k]
        try { if (($t.Status -eq 'RanToCompletion') -and ($t.Result.Status -eq 'Success')) { $alive[$k] = $true } } catch {}
    }

    $nb = @(Get-NetNeighbor -InterfaceIndex $ad.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object {
        ($_.IPAddress -like ($base + '.*')) -and (@('Unreachable', 'Incomplete') -notcontains [string]$_.State) -and
        $_.LinkLayerAddress -and ([string]$_.LinkLayerAddress -ne 'FF-FF-FF-FF-FF-FF') -and ($_.IPAddress -ne ($base + '.255'))
    })
    $rows = @($nb | Sort-Object { [int]($_.IPAddress.Split('.')[3]) })

    Write-Host ''
    Write-Host ('  ' + 'IP'.PadRight(17) + 'MAC'.PadRight(20) + 'PING'.PadRight(6) + 'NOTAS')
    Write-Host ('  ' + $my.PadRight(17) + ([string]$ad.MacAddress).PadRight(20) + '-'.PadRight(6) + 'ESTE PC')
    foreach ($r in $rows) {
        if ($r.IPAddress -eq $my) { continue }
        $notes = @()
        if ($r.IPAddress -eq $gw) { $notes += 'router / puerta de enlace' }
        $first = [Convert]::ToInt32(([string]$r.LinkLayerAddress).Substring(0, 2), 16)
        if (($first -band 2) -ne 0) { $notes += 'MAC aleatoria/privada (movil moderno)' }
        $pg = 'no'
        if ($alive.ContainsKey([string]$r.IPAddress)) { $pg = 'si' }
        Write-Host ('  ' + ([string]$r.IPAddress).PadRight(17) + ([string]$r.LinkLayerAddress).PadRight(20) + $pg.PadRight(6) + ($notes -join ', '))
    }
    Write-Host ''
    Say-Info ('{0} dispositivos detectados (contando este PC).' -f (@($rows | Where-Object { $_.IPAddress -ne $my }).Count + 1))
    Write-Host '  Si ves uno que no reconoces, cambia la clave del Wi-Fi en el router.'
    Write-Log ('Escaneo LAN {0}.0/24' -f $base)
    Pause-Key
}

# ------------------------------ 8 / 9. EXTRAS ---------------------------------
function Run-Adapter {
    Set-Theme 'blue'
    Ui-Title 'SELECCIONAR ADAPTADOR'
    Write-Host ''
    $all = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue)
    if ($all.Count -eq 0) { Say-Warn 'No hay adaptadores fisicos.'; Pause-Key; return }
    for ($i = 0; $i -lt $all.Count; $i++) {
        Write-Host ('  [{0}] {1,-18} {2,-12} {3}' -f ($i + 1), $all[$i].Name, $all[$i].Status, $all[$i].InterfaceDescription)
    }
    Write-Host ''
    $a = (Read-Host '  Numero (ENTER = cancelar)').Trim()
    if (($a -match '^\d+$') -and ([int]$a -ge 1) -and ([int]$a -le $all.Count)) {
        $Script:AdName = [string]$all[[int]$a - 1].Name
        Say-Ok ('Adaptador activo: ' + $Script:AdName)
        Pause-Key
    }
}

function Run-Log {
    Set-Theme 'blue'
    Ui-Title ('REGISTRO: ' + $Script:Log)
    Write-Host ''
    if (Test-Path $Script:Log) {
        foreach ($l in @(Get-Content -Path $Script:Log -Tail 30)) { Write-Host ('  ' + (Cut-Text ([string]$l) ($Script:Width - 3))) }
    } else { Write-Host '  (aun no hay registro)' }
    Pause-Key
}


# ---------------------------- A. OPTIMIZAR RAM --------------------------------
$Script:MemCode = @'
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;

public static class NsMem
{
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
    [DllImport("psapi.dll")] static extern bool EmptyWorkingSet(IntPtr h);
    [DllImport("ntdll.dll")] static extern int NtSetSystemInformation(int cls, IntPtr info, int len);
    [DllImport("advapi32.dll", SetLastError = true)]
    static extern bool OpenProcessToken(IntPtr proc, uint access, out IntPtr token);
    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool LookupPrivilegeValue(string sys, string name, out long luid);
    [DllImport("advapi32.dll", SetLastError = true)]
    static extern bool AdjustTokenPrivileges(IntPtr token, bool disableAll, ref TokenPriv np, int len, IntPtr prev, IntPtr retLen);

    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    struct TokenPriv { public int Count; public long Luid; public int Attr; }

    static bool EnablePriv(string name)
    {
        IntPtr tok;
        if (!OpenProcessToken(GetCurrentProcess(), 0x28, out tok)) return false;
        TokenPriv tp = new TokenPriv();
        tp.Count = 1;
        tp.Attr = 2;
        if (!LookupPrivilegeValue(null, name, out tp.Luid)) { CloseHandle(tok); return false; }
        bool ok = AdjustTokenPrivileges(tok, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero);
        int err = Marshal.GetLastWin32Error();
        CloseHandle(tok);
        return ok && err == 0;
    }

    public static int TrimAll()
    {
        int n = 0;
        foreach (Process p in Process.GetProcesses())
        {
            try
            {
                IntPtr h = OpenProcess(0x0500, false, p.Id);
                if (h != IntPtr.Zero)
                {
                    if (EmptyWorkingSet(h)) n++;
                    CloseHandle(h);
                }
            }
            catch { }
        }
        return n;
    }

    public static int PurgeStandby()
    {
        if (!EnablePriv("SeProfileSingleProcessPrivilege")) return -1;
        IntPtr buf = Marshal.AllocHGlobal(4);
        try
        {
            Marshal.WriteInt32(buf, 4);
            return NtSetSystemInformation(80, buf, 4);
        }
        finally { Marshal.FreeHGlobal(buf); }
    }
}
'@

function Get-RamInfo {
    Add-Type -AssemblyName Microsoft.VisualBasic
    $ci = New-Object Microsoft.VisualBasic.Devices.ComputerInfo
    $tot = [double]$ci.TotalPhysicalMemory
    $av = [double]$ci.AvailablePhysicalMemory
    return [pscustomobject]@{
        TotalMB = [int][math]::Round($tot / 1MB)
        FreeMB  = [int][math]::Round($av / 1MB)
        UsedPct = [int][math]::Round(100 * ($tot - $av) / $tot)
    }
}

function Run-Ram {
    Set-Theme 'green'
    Ui-Title 'OPTIMIZADOR DE MEMORIA RAM'
    Write-Host ''
    $Script:Ok = 0; $Script:Fail = 0
    $a = Get-RamInfo
    Write-Host ('  ANTES   : {0} MB libres de {1} MB   ({2}% en uso)' -f $a.FreeMB, $a.TotalMB, $a.UsedPct)
    Write-Host ''
    Step 'Motor de memoria cargado' {
        if (-not ('NsMem' -as [type])) { Add-Type -TypeDefinition $Script:MemCode -Language CSharp }
    }
    Step 'Memoria de los procesos compactada' {
        $n = [NsMem]::TrimAll()
        ('{0} procesos' -f $n)
    }
    Step 'Cache de memoria (standby) vaciada' {
        $r = [NsMem]::PurgeStandby()
        if ($r -ne 0) { throw ('Windows rechazo la orden (codigo 0x{0:X8})' -f $r) }
    }
    Start-Sleep -Seconds 2
    $b = Get-RamInfo
    Write-Host ''
    Write-Host ('  DESPUES : {0} MB libres de {1} MB   ({2}% en uso)' -f $b.FreeMB, $b.TotalMB, $b.UsedPct)
    $gain = $b.FreeMB - $a.FreeMB
    Write-Host ''
    Write-Host (Ui-Line '=')
    Write-Host (Ui-Row ('MEMORIA LIBERADA: {0} MB' -f $gain))
    Write-Host (Ui-Line '=')
    Say-Info 'Windows ya gestiona la RAM solo: esto sirve sobre todo justo antes de abrir un juego pesado.'
    Say-Info 'Los programas abiertos tardan un instante en volver a cargar lo que se les quito.'
    Write-Log ('RAM optimizada: +{0} MB libres' -f $gain)
    Beep 700 120; Beep 1000 180
    Pause-Key
}

# ------------------------- B. BORRADO SEGURO DEL DISCO ------------------------
function Get-DriveMedia([string]$letter) {
    try {
        $part = Get-Partition -DriveLetter $letter -ErrorAction Stop
        $pd = Get-PhysicalDisk -ErrorAction Stop | Where-Object { [string]$_.DeviceId -eq [string]$part.DiskNumber } | Select-Object -First 1
        if ($pd -and ([string]$pd.MediaType -ne 'Unspecified')) { return [string]$pd.MediaType }
    } catch {}
    return 'Desconocido'
}

function Run-Wipe {
    Set-Theme 'alert'
    Ui-Title 'BORRADO SEGURO DEL ESPACIO LIBRE'
    Write-Host ''
    Write-Host '  Sobrescribe todo el espacio VACIO del disco con datos basura (3 pasadas),'
    Write-Host '  para que los archivos que ya borraste NO se puedan recuperar.'
    Write-Host '  Tus archivos actuales NO se tocan.'
    Write-Host ''
    Say-Warn 'Puede tardar HORAS en discos grandes. Cierra programas y descargas antes.'
    Say-Warn 'Mientras corre, el disco se llena al 100% de forma temporal.'
    Write-Host ''
    $vols = @(Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveLetter -and ([string]$_.DriveType -eq 'Fixed') } | Sort-Object DriveLetter)
    if ($vols.Count -eq 0) { Say-Fail 'No encuentro discos fijos.'; Pause-Key; return }
    for ($i = 0; $i -lt $vols.Count; $i++) {
        $v = $vols[$i]
        $media = Get-DriveMedia ([string]$v.DriveLetter)
        Write-Host ('  [{0}] {1}:  {2,-14} {3,-10} {4,6:N0} GB libres de {5:N0} GB' -f ($i + 1), $v.DriveLetter, [string]$v.FileSystemLabel, $media, ($v.SizeRemaining / 1GB), ($v.Size / 1GB))
    }
    Write-Host ''
    $a = (Read-Host '  Disco a limpiar (numero, ENTER = cancelar)').Trim()
    if (-not (($a -match '^\d+$') -and ([int]$a -ge 1) -and ([int]$a -le $vols.Count))) { return }
    $letter = [string]$vols[[int]$a - 1].DriveLetter
    $media = Get-DriveMedia $letter
    $root = ('{0}:\' -f $letter)

    Write-Host ''
    if ($media -eq 'SSD') {
        Say-Warn 'Esto es un SSD/NVMe: el controlador reparte las escrituras, asi que sobrescribir'
        Say-Warn 'puede dejar celdas sin tocar y gasta vida util del disco. Al final se hace TRIM.'
        Say-Warn 'Para SSD lo realmente fiable es cifrar el disco con BitLocker.'
        Write-Host ''
    }
    $empty = Ask-YesNo 'Vaciar antes la papelera?' $true
    if (-not (Ask-YesNo ('Empezar el borrado seguro de ' + $letter + ': ahora?') $false)) { return }

    $Script:Ok = 0; $Script:Fail = 0
    Write-Host ''
    if ($empty) {
        Step 'Papelera vaciada' { Clear-RecycleBin -DriveLetter $letter -Force -ErrorAction SilentlyContinue }
    }
    $t0 = Get-Date
    Write-Log ('Borrado seguro iniciado en ' + $letter)
    Write-Host ('  Inicio: {0}     (Ctrl+C para cancelar)' -f $t0.ToString('HH:mm:ss'))
    Write-Host ''
    try {
        & cipher.exe ('/w:' + $root)
    } finally {
        Remove-Item -LiteralPath ($root + 'EFSTMPWP') -Recurse -Force -ErrorAction SilentlyContinue
    }
    if ($media -eq 'SSD') {
        Step 'TRIM del SSD' { Optimize-Volume -DriveLetter $letter -ReTrim }
    }
    $el = (Get-Date) - $t0
    Write-Host ''
    Write-Host (Ui-Line '=')
    Write-Host (Ui-Row ('BORRADO SEGURO TERMINADO en {0} min' -f [math]::Round($el.TotalMinutes)))
    Write-Host (Ui-Line '=')
    Write-Log ('Borrado seguro terminado en ' + $letter)
    Beep 700 120; Beep 1000 180
    Pause-Key
}

# --------------------------- C. LIMPIAR TEMPORALES ----------------------------
function Get-DirSize([string]$p) {
    try {
        $m = Get-ChildItem -LiteralPath $p -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum
        if ($m -and $m.Sum) { return [long]$m.Sum }
    } catch {}
    return [long]0
}

function Run-Clean {
    Set-Theme 'green'
    Ui-Title 'LIMPIAR ARCHIVOS TEMPORALES'
    Write-Host ''
    $Script:Ok = 0; $Script:Fail = 0
    $targets = @($env:TEMP, (Join-Path $env:SystemRoot 'Temp'), (Join-Path $env:LOCALAPPDATA 'CrashDumps'))
    $targets = @($targets | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique)
    $total = [long]0
    foreach ($t in $targets) {
        $before = Get-DirSize $t
        Step ('Limpiando ' + $t) {
            Get-ChildItem -LiteralPath $t -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        }
        $after = Get-DirSize $t
        $total += ($before - $after)
    }
    Step 'Papelera vaciada' { Clear-RecycleBin -Force -ErrorAction SilentlyContinue }
    Write-Host ''
    Write-Host (Ui-Line '=')
    Write-Host (Ui-Row ('ESPACIO LIBERADO (aprox.): {0:N1} MB' -f ($total / 1MB)))
    Write-Host (Ui-Line '=')
    Say-Info 'Los archivos que estaban en uso se saltan solos.'
    Write-Log ('Temporales limpiados: {0:N1} MB' -f ($total / 1MB))
    Pause-Key
}

# ------------------- D / E. DESACTIVAR BASURA DE WINDOWS ----------------------
$Script:BloatFile = Join-Path $Script:Dir 'debloat.json'
$EdgeKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
$CloudKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'
$CdmKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
$DcKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'
$SysKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'

$Script:Bloat = @(
    @{ Id = 1; Desc = 'Widgets, Noticias e intereses y Tiempo en la barra de tareas'; Svc = @(); Items = @(
        @{ P = 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh'; N = 'AllowNewsAndInterests'; V = 0 },
        @{ P = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds'; N = 'EnableFeeds'; V = 0 },
        @{ P = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; N = 'TaskbarDa'; V = 0 }
    ) },
    @{ Id = 2; Desc = 'Edge pesado: arranque rapido, segundo plano, barra lateral, noticias y compras'; Svc = @(); Items = @(
        @{ P = $EdgeKey; N = 'StartupBoostEnabled'; V = 0 },
        @{ P = $EdgeKey; N = 'BackgroundModeEnabled'; V = 0 },
        @{ P = $EdgeKey; N = 'HubsSidebarEnabled'; V = 0 },
        @{ P = $EdgeKey; N = 'EdgeShoppingAssistantEnabled'; V = 0 },
        @{ P = $EdgeKey; N = 'ShowRecommendationsEnabled'; V = 0 },
        @{ P = $EdgeKey; N = 'NewTabPageContentEnabled'; V = 0 }
    ) },
    @{ Id = 3; Desc = 'Busqueda de Windows: sin resultados de Bing ni "destacados" del buscador'; Svc = @(); Items = @(
        @{ P = 'HKCU:\Software\Policies\Microsoft\Windows\Explorer'; N = 'DisableSearchBoxSuggestions'; V = 1 },
        @{ P = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search'; N = 'DisableWebSearch'; V = 1 },
        @{ P = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search'; N = 'ConnectedSearchUseWeb'; V = 0 },
        @{ P = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings'; N = 'IsDynamicSearchBoxEnabled'; V = 0 }
    ) },
    @{ Id = 4; Desc = 'Publicidad, apps promocionadas y sugerencias en Inicio / pantalla de bloqueo'; Svc = @(); Items = @(
        @{ P = $CloudKey; N = 'DisableWindowsConsumerFeatures'; V = 1 },
        @{ P = $CloudKey; N = 'DisableSoftLanding'; V = 1 },
        @{ P = $CloudKey; N = 'DisableWindowsSpotlightFeatures'; V = 1 },
        @{ P = $CloudKey; N = 'DisableCloudOptimizedContent'; V = 1 },
        @{ P = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo'; N = 'DisabledByGroupPolicy'; V = 1 },
        @{ P = $CdmKey; N = 'SystemPaneSuggestionsEnabled'; V = 0 },
        @{ P = $CdmKey; N = 'SilentInstalledAppsEnabled'; V = 0 },
        @{ P = $CdmKey; N = 'SoftLandingEnabled'; V = 0 },
        @{ P = $CdmKey; N = 'SubscribedContent-338388Enabled'; V = 0 },
        @{ P = $CdmKey; N = 'SubscribedContent-338389Enabled'; V = 0 },
        @{ P = $CdmKey; N = 'SubscribedContent-353694Enabled'; V = 0 },
        @{ P = $CdmKey; N = 'SubscribedContent-353696Enabled'; V = 0 }
    ) },
    @{ Id = 5; Desc = 'Telemetria, historial de actividad y servicios de diagnostico'; Svc = @('DiagTrack', 'dmwappushservice'); Items = @(
        @{ P = $DcKey; N = 'AllowTelemetry'; V = 0 },
        @{ P = $DcKey; N = 'DoNotShowFeedbackNotifications'; V = 1 },
        @{ P = $SysKey; N = 'EnableActivityFeed'; V = 0 },
        @{ P = $SysKey; N = 'PublishUserActivities'; V = 0 },
        @{ P = $SysKey; N = 'UploadUserActivities'; V = 0 }
    ) },
    @{ Id = 6; Desc = 'Copilot, Recall (analisis con IA) y el icono de Chat/Teams'; Svc = @(); Items = @(
        @{ P = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot'; N = 'TurnOffWindowsCopilot'; V = 1 },
        @{ P = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; N = 'DisableAIDataAnalysis'; V = 1 },
        @{ P = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Chat'; N = 'ChatIcon'; V = 3 }
    ) },
    @{ Id = 7; Desc = 'Optimizacion de entrega: que Windows no suba actualizaciones a otros PCs'; Svc = @(); Items = @(
        @{ P = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization'; N = 'DODownloadMode'; V = 0 }
    ) }
)

function Load-Bloat {
    if (Test-Path $Script:BloatFile) {
        try { return (Get-Content -Path $Script:BloatFile -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
    }
    return $null
}

function Ask-RestartExplorer {
    Write-Host ''
    if (Ask-YesNo 'Reiniciar el Explorador de Windows ahora (aplica los cambios de la barra de tareas)?' $true) {
        Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    }
}

function Run-Debloat {
    Set-Theme 'blue'
    Ui-Title 'DESACTIVAR BASURA DE WINDOWS'
    Write-Host ''
    foreach ($b in $Script:Bloat) { Write-Host ('  [{0}] {1}' -f $b.Id, $b.Desc) }
    Write-Host ''
    Say-Info 'Edge WebView2 NO se toca: lo usan Teams, Office, Outlook y muchos programas.'
    Say-Info 'Lo que se ajusta es el navegador Edge (arranque, segundo plano, barra lateral).'
    Say-Info 'Todo se deshace con RESTAURAR WINDOWS (se guarda el valor original de cada ajuste).'
    Write-Host ''
    $a = (Read-Host '  Numeros separados por comas (ENTER = todos, 0 = cancelar)').Trim()
    if ($a -eq '0') { return }
    $sel = @()
    if ($a -eq '') { $sel = @($Script:Bloat | ForEach-Object { [int]$_.Id }) }
    else { foreach ($x in ($a -split '[,\s]+')) { if ($x -match '^\d+$') { $sel += [int]$x } } }
    if ($sel.Count -eq 0) { Say-Warn 'Seleccion no valida.'; Pause-Key; return }

    $regBk = New-Object System.Collections.ArrayList
    $svcBk = New-Object System.Collections.ArrayList
    $prevBk = Load-Bloat
    if ($prevBk) {
        foreach ($r in @($prevBk.reg)) { [void]$regBk.Add($r) }
        foreach ($sv in @($prevBk.svc)) { [void]$svcBk.Add($sv) }
    }
    $Script:Ok = 0; $Script:Fail = 0
    Write-Log ('Desbloater: grupos ' + ($sel -join ','))
    if (Ask-YesNo 'Crear antes un punto de restauracion de Windows?' $true) {
        Step 'Punto de restauracion de Windows' { New-RestorePoint 'NET-SHIELD: antes de quitar basura de Windows' }
    }

    foreach ($b in @($Script:Bloat | Where-Object { $sel -contains [int]$_.Id })) {
        Write-Host ''
        Write-Host ('  >> ' + $b.Desc)
        foreach ($t in @($b.Items)) {
            Step ('{0} -> {1}' -f (Split-Path $t.P -Leaf), $t.N) {
                $cur = Get-ItemProperty -Path $t.P -Name $t.N -ErrorAction SilentlyContinue
                $prev = $null
                if ($cur) { $prev = $cur.($t.N) }
                $known = @($regBk | Where-Object { ($_.Path -eq $t.P) -and ($_.Name -eq $t.N) })
                if ($known.Count -eq 0) { [void]$regBk.Add([pscustomobject]@{ Path = $t.P; Name = $t.N; Old = $prev }) }
                if (-not (Test-Path $t.P)) { New-Item -Path $t.P -Force | Out-Null }
                New-ItemProperty -Path $t.P -Name $t.N -Value $t.V -PropertyType DWord -Force | Out-Null
            }
        }
        foreach ($sn in @($b.Svc)) {
            Step ('Servicio ' + $sn) {
                $svc = Get-Service -Name $sn -ErrorAction SilentlyContinue
                if (-not $svc) { return 'no existe en este Windows' }
                $known = @($svcBk | Where-Object { $_.Name -eq $sn })
                if ($known.Count -eq 0) {
                    [void]$svcBk.Add([pscustomobject]@{ Name = $sn; Start = [string]$svc.StartType; Running = [bool]($svc.Status -eq 'Running') })
                }
                Stop-Service -Name $sn -Force -ErrorAction SilentlyContinue
                Set-Service -Name $sn -StartupType Disabled
            }
        }
    }

    $o = [ordered]@{ created = (Get-Date).ToString('s'); reg = @($regBk); svc = @($svcBk) }
    $o | ConvertTo-Json -Depth 5 | Set-Content -Path $Script:BloatFile -Encoding UTF8
    Write-Host ''
    Write-Host (Ui-Line '=')
    Write-Host (Ui-Row ('LISTO: {0} ajustes OK / {1} con fallos' -f $Script:Ok, $Script:Fail))
    Write-Host (Ui-Line '=')
    Say-Info 'Windows puede reponer algunos ajustes tras una gran actualizacion: vuelve a ejecutarlo.'
    Ask-RestartExplorer
    Pause-Key
}

function Run-Unbloat {
    Set-Theme 'blue'
    Ui-Title 'RESTAURAR WINDOWS (deshacer el desbloater)'
    Write-Host ''
    $bk = Load-Bloat
    if (-not $bk) { Say-Info 'No hay cambios guardados que deshacer.'; Pause-Key; return }
    if (-not (Ask-YesNo 'Deshacer TODOS los ajustes de "Desactivar basura de Windows"?' $true)) { return }
    $Script:Ok = 0; $Script:Fail = 0
    Write-Host ''
    foreach ($r in @($bk.reg)) {
        Step ('{0} -> {1}' -f (Split-Path ([string]$r.Path) -Leaf), $r.Name) {
            if ($null -eq $r.Old) { Remove-ItemProperty -Path ([string]$r.Path) -Name ([string]$r.Name) -ErrorAction SilentlyContinue }
            else { Set-ItemProperty -Path ([string]$r.Path) -Name ([string]$r.Name) -Value ([int]$r.Old) }
        }
    }
    foreach ($v in @($bk.svc)) {
        Step ('Servicio ' + $v.Name) {
            Set-Service -Name ([string]$v.Name) -StartupType ([string]$v.Start)
            if ($v.Running) { Start-Service -Name ([string]$v.Name) -ErrorAction SilentlyContinue }
        }
    }
    if ($Script:Fail -eq 0) { Remove-Item $Script:BloatFile -Force -ErrorAction SilentlyContinue }
    else { Say-Warn 'Hubo fallos: se conserva la copia para que puedas reintentar.' }
    Write-Log 'Desbloater deshecho'
    Write-Host ''
    Write-Host (Ui-Line '=')
    Write-Host (Ui-Row ('RESTAURADO: {0} OK / {1} con fallos' -f $Script:Ok, $Script:Fail))
    Write-Host (Ui-Line '=')
    Ask-RestartExplorer
    Pause-Key
}

# --------------------------- S. ANTI-ESPIONAJE --------------------------------
# Detecta los ataques ACTIVOS tipicos de alguien dentro de tu red (hogar):
# ARP spoofing, desvio de ruta, DHCP/IPv6 falsos, DNS falsos, HTTPS interceptado, proxy.
# Un espia que solo ESCUCHA sin tocar la red no deja huella y no se puede detectar desde aqui.
$Script:BaseFile = Join-Path $Script:Dir 'referencia.json'
$Script:SpyHigh = 0
$Script:SpyLow = 0
$Script:SpyOk = 0
$Script:TlsErr = 'None'
$Script:TlsRegex = 'mitmproxy|burp|portswigger|charles|fiddler|zscaler|fortinet|fortigate|sophos|palo alto|blue ?coat|netskope|forcepoint|kaspersky|avast|\bavg\b|\beset\b|bitdefender|bullguard|cisco umbrella|untangle|squid|do not trust'

function Spy-Ok([string]$m)   { $Script:SpyOk++;   Say-Ok $m }
function Spy-Low([string]$m)  { $Script:SpyLow++;  Say-Warn $m }
function Spy-High([string]$m) { $Script:SpyHigh++; Say-Fail ('ALERTA: ' + $m) }

function Test-PrivateIp([string]$ip) {
    return [bool](($ip -match '^(10\.|127\.|169\.254\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.|0\.)') -or ($ip -match '^(fe80|fc|fd|::1)'))
}

function Get-NetName([int]$idx) {
    $p = Get-NetConnectionProfile -InterfaceIndex $idx -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($p) { return [string]$p.Name }
    return 'red'
}

# Router: IP, MAC (tras un ping para refrescar la tabla ARP) y nombre de la red
function Get-GwInfo {
    $ad = Cur-Ad
    if (-not $ad) { return $null }
    $r = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -InterfaceIndex $ad.ifIndex -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1
    if (-not $r) { return $null }
    $gw = [string]$r.NextHop
    try { $p = New-Object System.Net.NetworkInformation.Ping; [void]$p.Send($gw, 800) } catch {}
    $n = Get-NetNeighbor -IPAddress $gw -InterfaceIndex $ad.ifIndex -ErrorAction SilentlyContinue | Select-Object -First 1
    $mac = ''
    if ($n -and $n.LinkLayerAddress) { $mac = ([string]$n.LinkLayerAddress).ToUpper() }
    return [pscustomobject]@{ Gw = $gw; Mac = $mac; Index = [int]$ad.ifIndex; Net = (Get-NetName ([int]$ad.ifIndex)) }
}

function Get-Neigh([int]$idx) {
    return @(Get-NetNeighbor -InterfaceIndex $idx -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object {
        $_.LinkLayerAddress -and (@('Unreachable', 'Incomplete') -notcontains [string]$_.State) -and
        ([string]$_.LinkLayerAddress -ne 'FF-FF-FF-FF-FF-FF') -and (([string]$_.LinkLayerAddress) -notmatch '^(01-00-5E|33-33)') -and
        ($_.IPAddress -notmatch '^(224\.|239\.|255\.)') -and ($_.IPAddress -notmatch '\.255$')
    })
}

function Load-Baseline {
    if (Test-Path $Script:BaseFile) {
        try { return @(Get-Content -Path $Script:BaseFile -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return @() }
    }
    return @()
}

function Save-Baseline($gi) {
    $list = @(Load-Baseline | Where-Object { -not (($_.Gw -eq $gi.Gw) -and ($_.Net -eq $gi.Net)) })
    $list += [pscustomobject]@{ Net = $gi.Net; Gw = $gi.Gw; Mac = $gi.Mac; Saved = (Get-Date).ToString('s') }
    ConvertTo-Json -InputObject @($list) -Depth 3 | Set-Content -Path $Script:BaseFile -Encoding UTF8
}

# --- 1. ARP -------------------------------------------------------------------
function Spy-CheckArp($gi) {
    Write-Host ''
    Write-Host '  [1/8] ARP: alguien se hace pasar por tu router?' -ForegroundColor White
    if (-not $gi.Mac) { Spy-Low 'No pude leer la MAC del router (no responde): no se puede comprobar ARP.'; return }
    $nb = Get-Neigh $gi.Index
    $same = @($nb | Where-Object { (([string]$_.LinkLayerAddress).ToUpper() -eq $gi.Mac) -and ($_.IPAddress -ne $gi.Gw) })
    if ($same.Count -gt 0) {
        $ips = (($same | ForEach-Object { [string]$_.IPAddress }) -join ', ')
        Spy-High ('La MAC de tu router ({0}) tambien la usa {1}: es la huella de un ARP spoofing (o de un repetidor/mesh).' -f $gi.Mac, $ips)
    } else { Spy-Ok 'Ningun otro equipo usa la MAC de tu router' }

    $groups = @($nb | Group-Object { ([string]$_.LinkLayerAddress).ToUpper() } | Where-Object { ($_.Count -gt 1) -and ($_.Name -ne $gi.Mac) })
    foreach ($gr in $groups) {
        $ips = (($gr.Group | ForEach-Object { [string]$_.IPAddress }) -join ', ')
        Spy-Low ('Varias IPs comparten la MAC {0}: {1} (normal en repetidores, maquinas virtuales o equipos con varias IP).' -f $gr.Name, $ips)
    }

    $base = @(Load-Baseline | Where-Object { ($_.Gw -eq $gi.Gw) -and ($_.Net -eq $gi.Net) } | Select-Object -First 1)
    if ($base.Count -eq 0) {
        Say-Info 'Sin referencia guardada de esta red (puedes guardarla cuando sepas que esta limpia).'
    } elseif (([string]$base[0].Mac).ToUpper() -eq $gi.Mac) {
        Spy-Ok 'La MAC del router coincide con tu referencia de confianza'
    } else {
        Spy-High ('La MAC del router CAMBIO. Referencia: {0}  Ahora: {1}. O cambiaste de router, o alguien lo suplanta.' -f $base[0].Mac, $gi.Mac)
    }

    $pinned = @(Get-NetNeighbor -IPAddress $gi.Gw -InterfaceIndex $gi.Index -ErrorAction SilentlyContinue | Where-Object { [string]$_.State -eq 'Permanent' })
    if ($pinned.Count -gt 0) { Spy-Ok 'La MAC del router esta FIJADA (inmune al ARP spoofing)' }
}

# --- 2. RUTA ------------------------------------------------------------------
function Spy-CheckRoute($gi) {
    Write-Host ''
    Write-Host '  [2/8] RUTA: pasa tu trafico por otro equipo antes del router?' -ForegroundColor White
    try {
        $p = New-Object System.Net.NetworkInformation.Ping
        $opt = [System.Net.NetworkInformation.PingOptions]::new(1, $true)
        $buf = New-Object byte[] 32
        $r = $p.Send('1.1.1.1', 2000, $buf, $opt)
        if ([string]$r.Status -eq 'TtlExpired') {
            if ([string]$r.Address -eq $gi.Gw) { Spy-Ok 'El primer salto es tu router' }
            else { Spy-High ('El primer salto es {0} y NO tu router ({1}): tu trafico pasa por otro dispositivo.' -f $r.Address, $gi.Gw) }
        } else {
            Say-Info ('El router no contesta a la prueba de ruta (estado: {0}); no concluyente.' -f $r.Status)
        }
    } catch { Say-Info 'No se pudo hacer la prueba de ruta.' }
}

# --- 3. DHCP / IPv6 -----------------------------------------------------------
function Spy-CheckDhcp($gi) {
    Write-Host ''
    Write-Host '  [3/8] DHCP e IPv6: reparte la red solo tu router?' -ForegroundColor White
    $cfg = Get-CimInstance Win32_NetworkAdapterConfiguration -Filter ('InterfaceIndex=' + $gi.Index) -ErrorAction SilentlyContinue
    if ($cfg -and $cfg.DHCPEnabled) {
        $ds = [string]$cfg.DHCPServer
        if ($ds -eq $gi.Gw) { Spy-Ok 'El servidor DHCP es tu router' }
        elseif ($ds) { Spy-Low ('El servidor DHCP ({0}) no es tu router ({1}). Si no es un segundo router tuyo, alguien reparte IPs falsas.' -f $ds, $gi.Gw) }
    } else { Say-Info 'Usas IP fija (sin DHCP).' }
    try {
        $r6 = @(Get-NetRoute -AddressFamily IPv6 -DestinationPrefix '::/0' -InterfaceIndex $gi.Index -ErrorAction Stop)
        $hops = @($r6 | ForEach-Object { [string]$_.NextHop } | Where-Object { $_ -and ($_ -ne '::') } | Select-Object -Unique)
        if ($hops.Count -eq 0) { Say-Info 'Sin IPv6 con salida (nada que comprobar).'; return }
        if ($hops.Count -gt 1) { Spy-Low ('Tienes {0} puertas de enlace IPv6 distintas: {1}' -f $hops.Count, ($hops -join ', ')) }
        foreach ($h in $hops) {
            try { $pp = New-Object System.Net.NetworkInformation.Ping; [void]$pp.Send(($h + '%' + $gi.Index), 800) } catch {}
            $n6 = Get-NetNeighbor -IPAddress $h -InterfaceIndex $gi.Index -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($n6 -and $n6.LinkLayerAddress -and $gi.Mac) {
                $m6 = ([string]$n6.LinkLayerAddress).ToUpper()
                if ($m6 -eq $gi.Mac) { Spy-Ok ('Puerta de enlace IPv6 {0} = tu router' -f $h) }
                else { Spy-Low ('Tu puerta IPv6 ({0}, MAC {1}) no es tu router ({2}): posible ataque "mitm6" (o un router con IPv6 propio).' -f $h, $m6, $gi.Mac) }
            }
        }
    } catch { Say-Info 'Sin IPv6 con salida (nada que comprobar).' }
}

# --- 4. DNS -------------------------------------------------------------------
function Spy-CheckDns($gi) {
    Write-Host ''
    Write-Host '  [4/8] DNS: te mienten las consultas de nombres?' -ForegroundColor White
    $dns = @((Get-DnsClientServerAddress -InterfaceIndex $gi.Index -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses)
    foreach ($d in $dns) {
        if ($d -eq $gi.Gw) { Say-Info ('DNS {0}: tu router (lo normal en casa)' -f $d) }
        elseif (Test-PrivateIp $d) { Spy-Low ('El DNS {0} es un equipo de tu red que NO es el router (Pi-hole? o alguien que desvia tus consultas).' -f $d) }
        else { Say-Info ('DNS {0}: servidor de Internet' -f $d) }
    }

    $hij = $false
    try {
        $x = Resolve-DnsName -Name 'example.com' -Type A -Server '192.0.2.1' -DnsOnly -QuickTimeout -ErrorAction Stop
        if ($x) { $hij = $true }
    } catch {}
    if ($hij) { Spy-High 'Alguien intercepta TODAS tus consultas DNS (contestan hasta a una IP que no existe). Algunos routers con control parental lo hacen a proposito.' }
    else { Spy-Ok 'Las consultas DNS no son interceptadas en la red' }

    $bads = 0; $fails = 0
    foreach ($dom in @('www.google.com', 'www.microsoft.com', 'www.paypal.com', 'www.wikipedia.org')) {
        try {
            $ans = @(Resolve-DnsName -Name $dom -Type A -DnsOnly -ErrorAction Stop | Where-Object { [string]$_.Type -eq 'A' })
            $loc = @($ans | Where-Object { Test-PrivateIp ([string]$_.IPAddress) })
            if ($loc.Count -gt 0) {
                $bads++
                Spy-High ('{0} resuelve a una IP LOCAL ({1}): te estan desviando a otro equipo.' -f $dom, (($loc | ForEach-Object { [string]$_.IPAddress }) -join ', '))
            }
        } catch { $fails++ }
    }
    if ($fails -eq 4) { Say-Info 'No pude resolver los dominios de prueba (sin Internet o DNS bloqueado).' }
    elseif ($bads -eq 0) { Spy-Ok 'Los dominios conocidos resuelven a IPs publicas' }

    $rnd = 'ns-' + ([guid]::NewGuid().ToString('N').Substring(0, 12)) + '.com'
    $hit = $false
    try {
        $z = @(Resolve-DnsName -Name $rnd -Type A -DnsOnly -ErrorAction Stop | Where-Object { [string]$_.Type -eq 'A' })
        if ($z.Count -gt 0) { $hit = $true }
    } catch {}
    if ($hit) { Spy-Low 'Tu DNS inventa respuestas para dominios que no existen (tipico de operadores con publicidad o de un DNS falso).' }
    else { Spy-Ok 'Los dominios inexistentes dan error (DNS honesto)' }
}

# --- 5. HTTPS -----------------------------------------------------------------
function Test-TlsSite([string]$hostName) {
    $tcp = New-Object System.Net.Sockets.TcpClient
    try {
        $iar = $tcp.BeginConnect($hostName, 443, $null, $null)
        if (-not $iar.AsyncWaitHandle.WaitOne(4000)) { return $null }
        $tcp.EndConnect($iar)
        $Script:TlsErr = 'None'
        $cb = [System.Net.Security.RemoteCertificateValidationCallback]{ param($s, $c, $ch, $e) $Script:TlsErr = [string]$e; return $true }
        $ssl = [System.Net.Security.SslStream]::new($tcp.GetStream(), $false, $cb)
        try {
            $ssl.AuthenticateAsClient($hostName, $null, [System.Security.Authentication.SslProtocols]::Tls12, $false)
            $cert = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new([System.Security.Cryptography.X509Certificates.X509Certificate]$ssl.RemoteCertificate)
            return [pscustomobject]@{ Site = $hostName; Issuer = [string]$cert.Issuer; Errors = [string]$Script:TlsErr }
        } finally { $ssl.Dispose() }
    } finally { $tcp.Close() }
}

function Spy-CheckTls {
    Write-Host ''
    Write-Host '  [5/8] HTTPS: alguien abre y re-cifra tus conexiones seguras?' -ForegroundColor White
    $tested = 0; $clean = 0
    foreach ($site in @('www.google.com', 'www.microsoft.com', 'github.com', 'www.cloudflare.com')) {
        $r = $null
        try { $r = Test-TlsSite $site } catch { $r = $null }
        if (-not $r) { Say-Info ('No pude conectar con {0} (sin Internet o bloqueado)' -f $site); continue }
        $tested++
        $org = '?'
        if ($r.Issuer -match 'O=([^,]+)') { $org = $Matches[1].Trim() }
        Say-Info ('{0}: emisor del certificado = {1}' -f $site, $org)
        if ($r.Errors -ne 'None') {
            Spy-High ('{0}: certificado NO valido ({1}). Alguien esta interceptando tu HTTPS.' -f $site, $r.Errors)
        } elseif ($r.Issuer -match $Script:TlsRegex) {
            Spy-Low ('{0}: certificado emitido por "{1}". Normal si tu antivirus escanea HTTPS; si no, alguien intercepta.' -f $site, $org)
        } else { $clean++ }
    }
    if (($tested -gt 0) -and ($clean -eq $tested)) { Spy-Ok ('Certificados de {0} webs validos y de emisores publicos normales' -f $tested) }

    $susp = @()
    foreach ($store in @('Cert:\CurrentUser\Root', 'Cert:\LocalMachine\Root')) {
        $susp += @(Get-ChildItem $store -ErrorAction SilentlyContinue | Where-Object { (([string]$_.Subject) + ' ' + ([string]$_.Issuer)) -match $Script:TlsRegex } | ForEach-Object { [string]$_.Subject })
    }
    $susp = @($susp | Select-Object -Unique)
    if ($susp.Count -gt 0) { Spy-Low ('Certificados raiz de herramientas de interceptacion/antivirus instalados: ' + (($susp | Select-Object -First 4) -join ' | ')) }
    else { Spy-Ok 'No hay certificados raiz de herramientas de interceptacion' }
}

# --- 6. PROXY / HOSTS ---------------------------------------------------------
function Spy-CheckProxy {
    Write-Host ''
    Write-Host '  [6/8] PROXY, SCRIPT PAC Y ARCHIVO HOSTS' -ForegroundColor White
    $is = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction SilentlyContinue
    $bad = $false
    if ($is -and ($is.ProxyEnable -eq 1)) { Spy-Low ('Hay un proxy configurado: {0}. Si no lo pusiste tu, tu trafico web pasa por ahi.' -f $is.ProxyServer); $bad = $true }
    if ($is -and $is.AutoConfigURL) { Spy-Low ('Hay un script de proxy automatico (PAC): {0}' -f $is.AutoConfigURL); $bad = $true }
    $wh = ''
    try { $wh = ((& netsh winhttp show proxy) -join ' ') } catch {}
    if ($wh -and ($wh -notmatch 'Direct|directo')) { Spy-Low 'WinHTTP usa un proxy del sistema (netsh winhttp show proxy).'; $bad = $true }
    if (-not $bad) { Spy-Ok 'Sin proxy ni script PAC configurados' }

    $hp = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
    $odd = @()
    if (Test-Path $hp) {
        foreach ($ln in @(Get-Content -Path $hp -ErrorAction SilentlyContinue)) {
            $t = ([string]$ln).Trim()
            if ((-not $t) -or $t.StartsWith('#')) { continue }
            $parts = @($t -split '\s+')
            if (($parts.Count -ge 2) -and (@('127.0.0.1', '0.0.0.0', '::1') -notcontains $parts[0])) { $odd += $t }
        }
    }
    if ($odd.Count -gt 0) { Spy-Low ('El archivo hosts desvia {0} nombre(s) a otras IPs: {1}' -f $odd.Count, (($odd | Select-Object -First 3) -join ' | ')) }
    else { Spy-Ok 'El archivo hosts no desvia nada raro' }
}

# --- 7. ESPIAS EN ESTE PC -----------------------------------------------------
function Spy-CheckLocal {
    Write-Host ''
    Write-Host '  [7/8] ESPIAS EN ESTE PC: capturadores de red y control remoto' -ForegroundColor White
    $procs = @(Get-Process -ErrorAction SilentlyContinue)
    $sn = @($procs | Where-Object { $_.ProcessName -match 'wireshark|dumpcap|tshark|fiddler|mitmproxy|burp|charles|ettercap|cain|netmon|rawcap|tcpdump|networkminer|smartsniff|windump|bettercap' } | ForEach-Object { [string]$_.ProcessName } | Select-Object -Unique)
    if ($sn.Count -gt 0) { Spy-Low ('Capturadores de trafico en ejecucion: ' + ($sn -join ', ')) }
    else { Spy-Ok 'No hay capturadores de trafico en ejecucion' }

    $rt = @($procs | Where-Object { $_.ProcessName -match 'anydesk|teamviewer|rustdesk|ultravnc|winvnc|tightvnc|tvnserver|radmin|screenconnect|connectwise|splashtop|logmein|remoting_host|supremo|ammyy|dwagent|meshagent|vncserver|msra' } | ForEach-Object { [string]$_.ProcessName } | Select-Object -Unique)
    if ($rt.Count -gt 0) { Spy-Low ('Programas de control remoto en ejecucion: ' + ($rt -join ', ') + ' (si no los abriste tu, investiga)') }
    else { Spy-Ok 'No hay programas de control remoto en ejecucion' }

    $rem = @()
    $rdp = Try-Val { (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections).fDenyTSConnections } $null
    if ($rdp -eq 0) { $rem += 'Escritorio remoto (RDP)' }
    foreach ($n in @('WinRM', 'sshd', 'RemoteRegistry')) {
        $sv = Get-Service -Name $n -ErrorAction SilentlyContinue
        if ($sv -and ($sv.Status -eq 'Running')) { $rem += $n }
    }
    if ($rem.Count -gt 0) { Spy-Low ('Accesos remotos habilitados en este PC: ' + ($rem -join ', ')) }
    else { Spy-Ok 'Sin servicios de acceso remoto habilitados' }
}

# --- 8. QUIEN ESTA CONECTADO A MI PC -----------------------------------------
function Spy-CheckIncoming {
    Write-Host ''
    Write-Host '  [8/8] QUIEN ESTA CONECTADO A TU PC AHORA MISMO' -ForegroundColor White
    $ses = @(Try-Val { Get-SmbSession } @())
    if ($ses.Count -gt 0) {
        foreach ($x in ($ses | Select-Object -First 6)) { Spy-Low ('Sesion SMB entrante: {0} (usuario {1})' -f $x.ClientComputerName, $x.ClientUserName) }
    } else { Spy-Ok 'Nadie tiene sesion abierta en tus carpetas compartidas' }

    $listen = @(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | ForEach-Object { [int]$_.LocalPort } | Select-Object -Unique)
    $map = Get-ProcMap
    $inc = @(Get-NetTCPConnection -State Established -ErrorAction SilentlyContinue | Where-Object {
        ($listen -contains [int]$_.LocalPort) -and (Test-PrivateIp ([string]$_.RemoteAddress)) -and (@('127.0.0.1', '::1') -notcontains [string]$_.RemoteAddress)
    })
    if ($inc.Count -gt 0) {
        foreach ($c in ($inc | Select-Object -First 8)) {
            Spy-Low ('Desde {0} se conectan a tu puerto {1} ({2})' -f $c.RemoteAddress, $c.LocalPort, (Get-ProcName $map ([int]$c.OwningProcess)))
        }
    } else { Spy-Ok 'Ningun equipo de tu red esta conectado a servicios de este PC' }
}

# --- ESCANEO COMPLETO ---------------------------------------------------------
function Invoke-SpyScan {
    Set-Theme 'blue'
    Ui-Title 'ESCANER ANTI-ESPIONAJE DE RED LOCAL'
    Write-Host ''
    $gi = Get-GwInfo
    if (-not $gi) { Say-Fail 'No hay conexion o no tienes puerta de enlace.'; Pause-Key; return }
    $Script:SpyHigh = 0; $Script:SpyLow = 0; $Script:SpyOk = 0
    $macTxt = '(no responde)'
    if ($gi.Mac) { $macTxt = $gi.Mac }
    Say-Info ('Red: {0}    Router: {1}    MAC del router: {2}' -f $gi.Net, $gi.Gw, $macTxt)
    Write-Log ('Escaneo anti-espionaje en {0} (router {1})' -f $gi.Net, $gi.Gw)

    Spy-CheckArp $gi
    Spy-CheckRoute $gi
    Spy-CheckDhcp $gi
    Spy-CheckDns $gi
    Spy-CheckTls
    Spy-CheckProxy
    Spy-CheckLocal
    Spy-CheckIncoming

    Write-Host ''
    Write-Host (Ui-Line '=')
    Write-Host (Ui-Row ('RESULTADO: {0} alertas fuertes / {1} avisos / {2} comprobaciones OK' -f $Script:SpyHigh, $Script:SpyLow, $Script:SpyOk))
    if ($Script:SpyHigh -gt 0) { Write-Host (Ui-Row 'ALERTA: hay senales compatibles con espionaje. Mira los puntos FAIL.') }
    elseif ($Script:SpyLow -gt 0) { Write-Host (Ui-Row 'AVISOS: nada grave, pero revisa los puntos amarillos.') }
    else { Write-Host (Ui-Row 'RED LIMPIA: no veo senales de ataques activos.') }
    Write-Host (Ui-Line '=')
    Say-Info 'Un espia que solo escucha (sin tocar la red) no deja huella: esto detecta ataques ACTIVOS.'
    if ($Script:SpyHigh -gt 0) {
        Write-Host ''
        Write-Host '  QUE HACER:'
        Write-Host '   1) Cambia la clave del Wi-Fi (WPA2/WPA3) y apaga WPS en el router.'
        Write-Host '   2) En el router mira la lista de dispositivos conectados y echa al que no conozcas.'
        Write-Host '   3) Activa "aislamiento de clientes" (AP isolation) y una red de invitados.'
        Write-Host '   4) Fija la MAC del router (opcion 3 de este menu) y usa el ESCUDO (DNS cifrado).'
        Write-Host '   5) Evita iniciar sesion en webs sin HTTPS hasta aclararlo; usa una VPN.'
    }
    if ($gi.Mac -and ($Script:SpyHigh -eq 0)) {
        $has = @(Load-Baseline | Where-Object { ($_.Gw -eq $gi.Gw) -and ($_.Net -eq $gi.Net) })
        if ($has.Count -eq 0) {
            Write-Host ''
            if (Ask-YesNo 'Guardar esta red como de confianza? (hazlo solo si estas en tu casa y la red es la tuya)' $false) {
                Save-Baseline $gi
                Say-Ok 'Referencia guardada: el proximo escaneo avisara si la MAC del router cambia'
            }
        }
    }
    Pause-Key
}

# --- VIGILANCIA ARP EN VIVO ---------------------------------------------------
function Run-SpyWatch {
    Set-Theme 'alert'
    Ui-Title 'VIGILANCIA ARP EN VIVO'
    Write-Host ''
    $gi = Get-GwInfo
    if ((-not $gi) -or (-not $gi.Mac)) { Say-Fail 'No puedo leer la MAC de tu router: sin conexion?'; Pause-Key; return }
    $gw = $gi.Gw
    $idx = $gi.Index
    $good = $gi.Mac
    $lastBad = ''
    $alerts = 0
    Say-Info ('Vigilando al router {0}  (MAC {1}). Pulsa una tecla para parar.' -f $gw, $good)
    Write-Log ('Vigilancia ARP iniciada sobre ' + $gw)
    Write-Host ''
    while (-not (Test-Stop)) {
        try {
            $p = New-Object System.Net.NetworkInformation.Ping
            [void]$p.Send($gw, 500)
            $n = Get-NetNeighbor -IPAddress $gw -InterfaceIndex $idx -ErrorAction SilentlyContinue | Select-Object -First 1
            $cur = ''
            if ($n -and $n.LinkLayerAddress) { $cur = ([string]$n.LinkLayerAddress).ToUpper() }
            $stamp = Get-Date -Format 'HH:mm:ss'
            if ($cur -and ($cur -ne $good) -and ($cur -ne $lastBad)) {
                $lastBad = $cur; $alerts++
                Write-Host ''
                Beep 1500 200; Beep 1000 200; Beep 1500 200
                Say-Fail ('[{0}] LA MAC DE TU ROUTER CAMBIO: antes {1}, ahora {2}' -f $stamp, $good, $cur)
                Write-Log ('ALERTA ARP: router {0} paso de {1} a {2}' -f $gw, $good, $cur)
            }
            $dups = @(Get-Neigh $idx | Where-Object { (([string]$_.LinkLayerAddress).ToUpper() -eq $good) -and ($_.IPAddress -ne $gw) })
            if (($dups.Count -gt 0) -and ($lastBad -ne ('dup' + $dups[0].IPAddress))) {
                $lastBad = 'dup' + $dups[0].IPAddress; $alerts++
                Write-Host ''
                Beep 1500 200; Beep 1000 200; Beep 1500 200
                Say-Fail ('[{0}] {1} esta usando la MAC de tu router ({2})' -f $stamp, $dups[0].IPAddress, $good)
                Write-Log ('ALERTA ARP: {0} usa la MAC del router' -f $dups[0].IPAddress)
            }
            Write-Host ("`r  [{0}] vigilando... router {1}  MAC {2}  alertas: {3}      " -f $stamp, $gw, $good, $alerts) -NoNewline
        } catch {}
        for ($i = 0; ($i -lt 15) -and (-not (Test-Stop)); $i++) { Start-Sleep -Milliseconds 100 }
    }
    Eat-Key
    Write-Host ''
    Write-Host ''
    Say-Info ('Vigilancia terminada. Alertas: {0}' -f $alerts)
    Pause-Key
}

# --- FIJAR / QUITAR MAC DEL ROUTER -------------------------------------------
function Spy-Pin {
    Write-Host ''
    $gi = Get-GwInfo
    if ((-not $gi) -or (-not $gi.Mac)) { Say-Fail 'No puedo leer la MAC de tu router.'; return }
    Write-Host ('  Router: {0}    MAC actual: {1}' -f $gi.Gw, $gi.Mac)
    Say-Warn 'Fijala solo si ESTAS SEGURO de que esa es la MAC real (mira la etiqueta del router).'
    Say-Info 'Se pierde al reiniciar el PC, para que nunca te quedes sin red si cambias de router.'
    if (-not (Ask-YesNo 'Fijar esta MAC?' $false)) { return }
    try {
        Remove-NetNeighbor -IPAddress $gi.Gw -InterfaceIndex $gi.Index -Confirm:$false -ErrorAction SilentlyContinue
        New-NetNeighbor -IPAddress $gi.Gw -InterfaceIndex $gi.Index -LinkLayerAddress $gi.Mac -State Permanent | Out-Null
        Say-Ok ('MAC del router fijada: {0} -> {1}' -f $gi.Gw, $gi.Mac)
        Write-Log ('MAC del router fijada: {0} {1}' -f $gi.Gw, $gi.Mac)
    } catch { Say-Fail ('No se pudo fijar: ' + $_.Exception.Message) }
}

function Spy-Unpin {
    Write-Host ''
    $gi = Get-GwInfo
    if (-not $gi) { Say-Fail 'Sin puerta de enlace.'; return }
    try {
        Remove-NetNeighbor -IPAddress $gi.Gw -InterfaceIndex $gi.Index -Confirm:$false -ErrorAction Stop
        Say-Ok 'MAC fijada eliminada: vuelve la resolucion ARP normal'
        Write-Log 'MAC del router desbloqueada'
    } catch { Say-Info 'No habia ninguna MAC fijada.' }
}

function Spy-SaveRef {
    Write-Host ''
    $gi = Get-GwInfo
    if ((-not $gi) -or (-not $gi.Mac)) { Say-Fail 'No puedo leer la MAC de tu router.'; return }
    Write-Host ('  Red: {0}    Router: {1}    MAC: {2}' -f $gi.Net, $gi.Gw, $gi.Mac)
    Say-Warn 'Guardala solo si estas en TU red y sabes que esa es la MAC real de tu router.'
    if (Ask-YesNo 'Guardar como referencia de confianza?' $false) {
        Save-Baseline $gi
        Say-Ok 'Referencia guardada'
    }
}

function Run-Spy {
    while ($true) {
        Set-Theme 'alert'
        Ui-Title 'ANTI-ESPIA: DETECTOR DE ESPIONAJE EN LA RED LOCAL'
        Write-Host ''
        Write-Host '   [1] ESCANEO COMPLETO    ARP, ruta, DHCP/IPv6, DNS, HTTPS, proxy, sniffers, accesos'
        Write-Host '   [2] VIGILANCIA EN VIVO  alarma si alguien suplanta a tu router'
        Write-Host '   [3] FIJAR la MAC de mi router   (escudo anti ARP-spoofing, hasta reiniciar)'
        Write-Host '   [4] QUITAR la MAC fijada'
        Write-Host '   [5] GUARDAR esta red como de confianza (referencia)'
        Write-Host '   [0] Volver'
        Write-Host ''
        Write-Host '  Detecta los ataques ACTIVOS tipicos desde otro equipo de la casa: ARP spoofing,'
        Write-Host '  desvio de ruta, DNS/HTTPS falsos, DHCP/IPv6 falsos. Quien solo ESCUCHA sin tocar'
        Write-Host '  la red no deja huella: contra eso sirven el cifrado (HTTPS/VPN) y WPA2/WPA3.'
        Write-Host ''
        $o = (Read-Host '  C:\NETSHIELD\SPY> OPCION').Trim()
        switch ($o) {
            '1' { Invoke-SpyScan }
            '2' { Run-SpyWatch }
            '3' { Spy-Pin; Pause-Key }
            '4' { Spy-Unpin; Pause-Key }
            '5' { Spy-SaveRef; Pause-Key }
            '0' { return }
            default { }
        }
    }
}

# ------------------- INFORME DE ACCIONES Y ESTADOS ----------------------------
$Script:ActLabels = @{
    shield = 'ESCUDO TOTAL'; radar = 'RADAR DE RED'; block = 'BLOQUEAR IPs'; blockadd = 'BLOQUEAR IP'
    blockdel = 'DESBLOQUEAR IP'; blockimport = 'IMPORTAR IPs'; kill = 'KILL-SWITCH'; restore = 'RESTAURAR RED'
    audit = 'AUDITORIA'; lan = 'DISPOSITIVOS LAN'; spy = 'ANTI-ESPIA'; ram = 'OPTIMIZAR RAM'
    wipe = 'BORRADO SEGURO'; clean = 'TEMPORALES'; debloat = 'DESBLOATER'; unbloat = 'RESTAURAR WINDOWS'
    adapter = 'ADAPTADOR'; log = 'REGISTRO'; report = 'INFORME'
    spyscan = 'ANTI-ESPIA'; spywatch = 'ANTI-ESPIA (VIGILANCIA)'; spypin = 'ANTI-ESPIA (MAC FIJA)'
    spyunpin = 'ANTI-ESPIA (MAC FIJA)'; spyref = 'ANTI-ESPIA (REFERENCIA)'
    killcut = 'KILL-SWITCH'; killall = 'KILL-SWITCH'; killback = 'KILL-SWITCH'
}

function Read-Events([int]$n) {
    $out = @()
    if (Test-Path $Script:EvFile) {
        foreach ($ln in @(Get-Content -Path $Script:EvFile -Tail $n -Encoding UTF8 -ErrorAction SilentlyContinue)) {
            try { $out += (ConvertFrom-Json (([string]$ln).TrimStart([char]0xFEFF))) } catch {}
        }
    }
    return $out
}

function New-Row([string]$cat, [string]$item, [string]$state, [string]$detail) {
    return [pscustomobject]@{ Cat = $cat; Item = $item; State = $state; Detail = $detail }
}

function Yn([bool]$b) { if ($b) { return 'SI' } else { return 'NO' } }

# Estado actual de todo lo que toca la suite (cada fila: OK / WARN / FAIL / INFO)
function Get-StateRows {
    $rows = New-Object System.Collections.ArrayList
    $ad = Cur-Ad

    $s = Load-State
    if ($s) { [void]$rows.Add((New-Row 'ESCUDO' 'Escudo total' 'OK' ('ACTIVO desde ' + $s.created + ' (copia original guardada)'))) }
    else { [void]$rows.Add((New-Row 'ESCUDO' 'Escudo total' 'INFO' 'No aplicado')) }

    try {
        foreach ($p in @(Get-NetFirewallProfile)) {
            $on = ([string]$p.Enabled -eq 'True')
            $inb = [string]$p.DefaultInboundAction
            $st = 'FAIL'
            if ($on -and ($inb -eq 'Block')) { $st = 'OK' } elseif ($on) { $st = 'WARN' }
            [void]$rows.Add((New-Row 'FIREWALL' ('Perfil ' + $p.Name) $st ('activo: {0}  |  entrada por defecto: {1}' -f (Yn $on), $inb)))
        }
    } catch { [void]$rows.Add((New-Row 'FIREWALL' 'Perfiles' 'WARN' 'No se pudo leer el firewall')) }

    $p4 = Get-NetFirewallRule -Name 'NETSHIELD_PING4' -ErrorAction SilentlyContinue
    if ($p4) { [void]$rows.Add((New-Row 'FIREWALL' 'Ping entrante' 'OK' 'Bloqueado (IPv4 e IPv6)')) }
    else { [void]$rows.Add((New-Row 'FIREWALL' 'Ping entrante' 'INFO' 'Sin bloquear')) }

    $bl = @(Get-Blocked)
    if ($bl.Count -eq 0) { [void]$rows.Add((New-Row 'IPs BLOQUEADAS' 'Lista' 'INFO' 'Ninguna IP bloqueada')) }
    foreach ($a in $bl) {
        $tag = Ip-Tag $a
        $ri = Get-NetFirewallRule -Name ('NETSHIELD_IP_INBOUND_' + $tag) -ErrorAction SilentlyContinue
        $ro = Get-NetFirewallRule -Name ('NETSHIELD_IP_OUTBOUND_' + $tag) -ErrorAction SilentlyContinue
        $okI = [bool]($ri -and ([string]$ri.Enabled -eq 'True') -and ([string]$ri.Action -eq 'Block'))
        $okO = [bool]($ro -and ([string]$ro.Enabled -eq 'True') -and ([string]$ro.Action -eq 'Block'))
        $st = 'FAIL'
        if ($okI -and $okO) { $st = 'OK' } elseif ($okI -or $okO) { $st = 'WARN' }
        $ti = 'ACTIVA'; if (-not $okI) { $ti = 'FALTA' }
        $to = 'ACTIVA'; if (-not $okO) { $to = 'FALTA' }
        [void]$rows.Add((New-Row 'IPs BLOQUEADAS' $a $st ('ENTRADA: {0}  |  SALIDA: {1}' -f $ti, $to)))
    }

    if ($ad) {
        $dns = @((Get-DnsClientServerAddress -InterfaceIndex $ad.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses)
        $known = @()
        foreach ($p in $Script:DnsList) { $known += $p.V4 }
        $sec = (@($dns | Where-Object { $known -contains $_ }).Count -gt 0)
        $st = 'INFO'; if ($sec) { $st = 'OK' }
        [void]$rows.Add((New-Row 'RED' 'DNS en uso (IPv4)' $st (($dns -join ', ') + $(if ($sec) { '   (DNS segura)' } else { '   (las de tu operador/router)' }))))
        $key = Get-AdapterRegKey $ad
        $ov = $null
        if ($key) { $ov = (Get-ItemProperty -Path $key -Name NetworkAddress -ErrorAction SilentlyContinue).NetworkAddress }
        if ($ov) { [void]$rows.Add((New-Row 'RED' 'MAC del adaptador' 'OK' ('{0}  (MAC personalizada: {1})' -f $ad.MacAddress, $ov))) }
        else { [void]$rows.Add((New-Row 'RED' 'MAC del adaptador' 'INFO' ('{0}  (la original)' -f $ad.MacAddress))) }
        $st = 'OK'; if ([string]$ad.Status -ne 'Up') { $st = 'WARN' }
        [void]$rows.Add((New-Row 'RED' 'Adaptador' $st ('{0}  [{1}]' -f $ad.Name, $ad.Status)))
    }
    $cut = @(Load-Cut)
    if ($cut.Count -gt 0) { [void]$rows.Add((New-Row 'RED' 'Kill-switch' 'WARN' ('RED CORTADA: ' + ($cut -join ', ')))) }
    else { [void]$rows.Add((New-Row 'RED' 'Kill-switch' 'OK' 'Red conectada')) }

    foreach ($n in $Script:Services) {
        $sv = Get-Service -Name $n -ErrorAction SilentlyContinue
        if ($sv) {
            $off = ([string]$sv.StartType -eq 'Disabled')
            $st = 'INFO'; if ($off) { $st = 'OK' }
            [void]$rows.Add((New-Row 'AISLAMIENTO' ('Servicio ' + $n) $st ('{0}  |  inicio: {1}' -f $sv.Status, $sv.StartType)))
        }
    }
    $llmnr = Try-Val { (Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient' -Name EnableMulticast).EnableMulticast } $null
    $st = 'INFO'; if ($llmnr -eq 0) { $st = 'OK' }
    [void]$rows.Add((New-Row 'AISLAMIENTO' 'LLMNR' $st $(if ($llmnr -eq 0) { 'Desactivado' } else { 'Activo (por defecto)' })))
    if ($ad) {
        $nb = Try-Val { (Get-CimInstance Win32_NetworkAdapterConfiguration -Filter ('InterfaceIndex=' + [int]$ad.ifIndex)).TcpipNetbiosOptions } $null
        $st = 'INFO'; if ($nb -eq 2) { $st = 'OK' }
        [void]$rows.Add((New-Row 'AISLAMIENTO' 'NetBIOS sobre TCP/IP' $st $(if ($nb -eq 2) { 'Desactivado' } else { 'Activo (por defecto)' })))
    }
    $smb1 = [bool](Try-Val { (Get-SmbServerConfiguration).EnableSMB1Protocol } $false)
    $st = 'OK'; if ($smb1) { $st = 'FAIL' }
    [void]$rows.Add((New-Row 'AISLAMIENTO' 'SMBv1' $st $(if ($smb1) { 'ACTIVADO (inseguro)' } else { 'Desactivado' })))

    $bk = Load-Bloat
    if ($bk) { [void]$rows.Add((New-Row 'WINDOWS' 'Desbloater' 'OK' ('Aplicado: {0} ajustes de registro, {1} servicios' -f @($bk.reg).Count, @($bk.svc).Count))) }
    else { [void]$rows.Add((New-Row 'WINDOWS' 'Desbloater' 'INFO' 'No aplicado')) }

    try {
        $gi = Get-GwInfo
        if ($gi) {
            $ref = @(Load-Baseline | Where-Object { ($_.Gw -eq $gi.Gw) -and ($_.Net -eq $gi.Net) } | Select-Object -First 1)
            $st = 'INFO'; $dt = 'Sin referencia guardada de esta red'
            if ($ref.Count -gt 0) {
                if (([string]$ref[0].Mac).ToUpper() -eq $gi.Mac) { $st = 'OK'; $dt = 'La MAC del router coincide con la referencia' }
                else { $st = 'FAIL'; $dt = ('LA MAC DEL ROUTER CAMBIO: referencia {0}, ahora {1}' -f $ref[0].Mac, $gi.Mac) }
            }
            [void]$rows.Add((New-Row 'ANTI-ESPIA' ('Router ' + $gi.Gw) $st ('MAC {0}  |  {1}' -f $gi.Mac, $dt)))
            $pin = @(Get-NetNeighbor -IPAddress $gi.Gw -InterfaceIndex $gi.Index -ErrorAction SilentlyContinue | Where-Object { [string]$_.State -eq 'Permanent' })
            $st = 'INFO'; if ($pin.Count -gt 0) { $st = 'OK' }
            [void]$rows.Add((New-Row 'ANTI-ESPIA' 'MAC del router fijada' $st $(if ($pin.Count -gt 0) { 'SI (inmune a ARP spoofing hasta reiniciar)' } else { 'NO' })))
        }
    } catch {}

    $ev = @(Read-Events 800)
    foreach ($k in @('ESCUDO TOTAL', 'RESTAURAR RED', 'AUDITORIA', 'ANTI-ESPIA', 'OPTIMIZAR RAM', 'BORRADO SEGURO', 'TEMPORALES', 'DESBLOATER', 'RESTAURAR WINDOWS')) {
        $last = @($ev | Where-Object { ($_.a -eq $k) -and ($_.l -eq 'FIN') } | Select-Object -Last 1)
        if ($last.Count -gt 0) { [void]$rows.Add((New-Row 'ULTIMAS EJECUCIONES' $k 'INFO' ('{0}   {1}' -f ([string]$last[0].t).Replace('T', ' '), $last[0].m))) }
        else { [void]$rows.Add((New-Row 'ULTIMAS EJECUCIONES' $k 'INFO' 'Aun no se ha ejecutado')) }
    }
    return @($rows)
}

function Run-Report {
    Set-Theme 'blue'
    Ui-Title 'INFORME DE ESTADO Y ACTIVIDAD'
    Write-Host ''
    $rows = @(Get-StateRows)
    if ($Script:GuiMode) {
        foreach ($r in $rows) {
            Gui-Emit ('S|{0}|{1}|{2}|{3}' -f $r.Cat, ($r.Item -replace '\|', '/'), $r.State, (To-B64 $r.Detail))
        }
        return
    }
    $cat = ''
    foreach ($r in $rows) {
        if ($r.Cat -ne $cat) {
            $cat = $r.Cat
            Write-Host ''
            Write-Host ('  == ' + $cat + ' ==') -ForegroundColor White
        }
        switch ($r.State) {
            'OK'   { Tag ' OK ' 'Black' 'Green' }
            'WARN' { Tag 'WARN' 'Black' 'Yellow' }
            'FAIL' { Tag 'FAIL' 'White' 'DarkRed' }
            default { Tag 'INFO' 'Black' 'Gray' }
        }
        Write-Host ('{0,-26} {1}' -f $r.Item, $r.Detail)
    }
    Write-Host ''
    Write-Host '  == ULTIMAS ACCIONES ==' -ForegroundColor White
    foreach ($e in @(Read-Events 15)) {
        Write-Host ('  {0}  {1,-18} {2,-6} {3}' -f ([string]$e.t).Replace('T', ' '), $e.a, $e.l, (Cut-Text ([string]$e.m) 36))
    }
    Pause-Key
}

# ---------------- acciones de bloqueo (las usa la ventana de IPs) -------------
function Split-Addrs([string]$s) {
    return @(($s -split '[;,\s]+') | Where-Object { $_ })
}

function Run-BlockAdd([string]$list) {
    Set-Theme 'alert'
    Ui-Title 'BLOQUEAR IP / RANGO'
    Write-Host ''
    $addrs = @(Split-Addrs $list)
    if ($addrs.Count -eq 0) { Say-Fail 'No se indico ninguna IP.'; return }
    $okN = 0; $badN = 0
    foreach ($a in $addrs) {
        Write-Host ('  >> ' + $a)
        if (Add-Block $a) { $okN++; Say-Ok ('RESULTADO: {0} BLOQUEADA y verificada (entrada y salida)' -f $a) }
        else { $badN++; Say-Fail ('RESULTADO: {0} NO quedo bloqueada. Mira los mensajes de arriba.' -f $a) }
        Write-Host ''
    }
    if ($okN -gt 0) { Beep 400 200; Beep 300 300 }
    Say-Info ('Total: {0} bloqueadas, {1} rechazadas.' -f $okN, $badN)
}

function Run-BlockDel([string]$list) {
    Set-Theme 'alert'
    Ui-Title 'DESBLOQUEAR IP / RANGO'
    Write-Host ''
    $addrs = @(Split-Addrs $list)
    if ($addrs.Count -eq 0) { Say-Fail 'No se indico ninguna IP.'; return }
    foreach ($a in $addrs) {
        Remove-Block $a
        $tag = Ip-Tag $a
        $left = 0
        foreach ($d in @('INBOUND', 'OUTBOUND')) {
            if (Get-NetFirewallRule -Name ('NETSHIELD_IP_{0}_{1}' -f $d, $tag) -ErrorAction SilentlyContinue) { $left++ }
        }
        if ($left -eq 0) { Say-Ok ('RESULTADO: {0} DESBLOQUEADA (verificado: las reglas ya no existen)' -f $a) }
        else { Say-Fail ('RESULTADO: {0} sigue teniendo {1} regla(s) activas' -f $a, $left) }
    }
    Say-Info ('IPs / rangos bloqueados ahora mismo: {0}' -f @(Get-Blocked).Count)
}

function Run-BlockImport([string]$path) {
    Set-Theme 'alert'
    Ui-Title 'IMPORTAR LISTA DE IPs A BLOQUEAR'
    Write-Host ''
    if ((-not $path) -or (-not (Test-Path -LiteralPath $path))) { Say-Fail 'No encuentro ese archivo.'; return }
    $okN = 0; $badN = 0
    foreach ($line in @(Get-Content -LiteralPath $path)) {
        $x = ([string]$line).Trim()
        if ((-not $x) -or $x.StartsWith('#')) { continue }
        Write-Host ('  >> ' + $x)
        if (Add-Block $x) { $okN++ } else { $badN++ }
    }
    Write-Host ''
    Say-Info ('Importadas y verificadas: {0}    Rechazadas: {1}' -f $okN, $badN)
}

# ---------------- kill-switch por acciones (botones de la ventana) -----------
function Run-KillAct([string]$mode) {
    Set-Theme 'alert'
    Ui-Title 'EMERGENCY NETWORK KILL-SWITCH'
    Write-Host ''
    switch ($mode) {
        'cut' {
            $ad = Cur-Ad
            if ($ad) { Cut-Adapters @($ad); Beep 250 500 } else { Say-Warn 'No hay adaptador principal.' }
        }
        'all' {
            $all = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })
            if ($all.Count -eq 0) { Say-Info 'No hay adaptadores activos que cortar.' } else { Cut-Adapters $all; Beep 250 500 }
        }
        'back' { Reconnect-Adapters; Beep 700 150 }
    }
    Write-Host ''
    Write-Host '  ESTADO ACTUAL DE LOS ADAPTADORES (verificacion):'
    foreach ($a in @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue)) {
        Say-Info ('{0}: {1}' -f $a.Name, $a.Status)
    }
}

# --------------------------------- MENU ---------------------------------------
function Show-Menu {
    Set-Theme 'blue'
    $ad = Cur-Ad
    $nm = '-'; $st = 'SIN ADAPTADOR'; $mac = '-'; $ip = '-'
    if ($ad) {
        $nm = [string]$ad.Name; $st = [string]$ad.Status; $mac = [string]$ad.MacAddress
        $a4 = Get-NetIPAddress -InterfaceIndex $ad.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($a4) { $ip = [string]$a4.IPAddress }
    }
    $shield = 'INACTIVO'
    if (Test-Path $Script:State) { $shield = 'ACTIVO  (hay copia original para restaurar)' }
    $cut = @(Load-Cut)

    Write-Host (Ui-Line '=')
    Write-Host (Ui-Row ('N E T - S H I E L D   v {0}         (C) 1988-2026 CYBER-DEFENSE CORP.' -f $Script:Ver))
    Write-Host (Ui-Line '=')
    Write-Host (Ui-Row 'SYSTEM: IBM-PC COMPATIBLE / WIN-NT KERNEL       AUDIO: PC-SPEAKER ENABLED')
    Write-Host (Ui-Row ('ADAPTADOR: {0} [{1}]  IP: {2}  MAC: {3}' -f $nm, $st, $ip, $mac))
    $sline = 'ESCUDO   : ' + $shield
    if ($cut.Count -gt 0) { $sline += '   *** RED CORTADA ***' }
    Write-Host (Ui-Row $sline)
    Write-Host (Ui-Line '-')
    Write-Host (Ui-Row '')
    foreach ($b in $Script:Banner) { Write-Host (Ui-Mid $b) -ForegroundColor White }
    Write-Host (Ui-Row '')
    Write-Host (Ui-Line '-')
    Write-Host (Ui-Row 'SELECCIONA UNA OPERACION EN EL TERMINAL:')
    Write-Host (Ui-Row '')
    Write-Host (Ui-Row '  [1] ESCUDO TOTAL    Caches + DNS seguras + Firewall + Aislar + Anti-fuga + MAC')
    Write-Host (Ui-Row '  [2] RADAR DE RED    Procesos TCP/UDP y puertos abiertos (modo EN VIVO)')
    Write-Host (Ui-Row '  [3] BLOQUEAR IPs    Bloquear / listar / desbloquear / importar lista')
    Write-Host (Ui-Row '  [4] KILL-SWITCH     Cortar / reconectar la red al instante')
    Write-Host (Ui-Row '  [5] RESTAURAR RED   Devuelve tu red a como estaba antes del escudo')
    Write-Host (Ui-Row '  [6] AUDITORIA       Puntuacion de seguridad de tu red')
    Write-Host (Ui-Row '  [7] DISPOSITIVOS    Quien esta conectado a tu Wi-Fi / LAN')
    Write-Host (Ui-Row '  [S] ANTI-ESPIA      ARP spoofing, DNS/HTTPS falsos, sniffers, accesos remotos')
    Write-Host (Ui-Row '  [A] OPTIMIZAR RAM   Libera memoria en cache y procesos dormidos')
    Write-Host (Ui-Row '  [B] BORRADO SEGURO  Sobrescribe el espacio libre (lo borrado no se recupera)')
    Write-Host (Ui-Row '  [C] TEMPORALES      Limpia temporales y papelera')
    Write-Host (Ui-Row '  [D] DESBLOATER      Widgets/noticias, publicidad, Edge pesado, telemetria')
    Write-Host (Ui-Row '  [E] RESTAURAR WIN   Deshace la opcion D')
    Write-Host (Ui-Row '  [R] INFORME         Estado de todo + historial de acciones realizadas')
    Write-Host (Ui-Row '  [8] ADAPTADOR       [9] REGISTRO        [0] SALIR')
    Write-Host (Ui-Row '')
    Write-Host (Ui-Line '=')
    Write-Host ''
}

function Invoke-Action([string]$act) {
    $key = $act.ToLower()
    $label = $key.ToUpper()
    if ($Script:ActLabels.ContainsKey($key)) { $label = [string]$Script:ActLabels[$key] }
    $Script:Ctx = $label
    $Script:EvOk = 0; $Script:EvWarn = 0; $Script:EvFail = 0
    if ($key -ne 'report') { Write-Event 'INICIO' 'Herramienta iniciada' }
    try {
        switch ($key) {
            'shield'      { Run-Shield }
            'radar'       { Run-Radar }
            'block'       { Run-Block }
            'blockadd'    { Run-BlockAdd $Arg }
            'blockdel'    { Run-BlockDel $Arg }
            'blockimport' { Run-BlockImport $Arg }
            'kill'        { Run-Kill }
            'restore'     { Run-Restore }
            'audit'       { Run-Audit }
            'lan'         { Run-Lan }
            'spy'         { Run-Spy }
            'spyscan'     { Invoke-SpyScan }
            'spywatch'    { Run-SpyWatch }
            'spypin'      { Spy-Pin }
            'spyunpin'    { Spy-Unpin }
            'spyref'      { Spy-SaveRef }
            'killcut'     { Run-KillAct 'cut' }
            'killall'     { Run-KillAct 'all' }
            'killback'    { Run-KillAct 'back' }
            'ram'         { Run-Ram }
            'wipe'        { Run-Wipe }
            'clean'       { Run-Clean }
            'debloat'     { Run-Debloat }
            'unbloat'     { Run-Unbloat }
            'adapter'     { Run-Adapter }
            'log'         { Run-Log }
            'report'      { Run-Report }
            default       { }
        }
    } catch {
        Say-Fail ('Error inesperado: ' + $_.Exception.Message)
    }
    if ($key -ne 'report') { Write-Event 'FIN' ('{0} OK, {1} avisos, {2} fallos' -f $Script:EvOk, $Script:EvWarn, $Script:EvFail) }
}

# -------------------------------- ARRANQUE ------------------------------------
if ($Script:GuiMode) {
    Remove-Item $Script:StopFile -Force -ErrorAction SilentlyContinue
} else {
    $Host.UI.RawUI.WindowTitle = 'NET-SHIELD v' + $Script:Ver + ' [MS-DOS TACTICAL SUITE - (C) 1988]'
}
try {
    if ((Test-Path $Script:EvFile) -and ((Get-Item $Script:EvFile).Length -gt 3MB)) { Move-Item $Script:EvFile ($Script:EvFile + '.old') -Force }
} catch {}

$wid = [Security.Principal.WindowsIdentity]::GetCurrent()
$isAdmin = (New-Object Security.Principal.WindowsPrincipal($wid)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Set-Theme 'red'
    Write-Host ''
    Write-Host (Ui-Line '=')
    Write-Host (Ui-Row '*** CRITICAL SYSTEM HALT - ERROR 05 ***')
    Write-Host (Ui-Line '=')
    Write-Host (Ui-Row 'ACCESO DENEGADO: ejecuta netshield.bat (pide permisos de administrador).')
    Write-Host (Ui-Line '=')
    Beep 300 400
    Pause-Key
    exit 1
}

$first = Get-MainAdapter
if ($first) { $Script:AdName = [string]$first.Name }
Write-Log 'Sesion iniciada'

# Modo accion: lo usa el panel grafico para abrir una sola herramienta en esta ventana
if ($Run -and ($Run.ToLower() -ne 'menu')) {
    if (-not $Script:GuiMode) { try { & cmd.exe /c 'mode con: cols=90 lines=46' | Out-Null } catch {} }
    Invoke-Action $Run
    exit 0
}
try { & cmd.exe /c 'mode con: cols=90 lines=46' | Out-Null } catch {}

$MenuMap = @{
    '1' = 'shield'; '2' = 'radar'; '3' = 'block'; '4' = 'kill'; '5' = 'restore'; '6' = 'audit'; '7' = 'lan'
    '8' = 'adapter'; '9' = 'log'; 's' = 'spy'; 'a' = 'ram'; 'b' = 'wipe'; 'c' = 'clean'; 'd' = 'debloat'
    'e' = 'unbloat'; 'r' = 'report'
}
while ($true) {
    Show-Menu
    $opt = (Read-Host '  C:\NETSHIELD> INTRODUCE OPCION [0-9 / S A B C D E R]').Trim().ToLower()
    if ($opt -eq '0') { [Console]::ResetColor(); Clear-Host; Write-Log 'Sesion cerrada'; exit 0 }
    if ($MenuMap.ContainsKey($opt)) { Invoke-Action $MenuMap[$opt] }
}
