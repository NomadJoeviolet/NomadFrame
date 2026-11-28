[CmdletBinding()]
param(
    [switch]$NoCommit
)

$ErrorActionPreference = 'Stop'
$repoRoot = $PSScriptRoot
Set-Location -LiteralPath $repoRoot

if (-not (Test-Path -LiteralPath '.git')) {
    throw '当前目录不是 Git 仓库根目录，请先克隆项目仓库后再执行 .\init.cmd'
}
if (-not (Test-Path -LiteralPath '.gitmodules')) {
    throw '未找到 .gitmodules 配置文件。'
}

# 开启 Windows 长路径支持（防止 FreeRTOS 等深层目录触发 260 字符 MAX_PATH 限制）与推送保护
git config core.longpaths true
git config push.recurseSubmodules check

$rebound = $false
$entries = git config -f .gitmodules --get-regexp '^submodule\..*\.path$'
foreach ($entry in $entries) {
    $parts = $entry -split '\s+', 2
    $name  = $parts[0] -replace '^submodule\.(.*)\.path$', '$1'
    $path  = $parts[1]
    $url   = git config -f .gitmodules "submodule.$name.url"
    $branch = git config -f .gitmodules --default main "submodule.$name.branch"

    $stage = git ls-files --stage -- $path
    if ($stage -match '^160000\s+') {
        Write-Host "[NomadFrame] 子模块 '$path' 索引已存在，执行同步与拉取..." -ForegroundColor Cyan
        continue
    }

    Write-Host "[NomadFrame] 检测到 Use this template 派生仓库缺失 '$path' gitlink，正在绑定..." -ForegroundColor Yellow
    if ((Test-Path -LiteralPath $path) -and -not (Test-Path -LiteralPath (Join-Path $path '.git'))) {
        $items = Get-ChildItem -Force -LiteralPath $path
        if ($items.Count -eq 0) {
            Remove-Item -Force -LiteralPath $path
        } else {
            throw "目录 '$path' 非空且不是 Git 仓库，请先清理后再运行初始化脚本。"
        }
    }
    git -c core.longpaths=true submodule add -f -b $branch -- $url $path
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    $rebound = $true
}

git submodule sync --recursive
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
git -c core.longpaths=true submodule update --init --recursive
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# 若从 NomadFrame 派生为新项目目录名，自动将根 CMakeLists.txt 中的工程名同步为当前目录名
$projectRenamed = $false
$folderName = Split-Path -Leaf $repoRoot
$targetName = ($folderName -replace '[^A-Za-z0-9_]', '_')
if ($targetName -match '^[0-9]') { $targetName = "_$targetName" }
$cmakeFile = Join-Path $repoRoot 'CMakeLists.txt'
if ($targetName -and $targetName -ne 'NomadFrame' -and (Test-Path -LiteralPath $cmakeFile)) {
    $raw = [System.IO.File]::ReadAllText($cmakeFile)
    $updated = $raw -replace 'project\(NomadFrame\s+LANGUAGES\s+C\s+CXX\s+ASM\)', "project($targetName LANGUAGES C CXX ASM)"
    if ($updated -ne $raw) {
        [System.IO.File]::WriteAllText($cmakeFile, $updated, [System.Text.UTF8Encoding]::new($false))
        git add -- CMakeLists.txt
        $projectRenamed = $true
        Write-Host "[NomadFrame] 已将 CMake 工程名同步为 '$targetName'" -ForegroundColor Green
    }
}

if (($rebound -or $projectRenamed) -and -not $NoCommit) {
    git add -- .gitmodules
    $staged = git diff --cached --name-only
    if ($staged) {
        git commit -m "初始化：绑定 BSP 与 NomadOS 子模块"
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }
}

Write-Host "[NomadFrame] 初始化完成！可执行 'cmake --preset Debug && cmake --build --preset Debug' 构建固件。" -ForegroundColor Green
