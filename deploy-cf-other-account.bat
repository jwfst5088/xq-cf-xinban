@echo off
setlocal EnableExtensions EnableDelayedExpansion
title 一键部署 xq-cf-xinban (cf-chess) 到 Cloudflare 其他账号
cd /d "%~dp0"
echo(
echo ================================================================
echo   一键把 GitHub 仓库 xq-cf-xinban 部署到 Cloudflare 另一个账号
echo   任意目录双击即可 · 自动下载代码 · 自动建库建表 · 自动部署
echo ================================================================
echo(
rem ---------- 便携版 Node.js: 复用已有的, 或自动下载到本目录 ----------
set "NODEDIR="
for /d %%n in ("%~dp0node-v*-win-x64") do if exist "%%~n\node.exe" set "NODEDIR=%%~n"
where node >nul 2>nul
if errorlevel 1 if not defined NODEDIR (
  echo [准备] 未检测到 Node.js, 正在自动下载便携版 node-v26.14.0 到本目录 ^(首次仅一次^)...
  set "NODEZIP=%~dp0node-v26.14.0-win-x64.zip"
  curl -L --fail --retry 3 --retry-delay 2 --connect-timeout 20 --max-time 900 -o "!NODEZIP!" "https://nodejs.org/dist/v26.14.0/node-v26.14.0-win-x64.zip"
  if errorlevel 1 (
    echo        官方源失败, 改用国内镜像...
    curl -L --fail --retry 3 --retry-delay 2 --connect-timeout 20 --max-time 900 -o "!NODEZIP!" "https://npmmirror.com/mirrors/node/v26.14.0/node-v26.14.0-win-x64.zip"
  )
  set "NODEZIPSIZE=0"
  for %%F in ("!NODEZIP!") do set "NODEZIPSIZE=%%~zF"
  if !NODEZIPSIZE! LSS 20000000 (
    echo [错误] Node.js 下载失败 ^(!NODEZIPSIZE! 字节^)。请检查网络, 或手动把 node-v26.14.0-win-x64.zip 放到本 bat 旁边。
    pause
    exit /b 1
  )
  set "TAREXE=%WINDIR%\System32\tar.exe"
  if not exist "!TAREXE!" set "TAREXE=tar"
  "!TAREXE!" -xf "!NODEZIP!" -C "%~dp0."
  if errorlevel 1 (
    echo [错误] Node.js 解压失败。
    pause
    exit /b 1
  )
  del "!NODEZIP!" >nul 2>nul
  for /d %%n in ("%~dp0node-v*-win-x64") do if exist "%%~n\node.exe" set "NODEDIR=%%~n"
)
if defined NODEDIR set "PATH=!NODEDIR!;%PATH%"
where node >nul 2>nul
if errorlevel 1 (
  echo [错误] Node.js 仍不可用, 请到 https://nodejs.org 安装后重试。
  pause
  exit /b 1
)
for /f "tokens=*" %%v in ('node -v') do set "NODEVER=%%v"
echo [准备] Node.js !NODEVER! 已就绪
if not defined CF_TOKEN set /p "CF_TOKEN=[输入] 目标 Cloudflare 账号的 API 令牌 (cfut_ 开头, 直接粘贴后回车): "
if "!CF_TOKEN!"=="" (
  echo [错误] 令牌不能为空。
  pause
  exit /b 1
)
set "WORK=%~dp0_deploy_work"
if not exist "%WORK%" mkdir "%WORK%"
cd /d "%WORK%"
echo(
echo ===== 第1步/共4步: 准备仓库代码 =====
for /f "usebackq delims=" %%p in (`powershell -NoProfile -Command "$r='';Get-ChildItem -LiteralPath '%~dp0' -Recurse -Filter 'wrangler.jsonc' -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch 'node_modules' } | Select-Object -First 1 | ForEach-Object { $r=Split-Path $_.FullName -Parent };if(-not $r){Get-ChildItem -LiteralPath '%WORK%' -Recurse -Filter 'wrangler.jsonc' -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch 'node_modules' } | Select-Object -First 1 | ForEach-Object { $r=Split-Path $_.FullName -Parent }};if($r){Write-Output $r}"`) do set "REPODIR=%%p"
if defined REPODIR goto :SKIP_DOWNLOAD
echo 首次运行, 从 GitHub 下载仓库...
rem 仅在没有本地源码、确实要从 GitHub 下载时才需要 GitHub 令牌
if not defined GH_TOKEN set /p "GH_TOKEN=[输入] GitHub 访问令牌 (用于下载私有仓库, 如 ghp_xxx 或 github_pat_xxx, 直接粘贴后回车): "
if "!GH_TOKEN!"=="" (
  echo [错误] GitHub 令牌不能为空。
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; $gh=$env:GH_TOKEN; $ok=$false; try { Invoke-WebRequest -Uri ('https://api.github.com/repos/jwfst5088/xq-cloudflare-pikafish/zipball/main?cb=' + [DateTime]::Now.Ticks) -Headers @{Authorization=('Bearer '+$gh);'User-Agent'='deploy-bat';Accept='application/vnd.github+json'} -OutFile 'repo.zip' -UseBasicParsing; $ok=$true } catch { Write-Host ('下载失败: '+$_.Exception.Message) }; if(-not $ok){ exit 1 }"
if errorlevel 1 (
  echo [错误] 仓库下载失败: GitHub 令牌无效或已过期, 或网络不通。
  pause
  exit /b 1
)
echo 下载完成
powershell -NoProfile -ExecutionPolicy Bypass -Command "Expand-Archive -Path 'repo.zip' -DestinationPath 'extract' -Force"
del /q "repo.zip" >nul 2>nul
:SKIP_DOWNLOAD
echo 仓库代码就绪 ^(已存在则跳过下载^)
echo ===== 第2步/共4步: 校验 Cloudflare 令牌并建库建表 =====
echo ===== 第3步/共4步: 部署 (含建库/建表/自动指向, 首次约3-5分钟) =====
rem --- 内嵌部署脚本在内存中直接执行, 不生成任何 ps1 文件 ---
set "BATFILE=%~f0"
rem --- 定位仓库目录(优先用已找到的, 否则从新解压的 extract 找) ---
if not defined REPODIR for /f "usebackq delims=" %%p in (`powershell -NoProfile -Command "$r='';Get-ChildItem -LiteralPath '%~dp0' -Recurse -Filter 'wrangler.jsonc' -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch 'node_modules' } | Select-Object -First 1 | ForEach-Object { $r=Split-Path $_.FullName -Parent };if(-not $r){Get-ChildItem -LiteralPath '%WORK%' -Recurse -Filter 'wrangler.jsonc' -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch 'node_modules' } | Select-Object -First 1 | ForEach-Object { $r=Split-Path $_.FullName -Parent }};if($r){Write-Output $r}"`) do set "REPODIR=%%p"
if not defined REPODIR (
  echo [错误] 未找到解压出的仓库目录。
  pause
  exit /b 1
)
rem --- 执行部署脚本(内存执行, 无临时文件) ---
powershell -NoProfile -ExecutionPolicy Bypass -EncodedCommand JABiAD0AWwBJAE8ALgBGAGkAbABlAF0AOgA6AFIAZQBhAGQAQQBsAGwAVABlAHgAdAAoACQAZQBuAHYAOgBCAEEAVABGAEkATABFACwAWwBUAGUAeAB0AC4ARQBuAGMAbwBkAGkAbgBnAF0AOgA6AEcAZQB0AEUAbgBjAG8AZABpAG4AZwAoADkAMwA2ACkAKQAKACQAbQA9ACcAOgA6AEgARQBMAFAARQBSAF8AUABTADEAXwBCAEUARwBJAE4AJwAKACQAaQA9ACQAYgAuAEkAbgBkAGUAeABPAGYAKAAkAG0AKQAKAGkAZgAoACQAaQAgAC0AbAB0ACAAMAApAHsAZQB4AGkAdAAgADEAfQAKACQAcAA9ACQAYgAuAFMAdQBiAHMAdAByAGkAbgBnACgAJABpACsAJABtAC4ATABlAG4AZwB0AGgAKQAuAFQAcgBpAG0AUwB0AGEAcgB0ACgAWwBjAGgAYQByAF0AMQAzACwAWwBjAGgAYQByAF0AMQAwACkACgAkAHMAYgA9AFsAUwBjAHIAaQBwAHQAQgBsAG8AYwBrAF0AOgA6AEMAcgBlAGEAdABlACgAJABwACkACgAmACAAJABzAGIAIAAtAFQAbwBrAGUAbgAgACQAZQBuAHYAOgBDAEYAXwBUAE8ASwBFAE4AIAAtAFIAZQBwAG8ARABpAHIAIAAkAGUAbgB2ADoAUgBFAFAATwBEAEkAUgA=
if errorlevel 1 (
  echo [提示] 上一步未成功。常见原因: 令牌权限不足或网络波动。修正后直接重跑本文件即可。
  pause
  exit /b 1
)
echo ===== 第4步/共4步: 完成 =====
cd /d "%~dp0"
echo [提示] 仓库代码已缓存在 %WORK% 目录, 下次运行将跳过下载; 删除该目录可强制重新下载最新版。
echo(
echo ================================================================
echo   全部完成! 到 Cloudflare 控制台 Workers 页面查看新部署。
echo   若要绑定自己的域名: 控制台 → Workers → 该Worker → 设置 → 域名与路由
echo ================================================================
pause
goto :EOF
::HELPER_PS1_BEGIN
param(
  [string]$Token = '',
  [string]$TokenFile = '',
  [string]$RepoDir = ''
)
$Repo = $RepoDir
if (-not $Repo) { $Repo = $PSScriptRoot }
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
function Read-Lines($p) { $out = @(Get-Content -Path $p -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ }); return ,$out }

Write-Host "----- A. 校验目标账号令牌 -----"
$token = $Token
if (-not $token -and $TokenFile) {
  $lines = Read-Lines $TokenFile
  if ($lines.Count -ge 1 -and $lines[0]) { $token = $lines[0] }
}
$token = $token.Trim()
if (-not $token) { Write-Host "[错误] 未获取到 API 令牌, 请在黑窗口输入或以 CF_TOKEN 环境变量提供"; exit 1 }
if ($token.Length -lt 20) { Write-Host "[错误] 令牌内容异常(长度$($token.Length)): 请确认粘贴的是完整 API 令牌后重跑"; exit 1 }
$H = @{ Authorization = "Bearer $token"; "Content-Type" = "application/json"; "User-Agent" = "deploy-bat" }
try { $v = Invoke-RestMethod -Uri "https://api.cloudflare.com/client/v4/user/tokens/verify" -Headers $H -Method Get } catch { $rb = ""; try { $rb = (New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())).ReadToEnd() } catch {}; Write-Host "[错误] 令牌校验失败: $($_.Exception.Message)"; if ($rb) { Write-Host ("[详情] " + $rb.Substring(0, [Math]::Min(300, $rb.Length))) }; exit 1 }
if (-not $v.success) { Write-Host "[错误] 令牌无效: $($v.errors | ConvertTo-Json -Compress)"; exit 1 }
Write-Host "令牌有效. 正在通过令牌自动识别账号..."
$accts = Invoke-RestMethod -Uri "https://api.cloudflare.com/client/v4/accounts" -Headers $H -Method Get
if (-not $accts.success -or @($accts.result).Count -eq 0) { Write-Host "[错误] 无法识别账号ID, 请使用单一账号的 API 令牌"; exit 1 }
if (@($accts.result).Count -gt 1) { Write-Host "[错误] 该令牌可访问多个账号, 请使用只授权单个账号的 API 令牌:"; $accts.result | ForEach-Object { Write-Host ("    " + $_.name + " = " + $_.id) }; exit 1 }
$acc = $accts.result[0].id
Write-Host "自动识别账号: $($accts.result[0].name) = $acc"

Write-Host "----- B. 准备目标账号的 D1 数据库 -----"
$dbName = "cf-chess-db"
$dbs = Invoke-RestMethod -Uri "https://api.cloudflare.com/client/v4/accounts/$acc/d1/database" -Headers $H -Method Get
$db = $dbs.result | Where-Object { $_.name -eq $dbName } | Select-Object -First 1
if (-not $db) {
  Write-Host "目标账号还没有 $dbName, 正在创建..."
  $body = @{ name = $dbName } | ConvertTo-Json
  $c = Invoke-RestMethod -Uri "https://api.cloudflare.com/client/v4/accounts/$acc/d1/database" -Headers $H -Method Post -Body $body
  if (-not $c.success) { Write-Host "[错误] 创建D1失败: $($c.errors | ConvertTo-Json -Compress)"; exit 1 }
  $db = $c.result
}
$newId = $db.uuid
Write-Host "D1 就绪: $($db.name) = $newId"

Write-Host "----- B2. 初始化表结构(幂等, 重复运行安全) -----"
$schemaJson = @'

["CREATE TABLE IF NOT EXISTS ai_weights (id INTEGER PRIMARY KEY, weights TEXT, stats TEXT, updated_at INTEGER)", "CREATE TABLE IF NOT EXISTS announcements (id INTEGER PRIMARY KEY AUTOINCREMENT, text TEXT, url TEXT, active INTEGER DEFAULT 1, created_at INTEGER)", "CREATE TABLE IF NOT EXISTS candidates (ip TEXT PRIMARY KEY, score REAL DEFAULT 0, rate REAL DEFAULT 0, samples INTEGER DEFAULT 0, last_ts INTEGER DEFAULT 0)", "CREATE TABLE IF NOT EXISTS endgame_puzzles (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, difficulty INTEGER DEFAULT 1, side TEXT DEFAULT 'red', pieces TEXT NOT NULL, goal TEXT DEFAULT '', enabled INTEGER DEFAULT 1, created_at INTEGER, solution TEXT DEFAULT '[]')", "CREATE TABLE IF NOT EXISTS endgame_records (id INTEGER PRIMARY KEY AUTOINCREMENT, puzzle_id INTEGER, uid TEXT, moves INTEGER, win INTEGER, created_at INTEGER)", "CREATE TABLE IF NOT EXISTS entry_fail (ts INTEGER, entry TEXT, kind TEXT, rip TEXT)", "CREATE TABLE IF NOT EXISTS game_history (id INTEGER PRIMARY KEY AUTOINCREMENT, device_id TEXT NOT NULL, ts INTEGER NOT NULL, gm TEXT, my_color TEXT, winner TEXT, moves TEXT NOT NULL, move_count INTEGER)", "CREATE TABLE IF NOT EXISTS game_quota (id TEXT, day TEXT, kind TEXT, count INTEGER, PRIMARY KEY (id, day, kind))", "CREATE TABLE IF NOT EXISTS games (id INTEGER PRIMARY KEY AUTOINCREMENT, room_id TEXT, red_device TEXT, black_device TEXT, red_name TEXT, black_name TEXT, result TEXT, reason TEXT, moves INTEGER, red_elo_before INTEGER, black_elo_before INTEGER, red_elo_after INTEGER, black_elo_after INTEGER, end_ts INTEGER)", "CREATE TABLE IF NOT EXISTS ig_deny (ip TEXT PRIMARY KEY, ts TEXT, src TEXT)", "CREATE TABLE IF NOT EXISTS ig_log (ts TEXT, level TEXT, host TEXT, ip TEXT, code TEXT, detail TEXT)", "CREATE TABLE IF NOT EXISTS ig_state (k TEXT PRIMARY KEY, strikes INTEGER, updated TEXT)", "CREATE TABLE IF NOT EXISTS pay_hb (id INTEGER PRIMARY KEY, ts INTEGER)", "CREATE TABLE IF NOT EXISTS pay_orders (id TEXT PRIMARY KEY, tier TEXT, days INTEGER, amount_cents INTEGER, status TEXT DEFAULT 'pending', code TEXT, created_at INTEGER, paid_at INTEGER)", "CREATE TABLE IF NOT EXISTS players (device_id TEXT PRIMARY KEY, name TEXT, elo INTEGER DEFAULT 1200, games INTEGER DEFAULT 0, wins INTEGER DEFAULT 0, losses INTEGER DEFAULT 0, draws INTEGER DEFAULT 0, created_at INTEGER, last_seen INTEGER)", "CREATE TABLE IF NOT EXISTS race_report (\n  id INTEGER PRIMARY KEY AUTOINCREMENT,\n  ts INTEGER NOT NULL,\n  asn INTEGER DEFAULT 0,\n  city TEXT DEFAULT '',\n  entry TEXT DEFAULT '',\n  t_self INTEGER DEFAULT 0,\n  t_alt INTEGER DEFAULT 0,\n  t_p1 INTEGER DEFAULT 0,\n  t_p2 INTEGER DEFAULT 0,\n  t_p3 INTEGER DEFAULT 0\n, t_p4 INTEGER DEFAULT 0, t_p5 INTEGER DEFAULT 0, t_p6 INTEGER DEFAULT 0, t_p7 INTEGER DEFAULT 0, t_p8 INTEGER DEFAULT 0, t_p9 INTEGER DEFAULT 0)", "CREATE TABLE IF NOT EXISTS rej_log (room_id TEXT, ts INTEGER, reason TEXT, your_color TEXT, current_turn TEXT, hist_len INTEGER, client_ver TEXT, players_color TEXT, att_color TEXT)", "CREATE TABLE IF NOT EXISTS room_state (room_id TEXT PRIMARY KEY, state TEXT, updated_at INTEGER)", "CREATE TABLE IF NOT EXISTS rooms_registry (id TEXT PRIMARY KEY, red TEXT, black TEXT, status TEXT, watchers INTEGER DEFAULT 0, updated_at INTEGER)", "CREATE TABLE IF NOT EXISTS sys_cfg (k TEXT PRIMARY KEY, v TEXT)", "CREATE TABLE IF NOT EXISTS user_auth (username TEXT PRIMARY KEY, pass_hash TEXT NOT NULL, pass_salt TEXT NOT NULL, created_at INTEGER)", "CREATE TABLE IF NOT EXISTS vip_codes (code TEXT PRIMARY KEY, tier TEXT, days INTEGER, used_by TEXT, used_at INTEGER, created_at INTEGER)", "CREATE TABLE IF NOT EXISTS vip_members (id TEXT PRIMARY KEY, tier TEXT, expires_at INTEGER, created_at INTEGER, source TEXT)", "CREATE TABLE IF NOT EXISTS vip_usage (id TEXT, day TEXT, count INTEGER, PRIMARY KEY (id, day))", "CREATE INDEX IF NOT EXISTS idx_gh_dev ON game_history(device_id, ts DESC)", "CREATE UNIQUE INDEX IF NOT EXISTS pay_orders_pending_amt ON pay_orders(amount_cents) WHERE status = 'pending'", "CREATE TABLE IF NOT EXISTS diag_log (id INTEGER PRIMARY KEY AUTOINCREMENT, ts INTEGER, room_id TEXT, ev TEXT, a TEXT, b TEXT, c TEXT)"]

'@
$stmts = @($schemaJson | ConvertFrom-Json)
if ($stmts.Count -eq 1 -and $stmts[0] -is [System.Array]) { $stmts = @($stmts[0]) }
$stmts = @($stmts | ForEach-Object { $_ })
$done = 0
foreach ($s in $stmts) {
  $ok = $false
  for ($i = 0; $i -lt 3 -and -not $ok; $i++) {
    try {
      $r = Invoke-RestMethod -Uri "https://api.cloudflare.com/client/v4/accounts/$acc/d1/database/$newId/query" -Headers $H -Method Post -Body (@{ sql = $s } | ConvertTo-Json -Compress)
      if ($r.success) { $ok = $true } else { Start-Sleep -Seconds 2 }
    } catch { Start-Sleep -Seconds 2 }
  }
  if (-not $ok) { Write-Host ("[错误] 建表失败: " + $s.Substring(0, [Math]::Min(60, $s.Length)) + "..."); exit 1 }
  $done++
}
Write-Host "表结构就绪: $done/$($stmts.Count) 条"

Write-Host "----- C. 生成部署专用配置(不动本地 wrangler.jsonc) -----"
# xinban 用声明式 exports 声明 DO（禁用 migrations，否则 reconciliation 报 provisioned_class_missing_from_config）；
# 部署配置声明 ChessRoom+MatchQueue 两个 DO，均为 sqlite 存储，与已建命名空间对齐。
# 生成临时 wrangler.deploy.jsonc，部署后删除，源文件零改动。
$newId = $newId.Trim()
$deployCfg = @'
{
  "$schema": "node_modules/wrangler/config-schema.json",
  "name": "cf-chess",
  "main": "modules/cf-chess.js",
  "compatibility_date": "2024-01-01",
  "exports": {
    "ChessRoom": { "type": "durable-object", "storage": "sqlite" },
    "MatchQueue": { "type": "durable-object", "storage": "sqlite" }
  },
  "assets": {
    "directory": "dist",
    "binding": "ASSETS"
  },
  "durable_objects": {
    "bindings": [
      { "name": "CHESS_ROOM", "class_name": "ChessRoom" },
      { "name": "MATCH_QUEUE", "class_name": "MatchQueue" }
    ]
  },
  "d1_databases": [
    { "binding": "CHESS_DB", "database_name": "cf-chess-db", "database_id": "__DBID__" }
  ],
  "vars": {
    "AI_SERVER_URL": "https://xq.xqz.kdns.fr"
  }
}
'@
$deployCfg = $deployCfg -replace '__DBID__', $newId
$cfgPath = Join-Path $Repo 'wrangler.deploy.jsonc'
[IO.File]::WriteAllText($cfgPath, $deployCfg, (New-Object System.Text.UTF8Encoding $false))
Write-Host "已生成临时部署配置 wrangler.deploy.jsonc (database_id=$newId)"

Write-Host "----- D. 部署 (wrangler deploy, 首次可能要1-3分钟) -----"
$env:CLOUDFLARE_API_TOKEN = $token
$env:CLOUDFLARE_ACCOUNT_ID = $acc
# wrangler 装到用户目录, 不污染源仓库(源目录保持干净, 不再膨胀到220M)
$toolDir = Join-Path $env:LOCALAPPDATA "xq-cf-xinban-wrangler"
if (-not (Test-Path $toolDir)) { New-Item -ItemType Directory -Path $toolDir -Force | Out-Null }
Push-Location $toolDir
$npxCache = Join-Path $env:LOCALAPPDATA "npm-cache\_npx"
if (Test-Path $npxCache) { Get-ChildItem $npxCache -Directory | Where-Object { -not (Test-Path (Join-Path $_.FullName "package.json")) } | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue }
$wranglerBin = Join-Path $toolDir "node_modules\.bin\wrangler.cmd"
if (-not (Test-Path $wranglerBin)) {
  Write-Host "  首次运行: 正在安装 wrangler 到用户目录..."
  $inst = cmd /c "npm install --no-audit --no-fund --registry=https://registry.npmmirror.com wrangler@4.149.0 2>&1"
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path $wranglerBin)) {
    Write-Host "  镜像源安装失败, 改用官方源重试..."
    $inst = cmd /c "npm install --no-audit --no-fund --registry=https://registry.npmjs.org wrangler@4.149.0 2>&1"
  }
  if (-not (Test-Path $wranglerBin)) { Write-Host "[错误] wrangler 安装失败:"; $inst | ForEach-Object { Write-Host "  $_" }; exit 1 }
}
Pop-Location
Push-Location $Repo
$out = cmd /c ("`"" + $wranglerBin + "`" deploy --config `"" + $cfgPath + "`" 2>&1")
Pop-Location
# 删除临时配置, 源文件零改动
Remove-Item $cfgPath -Force -ErrorAction SilentlyContinue
$out | ForEach-Object { Write-Host "  $_" }
if (-not ($out -match "Current Version ID")) { Write-Host "[错误] 部署似乎失败, 请把上面输出截图求助"; exit 1 }
$url = $out | Where-Object { $_ -match "https://[^\s]+workers\.dev" } | Select-Object -First 1
Write-Host "----- E. 部署成功 -----"
if ($url) { Write-Host "访问地址: $url" }
Write-Host "控制台: https://dash.cloudflare.com/$acc/workers"
Write-Host "[提示] 若要自指域名, 请把变量 AI_SERVER_URL 改成新站域名(控制台 → Worker → 设置 → 变量)。"


Write-Host "----- F. 自动配置 Pikafish nnue 边缘缓存 Page Rules -----"
try {
  # 域名不写死: 从本账号该 Worker 实际绑定的自定义域名动态获取 (hostname + zone_id)
  $workerName = 'cf-chess'
  $bindings = @((Invoke-RestMethod -Uri "https://api.cloudflare.com/client/v4/accounts/$acc/workers/scripts/$workerName/domains" -Headers $H -Method Get).result)
  if ($bindings.Count -eq 0) {
    Write-Host "  [提示] Worker $workerName 未绑定自定义域名, 跳过缓存规则(不影响部署)"
  }
  foreach ($b in $bindings) {
    $hostName = $b.hostname
    $zoneId = $b.zone_id
    if (-not $hostName -or -not $zoneId) { continue }
    try {
      $pattern = "*$hostName/pikafish.nnue.part*"
      $ruleVal = (Invoke-RestMethod -Uri "https://api.cloudflare.com/client/v4/zones/$zoneId/pagerules" -Headers $H -Method Get).result
      $exists = $false
      foreach ($r in @($ruleVal)) {
        $v = ''
        try { $v = $r.targets[0].constraint.value } catch {}
        $isCache = $false
        foreach ($act in @($r.actions)) { if ($act.id -eq 'cache_level' -and $act.value -eq 'cache_everything') { $isCache = $true } }
        if ($isCache -and $v -like "*$hostName*" -and $v -like '*pikafish.nnue.part*') { $exists = $true; break }
      }
      if ($exists) {
        Write-Host "  $hostName : nnue 缓存规则已存在, 跳过"
      } else {
        $bodyObj = @{
          targets = @(@{ target='url'; constraint=@{ operator='matches'; value=$pattern } })
          actions = @(@{ id='cache_level'; value='cache_everything' }, @{ id='edge_cache_ttl'; value=86400 })
          priority = 1
          status = 'active'
        }
        $body = $bodyObj | ConvertTo-Json -Depth 8 -Compress
        $cr = Invoke-RestMethod -Uri "https://api.cloudflare.com/client/v4/zones/$zoneId/pagerules" -Headers $H -Method Post -Body $body
        if ($cr.success) { Write-Host "  $hostName : 已添加 $pattern" }
        else { Write-Host "  $hostName : 添加失败(免费版每zone上限3条?): $($cr.errors | ConvertTo-Json -Compress)" }
      }
    } catch {
      Write-Host "  $hostName : 处理失败(不影响部署): $($_.Exception.Message)"
    }
  }
} catch {
  Write-Host "  [提示] 缓存规则配置失败(不影响部署): $($_.Exception.Message)"
}
