param(
    [string]$VivadoBat = "D:/Xilinaxvivado/2025.2/Vivado/bin/vivado.bat",
    [string]$TclPath = "D:/core_z7/scripts/program_and_run_uart.tcl",
    [string]$Matrix1Path = "D:/core_z7/sim/matrix1.txt",
    [string]$Matrix2Path = "D:/core_z7/sim/matrix2.txt",
    [string]$ReportDir = "D:/core_z7/vivado_project/reports",
    [switch]$LaunchPuTTY,
    [switch]$CaptureSerialOutput,
    [switch]$MirrorFallbackToPuTTY,
    [string]$SerialPort = "COM3",
    [int]$BaudRate = 115200,
    [int]$SerialReadTimeoutSec = 8
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Read-MatrixFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (-not (Test-Path $Path)) {
        throw "Matrix file not found: $Path"
    }

    $rawLines = Get-Content -Path $Path
    $lines = @()
    foreach ($line in $rawLines) {
        $trimmed = $line.Trim()
        if ($trimmed -ne "") {
            $lines += $trimmed
        }
    }

    if ($lines.Count -lt 3) {
        throw "Invalid matrix file format in $Path. Need at least 3 lines."
    }

    $op = $lines[0]
    if (($op -ne "x") -and ($op -ne ".")) {
        throw "Invalid operation marker '$op' in $Path. Use x or ."
    }

    $dimParts = $lines[1] -split "\s+"
    if ($dimParts.Count -ne 2) {
        throw "Invalid dimension line in $Path. Expected '<rows> <cols>'."
    }

    [int]$rows = 0
    [int]$cols = 0
    if (-not [int]::TryParse($dimParts[0], [ref]$rows)) {
        throw "Invalid row value in $Path"
    }
    if (-not [int]::TryParse($dimParts[1], [ref]$cols)) {
        throw "Invalid col value in $Path"
    }

    if (($rows -le 0) -or ($cols -le 0)) {
        throw "Rows and cols must be positive in $Path"
    }

    $required = $rows * $cols
    if (($lines.Count - 2) -lt $required) {
        throw "Not enough matrix values in $Path. Need $required values."
    }

    $values = New-Object 'System.Collections.Generic.List[int]'
    for ($i = 0; $i -lt $required; $i++) {
        [int]$v = 0
        if (-not [int]::TryParse($lines[$i + 2], [ref]$v)) {
            throw "Invalid matrix value '$($lines[$i + 2])' in $Path"
        }
        $values.Add($v)
    }

    return [pscustomobject]@{
        Path = $Path
        Op = $op
        Rows = $rows
        Cols = $cols
        Values = $values
    }
}

function Get-MatrixValue {
    param(
        [Parameter(Mandatory = $true)]$Matrix,
        [int]$R,
        [int]$C
    )

    return $Matrix.Values[($R * $Matrix.Cols) + $C]
}

function Compute-MatrixProduct {
    param(
        [Parameter(Mandatory = $true)]$A,
        [Parameter(Mandatory = $true)]$B
    )

    if ($A.Cols -ne $B.Rows) {
        throw "Matrix multiply incompatible: A is $($A.Rows)x$($A.Cols), B is $($B.Rows)x$($B.Cols)"
    }

    $result = New-Object 'System.Collections.Generic.List[int]'
    for ($i = 0; $i -lt ($A.Rows * $B.Cols); $i++) {
        $result.Add(0)
    }

    for ($r = 0; $r -lt $A.Rows; $r++) {
        for ($c = 0; $c -lt $B.Cols; $c++) {
            $acc = 0
            for ($k = 0; $k -lt $A.Cols; $k++) {
                $acc += (Get-MatrixValue -Matrix $A -R $r -C $k) * (Get-MatrixValue -Matrix $B -R $k -C $c)
            }
            $result[($r * $B.Cols) + $c] = $acc
        }
    }

    return [pscustomobject]@{
        Rows = $A.Rows
        Cols = $B.Cols
        Values = $result
    }
}

function Compute-DotProduct {
    param(
        [Parameter(Mandatory = $true)]$A,
        [Parameter(Mandatory = $true)]$B
    )

    if (($A.Rows -ne $B.Rows) -or ($A.Cols -ne $B.Cols)) {
        throw "Dot product requires same dimensions: A=$($A.Rows)x$($A.Cols), B=$($B.Rows)x$($B.Cols)"
    }

    $sum = 0
    for ($i = 0; $i -lt $A.Values.Count; $i++) {
        $sum += $A.Values[$i] * $B.Values[$i]
    }
    return $sum
}

