param(
    [string]$ProjectDir = "$env:USERPROFILE\.qoder-cn\projects\E--GodotProject-WebGameGD-XunHuanGD",
    [int]$InitialEvents = 18
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8
$Host.UI.RawUI.WindowTitle = "Qoder CN 实时对话与状态监控 (XunHuanGD)"

function Truncate-Text([string]$Text, [int]$MaxLen = 400) {
    if (-not $Text) { return "" }
    $clean = ($Text -replace "`r`n", "`n").Trim()
    if ($clean.Length -gt $MaxLen) {
        return $clean.Substring(0, $MaxLen) + " ...[truncated]"
    }
    return $clean
}

function Format-LocalTime([string]$Iso) {
    try {
        return ([DateTimeOffset]::Parse($Iso)).ToLocalTime().ToString("HH:mm:ss")
    } catch {
        return (Get-Date -Format "HH:mm:ss")
    }
}

function Show-Entry($obj) {
    if (-not $obj -or -not $obj.type) { return $false }
    if ($obj.type -eq "active-leaf" -or $obj.type -eq "summary" -or $obj.type -eq "system") {
        return $false
    }

    $t = Format-LocalTime $obj.timestamp
    $msg = $obj.message
    if (-not $msg) { return $false }

    $shown = $false
    $content = $msg.content

    if ($obj.type -eq "user") {
        if ($content -is [string]) {
            Write-Host ""
            Write-Host "[$t] >>> [Antigravity / User -> Qoder CN]" -ForegroundColor Cyan
            Write-Host (Truncate-Text $content 800) -ForegroundColor White
            $shown = $true
        } elseif ($content -is [System.Array]) {
            foreach ($item in $content) {
                if ($item.type -eq "text" -and $item.text) {
                    Write-Host ""
                    Write-Host "[$t] >>> [Antigravity / User -> Qoder CN]" -ForegroundColor Cyan
                    Write-Host (Truncate-Text $item.text 800) -ForegroundColor White
                    $shown = $true
                } elseif ($item.type -eq "tool_result") {
                    $c = if ($item.content -is [string]) { $item.content } else { ($item.content | ConvertTo-Json -Compress -Depth 3) }
                    $isErr = ($item.is_error -eq $true)
                    $color = if ($isErr) { "Red" } else { "DarkGray" }
                    Write-Host "[$t]   [工具结果 $($item.tool_use_id)] $(Truncate-Text $c 220)" -ForegroundColor $color
                    $shown = $true
                }
            }
        }
    } elseif ($obj.type -eq "assistant") {
        if ($content -is [System.Array]) {
            foreach ($item in $content) {
                if ($item.type -eq "text" -and $item.text) {
                    Write-Host ""
                    Write-Host "[$t] <<< [Qoder CN 回复]" -ForegroundColor Green
                    Write-Host (Truncate-Text $item.text 900) -ForegroundColor White
                    $shown = $true
                } elseif ($item.type -eq "thinking" -and $item.thinking) {
                    Write-Host "[$t]   [思考] $(Truncate-Text $item.thinking 160)" -ForegroundColor DarkCyan
                    $shown = $true
                } elseif ($item.type -eq "tool_use") {
                    $name = $item.name
                    $argSummary = ""
                    if ($item.input) {
                        if ($item.input.file_path) { $argSummary = $item.input.file_path }
                        elseif ($item.input.path) { $argSummary = $item.input.path }
                        elseif ($item.input.command) { $argSummary = Truncate-Text $item.input.command 160 }
                        elseif ($item.input.pattern) { $argSummary = "pattern=$($item.input.pattern)" }
                        else { $argSummary = Truncate-Text ($item.input | ConvertTo-Json -Compress -Depth 3) 140 }
                    }
                    Write-Host "[$t]   [调用工具] $name -> $argSummary" -ForegroundColor Yellow
                    $shown = $true
                }
            }
        }
    }
    return $shown
}

function Get-LatestSessionFile {
    Get-ChildItem -Path $ProjectDir -File -Filter "*.jsonl" -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
}

Clear-Host
Write-Host "=================================================================" -ForegroundColor Magenta
Write-Host " Qoder CN 实时对话与工作状态监控" -ForegroundColor Magenta
Write-Host " 监听目录: $ProjectDir" -ForegroundColor DarkGray
Write-Host " 按 Ctrl+C 退出" -ForegroundColor DarkGray
Write-Host "=================================================================" -ForegroundColor Magenta

$currentFile = $null
$lineOffset = 0
$lastCheck = Get-Date

while ($true) {
    $now = Get-Date
    if (-not $currentFile -or ($now - $lastCheck).TotalSeconds -ge 3) {
        $lastCheck = $now
        $latest = Get-LatestSessionFile
        if ($latest -and ($null -eq $currentFile -or $latest.FullName -ne $currentFile)) {
            $currentFile = $latest.FullName
            $lineOffset = 0
            Write-Host ""
            Write-Host "[切换监听会话] $($latest.Name) (更新于 $($latest.LastWriteTime.ToString('HH:mm:ss')))" -ForegroundColor Magenta
            Write-Host "-----------------------------------------------------------------" -ForegroundColor DarkGray

            try {
                $allLines = [System.IO.File]::ReadAllLines($currentFile, [System.Text.Encoding]::UTF8)
                $lineOffset = $allLines.Length
                $startIdx = [Math]::Max(0, $allLines.Length - 80)
                $parsed = @()
                for ($i = $startIdx; $i -lt $allLines.Length; $i++) {
                    try {
                        $o = $allLines[$i] | ConvertFrom-Json
                        if ($o.type -eq "user" -or $o.type -eq "assistant") { $parsed += $o }
                    } catch {}
                }
                if ($parsed.Count -gt $InitialEvents) {
                    $parsed = $parsed[($parsed.Count - $InitialEvents)..($parsed.Count - 1)]
                }
                foreach ($o in $parsed) {
                    [void](Show-Entry $o)
                }
                Write-Host "-----------------------------------------------------------------" -ForegroundColor DarkGray
                Write-Host "[实时监听中... 等待新消息]" -ForegroundColor DarkGreen
            } catch {
                Write-Host "[读取异常] $_" -ForegroundColor Red
            }
        }
    }

    if ($currentFile -and (Test-Path $currentFile)) {
        try {
            $fs = [System.IO.File]::Open($currentFile, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
            $sr = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8)
            $idx = 0
            while (-not $sr.EndOfStream) {
                $line = $sr.ReadLine()
                if ($idx -ge $lineOffset -and $line.Trim().Length -gt 0) {
                    try {
                        $o = $line | ConvertFrom-Json
                        [void](Show-Entry $o)
                    } catch {}
                }
                $idx++
            }
            $lineOffset = $idx
            $sr.Close()
            $fs.Close()
        } catch {}
    }

    Start-Sleep -Milliseconds 500
}
