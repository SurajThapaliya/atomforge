<#
.SYNOPSIS
  AtomForge bootstrap (Windows-native mirror of bootstrap.sh; canonical spec: BOOTSTRAP.md).
  AtomForge by Suraj Thapaliya <SurajThapaliya@gmail.com> — proprietary, all rights reserved.
  Use or setup only with the author's written permission (see LICENSE).
.DESCRIPTION
  Initializes a target project: .atomforge/ metadata (blueprints, commands, skills),
  docs/ structure, state/manifest, and a managed CLAUDE.md block. Idempotent; zero dependencies.
.EXAMPLE
  .\bootstrap.ps1 C:\work\my-app -Skills git,nextjs,postgres
.EXAMPLE
  .\bootstrap.ps1 C:\work\my-app -Harness claude -Metrics
  Opt into agent metrics (needs Python 3, git, and bash — Git Bash or WSL — in the target).
  Re-runs keep it on and refresh the scripts; -NoMetrics turns it off (data kept).
#>
[CmdletBinding()]
param(
  [Parameter(Position = 0)] [string] $Target = (Get-Location).Path,
  [string[]] $Skills = @(),
  [string] $Harness = '',
  [switch] $ListSkills,
  [switch] $Metrics,
  [switch] $NoMetrics,
  [switch] $CommitEvidence,
  [string] $GuardrailPack = '',
  [switch] $DryRun,
  [switch] $Force
)

$ErrorActionPreference = 'Stop'
$FrameworkRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$Version = if (Test-Path "$FrameworkRoot\VERSION") { (Get-Content "$FrameworkRoot\VERSION" -Raw).Trim() } else { '1.0.0' }
$Date = Get-Date -Format 'yyyy-MM-dd'
$Ts   = Get-Date -Format 'yyyyMMddHHmmss'
$Blueprints = @('srs', 'adr', 'plan', 'atom', 'review', 'design-guide', 'prd', 'db-schema', 'guardrails', 'finding')

function Log([string]$m)  { Write-Host "  [atomforge] $m" -ForegroundColor Cyan }
function Warn([string]$m) { Write-Host "  [atomforge] $m" -ForegroundColor Yellow }
function Die([string]$m, [int]$code = 1) { Write-Host "  [atomforge] ERROR: $m" -ForegroundColor Red; exit $code }
# Exit codes: 0 ok, 1 bad args, 2 framework files missing, 3 target not writable,
#             4 CLAUDE.md has broken ATOMFORGE markers (nothing changed; fix by hand)
#             5 framework files do not match SHA256SUMS (nothing installed)

# UTF-8 WITHOUT a byte-order mark. Windows PowerShell 5.1's `Set-Content -Encoding UTF8` writes
# a BOM, which breaks JSON readers (and Python's json.load) on state.json / manifest.json.
$Utf8NoBom = New-Object System.Text.UTF8Encoding $false
# .NET file APIs take paths verbatim; resolve through PowerShell first so '\' separators also
# work under pwsh on macOS/Linux (no-op on Windows).
function Get-FsPath([string]$Path) { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path) }
function Write-Utf8([string]$Path, [string]$Text) { [System.IO.File]::WriteAllText((Get-FsPath $Path), $Text, $Utf8NoBom) }
function Read-Utf8([string]$Path) { [System.IO.File]::ReadAllText((Get-FsPath $Path)) }
function Test-Inside([string]$Child, [string]$Parent) {
  $c = $Child.TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
  $p = $Parent.TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
  return $c.StartsWith($p, [StringComparison]::OrdinalIgnoreCase)
}

# ---------------------------------------------------------------- list skills
$AllSkillFiles = Get-ChildItem "$FrameworkRoot\skills" -Recurse -Filter '*.md' | Sort-Object FullName
if ($ListSkills) {
  $AllSkillFiles | ForEach-Object {
    '  {0,-10} {1}' -f $_.Directory.Name, $_.BaseName | Write-Host
  }
  exit 0
}