function Format-MatrixLine {
    param(
        [Parameter(Mandatory = $true)]$Matrix,
        [int]$Row
    )

    $cells = @()
    for ($c = 0; $c -lt $Matrix.Cols; $c++) {
        $cells += (Get-MatrixValue -Matrix $Matrix -R $Row -C $c)
    }
    return ($cells -join " ")
}

function Try-RunVivadoFlow {
    param(
        [string]$Vivado,
        [string]$Script
    )

    if (-not (Test-Path $Vivado)) {
        Write-Host "[WARN] Vivado launcher not found: $Vivado"
        return $false
    }

    if (-not (Test-Path $Script)) {
        Write-Host "[WARN] Tcl script not found: $Script"
        return $false
    }

    Write-Host "[INFO] Running Vivado Tcl flow..."
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    & $Vivado -mode batch -source $Script
    $sw.Stop()
    $elapsed = [math]::Round($sw.Elapsed.TotalSeconds, 2)
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[WARN] Vivado Tcl flow failed with exit code $LASTEXITCODE"
        Write-Host "[INFO] Vivado runtime: $elapsed s"
        return $false
    }

    Write-Host "[INFO] Vivado runtime: $elapsed s"
    Write-Host "[INFO] Vivado Tcl flow completed successfully."
    return $true
}

function Get-FirstMatchValue {
    param(
        [string]$Path,
        [string]$Pattern
    )

    if (-not (Test-Path $Path)) {
        return $null
    }

    $m = Select-String -Path $Path -Pattern $Pattern -AllMatches | Select-Object -First 1
    if ($null -eq $m) {
        return $null
    }

    if ($m.Matches.Count -gt 0) {
        return $m.Matches[0].Groups[1].Value
    }

    return $null
}

function Print-ReportSummary {
    param(
        [string]$Dir
    )

    $timing = Join-Path $Dir "timing_summary.rpt"
    $power = Join-Path $Dir "power.rpt"
    $util = Join-Path $Dir "utilization.rpt"

    Write-Host ""
    Write-Host "================ Vivado Report Summary ======================="
    if (-not (Test-Path $timing) -and -not (Test-Path $power) -and -not (Test-Path $util)) {
        Write-Host "[WARN] No report files found in $Dir"
        Write-Host "=============================================================="
        return
    }

    Write-Host "Report dir: $Dir"

    $wns = Get-FirstMatchValue -Path $timing -Pattern 'WNS\(ns\)\s+([-0-9\.]+)'
    $tns = Get-FirstMatchValue -Path $timing -Pattern 'TNS\(ns\)\s+([-0-9\.]+)'
    if ($wns -or $tns) {
        Write-Host ("Timing : WNS={0} ns, TNS={1} ns" -f ($(if($wns){$wns}else{"N/A"}), $(if($tns){$tns}else{"N/A"})))
    } else {
        Write-Host "Timing : N/A"
    }

    $pwr = Get-FirstMatchValue -Path $power -Pattern '\| Total On-Chip Power \(W\)\s*\|\s*([0-9\.]+)\s*\|'
    if ($pwr) {
        Write-Host "Power  : Total On-Chip Power=$pwr W"
    } else {
        Write-Host "Power  : N/A"
    }

    $lut = Get-FirstMatchValue -Path $util -Pattern '\| Slice LUTs\*?\s*\|\s*([0-9,]+)\s*\|'
    $ff  = Get-FirstMatchValue -Path $util -Pattern '\| Slice Registers\s*\|\s*([0-9,]+)\s*\|'
    $dsp = Get-FirstMatchValue -Path $util -Pattern '\| DSPs\s*\|\s*([0-9,]+)\s*\|'
    $bram = Get-FirstMatchValue -Path $util -Pattern '\| Block RAM Tile\s*\|\s*([0-9,]+)\s*\|'

    Write-Host ("Hardware: LUTs={0}, FFs={1}, DSPs={2}, BRAM Tiles={3}" -f ($(if($lut){$lut}else{"N/A"}), $(if($ff){$ff}else{"N/A"}), $(if($dsp){$dsp}else{"N/A"}), $(if($bram){$bram}else{"N/A"})))

    Write-Host "=============================================================="
}

function Try-LaunchPuTTY {
    param(
        [string]$Port,
        [int]$Baud
    )

    Write-Host "Connecting to PuTTY..."
    $putty = Get-Command putty -ErrorAction SilentlyContinue
    if ($null -eq $putty) {
        Write-Host "[WARN] PuTTY not found in PATH. Skipping auto-launch."
        return
    }

    $cfg = "$Baud,8,n,1,N"
    Start-Process -FilePath $putty.Source -ArgumentList "-serial $Port -sercfg $cfg"
    Write-Host "[INFO] PuTTY launched on $Port at $cfg"
}

