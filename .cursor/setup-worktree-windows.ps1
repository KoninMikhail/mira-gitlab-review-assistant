$ErrorActionPreference = 'Stop'

npm ci

$root = $env:ROOT_WORKTREE_PATH
if ($root -and (Test-Path (Join-Path $root '.env'))) {
  Copy-Item (Join-Path $root '.env') -Destination '.env' -Force
}

Write-Host 'Worktree setup complete'