# ---------------------------------------------------------------- validate
$AbsTarget = [IO.Path]::GetFullPath($(if ([IO.Path]::IsPathRooted($Target)) { $Target } else { Join-Path (Get-Location).Path $Target }))
if (Test-Inside $AbsTarget $FrameworkRoot) { Die "target may not be the framework directory or a folder inside it: $AbsTarget" }
# Release checksums (P1-7), before anything is created: every listed file must match and
# every shipped file must be listed. A development checkout has no SHA256SUMS: say so.
$SumsFile = Join-Path $FrameworkRoot 'SHA256SUMS'
if (Test-Path $SumsFile) {
  $bad = @(); $listed = @{}
  foreach ($line in (Get-Content $SumsFile)) {
    if ($line -notmatch '^([0-9a-f]{64})\s+\*?(.+)$') { $bad += "unparsable line: $line"; continue }
    $listed[$Matches[2]] = $true
    $p = Join-Path $FrameworkRoot $Matches[2]
    if (-not (Test-Path $p -PathType Leaf) -or (Get-FileHash -Algorithm SHA256 $p).Hash.ToLower() -ne $Matches[1]) { $bad += $Matches[2] }
  }
  if ($bad.Count -gt 0) { Die ("framework files do not match SHA256SUMS (modified or corrupted copy); nothing installed: " + ($bad -join ', ')) 5 }
  $extra = @()
  foreach ($d in 'agents', 'commands', 'core', 'scripts', 'skills', 'templates') {
    $dp = Join-Path $FrameworkRoot $d
    if (-not (Test-Path $dp)) { continue }
    foreach ($f in (Get-ChildItem -Path $dp -Recurse -File)) {
      if ($f.Name -like '*.pyc' -or $f.Name -eq '.DS_Store' -or $f.Name -like '*.bak.*' -or $f.FullName -match '[\\/]__pycache__[\\/]') { continue }
      $rel = $f.FullName.Substring($FrameworkRoot.TrimEnd('\', '/').Length + 1) -replace '\\', '/'
      if (-not $listed.ContainsKey($rel)) { $extra += $rel }
    }
  }
  if ($extra.Count -gt 0) { Die ("framework files not listed in SHA256SUMS (added to this copy); nothing installed: " + ($extra -join ', ')) 5 }
  Log "checksums verified ($($listed.Count) files)"
} else {
  Warn 'no SHA256SUMS: development checkout, framework files not verified'
}
if (-not (Test-Path $Target)) { New-Item -ItemType Directory -Path $Target -Force | Out-Null }
$Target = (Resolve-Path $Target).Path
if (Test-Inside $Target $FrameworkRoot) { Die "target may not be the framework directory or a folder inside it: $Target" }
if (Test-Inside $FrameworkRoot $Target) {
  Warn 'the framework folder is inside the target - its files are visible to the target''s git; keep it outside the project or git-ignore it'
}

# ---- CLAUDE.md pre-flight: exactly one BEGIN line before one END line, or none of either.
$BeginMark = '<!-- ATOMFORGE:BEGIN'
$EndMark = '<!-- ATOMFORGE:END -->'
$ClaudeMd = Join-Path $Target 'CLAUDE.md'
if (Test-Path $ClaudeMd) {
  $cl = @(Get-Content $ClaudeMd)
  $bl = @(for ($i = 0; $i -lt $cl.Count; $i++) { if ($cl[$i].StartsWith($BeginMark)) { $i } })
  $el = @(for ($i = 0; $i -lt $cl.Count; $i++) { if ($cl[$i].StartsWith($EndMark)) { $i } })
  $okNone = ($bl.Count -eq 0 -and $el.Count -eq 0)
  $okOne = ($bl.Count -eq 1 -and $el.Count -eq 1 -and $bl[0] -lt $el[0])
  if (-not ($okNone -or $okOne)) {
    Die "CLAUDE.md has $($bl.Count) BEGIN and $($el.Count) END AtomForge marker line(s) (need exactly one BEGIN before one END, or none). Nothing was changed - fix the markers by hand, then re-run." 4
  }
}

foreach ($f in @('core\master-instructions.md', 'core\claude-template.md', 'BOOTSTRAP.md', 'agents\design-capture.md', 'agents\atom-reviewer.md')) {
  if (-not (Test-Path "$FrameworkRoot\$f")) { Die "framework file missing: $f (broken checkout?)" 2 }
}
foreach ($b in $Blueprints) {
  if (-not (Test-Path "$FrameworkRoot\templates\$b-blueprint.md")) { Die "framework blueprint missing: $b" 2 }
}
if (-not (Test-Path "$FrameworkRoot\commands")) { Die 'framework commands\ directory missing' 2 }
$CommandFiles = Get-ChildItem "$FrameworkRoot\commands" -Filter '*.md' | Sort-Object Name
if ($Metrics -and $NoMetrics) { Die '-Metrics and -NoMetrics are mutually exclusive' }
$MetricsScripts = @('af-test.sh', 'af-toolcall-hook.sh', 'af-snapshot.sh', 'af-event.sh', 'af_verify.py', 'af_metrics.py', 'af_eval.sh')
foreach ($f in ($MetricsScripts + @('af_install.py', 'claude-settings.json'))) {
  if (-not (Test-Path "$FrameworkRoot\scripts\metrics\$f")) { Die "framework metrics file missing: scripts\metrics\$f" 2 }
}
$CoreScripts = @('af.py', 'af_lib.py', 'af_gate.py', 'af_redact.py', 'af_extract.py', 'af_review.py', 'af_state.py', 'af_recover.py', 'af_hitl.py', 'af_security.py', 'af_testq.py', 'af_pr.py', 'state.schema.json')
foreach ($f in ($CoreScripts + @('claude-gate-settings.json'))) {
  if (-not (Test-Path "$FrameworkRoot\scripts\core\$f")) { Die "framework gate file missing: scripts\core\$f" 2 }
}
foreach ($f in @('atomforge-verify.yml', 'atomforge-merged.yml', 'CODEOWNERS.example')) {
  if (-not (Test-Path "$FrameworkRoot\scripts\ci\$f")) { Die "framework CI file missing: scripts\ci\$f" 2 }
}

# ---------------------------------------------------------------- skill selection
# `pwsh -File … -Skills a,b` passes one string; split it like bootstrap.sh does
$Skills = @($Skills | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$Selected = @()
if ($Skills.Count -gt 0) {
  foreach ($n in ($Skills | ForEach-Object { $_.Trim() } | Where-Object { $_ })) {
    if ($n -cnotmatch '^[a-z0-9-]+$') { Die "invalid skill name: '$n' (letters a-z, digits, '-')" }
    $match = $AllSkillFiles | Where-Object { $_.BaseName -eq $n } | Select-Object -First 1
    if (-not $match) { Die "unknown skill: '$n' (try -ListSkills)" }
    $Selected += $match
  }
} elseif ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
  Write-Host "`n  Available skills:"
  for ($i = 0; $i -lt $AllSkillFiles.Count; $i++) {
    '   {0,2}) {1,-12} ({2})' -f ($i + 1), $AllSkillFiles[$i].BaseName, $AllSkillFiles[$i].Directory.Name | Write-Host
  }
  $pick = Read-Host "`n  Select skills (comma-separated numbers or names, empty for none)"
  foreach ($x in ($pick -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) {
    if ($x -match '^\d+$') {
      $idx = [int]$x - 1
      if ($idx -lt 0 -or $idx -ge $AllSkillFiles.Count) { Die "selection out of range: $x" }
      $Selected += $AllSkillFiles[$idx]
    } else {
      if ($x -cnotmatch '^[a-z0-9-]+$') { Die "invalid skill name: '$x'" }
      $match = $AllSkillFiles | Where-Object { $_.BaseName -eq $x } | Select-Object -First 1
      if (-not $match) { Die "unknown skill: '$x'" }
      $Selected += $match
    }
  }
} else {
  Warn 'non-interactive and no -Skills given: installing no stack skills (re-run with -Skills)'
}
# security baseline: always installed (P1-3)
foreach ($n in @('owasp', 'secrets', 'dependencies')) {
  $sp = Join-Path $FrameworkRoot "skills/security/$n.md"
  if ((Test-Path $sp) -and -not ($Selected | Where-Object { $_.FullName -eq (Get-Item $sp).FullName })) { $Selected += Get-Item $sp }
}

# ---------------------------------------------------------------- dry run
if ($DryRun) {
  Log "DRY RUN — would do the following in $Target"
  Log '  create .atomforge\{blueprints,commands,skills} + .claude\agents + docs\{decisions,design\assets,prd,guardrails,plans,atoms\reviews,findings,logs}'
  Log "  copy $($Blueprints.Count) blueprints + $($CommandFiles.Count) commands + master-instructions.md + design-capture and atom-reviewer agents (v$Version)"
  Log '  copy gate scripts to .atomforge\scripts\ and the CI template + CODEOWNERS example to .atomforge\ci\'
  Log '  add a managed block to .gitignore (*.bak.*, .atomforge/active.json)'
  if ($Harness -eq 'claude') { Log "  also copy $($CommandFiles.Count) commands into .claude\commands\ and merge the PreToolUse gate hook into .claude\settings.json" }
  if ($Metrics)   { Log '  metrics: copy scripts to .atomforge\scripts\, add state.json.metrics, wrap testRunner (+ .claude\settings.json hook/denies with -Harness claude)' }
  if ($NoMetrics) { Log '  metrics: set state.json.metrics.enabled=false, unwrap testRunner' }
  $Selected | ForEach-Object { Log "  install skill: $($_.BaseName)" }
  Log '  write/merge state.json, manifest.json, CLAUDE.md (managed block)'
  exit 0
}

# ---------------------------------------------------------------- scaffold
$Aia = Join-Path $Target '.atomforge'

$OldReviews = Join-Path $Target 'docs\atoms\findings'
$NewReviews = Join-Path $Target 'docs\atoms\reviews'
if ((Test-Path $OldReviews) -and -not (Test-Path $NewReviews)) {
  Move-Item $OldReviews $NewReviews
  Log 'renamed docs\atoms\findings\ -> docs\atoms\reviews\ (v1.3.0)'
  $StatePathPre = Join-Path $Aia 'state.json'
  if (Test-Path $StatePathPre) {
    Copy-Item $StatePathPre "$StatePathPre.bak.$Ts"
    Write-Utf8 $StatePathPre ((Get-Content $StatePathPre -Raw).Replace('"findings": "docs/atoms/findings/', '"reviews": "docs/atoms/reviews/'))
    Log "updated state.json atom entries: .findings -> .reviews (backup: state.json.bak.$Ts)"
  }
} elseif (Test-Path $OldReviews) {
  Warn 'both docs\atoms\findings\ and docs\atoms\reviews\ exist — reconcile manually'
}

foreach ($obsolete in @('specify', 'brainstorm')) {
  $obsoletePath = Join-Path "$Aia\commands" "$obsolete.md"
  if (Test-Path $obsoletePath) {
    Copy-Item $obsoletePath "$obsoletePath.bak.$Ts"
    Remove-Item $obsoletePath
    Log "removed obsolete command $obsolete.md (superseded by initial-setup.md; backup kept)"
  }
}

foreach ($d in @("$Aia\blueprints", "$Aia\commands", "$Aia\skills",
                 "$Target\.claude\agents",
                 "$Target\docs\decisions", "$Target\docs\design\assets",
                 "$Target\docs\prd", "$Target\docs\guardrails", "$Target\docs\plans",
                 "$Target\docs\atoms\reviews", "$Target\docs\findings", "$Target\docs\logs")) {
  New-Item -ItemType Directory -Path $d -Force | Out-Null
}
if ($Harness -eq 'claude') { New-Item -ItemType Directory -Path "$Target\.claude\commands" -Force | Out-Null }

function Copy-Managed([string]$Src, [string]$Dest) {
  if ((Test-Path $Dest) -and ((Get-FileHash $Src).Hash -ne (Get-FileHash $Dest).Hash)) {
    if (-not $Force) {
      Copy-Item $Dest "$Dest.bak.$Ts"
      Warn "updated $(Split-Path -Leaf $Dest) (previous version saved as .bak.$Ts)"
    }
  }
  Copy-Item $Src $Dest -Force
}

# Copy with ALWAYS-backup-on-change, regardless of -Force. Used for destinations that may
# contain the user's own files (e.g. .claude\commands\), never for framework-managed
# .atomforge\ paths — -Force must still be able to skip backups there.
function Copy-UserTerritory([string]$Src, [string]$Dest) {
  if ((Test-Path $Dest) -and ((Get-FileHash $Src).Hash -ne (Get-FileHash $Dest).Hash)) {
    Copy-Item $Dest "$Dest.bak.$Ts"
    Warn "updated $(Split-Path -Leaf $Dest) (previous version saved as .bak.$Ts)"
  }
  Copy-Item $Src $Dest -Force
}

foreach ($b in $Blueprints) {
  Copy-Managed "$FrameworkRoot\templates\$b-blueprint.md" "$Aia\blueprints\$b-blueprint.md"
}
Copy-Managed "$FrameworkRoot\core\master-instructions.md" "$Aia\master-instructions.md"
Copy-Managed "$FrameworkRoot\agents\design-capture.md" "$Target\.claude\agents\design-capture.md"
Copy-Managed "$FrameworkRoot\agents\atom-reviewer.md" "$Target\.claude\agents\atom-reviewer.md"
foreach ($c in $CommandFiles) { Copy-Managed $c.FullName (Join-Path "$Aia\commands" $c.Name) }
if ($Harness -eq 'claude') {
  foreach ($c in $CommandFiles) { Copy-UserTerritory $c.FullName (Join-Path "$Target\.claude\commands" $c.Name) }
}
foreach ($s in $Selected)     { Copy-Managed $s.FullName (Join-Path "$Aia\skills" $s.Name) }

$InstalledNames = Get-ChildItem "$Aia\skills" -Filter '*.md' | Sort-Object Name | ForEach-Object { $_.BaseName }

# ---- gate scripts + CI template: always shipped (enforcement is not a metrics feature)
New-Item -ItemType Directory -Path "$Aia\scripts", "$Aia\ci" -Force | Out-Null
foreach ($f in $CoreScripts) { Copy-Managed "$FrameworkRoot\scripts\core\$f" "$Aia\scripts\$f" }
foreach ($f in @('atomforge-verify.yml', 'atomforge-merged.yml', 'CODEOWNERS.example')) { Copy-Managed "$FrameworkRoot\scripts\ci\$f" "$Aia\ci\$f" }
$OldCi = "$Aia\scripts\ci\atomforge-verify.yml"   # pre-1.5 location
if (Test-Path $OldCi) {
  Move-Item $OldCi "$OldCi.bak.$Ts"
  Log "CI template moved to .atomforge\ci\ (old copy kept as $OldCi.bak.$Ts)"
}

# ---- managed blocks in the target's .gitignore and .gitattributes
$GiBegin = '# >>> ATOMFORGE:BEGIN (managed by AtomForge setup; edits inside this block are overwritten)'
$GiEnd = '# <<< ATOMFORGE:END'
function Set-ManagedBlock([string]$File, [string]$Body) {
  $block = "$GiBegin`n$Body`n$GiEnd`n"
  $text = if (Test-Path $File) { Read-Utf8 $File } else { '' }
  $bi = $text.IndexOf('# >>> ATOMFORGE:BEGIN')
  if ($bi -ge 0) {
    $ei = $text.IndexOf($GiEnd, $bi)
    if ($ei -ge 0 -and $text.IndexOf('# >>> ATOMFORGE:BEGIN', $bi + 1) -lt 0) {
      $after = $text.Substring($ei + $GiEnd.Length).TrimStart("`r").TrimStart("`n")
      $new = $text.Substring(0, $bi) + $block + $after
      if ($new -ne $text) { Write-Utf8 $File $new }
    } else {
      Warn "$(Split-Path $File -Leaf) AtomForge markers are broken - not touched; add the AtomForge lines by hand"
    }
  } else {
    $sep = if ($text.Length -gt 0 -and -not $text.EndsWith("`n")) { "`n" } else { '' }
    Write-Utf8 $File ($text + $sep + $block)
    Log "added AtomForge block to $(Split-Path $File -Leaf)"
  }
}
# backups, the implement lock and local snapshots are never committed
# metrics evidence is git-ignored unless the team opts in (P1-12 / retention ★)
$StateFile = Join-Path $Target '.atomforge/state.json'
if (-not $CommitEvidence -and (Test-Path $StateFile)) {
  try { if ((Get-Content $StateFile -Raw | ConvertFrom-Json).retention.commitEvidence) { $CommitEvidence = $true } } catch { }
}
$GiEvidence = if ($CommitEvidence) { '' } else { "`n.atomforge/metrics/evidence/" }
Set-ManagedBlock (Join-Path $Target '.gitignore') ("*.bak.*`n.atomforge/active.json`n.atomforge/*.tmp`n.atomforge/review-base/`n.atomforge/checkpoints/" + $GiEvidence)
# append-only logs merge by union: two branches' lines are both kept (P1-8)
Set-ManagedBlock (Join-Path $Target '.gitattributes') ".atomforge/audit.jsonl merge=union`n.atomforge/transitions.jsonl merge=union`n.atomforge/metrics/events.jsonl merge=union"

# ---------------------------------------------------------------- org compliance pack (P1-4)
if ($GuardrailPack) {
  if (-not (Test-Path $GuardrailPack -PathType Leaf)) { Die "-GuardrailPack: no such file: $GuardrailPack" 1 }
  $GDir = Join-Path $Target 'docs/guardrails'; New-Item -ItemType Directory -Force -Path $GDir | Out-Null
  $Ogp = Join-Path $GDir 'org-compliance.md'
  if (-not (Test-Path $Ogp)) {
    Copy-Item $GuardrailPack $Ogp; Log 'installed org compliance pack: docs/guardrails/org-compliance.md'
  } elseif ((Get-FileHash $GuardrailPack).Hash -ne (Get-FileHash $Ogp).Hash) {
    Warn "docs/guardrails/org-compliance.md differs from $GuardrailPack; kept the project's copy (compliance updates it through a reviewed PR)"
  }
  if (-not (Select-String -Path $Ogp -SimpleMatch 'atomforge:owner=compliance' -Quiet)) { Warn 'org-compliance.md has no atomforge:owner=compliance marker: the gate will not protect it' }
}

# ---------------------------------------------------------------- state.json (never clobber)
$StatePath = "$Aia\state.json"
if (-not (Test-Path $StatePath)) {
  [ordered]@{
    framework = 'atomforge'; version = $Version; setupDate = $Date
    mode = $null; stack = @(); testRunner = $null
    srs = [ordered]@{ file = 'docs/srs.md'; status = 'NONE' }
    design = [ordered]@{ file = 'docs/design/design-guide.md'; status = 'NONE'; sources = @() }
    nextPrd = 1; prds = @{}
    dbSchema = [ordered]@{ file = 'docs/db-schema.md'; status = 'NONE' }
    guardrails = [ordered]@{ folder = 'docs/guardrails/'; files = @() }
    plans = @{}; nextAtom = 1; atoms = @{}
    nextFinding = 1; findings = @{}
  } | ConvertTo-Json -Depth 5 | ForEach-Object { Write-Utf8 $StatePath ($_ + "`n") }
  Log 'initialized state.json'
} else {
  Log 'state.json exists — preserved untouched'
}

# ---------------------------------------------------------------- agent metrics (opt-in)
# On with -Metrics, or kept on (scripts refreshed) when state.json already has it enabled.
function Find-Python {
  foreach ($c in @('python3', 'python', 'py')) {
    $cmd = Get-Command $c -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
  }
  return $null
}
$Py = Find-Python
if ($Harness -eq 'claude') {
  if ($Py) {
    & $Py (Join-Path $FrameworkRoot 'scripts/metrics/af_install.py') --target $Target --version $Version --ts $Ts `
      --harness claude --gate-only --gate-fragment (Join-Path $FrameworkRoot 'scripts/core/claude-gate-settings.json')
    if ($LASTEXITCODE -ne 0) { Die 'gate installer failed (see message above)' }
    if (-not (Get-Command python3 -ErrorAction SilentlyContinue)) {
      Warn 'the gate hook runs `python3`; it is not on PATH here. Make python3 available to Claude Code (Git Bash), or the hook will fail OPEN (Claude Code treats a failing hook as allow)'
    }
  } else {
    Warn 'Python not found - the gate hook is NOT installed: source writes are not enforced (install Python 3 and re-run)'
  }
}
if ($CommitEvidence) {
  if ($Py) {
    & $Py -c "import json,sys`np=sys.argv[1]`ns=json.load(open(p,encoding='utf-8-sig'))`ns.setdefault('retention',{})['commitEvidence']=True`nopen(p,'w',encoding='utf-8').write(json.dumps(s,indent=2)+'\n')" $StateFile
  } else { Warn 'Python not found - set state.json retention.commitEvidence=true by hand' }
}
$MetricsOn = $false
try { $MetricsOn = [bool]((Get-Content $StatePath -Raw | ConvertFrom-Json).metrics.enabled) } catch { }
$Installer = Join-Path $FrameworkRoot 'scripts/metrics/af_install.py'
if ($NoMetrics) {
  if ($Py) { & $Py $Installer --target $Target --version $Version --ts $Ts --disable }
  else { Warn 'Python not found — set state.json metrics.enabled=false by hand' }
  $MetricsOn = $false
} elseif ($Metrics -or $MetricsOn) {
  if (-not $Py) { Die '-Metrics needs Python 3 on PATH (python3, python, or py)' }
  if (-not (Get-Command git -ErrorAction SilentlyContinue))  { Warn 'git not found — metrics scripts need git in the target' }
  if (-not (Get-Command bash -ErrorAction SilentlyContinue)) { Warn 'bash not found — the .sh metrics scripts need Git Bash or WSL' }
  foreach ($f in $MetricsScripts) { Copy-Managed "$FrameworkRoot\scripts\metrics\$f" "$Aia\scripts\$f" }
  & $Py $Installer --target $Target --version $Version --ts $Ts --harness $Harness `
    --settings-fragment (Join-Path $FrameworkRoot 'scripts/metrics/claude-settings.json')
  if ($LASTEXITCODE -ne 0) { Die 'metrics installer failed (see message above)' }
  $MetricsOn = $true
  Log 'metrics enabled — scripts in .atomforge\scripts\ (CI template: .atomforge\ci\)'
}

# ---------------------------------------------------------------- manifest.json
if ($Py) {
  & $Py (Join-Path $FrameworkRoot 'scripts/core/af_manifest.py') --target $Target --version $Version --date $Date --skills @($InstalledNames)
  if ($LASTEXITCODE -ne 0) { Die 'manifest writer failed (see message above)' }
} else {
  Warn 'Python not found - manifest.json has no file hashes (doctor cannot detect local edits)'
  [ordered]@{
    framework = 'atomforge'; version = $Version; installedAt = $Date
    skills = @($InstalledNames)
  } | ConvertTo-Json -Depth 5 | ForEach-Object { Write-Utf8 "$Aia\manifest.json" ($_ + "`n") }
}

# ---------------------------------------------------------------- render CLAUDE.md
$ProjectName = Split-Path -Leaf $Target
if ($InstalledNames.Count -eq 0) {
  $SkillsTable = '_No skills installed yet. Re-run bootstrap with `-Skills <names>`._'
} else {
  $rows = $InstalledNames | ForEach-Object { "| $_ | ``.atomforge/skills/$_.md`` |" }
  $SkillsTable = ("| Skill | Rules file |`n|---|---|`n" + ($rows -join "`n"))
}

$Rendered = (Get-Content "$FrameworkRoot\core\claude-template.md" -Raw).
  Replace('{{PROJECT_NAME}}', $ProjectName).
  Replace('{{VERSION}}', $Version).
  Replace('{{DATE}}', $Date).
  Replace('{{SKILLS_TABLE}}', $SkillsTable)

# Markers were validated in the pre-flight (exactly one BEGIN before one END, or none).
# Plain string splicing: no regex replacement, so '$1', '$&' or '\' in values stay literal.
if (-not (Test-Path $ClaudeMd)) {
  Write-Utf8 $ClaudeMd $Rendered
  Log 'created CLAUDE.md'
} else {
  $existing = Read-Utf8 $ClaudeMd
  Copy-Item $ClaudeMd "$ClaudeMd.bak.$Ts"
  $b = $existing.IndexOf($BeginMark)
  if ($b -ge 0) {
    $e = $existing.IndexOf($EndMark, $b)
    $updated = $existing.Substring(0, $b) + $Rendered.TrimEnd() + $existing.Substring($e + $EndMark.Length)
    Write-Utf8 $ClaudeMd $updated
    Log "updated managed block in CLAUDE.md (backup: CLAUDE.md.bak.$Ts)"
  } else {
    Write-Utf8 $ClaudeMd ($existing.TrimEnd() + "`n`n" + $Rendered)
    Log "appended managed block to existing CLAUDE.md (backup: CLAUDE.md.bak.$Ts)"
  }
}

# ---------------------------------------------------------------- summary
Write-Host ''
Log "AtomForge v$Version set up in: $Target"
Log ('  skills  : ' + $(if ($InstalledNames) { $InstalledNames -join ', ' } else { 'none' }))
Log '  workflow: initial-setup/create-prd -> mark-ready srs -> define-stack -> create-plan (feature|finding)'
Log '            -> mark-ready phase-NN -> create-atoms -> review-atom -> implement'
Log '            -> review -> validate -> review-change -> commit'
Log ('  metrics : ' + $(if ($MetricsOn) { 'on — commands: metrics, eval' } else { 'off (enable with -Metrics)' }))