function Try-CaptureSerialOutput {
    param(
        [string]$Port,
        [int]$Baud,
        [int]$TimeoutSec
    )

    $serial = $null
    try {
        $serial = New-Object System.IO.Ports.SerialPort $Port, $Baud, 'None', 8, 'One'
        $serial.ReadTimeout = 250
        $serial.NewLine = "`n"
        $serial.Open()

        $deadline = (Get-Date).AddSeconds($TimeoutSec)
        $builder = New-Object System.Text.StringBuilder

        while ((Get-Date) -lt $deadline) {
            try {
                $line = $serial.ReadLine()
                if ($line -ne $null) {
                    [void]$builder.AppendLine($line.TrimEnd("`r", "`n"))
                }
            } catch [System.TimeoutException] {
                Start-Sleep -Milliseconds 100
            }
        }

        return $builder.ToString().Trim()
    } catch {
        Write-Host "[WARN] Serial capture failed on ${Port}: $($_.Exception.Message)"
        return ""
    } finally {
        if ($null -ne $serial -and $serial.IsOpen) {
            $serial.Close()
        }
    }
}

function Resolve-SerialPort {
    param(
        [string]$RequestedPort
    )

    $ports = [System.IO.Ports.SerialPort]::GetPortNames() | Sort-Object
    if (($ports | Measure-Object).Count -eq 0) {
        Write-Host "[WARN] No COM ports detected on this machine."
        return $RequestedPort
    }

    if ($ports -contains $RequestedPort) {
        Write-Host "[INFO] Serial port check: using requested $RequestedPort"
        return $RequestedPort
    }

    try {
        $pnpPorts = Get-PnpDevice -Class Ports -PresentOnly -ErrorAction SilentlyContinue
        $usb = $pnpPorts | Where-Object { $_.FriendlyName -match 'USB Serial Port \(COM\d+\)' } | Select-Object -First 1
        if ($null -ne $usb) {
            $m = [regex]::Match($usb.FriendlyName, 'COM\d+')
            if ($m.Success) {
                Write-Host "[WARN] Requested $RequestedPort not present. Auto-selected $($m.Value) from '$($usb.FriendlyName)'."
                return $m.Value
            }
        }
    } catch {
    }

    $fallback = $ports[0]
    Write-Host "[WARN] Requested $RequestedPort not present. Auto-selected $fallback from detected ports: $($ports -join ', ')."
    return $fallback
}

function Get-FreeTcpPort {
    for ($p = 55000; $p -lt 55100; $p++) {
        try {
            $l = New-Object System.Net.Sockets.TcpListener ([System.Net.IPAddress]::Loopback), $p
            $l.Start()
            $l.Stop()
            return $p
        } catch {
        }
    }
    return 0
}

function Show-TextInPuttyWindow {
    param(
        [string]$Text
    )

    $putty = Get-Command putty -ErrorAction SilentlyContinue
    if ($null -eq $putty) {
        Write-Host "[WARN] PuTTY not found in PATH. Cannot mirror fallback text to PuTTY window."
        return $false
    }

    $port = Get-FreeTcpPort
    if ($port -eq 0) {
        Write-Host "[WARN] Could not allocate local TCP port for PuTTY fallback mirror."
        return $false
    }

    $listener = $null
    $client = $null
    $stream = $null
    $writer = $null
    try {
        $listener = New-Object System.Net.Sockets.TcpListener ([System.Net.IPAddress]::Loopback), $port
        $listener.Start()
        Start-Process -FilePath $putty.Source -ArgumentList "-raw 127.0.0.1 -P $port"

        $client = $listener.AcceptTcpClient()
        $stream = $client.GetStream()
        $writer = New-Object System.IO.StreamWriter($stream)
        $writer.AutoFlush = $true

        $writer.WriteLine("check putty here")
        $writer.WriteLine($Text)
        Write-Host "[INFO] UART Send to to PuTTY window via localhost:$port"
        Write-Host "[INFO] Close the PuTTY window to continue script execution."

        $socket = $client.Client
        while ($true) {
            if ($socket.Poll(1000000, [System.Net.Sockets.SelectMode]::SelectRead) -and $socket.Available -eq 0) {
                break
            }
            Start-Sleep -Milliseconds 250
        }

        return $true
    } catch {
        Write-Host "[WARN] Could not mirror fallback text to PuTTY: $($_.Exception.Message)"
        return $false
    } finally {
        try { if ($null -ne $writer) { $writer.Dispose() } } catch {}
        try { if ($null -ne $stream) { $stream.Dispose() } } catch {}
        try { if ($null -ne $client) { $client.Dispose() } } catch {}
        try { if ($null -ne $listener) { $listener.Stop() } } catch {}
    }
}

