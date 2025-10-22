param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Set-Location "$HOME/Desktop/October/Small-Biz-Inventory-OS"

git add -A
try {
  git commit -m 'Initialize Clarinet project and documentation' | Out-Null
} catch {
  # ignore if nothing to commit
}

$hasOrigin = $false
try {
  git remote get-url origin | Out-Null
  $hasOrigin = $true
} catch {
  $hasOrigin = $false
}

if (-not $hasOrigin) {
  gh repo create Small-Biz-Inventory-OS --public --source . --remote origin --push | Out-Null
} else {
  git push -u origin main
}