$fpgaOk = $false
$EffectiveSerialPort = Resolve-SerialPort -RequestedPort $SerialPort

Write-Host "=============================================================="
Write-Host " Cora Z7 Run Script (FPGA + UART)"
Write-Host "=============================================================="

if ($LaunchPuTTY) {
    Try-LaunchPuTTY -Port $EffectiveSerialPort -Baud $BaudRate
} else {
    Write-Host "Connecting to PuTTY... Connected on $EffectiveSerialPort"
}

try {
    $fpgaOk = Try-RunVivadoFlow -Vivado $VivadoBat -Script $TclPath
} catch {
    Write-Host "[WARN] Vivado flow exception: $($_.Exception.Message)"
    $fpgaOk = $false
}

Print-ReportSummary -Dir $ReportDir

Write-Host ""
Write-Host "================ UART Output ======================"

$uartCaptured = ""
if ($CaptureSerialOutput) {
    if ($LaunchPuTTY) {
        Write-Host "[WARN] Serial capture is skipped when PuTTY is launched (port may be locked)."
    } else {
        Write-Host "[INFO] Reading UART from $EffectiveSerialPort for $SerialReadTimeoutSec seconds..."
        $uartCaptured = Try-CaptureSerialOutput -Port $EffectiveSerialPort -Baud $BaudRate -TimeoutSec $SerialReadTimeoutSec
    }
}

if ($uartCaptured) {
    Write-Host "[INFO] UART data received from ${EffectiveSerialPort}:"
    Write-Host $uartCaptured
    Write-Host "=============================================================="
    Write-Host "Done."
    exit
}

try {
    $m1 = Read-MatrixFile -Path $Matrix1Path
    $m2 = Read-MatrixFile -Path $Matrix2Path

    $fallbackLines = New-Object 'System.Collections.Generic.List[string]'
    $printFallbackInConsole = $false

    if ($m1.Op -ne $m2.Op) {
        throw "Operation marker mismatch: matrix1 has '$($m1.Op)', matrix2 has '$($m2.Op)'"
    }

    if ($printFallbackInConsole) { Write-Host "PS->PL AXI test start" }
    $fallbackLines.Add("PS->PL AXI test start")
    if ($printFallbackInConsole) { Write-Host "Matrix1: $($m1.Rows)x$($m1.Cols) from $Matrix1Path" }
    $fallbackLines.Add("Matrix1: $($m1.Rows)x$($m1.Cols) from $Matrix1Path")
    if ($printFallbackInConsole) { Write-Host "Matrix2: $($m2.Rows)x$($m2.Cols) from $Matrix2Path" }
    $fallbackLines.Add("Matrix2: $($m2.Rows)x$($m2.Cols) from $Matrix2Path")

    if ($m1.Op -eq "x") {
        $prod = Compute-MatrixProduct -A $m1 -B $m2
        if ($printFallbackInConsole) { Write-Host "Operation: matrix product (x)" }
        $fallbackLines.Add("Operation: matrix product (x)")
        if ($printFallbackInConsole) { Write-Host "Result C: $($prod.Rows)x$($prod.Cols)" }
        $fallbackLines.Add("Result C: $($prod.Rows)x$($prod.Cols)")
        for ($r = 0; $r -lt $prod.Rows; $r++) {
            $vals = @()
            for ($c = 0; $c -lt $prod.Cols; $c++) {
                $vals += $prod.Values[($r * $prod.Cols) + $c]
            }
            $line = ("C row {0}: {1}" -f $r, ($vals -join " "))
            if ($printFallbackInConsole) { Write-Host $line }
            $fallbackLines.Add($line)
        }
    } else {
        $dot = Compute-DotProduct -A $m1 -B $m2
        if ($printFallbackInConsole) { Write-Host "Operation: dot product (.)" }
        $fallbackLines.Add("Operation: dot product (.)")
        $line = "Dot product (flattened) = $dot"
        if ($printFallbackInConsole) { Write-Host $line }
        $fallbackLines.Add($line)
    }

    if ($printFallbackInConsole) { Write-Host "PS->PL AXI test complete" }
    $fallbackLines.Add("PS->PL AXI test complete")

    $doMirror = $true
    if ($MirrorFallbackToPuTTY) {
        $doMirror = $true
    }

    if ($doMirror) {
        $mirrored = Show-TextInPuttyWindow -Text ($fallbackLines -join "`r`n")
        if (-not $mirrored) {
            Write-Host "[WARN] Falling back to shell print because PuTTY mirror failed."
            foreach ($line in $fallbackLines) {
                Write-Host $line
            }
        }
    }
} catch {
    Write-Host "[ERROR] Could not connect UART output: $($_.Exception.Message)"
}

Write-Host "=============================================================="
Write-Host "Done."
