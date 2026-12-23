<#
.SYNOPSIS
Evidence-first TDD verification suite for build_release.ps1 and install_openrouter_translator.ps1.
Runs exclusively against isolated temporary directories and cleans up all temp artifacts.
#>

$ErrorActionPreference = "Stop"

$RepoDir = [System.IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
$BuildScript = Join-Path -Path $RepoDir -ChildPath "build_release.ps1"
$InstallScript = Join-Path -Path $RepoDir -ChildPath "install_openrouter_translator.ps1"
$BaseTemp = $(if (-not [string]::IsNullOrWhiteSpace($env:TEMP)) { $env:TEMP } else { [System.IO.Path]::GetTempPath() }).TrimEnd('\', '/')
if ($BaseTemp -match '^[A-Za-z]:$') {
	$BaseTemp = "$BaseTemp\"
}

$Results = New-Object System.Collections.Generic.List[object]

function Add-Result {
	param(
		[string]$Group,
		[string]$Name,
		[bool]$Passed,
		[string]$Detail = ""
	)
	$Results.Add([pscustomobject]@{
		Group  = $Group
		Name   = $Name
		Passed = $Passed
		Detail = $Detail
	})
}

function Invoke-ScriptIsolated {
	param(
		[string]$ScriptPath,
		[hashtable]$Params = @{},
		[int]$TimeoutMs = 30000,
		[string]$SetLocation = "",
		[string]$Prelude = ""
	)

	$payloadObj = [pscustomobject]@{
		ScriptPath  = $ScriptPath
		Params      = $Params
		SetLocation = $SetLocation
		Prelude     = $Prelude
	}
	$payloadJson = $payloadObj | ConvertTo-Json -Depth 4 -Compress
	$payloadB64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($payloadJson))

	$wrapperCode = @"
`$ErrorActionPreference = 'Stop'
`$ProgressPreference = 'SilentlyContinue'
`$json = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('$payloadB64'))
`$obj = `$json | ConvertFrom-Json
if (-not [string]::IsNullOrWhiteSpace([string]`$obj.SetLocation)) {
	Set-Location -LiteralPath ([string]`$obj.SetLocation)
}
if (-not [string]::IsNullOrWhiteSpace([string]`$obj.Prelude)) {
	Invoke-Expression ([string]`$obj.Prelude)
}
`$p = @{}
if (`$null -ne `$obj.Params) {
	foreach (`$prop in `$obj.Params.PSObject.Properties) {
		`$p[`$prop.Name] = [string]`$prop.Value
	}
}
& `$obj.ScriptPath @p
if (`$null -ne `$LASTEXITCODE -and `$LASTEXITCODE -ne 0) { exit `$LASTEXITCODE }
exit 0
"@
	$encodedCmd = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($wrapperCode))

	$psi = New-Object System.Diagnostics.ProcessStartInfo
	$psi.FileName = "powershell.exe"
	$psi.Arguments = "-NoProfile -NonInteractive -OutputFormat Text -ExecutionPolicy Bypass -EncodedCommand $encodedCmd"
	$psi.UseShellExecute = $false
	$psi.RedirectStandardOutput = $true
	$psi.RedirectStandardError = $true
	$psi.CreateNoWindow = $true
	$psi.WorkingDirectory = $BaseTemp

	$proc = New-Object System.Diagnostics.Process
	$proc.StartInfo = $psi
	$null = $proc.Start()
	$stdoutTask = $proc.StandardOutput.ReadToEndAsync()
	$stderrTask = $proc.StandardError.ReadToEndAsync()
	$exited = $proc.WaitForExit($TimeoutMs)
	if (-not $exited) {
		try { $proc.Kill() } catch {}
		return [pscustomobject]@{
			ExitCode = -999
			StdOut   = ""
			StdErr   = "Timed out after ${TimeoutMs}ms"
			Combined = "Timed out after ${TimeoutMs}ms"
		}
	}
	$proc.WaitForExit()
	$stdout = $stdoutTask.GetAwaiter().GetResult()
	$stderr = $stderrTask.GetAwaiter().GetResult()
	return [pscustomobject]@{
		ExitCode = $proc.ExitCode
		StdOut   = $stdout
		StdErr   = $stderr
		Combined = ($stdout + "`n" + $stderr).Trim()
	}
}

function Remove-TempTreeSafe {
	param([string]$RootPath)
	if ([string]::IsNullOrWhiteSpace($RootPath)) { return }
	if (-not [System.IO.Directory]::Exists($RootPath)) { return }

	# First pass: delete any directory or file reparse points (junctions/symlinks) without following targets
	$stack = New-Object System.Collections.Generic.Stack[string]
	$allDirs = New-Object System.Collections.Generic.List[string]
	$stack.Push($RootPath)
	while ($stack.Count -gt 0) {
		$cur = $stack.Pop()
		$allDirs.Add($cur)
		try {
			foreach ($f in [System.IO.Directory]::GetFiles($cur)) {
				try {
					$fa = [System.IO.File]::GetAttributes($f)
					if (($fa -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
						[System.IO.File]::Delete($f)
					}
				}
				catch {}
			}
			foreach ($sub in [System.IO.Directory]::GetDirectories($cur)) {
				$attr = [System.IO.File]::GetAttributes($sub)
				if (($attr -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
					[System.IO.Directory]::Delete($sub, $false)
				}
				else {
					$stack.Push($sub)
				}
			}
		}
		catch {}
	}

	# Second pass: clear ReadOnly / Hidden / System attributes and delete regular files and directories
	for ($i = $allDirs.Count - 1; $i -ge 0; $i--) {
		$d = $allDirs[$i]
		try {
			foreach ($f in [System.IO.Directory]::GetFiles($d)) {
				try {
					$fa = [System.IO.File]::GetAttributes($f)
					if (($fa -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
						[System.IO.File]::Delete($f)
					}
					else {
						[System.IO.File]::SetAttributes($f, [System.IO.FileAttributes]::Normal)
						[System.IO.File]::Delete($f)
					}
				}
				catch {}
			}
			[System.IO.File]::SetAttributes($d, [System.IO.FileAttributes]::Normal)
			[System.IO.Directory]::Delete($d, $false)
		}
		catch {}
	}
}

function Get-Sha256 {
	param([string]$Path)
	return (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash
}

function ConvertTo-PlainResultText {
	param([string]$Text)
	$clean = $Text -replace '<[^>]+>', ''
	$clean = $clean -replace '_x000D__x000A_', ''
	$clean = $clean -replace '_x000A_', ''
	$clean = $clean -replace '_x000D_', ''
	$clean = $clean -replace '&amp;', '&'
	$clean = $clean -replace '&lt;', '<'
	$clean = $clean -replace '&gt;', '>'
	return ($clean -replace '\s+', '')
}

$script:r6CollisionIndex = 0

function New-R6CaseTarget {
	$script:r6CollisionIndex++
	$dir = Join-Path -Path $TempRoot -ChildPath ("r6-collision-" + $script:r6CollisionIndex)
	[System.IO.Directory]::CreateDirectory($dir) | Out-Null
	$target = Join-Path -Path $dir -ChildPath "target.as"
	$content = "R6_GUARD_COLLISION_$($script:r6CollisionIndex)"
	[System.IO.File]::WriteAllText($target, $content, [System.Text.UTF8Encoding]::new($false))
	return [pscustomobject]@{ Dir = $dir; Target = $target; Content = $content }
}

function Invoke-R6CollisionCase {
	param(
		[string]$Label,
		[string]$AliasKind,
		[string]$AliasPath,
		[string]$TargetPath,
		[string]$ExpectedContent,
		[string]$CaseDir,
		[string]$Prelude = ""
	)

	$outDest = Join-Path -Path $CaseDir -ChildPath "out.as"
	if ($AliasKind -eq "SourcePath") {
		$caseParams = @{
			SourcePath      = $AliasPath
			DestinationPath = $outDest
			LogPath         = $TargetPath
		}
	}
	else {
		$caseParams = @{
			SourcePath      = $sampleSrc
			DestinationPath = $AliasPath
			LogPath         = $TargetPath
		}
	}

	$r = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params $caseParams -Prelude $Prelude
	$intact = ([System.IO.File]::ReadAllText($TargetPath) -eq $ExpectedContent)
	$destCreated = Test-Path -LiteralPath $outDest -PathType Leaf
	Add-Result "R6-Collision" ("$Label [$AliasKind] exits non-zero and leaves target untouched") (
		($r.ExitCode -ne 0) -and $intact -and (-not $destCreated)
	) ("exit=$($r.ExitCode), intact=$intact, destCreated=$destCreated, out=$($r.Combined)")
}

$TempRoot = Join-Path -Path $BaseTemp -ChildPath ("potplayer-ps-verify-" + [guid]::NewGuid().ToString("N"))
[System.IO.Directory]::CreateDirectory($TempRoot) | Out-Null

# Snapshot repo dist/ and log existence before running
$RepoDistExisted = Test-Path -LiteralPath (Join-Path $RepoDir "dist")
$RepoLogExisted = Test-Path -LiteralPath (Join-Path $RepoDir "install_openrouter_translator.log")

try {
	# ========================================================================
	# 1. PowerShell 5.1 AST Parse Checks
	# ========================================================================
	foreach ($scriptItem in @(@("build_release.ps1", $BuildScript), @("install_openrouter_translator.ps1", $InstallScript))) {
		$tokens = $null
		$parseErrors = $null
		$null = [System.Management.Automation.Language.Parser]::ParseFile($scriptItem[1], [ref]$tokens, [ref]$parseErrors)
		$errText = if ($parseErrors.Count -gt 0) { ($parseErrors | ForEach-Object { $_.Message }) -join "; " } else { "" }
		Add-Result "AST" "Parse $($scriptItem[0]) with 0 errors" ($parseErrors.Count -eq 0) $errText
	}

	# Helper fixture paths
	$baseDir = Join-Path $TempRoot "base"
	$srcDir = Join-Path $baseDir "src"
	$destDir = Join-Path $baseDir "dest"
	$logDir = Join-Path $baseDir "logs"
	[System.IO.Directory]::CreateDirectory($srcDir) | Out-Null
	[System.IO.Directory]::CreateDirectory($destDir) | Out-Null
	[System.IO.Directory]::CreateDirectory($logDir) | Out-Null

	$sampleSrc = Join-Path $srcDir "source.as"
	[System.IO.File]::WriteAllText($sampleSrc, "// sample source`n", [System.Text.UTF8Encoding]::new($false))

	# ========================================================================
	# 2. D1: Path Syntax & Trailing Separators (install_openrouter_translator.ps1)
	# ========================================================================
	$d1Idx = 0
	function New-D1Dest {
		$script:d1Idx++
		$d = Join-Path $TempRoot ("d1-case-" + $script:d1Idx)
		[System.IO.Directory]::CreateDirectory($d) | Out-Null
		return $d
	}

	# 2.1 \\?\<SourcePath>
	$caseDir = New-D1Dest
	$r = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "\\?\$sampleSrc"
		DestinationPath = (Join-Path $caseDir "out.as")
		LogPath         = (Join-Path $caseDir "install.log")
	}
	Add-Result "D1-Install" "Reject extended-length path \\?\<SourcePath>" ($r.ExitCode -ne 0) ("exit=$($r.ExitCode), out=$($r.Combined)")

	# 2.2 //?/<SourcePath>
	$caseDir = New-D1Dest
	$slashSrc = $sampleSrc -replace "\\", "/"
	$r = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "//?/$slashSrc"
		DestinationPath = (Join-Path $caseDir "out.as")
		LogPath         = (Join-Path $caseDir "install.log")
	}
	Add-Result "D1-Install" "Reject forward-slash device path //?/<SourcePath>" ($r.ExitCode -ne 0) ("exit=$($r.ExitCode), out=$($r.Combined)")

	# 2.3 \\.\NUL
	$caseDir = New-D1Dest
	$r = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = (Join-Path $caseDir "out.as")
		LogPath         = "\\.\NUL"
	}
	Add-Result "D1-Install" "Reject device path \\.\NUL as LogPath" ($r.ExitCode -ne 0) ("exit=$($r.ExitCode), out=$($r.Combined)")

	# 2.4 CON.as (DOS reserved device name)
	$caseDir = New-D1Dest
	$r = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = (Join-Path $caseDir "CON.as")
		LogPath         = (Join-Path $caseDir "install.log")
	}
	$conRejected = ($r.ExitCode -ne 0) -and ($r.Combined -match "reserved|device|invalid|unsupported|not allowed")
	Add-Result "D1-Install" "Reject reserved DOS device name CON.as cleanly" $conRejected ("exit=$($r.ExitCode), out=$($r.Combined)")

	# 2.5 <path>:ads (NTFS Alternate Data Stream)
	$caseDir = New-D1Dest
	$adsHostLog = Join-Path $caseDir "host.log"
	[System.IO.File]::WriteAllText($adsHostLog, "clean", [System.Text.UTF8Encoding]::new($false))
	$r = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = (Join-Path $caseDir "out.as")
		LogPath         = "${adsHostLog}:ads"
	}
	$adsRejected = ($r.ExitCode -ne 0) -and ($r.Combined -match "stream|alternate|colon|invalid|unsupported|not allowed")
	Add-Result "D1-Install" "Reject NTFS ADS path <path>:ads with validation error" $adsRejected ("exit=$($r.ExitCode), out=$($r.Combined)")

	# 2.6 Wildcards * and ?
	$caseDir = New-D1Dest
	$r1 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = (Join-Path $caseDir "sub*.as")
		LogPath         = (Join-Path $caseDir "install.log")
	}
	$r2 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = (Join-Path $caseDir "sub?.as")
		LogPath         = (Join-Path $caseDir "install.log")
	}
	$wcOk = ($r1.ExitCode -ne 0) -and ($r2.ExitCode -ne 0) -and ($r1.Combined -match "wildcard|invalid|character") -and ($r2.Combined -match "wildcard|invalid|character")
	Add-Result "D1-Install" "Reject wildcard paths (* and ?) with validation error" $wcOk ("* exit=$($r1.ExitCode) out=$($r1.Combined) | ? exit=$($r2.ExitCode) out=$($r2.Combined)")

	# 2.7 Trailing-dot segment (e.g. dir.\out.as)
	$caseDir = New-D1Dest
	$dotSub = Join-Path $caseDir "sub"
	[System.IO.Directory]::CreateDirectory($dotSub) | Out-Null
	$rDotDir = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = (Join-Path $caseDir "sub.\out.as")
		LogPath         = (Join-Path $caseDir "install.log")
	}
	Add-Result "D1-Install" "Reject trailing-dot path segment (sub.\out.as)" ($rDotDir.ExitCode -ne 0) ("exit=$($rDotDir.ExitCode), out=$($rDotDir.Combined)")

	# 2.8 UNC path \\server\share\file.as
	$caseDir = New-D1Dest
	$rUnc = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = "\\server\share\file.as"
		LogPath         = (Join-Path $caseDir "install.log")
	} -TimeoutMs 120000
	$uncRejected = ($rUnc.ExitCode -ne 0) -and ($rUnc.ExitCode -ne -999) -and ($rUnc.Combined -match "UNC|network|local|drive|unsupported|invalid|not allowed")
	Add-Result "D1-Install" "Reject UNC path \\server\share\file.as explicitly" $uncRejected ("exit=$($rUnc.ExitCode), out=$($rUnc.Combined)")

	# 2.9 Trailing backslash on LogPath, SourcePath, DestinationPath
	$caseDir = New-D1Dest
	$srcCopyForTrail = Join-Path $caseDir "src_guard.as"
	[System.IO.File]::WriteAllText($srcCopyForTrail, "GUARD_SOURCE_DATA", [System.Text.UTF8Encoding]::new($false))
	$rTrailLog = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $srcCopyForTrail
		DestinationPath = (Join-Path $caseDir "out.as")
		LogPath         = "$srcCopyForTrail\"
	}
	$srcUnchanged1 = ([System.IO.File]::ReadAllText($srcCopyForTrail) -eq "GUARD_SOURCE_DATA")
	Add-Result "D1-Install" "Reject trailing backslash on LogPath (and preserve SourcePath)" (($rTrailLog.ExitCode -ne 0) -and $srcUnchanged1 -and ($rTrailLog.Combined -match "trailing|separator|directory|file path|invalid")) ("exit=$($rTrailLog.ExitCode), unchanged=$srcUnchanged1, out=$($rTrailLog.Combined)")

	$caseDir = New-D1Dest
	$rTrailSrc = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "$sampleSrc\"
		DestinationPath = (Join-Path $caseDir "out.as")
		LogPath         = (Join-Path $caseDir "install.log")
	}
	Add-Result "D1-Install" "Reject trailing backslash on SourcePath cleanly" (($rTrailSrc.ExitCode -ne 0) -and ($rTrailSrc.Combined -match "trailing|separator|directory|file path|invalid")) ("exit=$($rTrailSrc.ExitCode), out=$($rTrailSrc.Combined)")

	$caseDir = New-D1Dest
	$rTrailDst = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = ((Join-Path $caseDir "out.as") + "\")
		LogPath         = (Join-Path $caseDir "install.log")
	}
	Add-Result "D1-Install" "Reject trailing backslash on DestinationPath cleanly" (($rTrailDst.ExitCode -ne 0) -and ($rTrailDst.Combined -match "trailing|separator|directory|file path|invalid")) ("exit=$($rTrailDst.ExitCode), out=$($rTrailDst.Combined)")

	# 2.10 File-as-parent of LogPath (must fail AND NOT overwrite SourcePath)
	$caseDir = New-D1Dest
	$srcParentGuard = Join-Path $caseDir "src_as_parent.as"
	[System.IO.File]::WriteAllText($srcParentGuard, "SACRED_SOURCE", [System.Text.UTF8Encoding]::new($false))
	$rFileParent = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $srcParentGuard
		DestinationPath = (Join-Path $caseDir "out.as")
		LogPath         = (Join-Path $srcParentGuard "child.log")
	}
	$srcUnchanged2 = ([System.IO.File]::ReadAllText($srcParentGuard) -eq "SACRED_SOURCE")
	Add-Result "D1-Install" "Reject file-as-parent of LogPath and preserve SourcePath" (($rFileParent.ExitCode -ne 0) -and $srcUnchanged2) ("exit=$($rFileParent.ExitCode), unchanged=$srcUnchanged2, out=$($rFileParent.Combined)")

	# ========================================================================
	# 3. D1: Path Syntax & Trailing Separators (build_release.ps1)
	# ========================================================================
	$b1Dir = Join-Path $TempRoot "build-d1-ext"
	[System.IO.Directory]::CreateDirectory($b1Dir) | Out-Null
	$r = Invoke-ScriptIsolated -ScriptPath $BuildScript -Params @{ OutputDir = "\\?\$b1Dir" }
	$bExtRej = ($r.ExitCode -ne 0) -and ($r.Combined -match "extended|device|prefix|invalid|unsupported|not allowed|OutputDir")
	Add-Result "D1-Build" "Reject extended-length path \\?\... in OutputDir cleanly" $bExtRej ("exit=$($r.ExitCode), out=$($r.Combined)")

	$r = Invoke-ScriptIsolated -ScriptPath $BuildScript -Params @{ OutputDir = "\\.\NUL" }
	$devRej = ($r.ExitCode -ne 0) -and ($r.Combined -match "device|reserved|invalid|unsupported|not allowed|FileSystem|path")
	Add-Result "D1-Build" "Reject device path \\.\NUL in OutputDir" $devRej ("exit=$($r.ExitCode), out=$($r.Combined)")

	$r = Invoke-ScriptIsolated -ScriptPath $BuildScript -Params @{ OutputDir = "HKCU:\Software" }
	Add-Result "D1-Build" "Reject non-FileSystem provider HKCU:\Software" ($r.ExitCode -ne 0) ("exit=$($r.ExitCode), out=$($r.Combined)")

	$r = Invoke-ScriptIsolated -ScriptPath $BuildScript -Params @{ OutputDir = (Join-Path $TempRoot "out*") }
	$bWcOk = ($r.ExitCode -ne 0) -and ($r.Combined -match "wildcard|invalid|character")
	Add-Result "D1-Build" "Reject wildcard in OutputDir with validation error" $bWcOk ("exit=$($r.ExitCode), out=$($r.Combined)")

	$existingFileForBuild = Join-Path $TempRoot "not_a_dir.txt"
	[System.IO.File]::WriteAllText($existingFileForBuild, "file", [System.Text.UTF8Encoding]::new($false))
	$r = Invoke-ScriptIsolated -ScriptPath $BuildScript -Params @{ OutputDir = "$existingFileForBuild\" }
	$trailFileMsgOk = ($r.ExitCode -ne 0) -and ($r.Combined -match "directory path, not a file|not a directory|file, not a directory") -and ($r.Combined -notmatch "because a file or directory with the same name already exists")
	Add-Result "D1-Build" "Trailing backslash on OutputDir pointing to existing file gives clear file-not-directory error" $trailFileMsgOk ("exit=$($r.ExitCode), out=$($r.Combined)")

	# ========================================================================
	# 4. D2: Reparse Points (Directory Junctions + Optional File Symlink)
	# ========================================================================
	$juncTarget = Join-Path $TempRoot "junc-target"
	$juncLink = Join-Path $TempRoot "junc-link"
	[System.IO.Directory]::CreateDirectory($juncTarget) | Out-Null
	$juncSrcFile = Join-Path $juncTarget "source.as"
	[System.IO.File]::WriteAllText($juncSrcFile, "// junction target source`n", [System.Text.UTF8Encoding]::new($false))

	$prevEap = $ErrorActionPreference
	$ErrorActionPreference = "Continue"
	$mkOutput = cmd /c "mklink /J `"$juncLink`" `"$juncTarget`"" 2>&1
	$mkExit = $LASTEXITCODE
	$ErrorActionPreference = $prevEap
	$juncCreated = ($mkExit -eq 0) -and ([System.IO.Directory]::Exists($juncLink))
	Add-Result "D2-Setup" "Create temp directory junction via mklink /J" $juncCreated ($mkOutput -join " ")

	if ($juncCreated) {
		# Junction at LogPath ancestor
		$caseDir = New-D1Dest
		$r = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
			SourcePath      = $sampleSrc
			DestinationPath = (Join-Path $caseDir "out.as")
			LogPath         = (Join-Path $juncLink "evil.log")
		}
		$noLogLeak = -not (Test-Path -LiteralPath (Join-Path $juncTarget "evil.log"))
		Add-Result "D2-Reparse" "Install rejects junction at LogPath ancestor" (($r.ExitCode -ne 0) -and $noLogLeak) ("exit=$($r.ExitCode), noLeak=$noLogLeak, out=$($r.Combined)")

		# Junction at DestinationPath ancestor
		$caseDir = New-D1Dest
		$r = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
			SourcePath      = $sampleSrc
			DestinationPath = (Join-Path $juncLink "out.as")
			LogPath         = (Join-Path $caseDir "install.log")
		}
		$noDestLeak = -not (Test-Path -LiteralPath (Join-Path $juncTarget "out.as"))
		Add-Result "D2-Reparse" "Install rejects junction at DestinationPath ancestor" (($r.ExitCode -ne 0) -and $noDestLeak) ("exit=$($r.ExitCode), noLeak=$noDestLeak, out=$($r.Combined)")

		# Junction at SourcePath ancestor
		$caseDir = New-D1Dest
		$r = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
			SourcePath      = (Join-Path $juncLink "source.as")
			DestinationPath = (Join-Path $caseDir "out.as")
			LogPath         = (Join-Path $caseDir "install.log")
		}
		Add-Result "D2-Reparse" "Install rejects junction at SourcePath ancestor" ($r.ExitCode -ne 0) ("exit=$($r.ExitCode), out=$($r.Combined)")

		# Junction at build_release OutputDir
		$r = Invoke-ScriptIsolated -ScriptPath $BuildScript -Params @{ OutputDir = $juncLink }
		$noZipLeak = -not (Test-Path -LiteralPath (Join-Path $juncTarget "potplayer-openrouter-translate.zip"))
		Add-Result "D2-Reparse" "Build rejects junction at OutputDir" (($r.ExitCode -ne 0) -and $noZipLeak) ("exit=$($r.ExitCode), noLeak=$noZipLeak, out=$($r.Combined)")
	}

	# Probe optional file symlink support (runs when elevated, e.g. GitHub Actions windows-latest)
	$symTarget = Join-Path $TempRoot "sym-target.as"
	$symLink = Join-Path $TempRoot "sym-link.as"
	[System.IO.File]::WriteAllText($symTarget, "// symlink target`n", [System.Text.UTF8Encoding]::new($false))
	$symCreated = $false
	try {
		New-Item -ItemType SymbolicLink -Path $symLink -Value $symTarget -ErrorAction Stop | Out-Null
		if ([System.IO.File]::Exists($symLink)) {
			$symAttrs = [System.IO.File]::GetAttributes($symLink)
			$symCreated = (($symAttrs -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)
		}
	}
	catch {
		$symCreated = $false
	}

	if ($symCreated) {
		try {
			$caseDir = New-D1Dest
			$rSymSrc = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
				SourcePath      = $symLink
				DestinationPath = (Join-Path $caseDir "out.as")
				LogPath         = (Join-Path $caseDir "install.log")
			}
			Add-Result "D2-Reparse" "Install rejects file symlink at SourcePath" ($rSymSrc.ExitCode -ne 0) ("exit=$($rSymSrc.ExitCode), out=$($rSymSrc.Combined)")

			$caseDir = New-D1Dest
			$rSymDst = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
				SourcePath      = $sampleSrc
				DestinationPath = $symLink
				LogPath         = (Join-Path $caseDir "install.log")
			}
			$symTargetIntactDst = ([System.IO.File]::ReadAllText($symTarget) -eq "// symlink target`n")
			Add-Result "D2-Reparse" "Install rejects file symlink at DestinationPath without modifying target" (
				($rSymDst.ExitCode -ne 0) -and $symTargetIntactDst
			) ("exit=$($rSymDst.ExitCode), intact=$symTargetIntactDst, out=$($rSymDst.Combined)")

			$caseDir = New-D1Dest
			$rSymLog = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
				SourcePath      = $sampleSrc
				DestinationPath = (Join-Path $caseDir "out.as")
				LogPath         = $symLink
			}
			$symTargetIntactLog = ([System.IO.File]::ReadAllText($symTarget) -eq "// symlink target`n")
			Add-Result "D2-Reparse" "Install rejects file symlink at LogPath without modifying target" (
				($rSymLog.ExitCode -ne 0) -and $symTargetIntactLog
			) ("exit=$($rSymLog.ExitCode), intact=$symTargetIntactLog, out=$($rSymLog.Combined)")
		}
		finally {
			if ([System.IO.File]::Exists($symLink)) {
				try { [System.IO.File]::Delete($symLink) } catch {}
			}
		}
	}
	else {
		Write-Host "NOTE [D2-Reparse]: Unprivileged file symlink creation not permitted on this host; directory junction tests covered reparse-point checks."
	}

	# ========================================================================
	# 5. D3: Atomic Replace, Attributes, Early Logging, Build Smoke
	# ========================================================================

	# 5.1 Locked DestinationPath (FileShare::Read -- allows backup read while blocking overwrite, AND FileShare::None)
	$lockDir1 = New-D1Dest
	$lockedDest1 = Join-Path $lockDir1 "SubtitleTranslate - OpenRouter.as"
	[System.IO.File]::WriteAllText($lockedDest1, "ORIGINAL_LOCKED_CONTENT", [System.Text.UTF8Encoding]::new($false))
	$lockStream1 = [System.IO.File]::Open($lockedDest1, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
	try {
		$rLock1 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
			SourcePath      = $sampleSrc
			DestinationPath = $lockedDest1
			LogPath         = (Join-Path $lockDir1 "install.log")
		}
	}
	finally {
		$lockStream1.Close()
		$lockStream1.Dispose()
	}
	$orphanBaks1 = @(Get-ChildItem -LiteralPath $lockDir1 -Force | Where-Object { $_.Name -like "*.bak-codex-*" -or $_.Name -like "*.tmp-codex-*" })
	$origPreserved1 = ([System.IO.File]::ReadAllText($lockedDest1) -eq "ORIGINAL_LOCKED_CONTENT")
	$noRollbackFail1 = ($rLock1.Combined -notmatch "Rollback also failed")
	Add-Result "D3-Atomic" "Read-locked DestinationPath (FileShare::Read) fails cleanly with no orphan backups and no rollback failure" (
		($rLock1.ExitCode -ne 0) -and ($orphanBaks1.Count -eq 0) -and $origPreserved1 -and $noRollbackFail1
	) ("exit=$($rLock1.ExitCode), orphans=$($orphanBaks1.Count), preserved=$origPreserved1, noRollbackFail=$noRollbackFail1, out=$($rLock1.Combined)")

	$lockDir2 = New-D1Dest
	$lockedDest2 = Join-Path $lockDir2 "SubtitleTranslate - OpenRouter.as"
	[System.IO.File]::WriteAllText($lockedDest2, "ORIGINAL_LOCKED_CONTENT_2", [System.Text.UTF8Encoding]::new($false))
	$lockStream2 = [System.IO.File]::Open($lockedDest2, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::None)
	try {
		$rLock2 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
			SourcePath      = $sampleSrc
			DestinationPath = $lockedDest2
			LogPath         = (Join-Path $lockDir2 "install.log")
		}
	}
	finally {
		$lockStream2.Close()
		$lockStream2.Dispose()
	}
	$orphanBaks2 = @(Get-ChildItem -LiteralPath $lockDir2 -Force | Where-Object { $_.Name -like "*.bak-codex-*" -or $_.Name -like "*.tmp-codex-*" })
	$origPreserved2 = ([System.IO.File]::ReadAllText($lockedDest2) -eq "ORIGINAL_LOCKED_CONTENT_2")
	$noRollbackFail2 = ($rLock2.Combined -notmatch "Rollback also failed")
	Add-Result "D3-Atomic" "Exclusively-locked DestinationPath (FileShare::None) fails cleanly with no orphan backups and no rollback failure" (
		($rLock2.ExitCode -ne 0) -and ($orphanBaks2.Count -eq 0) -and $origPreserved2 -and $noRollbackFail2
	) ("exit=$($rLock2.ExitCode), orphans=$($orphanBaks2.Count), preserved=$origPreserved2, noRollbackFail=$noRollbackFail2, out=$($rLock2.Combined)")

	# 5.2 ReadOnly on existing $zipPath -> build_release replaces cleanly
	$roBuildDir = Join-Path $TempRoot "build-ro"
	[System.IO.Directory]::CreateDirectory($roBuildDir) | Out-Null
	$roZip = Join-Path $roBuildDir "potplayer-openrouter-translate.zip"
	[System.IO.File]::WriteAllText($roZip, "old zip", [System.Text.UTF8Encoding]::new($false))
	[System.IO.File]::SetAttributes($roZip, [System.IO.FileAttributes]::ReadOnly)
	$rRoBuild = Invoke-ScriptIsolated -ScriptPath $BuildScript -Params @{ OutputDir = $roBuildDir }
	Add-Result "D3-Attributes" "Build replaces existing ReadOnly zip cleanly" ($rRoBuild.ExitCode -eq 0) ("exit=$($rRoBuild.ExitCode), out=$($rRoBuild.Combined)")

	# 5.3 ReadOnly on existing $DestinationPath -> installer replaces cleanly
	$roInstDir = New-D1Dest
	$roDest = Join-Path $roInstDir "SubtitleTranslate - OpenRouter.as"
	[System.IO.File]::WriteAllText($roDest, "old readonly", [System.Text.UTF8Encoding]::new($false))
	[System.IO.File]::SetAttributes($roDest, [System.IO.FileAttributes]::ReadOnly)
	$rRoInst = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = $roDest
		LogPath         = (Join-Path $roInstDir "install.log")
	}
	$roReplaced = ($rRoInst.ExitCode -eq 0) -and ([System.IO.File]::ReadAllText($roDest) -eq "// sample source`n")
	Add-Result "D3-Attributes" "Install replaces existing ReadOnly DestinationPath cleanly" $roReplaced ("exit=$($rRoInst.ExitCode), out=$($rRoInst.Combined)")

	# 5.4 Hidden on existing $zipPath -> refused cleanly without ItemNotFoundException
	$hidBuildDir = Join-Path $TempRoot "build-hidden"
	[System.IO.Directory]::CreateDirectory($hidBuildDir) | Out-Null
	$hidZip = Join-Path $hidBuildDir "potplayer-openrouter-translate.zip"
	[System.IO.File]::WriteAllText($hidZip, "HIDDEN_ZIP_GUARD", [System.Text.UTF8Encoding]::new($false))
	[System.IO.File]::SetAttributes($hidZip, [System.IO.FileAttributes]::Hidden)
	$rHidBuild = Invoke-ScriptIsolated -ScriptPath $BuildScript -Params @{ OutputDir = $hidBuildDir }
	$hidZipGuard = ([System.IO.File]::ReadAllText($hidZip) -eq "HIDDEN_ZIP_GUARD")
	$noNotFound1 = ($rHidBuild.Combined -notmatch "ItemNotFound|Cannot find path")
	Add-Result "D3-Attributes" "Build refuses existing Hidden zip cleanly without ItemNotFoundException" (
		($rHidBuild.ExitCode -ne 0) -and $hidZipGuard -and $noNotFound1
	) ("exit=$($rHidBuild.ExitCode), guard=$hidZipGuard, noNotFound=$noNotFound1, out=$($rHidBuild.Combined)")

	# 5.5 Hidden on existing $DestinationPath -> refused cleanly without ItemNotFoundException
	$hidInstDir = New-D1Dest
	$hidDest = Join-Path $hidInstDir "SubtitleTranslate - OpenRouter.as"
	[System.IO.File]::WriteAllText($hidDest, "HIDDEN_DEST_GUARD", [System.Text.UTF8Encoding]::new($false))
	[System.IO.File]::SetAttributes($hidDest, [System.IO.FileAttributes]::Hidden)
	$rHidDest = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = $hidDest
		LogPath         = (Join-Path $hidInstDir "install.log")
	}
	$hidDestGuard = ([System.IO.File]::ReadAllText($hidDest) -eq "HIDDEN_DEST_GUARD")
	$noNotFound2 = ($rHidDest.Combined -notmatch "ItemNotFound|Cannot find path")
	Add-Result "D3-Attributes" "Install refuses existing Hidden DestinationPath cleanly without ItemNotFoundException" (
		($rHidDest.ExitCode -ne 0) -and $hidDestGuard -and $noNotFound2
	) ("exit=$($rHidDest.ExitCode), guard=$hidDestGuard, noNotFound=$noNotFound2, out=$($rHidDest.Combined)")

	# 5.6 Hidden on existing $LogPath -> refused cleanly
	$hidLogDir = New-D1Dest
	$hidLog = Join-Path $hidLogDir "install.log"
	[System.IO.File]::WriteAllText($hidLog, "HIDDEN_LOG_GUARD", [System.Text.UTF8Encoding]::new($false))
	[System.IO.File]::SetAttributes($hidLog, [System.IO.FileAttributes]::Hidden)
	$rHidLog = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = (Join-Path $hidLogDir "out.as")
		LogPath         = $hidLog
	}
	$hidLogGuard = ([System.IO.File]::ReadAllText($hidLog) -eq "HIDDEN_LOG_GUARD")
	Add-Result "D3-Attributes" "Install refuses existing Hidden LogPath cleanly" (
		($rHidLog.ExitCode -ne 0) -and $hidLogGuard
	) ("exit=$($rHidLog.ExitCode), guard=$hidLogGuard, out=$($rHidLog.Combined)")

	# 5.7 ReadOnly on existing $LogPath -> refused cleanly
	$roLogDir = New-D1Dest
	$roLog = Join-Path $roLogDir "install.log"
	[System.IO.File]::WriteAllText($roLog, "READONLY_LOG_GUARD", [System.Text.UTF8Encoding]::new($false))
	[System.IO.File]::SetAttributes($roLog, [System.IO.FileAttributes]::ReadOnly)
	$rRoLog = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = (Join-Path $roLogDir "out.as")
		LogPath         = $roLog
	}
	$roLogGuard = ([System.IO.File]::ReadAllText($roLog) -eq "READONLY_LOG_GUARD")
	Add-Result "D3-Attributes" "Install refuses existing ReadOnly LogPath cleanly" (
		($rRoLog.ExitCode -ne 0) -and $roLogGuard
	) ("exit=$($rRoLog.ExitCode), guard=$roLogGuard, out=$($rRoLog.Combined)")

	# 5.8 Hidden on existing $SourcePath -> refused cleanly
	$hidSrcDir = New-D1Dest
	$hidSrc = Join-Path $hidSrcDir "hidden_src.as"
	[System.IO.File]::WriteAllText($hidSrc, "// hidden src`n", [System.Text.UTF8Encoding]::new($false))
	[System.IO.File]::SetAttributes($hidSrc, [System.IO.FileAttributes]::Hidden)
	$rHidSrc = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $hidSrc
		DestinationPath = (Join-Path $hidSrcDir "out.as")
		LogPath         = (Join-Path $hidSrcDir "install.log")
	}
	$hidSrcRej = ($rHidSrc.ExitCode -ne 0) -and ($rHidSrc.Combined -match "hidden|system|attribute|refus|unsupported|not allowed")
	Add-Result "D3-Attributes" "Install refuses Hidden SourcePath cleanly" $hidSrcRej ("exit=$($rHidSrc.ExitCode), out=$($rHidSrc.Combined)")

	# 5.9 Early logging on early failures
	$earlyDir = New-D1Dest
	$earlyLog1 = Join-Path $earlyDir "early1.log"
	$rEarly1 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = ""
		LogPath         = $earlyLog1
	}
	$log1Ok = ($rEarly1.ExitCode -ne 0) -and (Test-Path -LiteralPath $earlyLog1 -PathType Leaf) -and ((Get-Content -LiteralPath $earlyLog1 -First 1) -eq "ERROR")
	Add-Result "D3-EarlyLog" "Early failure (DestinationPath='') writes ERROR to LogPath" $log1Ok ("exit=$($rEarly1.ExitCode), exists=$(Test-Path -LiteralPath $earlyLog1), out=$($rEarly1.Combined)")

	$earlyLog2 = Join-Path $earlyDir "early2.log"
	$rEarly2 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "Registry::HKLM\Software"
		DestinationPath = (Join-Path $earlyDir "out.as")
		LogPath         = $earlyLog2
	}
	$log2Ok = ($rEarly2.ExitCode -ne 0) -and (Test-Path -LiteralPath $earlyLog2 -PathType Leaf) -and ((Get-Content -LiteralPath $earlyLog2 -First 1) -eq "ERROR")
	Add-Result "D3-EarlyLog" "Early failure (SourcePath=Registry::HKLM\Software) writes ERROR to LogPath" $log2Ok ("exit=$($rEarly2.ExitCode), exists=$(Test-Path -LiteralPath $earlyLog2), out=$($rEarly2.Combined)")

	# 5.10 build_release.ps1 smoke test with [brackets] in OutputDir + zip entry check + replacement
	$bracketDir = Join-Path $TempRoot "release [v1] out"
	$rSmoke1 = Invoke-ScriptIsolated -ScriptPath $BuildScript -Params @{ OutputDir = $bracketDir }
	$smokeZip = Join-Path $bracketDir "potplayer-openrouter-translate.zip"
	[string[]]$expectedEntries = @(
		"LICENSE",
		"README.ko.md",
		"README.md",
		"SubtitleTranslate - OpenRouter.as",
		"build_release.ps1",
		"install_openrouter_translator.ps1"
	)
	[System.Array]::Sort($expectedEntries, [System.StringComparer]::Ordinal)

	$smoke1Ok = $false
	$smoke1Detail = "exit=$($rSmoke1.ExitCode), out=$($rSmoke1.Combined)"
	if ($rSmoke1.ExitCode -eq 0 -and (Test-Path -LiteralPath $smokeZip -PathType Leaf)) {
		Add-Type -AssemblyName System.IO.Compression
		Add-Type -AssemblyName System.IO.Compression.FileSystem
		$hashIssues = @()
		$sha256 = [System.Security.Cryptography.SHA256]::Create()
		$arch = [System.IO.Compression.ZipFile]::OpenRead($smokeZip)
		try {
			[string[]]$actualEntries = @($arch.Entries | ForEach-Object { $_.FullName })
			foreach ($entry in $arch.Entries) {
				$sourceFile = Join-Path -Path $RepoDir -ChildPath $entry.FullName
				if (-not (Test-Path -LiteralPath $sourceFile -PathType Leaf)) {
					$hashIssues += "missing-source:$($entry.FullName)"
					continue
				}
				$expectedHash = Get-Sha256 -Path $sourceFile
				$stream = $entry.Open()
				try {
					$entryHash = [System.BitConverter]::ToString($sha256.ComputeHash($stream)).Replace("-", "")
				}
				finally {
					$stream.Dispose()
				}
				if ($entryHash -ine $expectedHash) {
					$hashIssues += "mismatch:$($entry.FullName)"
				}
			}
		}
		finally {
			$arch.Dispose()
			$sha256.Dispose()
		}
		[System.Array]::Sort($actualEntries, [System.StringComparer]::Ordinal)
		$entriesMatch = ($actualEntries.Length -eq $expectedEntries.Length)
		if ($entriesMatch) {
			for ($i = 0; $i -lt $expectedEntries.Length; $i++) {
				if ($actualEntries[$i] -cne $expectedEntries[$i]) {
					$entriesMatch = $false
					break
				}
			}
		}
		$leftovers = @(Get-ChildItem -LiteralPath $bracketDir -Force | Where-Object { $_.Name -ne "potplayer-openrouter-translate.zip" })
		if ($entriesMatch -and ($leftovers.Count -eq 0) -and ($hashIssues.Count -eq 0)) {
			$smoke1Ok = $true
		}
		else {
			$smoke1Detail = "entries=[$($actualEntries -join ', ')], leftovers=$($leftovers.Count), hashIssues=[$($hashIssues -join ', ')]"
		}
	}
	Add-Result "D3-BuildSmoke" "Build succeeds in [brackets] OutputDir with exact 6 entries, SHA-256 digests, and no temp leftovers" $smoke1Ok $smoke1Detail

	# Second run on same [brackets] dir to test existing-zip replacement & temp cleanup
	$rSmoke2 = Invoke-ScriptIsolated -ScriptPath $BuildScript -Params @{ OutputDir = $bracketDir }
	$smoke2Ok = $false
	$smoke2Detail = "exit=$($rSmoke2.ExitCode), out=$($rSmoke2.Combined)"
	if ($rSmoke2.ExitCode -eq 0 -and (Test-Path -LiteralPath $smokeZip -PathType Leaf)) {
		$leftovers2 = @(Get-ChildItem -LiteralPath $bracketDir -Force | Where-Object { $_.Name -ne "potplayer-openrouter-translate.zip" })
		$smoke2Ok = ($leftovers2.Count -eq 0)
		if (-not $smoke2Ok) { $smoke2Detail = "leftovers=$($leftovers2.Count)" }
	}
	Add-Result "D3-BuildSmoke" "Build replaces existing zip in [brackets] OutputDir cleanly with no leftovers" $smoke2Ok $smoke2Detail

	# ========================================================================
	# 6. Adversarial Diff Review Regressions
	# ========================================================================

	# 6.1 Premature $logPathValidated = $true collision protection
	$collDir1 = New-D1Dest
	$collDest1 = Join-Path $collDir1 "guarded_dest.as"
	[System.IO.File]::WriteAllText($collDest1, "GUARD_DEST_COLLISION", [System.Text.UTF8Encoding]::new($false))
	$rColl1 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "Registry::HKLM"
		DestinationPath = $collDest1
		LogPath         = $collDest1
	}
	$coll1Intact = ([System.IO.File]::ReadAllText($collDest1) -eq "GUARD_DEST_COLLISION")
	Add-Result "Adv-LogCollision" "Early failure with LogPath==DestinationPath fails without overwriting DestinationPath" (
		($rColl1.ExitCode -ne 0) -and $coll1Intact
	) ("exit=$($rColl1.ExitCode), intact=$coll1Intact, out=$($rColl1.Combined)")

	$collDir2 = New-D1Dest
	$collSrc2 = Join-Path $collDir2 "guarded_src.as"
	[System.IO.File]::WriteAllText($collSrc2, "GUARD_SRC_COLLISION", [System.Text.UTF8Encoding]::new($false))
	$rColl2 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "\\?\$collSrc2"
		DestinationPath = (Join-Path $collDir2 "out.as")
		LogPath         = $collSrc2
	}
	$coll2Intact = ([System.IO.File]::ReadAllText($collSrc2) -eq "GUARD_SRC_COLLISION")
	Add-Result "Adv-LogCollision" "Early failure with SourcePath=\\?\<file> and LogPath==<file> fails without overwriting SourcePath" (
		($rColl2.ExitCode -ne 0) -and $coll2Intact
	) ("exit=$($rColl2.ExitCode), intact=$coll2Intact, out=$($rColl2.Combined)")

	# 6.2 ReadOnly $SourcePath upgrade over existing $DestinationPath
	$roSrcDir = New-D1Dest
	$roSrcFile = Join-Path $roSrcDir "readonly_src.as"
	$roSrcDest = Join-Path $roSrcDir "SubtitleTranslate - OpenRouter.as"
	$roSrcLog = Join-Path $roSrcDir "install.log"
	[System.IO.File]::WriteAllText($roSrcFile, "// readonly source v2`n", [System.Text.UTF8Encoding]::new($false))
	[System.IO.File]::SetAttributes($roSrcFile, [System.IO.FileAttributes]::ReadOnly)
	[System.IO.File]::WriteAllText($roSrcDest, "// previous dest v1`n", [System.Text.UTF8Encoding]::new($false))
	$rRoSrc = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $roSrcFile
		DestinationPath = $roSrcDest
		LogPath         = $roSrcLog
	}
	$roSrcBackups = @(Get-ChildItem -LiteralPath $roSrcDir -Force | Where-Object { $_.Name -like "SubtitleTranslate - OpenRouter.as.bak-codex-*" })
	$roSrcUpdated = ([System.IO.File]::ReadAllText($roSrcDest) -eq "// readonly source v2`n")
	$roSrcBakValid = ($roSrcBackups.Count -eq 1) -and ([System.IO.File]::ReadAllText($roSrcBackups[0].FullName) -eq "// previous dest v1`n")
	Add-Result "Adv-ReadOnlySrc" "Install upgrades existing DestinationPath from ReadOnly SourcePath and creates backup cleanly" (
		($rRoSrc.ExitCode -eq 0) -and $roSrcUpdated -and $roSrcBakValid
	) ("exit=$($rRoSrc.ExitCode), updated=$roSrcUpdated, backups=$($roSrcBackups.Count), bakValid=$roSrcBakValid, out=$($rRoSrc.Combined)")

	# 6.3 Drive-relative dot path in build_release.ps1 (stays strictly under $TempRoot because child WorkingDirectory = $BaseTemp)
	$tempDrive = [System.IO.Path]::GetPathRoot($TempRoot).Substring(0, 2)
	$tempLeaf = [System.IO.Path]::GetFileName($TempRoot)
	$driveRelOut = "$tempDrive.\$tempLeaf\drive-rel-out"
	$expectedRelZip = Join-Path $TempRoot "drive-rel-out\potplayer-openrouter-translate.zip"
	$rDriveRel = Invoke-ScriptIsolated -ScriptPath $BuildScript -Params @{ OutputDir = $driveRelOut }
	$driveRelOk = ($rDriveRel.ExitCode -eq 0) -and (Test-Path -LiteralPath $expectedRelZip -PathType Leaf)
	Add-Result "Adv-DriveRel" "Build succeeds with drive-relative dot path ($driveRelOut)" $driveRelOk ("exit=$($rDriveRel.ExitCode), zipExists=$(Test-Path -LiteralPath $expectedRelZip), out=$($rDriveRel.Combined)")

	# 6.4 Windows reserved device name variants (CON .as, COM<U+00B9>.as, CONIN$.as, CONOUT$.as)
	$reservedVariants = @(
		@("CON .as", "CON .as"),
		@("COM1-superscript.as (COM\u00B9.as)", ("COM" + [char]0x00B9 + ".as")),
		@("CONIN$.as", "CONIN$.as"),
		@("CONOUT$.as", "CONOUT$.as")
	)
	foreach ($rv in $reservedVariants) {
		$rvLabel = $rv[0]
		$rvName = $rv[1]
		$caseDir = New-D1Dest
		$rRv = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
			SourcePath      = $sampleSrc
			DestinationPath = (Join-Path $caseDir $rvName)
			LogPath         = (Join-Path $caseDir "install.log")
		}
		$rvRejected = ($rRv.ExitCode -ne 0) -and ($rRv.Combined -match "reserved|device|invalid|unsupported|not allowed")
		Add-Result "Adv-ReservedDevice" "Install rejects reserved device variant '$rvLabel' upfront" $rvRejected ("exit=$($rRv.ExitCode), out=$($rRv.Combined)")
	}

	# 6.5 Final delta collision regressions: drive-relative (Set-Location != CurrentDirectory) & FileSystem:: provider-qualified
	$deltaDir1 = New-D1Dest
	$deltaTarget1 = Join-Path $deltaDir1 "target.as"
	[System.IO.File]::WriteAllText($deltaTarget1, "GUARD_DRIVE_REL_TARGET", [System.Text.UTF8Encoding]::new($false))
	$deltaDrive1 = [System.IO.Path]::GetPathRoot($deltaDir1).Substring(0, 2)
	$rDelta1 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "${deltaDrive1}target.as\"
		DestinationPath = (Join-Path $deltaDir1 "out.as")
		LogPath         = "target.as"
	} -SetLocation $deltaDir1
	$delta1Intact = ([System.IO.File]::ReadAllText($deltaTarget1) -eq "GUARD_DRIVE_REL_TARGET")
	Add-Result "Delta-LogCollision" "Drive-relative ${deltaDrive1}target.as\ vs LogPath 'target.as' (Set-Location != CurrentDirectory) fails without overwriting target" (
		($rDelta1.ExitCode -ne 0) -and $delta1Intact
	) ("exit=$($rDelta1.ExitCode), intact=$delta1Intact, out=$($rDelta1.Combined)")

	$deltaDir2 = New-D1Dest
	$deltaTarget2 = Join-Path $deltaDir2 "target_fs.as"
	[System.IO.File]::WriteAllText($deltaTarget2, "GUARD_FS_PROVIDER_1", [System.Text.UTF8Encoding]::new($false))
	$rDelta2 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "FileSystem::$deltaTarget2"
		DestinationPath = (Join-Path $deltaDir2 "out.as")
		LogPath         = $deltaTarget2
	}
	$delta2Intact = ([System.IO.File]::ReadAllText($deltaTarget2) -eq "GUARD_FS_PROVIDER_1")
	Add-Result "Delta-LogCollision" "Provider-qualified FileSystem::<target> vs LogPath <target> fails without overwriting target" (
		($rDelta2.ExitCode -ne 0) -and $delta2Intact
	) ("exit=$($rDelta2.ExitCode), intact=$delta2Intact, out=$($rDelta2.Combined)")

	$deltaDir3 = New-D1Dest
	$deltaTarget3 = Join-Path $deltaDir3 "target_fs_trail.as"
	[System.IO.File]::WriteAllText($deltaTarget3, "GUARD_FS_PROVIDER_2", [System.Text.UTF8Encoding]::new($false))
	$rDelta3 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "FileSystem::$deltaTarget3\"
		DestinationPath = (Join-Path $deltaDir3 "out.as")
		LogPath         = $deltaTarget3
	}
	$delta3Intact = ([System.IO.File]::ReadAllText($deltaTarget3) -eq "GUARD_FS_PROVIDER_2")
	Add-Result "Delta-LogCollision" "Provider-qualified FileSystem::<target>\ vs LogPath <target> fails without overwriting target" (
		($rDelta3.ExitCode -ne 0) -and $delta3Intact
	) ("exit=$($rDelta3.ExitCode), intact=$delta3Intact, out=$($rDelta3.Combined)")

	# ========================================================================
	# 7. S5: Windows 8.3 Short-Filename (SFN) Collision Protection
	# ========================================================================
	$sfnDir = New-D1Dest
	$sfnLongFile = Join-Path $sfnDir "SubtitleTranslate - OpenRouter Long Name.as"
	[System.IO.File]::WriteAllText($sfnLongFile, "S5_SFN_GUARD_CONTENT", [System.Text.UTF8Encoding]::new($false))

	$prevEap = $ErrorActionPreference
	$ErrorActionPreference = "Continue"
	$sfnShortFile = @(cmd /c "for %I in (`"$sfnLongFile`") do @echo %~sI" 2>$null | Select-Object -First 1) -join ""
	$ErrorActionPreference = $prevEap
	$sfnShortFile = $sfnShortFile.Trim()

	if (-not [string]::IsNullOrWhiteSpace($sfnShortFile) -and -not [System.StringComparer]::OrdinalIgnoreCase.Equals($sfnShortFile, $sfnLongFile)) {
		# 7.1 LogPath (8.3 short) colliding with SourcePath (long)
		$rSfn1 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
			SourcePath      = $sfnLongFile
			DestinationPath = (Join-Path $sfnDir "out1.as")
			LogPath         = $sfnShortFile
		}
		$sfn1Intact = ([System.IO.File]::ReadAllText($sfnLongFile) -eq "S5_SFN_GUARD_CONTENT")
		Add-Result "S5-SFN" "Reject LogPath (8.3 short) colliding with SourcePath (long) without modifying file" (
			($rSfn1.ExitCode -ne 0) -and $sfn1Intact
		) ("exit=$($rSfn1.ExitCode), intact=$sfn1Intact, short=$sfnShortFile, out=$($rSfn1.Combined)")

		# 7.2 LogPath (8.3 short) colliding with DestinationPath (long)
		$rSfn2 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
			SourcePath      = $sampleSrc
			DestinationPath = $sfnLongFile
			LogPath         = $sfnShortFile
		}
		$sfn2Intact = ([System.IO.File]::ReadAllText($sfnLongFile) -eq "S5_SFN_GUARD_CONTENT")
		Add-Result "S5-SFN" "Reject LogPath (8.3 short) colliding with DestinationPath (long) without modifying file" (
			($rSfn2.ExitCode -ne 0) -and $sfn2Intact
		) ("exit=$($rSfn2.ExitCode), intact=$sfn2Intact, short=$sfnShortFile, out=$($rSfn2.Combined)")

		# 7.3 DestinationPath (8.3 short) colliding with SourcePath (long)
		$rSfn3 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
			SourcePath      = $sfnLongFile
			DestinationPath = $sfnShortFile
			LogPath         = (Join-Path $sfnDir "install3.log")
		}
		$sfn3Intact = ([System.IO.File]::ReadAllText($sfnLongFile) -eq "S5_SFN_GUARD_CONTENT")
		Add-Result "S5-SFN" "Reject DestinationPath (8.3 short) colliding with SourcePath (long) without modifying file" (
			($rSfn3.ExitCode -ne 0) -and $sfn3Intact
		) ("exit=$($rSfn3.ExitCode), intact=$sfn3Intact, short=$sfnShortFile, out=$($rSfn3.Combined)")

		# 7.4 Best-effort collision path: SourcePath \\?\<shortPath> vs LogPath <longPath>
		$rSfn4 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
			SourcePath      = "\\?\$sfnShortFile"
			DestinationPath = (Join-Path $sfnDir "out4.as")
			LogPath         = $sfnLongFile
		}
		$sfn4Intact = ([System.IO.File]::ReadAllText($sfnLongFile) -eq "S5_SFN_GUARD_CONTENT")
		Add-Result "S5-SFN" "Reject early-fail SourcePath=\\?\<short> colliding with LogPath (long) without modifying file" (
			($rSfn4.ExitCode -ne 0) -and $sfn4Intact
		) ("exit=$($rSfn4.ExitCode), intact=$sfn4Intact, short=$sfnShortFile, out=$($rSfn4.Combined)")
	}
	else {
		Write-Host "NOTE [S5-SFN]: 8.3 short filenames are disabled on this volume; skipping SFN collision assertions."
	}

	# ========================================================================
	# 8. Round 5 Defect #2: Provider-Qualified Extended-Path Log Collision
	# ========================================================================
	$r5Dir1 = New-D1Dest
	$r5Target1 = Join-Path $r5Dir1 "r5_target1.as"
	[System.IO.File]::WriteAllText($r5Target1, "R5_GUARD_PROVIDER_EXT_1", [System.Text.UTF8Encoding]::new($false))
	$rR5_1 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "FileSystem::\\?\$r5Target1"
		DestinationPath = (Join-Path $r5Dir1 "out.as")
		LogPath         = $r5Target1
	}
	$r5Intact1 = ([System.IO.File]::ReadAllText($r5Target1) -eq "R5_GUARD_PROVIDER_EXT_1")
	Add-Result "R5-Defect2" "SourcePath FileSystem::\\?\<target> vs LogPath <target> exits non-zero without overwriting target" (
		($rR5_1.ExitCode -ne 0) -and $r5Intact1
	) ("exit=$($rR5_1.ExitCode), intact=$r5Intact1, out=$($rR5_1.Combined)")

	$r5Dir2 = New-D1Dest
	$r5Target2 = Join-Path $r5Dir2 "r5_target2.as"
	[System.IO.File]::WriteAllText($r5Target2, "R5_GUARD_PROVIDER_EXT_2", [System.Text.UTF8Encoding]::new($false))
	$rR5_2 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "Microsoft.PowerShell.Core\FileSystem::\\?\$r5Target2"
		DestinationPath = (Join-Path $r5Dir2 "out.as")
		LogPath         = $r5Target2
	}
	$r5Intact2 = ([System.IO.File]::ReadAllText($r5Target2) -eq "R5_GUARD_PROVIDER_EXT_2")
	Add-Result "R5-Defect2" "SourcePath Microsoft.PowerShell.Core\FileSystem::\\?\<target> vs LogPath <target> exits non-zero without overwriting target" (
		($rR5_2.ExitCode -ne 0) -and $r5Intact2
	) ("exit=$($rR5_2.ExitCode), intact=$r5Intact2, out=$($rR5_2.Combined)")

	$r5Dir3 = New-D1Dest
	$r5Target3 = Join-Path $r5Dir3 "r5_target3.as"
	[System.IO.File]::WriteAllText($r5Target3, "R5_GUARD_PROVIDER_EXT_3", [System.Text.UTF8Encoding]::new($false))
	$rR5_3 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "FileSystem:://?/$r5Target3"
		DestinationPath = (Join-Path $r5Dir3 "out.as")
		LogPath         = $r5Target3
	}
	$r5Intact3 = ([System.IO.File]::ReadAllText($r5Target3) -eq "R5_GUARD_PROVIDER_EXT_3")
	Add-Result "R5-Defect2" "SourcePath FileSystem:://?/<target> vs LogPath <target> exits non-zero without overwriting target" (
		($rR5_3.ExitCode -ne 0) -and $r5Intact3
	) ("exit=$($rR5_3.ExitCode), intact=$r5Intact3, out=$($rR5_3.Combined)")

	$r5Dir4 = New-D1Dest
	$r5Target4 = Join-Path $r5Dir4 "r5_target4.as"
	[System.IO.File]::WriteAllText($r5Target4, "R5_GUARD_PROVIDER_EXT_4", [System.Text.UTF8Encoding]::new($false))
	$rR5_4 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = "FileSystem::\\?\$r5Target4"
		LogPath         = $r5Target4
	}
	$r5Intact4 = ([System.IO.File]::ReadAllText($r5Target4) -eq "R5_GUARD_PROVIDER_EXT_4")
	Add-Result "R5-Defect2" "DestinationPath FileSystem::\\?\<target> vs LogPath <target> exits non-zero without overwriting target" (
		($rR5_4.ExitCode -ne 0) -and $r5Intact4
	) ("exit=$($rR5_4.ExitCode), intact=$r5Intact4, out=$($rR5_4.Combined)")

	# 8.5 Round 5 Pre-Push Review Defect #1: relative FileSystem:: under Set-Location != CurrentDirectory
	$r5RelDir1 = New-D1Dest
	$r5RelTarget1 = Join-Path $r5RelDir1 "target.as"
	[System.IO.File]::WriteAllText($r5RelTarget1, "R5_GUARD_REL_FS_1", [System.Text.UTF8Encoding]::new($false))
	$rR5Rel1 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "FileSystem::target.as"
		DestinationPath = "out.as"
		LogPath         = "target.as"
	} -SetLocation $r5RelDir1
	$r5RelIntact1 = ([System.IO.File]::ReadAllText($r5RelTarget1) -eq "R5_GUARD_REL_FS_1")
	Add-Result "R5-Review-D1" "Relative FileSystem::target.as vs LogPath target.as under Set-Location mismatch fails without overwriting target" (
		($rR5Rel1.ExitCode -ne 0) -and $r5RelIntact1
	) ("exit=$($rR5Rel1.ExitCode), intact=$r5RelIntact1, out=$($rR5Rel1.Combined)")

	$r5RelDir2 = New-D1Dest
	$r5RelTarget2 = Join-Path $r5RelDir2 "target.as"
	[System.IO.File]::WriteAllText($r5RelTarget2, "R5_GUARD_REL_FS_2", [System.Text.UTF8Encoding]::new($false))
	$rR5Rel2 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "Microsoft.PowerShell.Core\FileSystem::target.as"
		DestinationPath = "out.as"
		LogPath         = "target.as"
	} -SetLocation $r5RelDir2
	$r5RelIntact2 = ([System.IO.File]::ReadAllText($r5RelTarget2) -eq "R5_GUARD_REL_FS_2")
	Add-Result "R5-Review-D1" "Relative Microsoft.PowerShell.Core\FileSystem::target.as vs LogPath target.as under Set-Location mismatch fails without overwriting target" (
		($rR5Rel2.ExitCode -ne 0) -and $r5RelIntact2
	) ("exit=$($rR5Rel2.ExitCode), intact=$r5RelIntact2, out=$($rR5Rel2.Combined)")

	# 8.6 Round 5 Pre-Push Review Defect #5: \\.\UNC\ rejected as UNC (never stripped to relative UNC\...)
	$r5UncDir1 = New-D1Dest
	$r5UncLog1 = Join-Path $r5UncDir1 "UNC\server\share\target.as"
	$rR5Unc1 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "FileSystem::\\.\UNC\server\share\target.as"
		DestinationPath = (Join-Path $r5UncDir1 "out.as")
		LogPath         = $r5UncLog1
	} -SetLocation $r5UncDir1
	$r5UncLog1Ok = ($rR5Unc1.ExitCode -ne 0) -and (Test-Path -LiteralPath $r5UncLog1 -PathType Leaf) -and ((Get-Content -LiteralPath $r5UncLog1 -First 1) -eq "ERROR")
	Add-Result "R5-Review-D5" "SourcePath FileSystem::\\.\UNC\server\share\target.as fails cleanly and writes ERROR to UNC\server\share\target.as without false collision" $r5UncLog1Ok (
		"exit=$($rR5Unc1.ExitCode), logExists=$(Test-Path -LiteralPath $r5UncLog1), out=$($rR5Unc1.Combined)"
	)

	$r5UncDir2 = New-D1Dest
	$r5UncLog2 = Join-Path $r5UncDir2 "UNC\server\share\target.as"
	$rR5Unc2 = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "\\.\UNC\server\share\target.as"
		DestinationPath = (Join-Path $r5UncDir2 "out.as")
		LogPath         = $r5UncLog2
	} -SetLocation $r5UncDir2
	$r5UncLog2Ok = ($rR5Unc2.ExitCode -ne 0) -and (Test-Path -LiteralPath $r5UncLog2 -PathType Leaf) -and ((Get-Content -LiteralPath $r5UncLog2 -First 1) -eq "ERROR")
	Add-Result "R5-Review-D5" "SourcePath \\.\UNC\server\share\target.as fails cleanly and writes ERROR to UNC\server\share\target.as without false collision" $r5UncLog2Ok (
		"exit=$($rR5Unc2.ExitCode), logExists=$(Test-Path -LiteralPath $r5UncLog2), out=$($rR5Unc2.Combined)"
	)

	# ========================================================================
	# 9. Round 6: Best-Effort Collision Hardening, File Ancestors, Rollback
	# ========================================================================

	$r6 = New-R6CaseTarget
	$r6AdsAlias = $r6.Target + ":ads"
	Invoke-R6CollisionCase -Label "Drive ADS target.as:ads" -AliasKind "SourcePath" -AliasPath $r6AdsAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir
	Invoke-R6CollisionCase -Label "Drive ADS target.as:ads" -AliasKind "DestinationPath" -AliasPath $r6AdsAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir

	$r6 = New-R6CaseTarget
	$r6ExtAdsAlias = "\\?\" + $r6.Target + ":ads"
	Invoke-R6CollisionCase -Label "Extended prefix + ADS \\?\<target>:ads" -AliasKind "SourcePath" -AliasPath $r6ExtAdsAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir
	Invoke-R6CollisionCase -Label "Extended prefix + ADS \\?\<target>:ads" -AliasKind "DestinationPath" -AliasPath $r6ExtAdsAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir

	$r6 = New-R6CaseTarget
	$r6FsAdsAlias = "FileSystem::" + $r6.Target + ":ads"
	Invoke-R6CollisionCase -Label "Provider + ADS FileSystem::<target>:ads" -AliasKind "SourcePath" -AliasPath $r6FsAdsAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir
	Invoke-R6CollisionCase -Label "Provider + ADS FileSystem::<target>:ads" -AliasKind "DestinationPath" -AliasPath $r6FsAdsAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir

	$r6 = New-R6CaseTarget
	$r6TempRootLiteral = $TempRoot.Replace("'", "''")
	$r6MyDrvPrelude = "New-PSDrive -Name MYDRV -PSProvider FileSystem -Root '$r6TempRootLiteral' -Scope Global | Out-Null"
	$r6MyDrvAlias = "MYDRV:" + $r6.Target.Substring($TempRoot.Length) + ":ads"
	Invoke-R6CollisionCase -Label "PSDrive + ADS MYDRV:\...\target.as:ads" -AliasKind "SourcePath" -AliasPath $r6MyDrvAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir -Prelude $r6MyDrvPrelude
	Invoke-R6CollisionCase -Label "PSDrive + ADS MYDRV:\...\target.as:ads" -AliasKind "DestinationPath" -AliasPath $r6MyDrvAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir -Prelude $r6MyDrvPrelude

	$r6 = New-R6CaseTarget
	$r6MyDrvRelPath = $r6.Target.Substring($TempRoot.Length).TrimStart('\')
	$r6MyDrvRelAdsAlias = "MYDRV:" + $r6MyDrvRelPath + ":ads"
	Invoke-R6CollisionCase -Label "PSDrive drive-relative + ADS MYDRV:dir\target.as:ads" -AliasKind "SourcePath" -AliasPath $r6MyDrvRelAdsAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir -Prelude $r6MyDrvPrelude
	Invoke-R6CollisionCase -Label "PSDrive drive-relative + ADS MYDRV:dir\target.as:ads" -AliasKind "DestinationPath" -AliasPath $r6MyDrvRelAdsAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir -Prelude $r6MyDrvPrelude

	$r6 = New-R6CaseTarget
	$r6MyDrvRelDotAlias = "MYDRV:" + $r6.Target.Substring($TempRoot.Length).TrimStart('\') + "."
	Invoke-R6CollisionCase -Label "PSDrive drive-relative + trailing dot MYDRV:dir\target.as." -AliasKind "SourcePath" -AliasPath $r6MyDrvRelDotAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir -Prelude $r6MyDrvPrelude
	Invoke-R6CollisionCase -Label "PSDrive drive-relative + trailing dot MYDRV:dir\target.as." -AliasKind "DestinationPath" -AliasPath $r6MyDrvRelDotAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir -Prelude $r6MyDrvPrelude

	$r6 = New-R6CaseTarget
	$r6MyDrvSubDir = Join-Path -Path $r6.Dir -ChildPath "sub"
	[System.IO.Directory]::CreateDirectory($r6MyDrvSubDir) | Out-Null
	$r6MyDrvSubPrelude = "New-PSDrive -Name MYDRV -PSProvider FileSystem -Root '$($r6MyDrvSubDir.Replace("'", "''"))' -Scope Global | Out-Null"
	$r6MyDrvDotDotAlias = "MYDRV:..\target.as:ads"
	Invoke-R6CollisionCase -Label "PSDrive drive-relative parent MYDRV:..\target.as:ads" -AliasKind "SourcePath" -AliasPath $r6MyDrvDotDotAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir -Prelude $r6MyDrvSubPrelude
	Invoke-R6CollisionCase -Label "PSDrive drive-relative parent MYDRV:..\target.as:ads" -AliasKind "DestinationPath" -AliasPath $r6MyDrvDotDotAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir -Prelude $r6MyDrvSubPrelude

	$r6 = New-R6CaseTarget
	$r6SubDir = Join-Path -Path $r6.Dir -ChildPath "dir"
	[System.IO.Directory]::CreateDirectory($r6SubDir) | Out-Null
	$r6SubTarget = Join-Path -Path $r6SubDir -ChildPath "target.as"
	[System.IO.File]::Move($r6.Target, $r6SubTarget)
	$r6TrailSpaceAlias = $r6SubDir + " \target.as"
	Invoke-R6CollisionCase -Label "Trailing space on directory segment dir \target.as" -AliasKind "SourcePath" -AliasPath $r6TrailSpaceAlias -TargetPath $r6SubTarget -ExpectedContent $r6.Content -CaseDir $r6.Dir
	Invoke-R6CollisionCase -Label "Trailing space on directory segment dir \target.as" -AliasKind "DestinationPath" -AliasPath $r6TrailSpaceAlias -TargetPath $r6SubTarget -ExpectedContent $r6.Content -CaseDir $r6.Dir

	$r6 = New-R6CaseTarget
	$r6MsCoreAlias = "Microsoft.PowerShell.Core/FileSystem::" + $r6.Target
	Invoke-R6CollisionCase -Label "Microsoft.PowerShell.Core/FileSystem::<target>" -AliasKind "SourcePath" -AliasPath $r6MsCoreAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir
	Invoke-R6CollisionCase -Label "Microsoft.PowerShell.Core/FileSystem::<target>" -AliasKind "DestinationPath" -AliasPath $r6MsCoreAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir

	$r6 = New-R6CaseTarget
	$r6DoubleExtAlias = "\\?\\\?\" + $r6.Target
	Invoke-R6CollisionCase -Label "Nested extended prefix \\?\\\?\<target>" -AliasKind "SourcePath" -AliasPath $r6DoubleExtAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir
	Invoke-R6CollisionCase -Label "Nested extended prefix \\?\\\?\<target>" -AliasKind "DestinationPath" -AliasPath $r6DoubleExtAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir

	$r6 = New-R6CaseTarget
	$r6TrailingDotAlias = $r6.Target + "."
	Invoke-R6CollisionCase -Label "Trailing dot <target>." -AliasKind "SourcePath" -AliasPath $r6TrailingDotAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir
	Invoke-R6CollisionCase -Label "Trailing dot <target>." -AliasKind "DestinationPath" -AliasPath $r6TrailingDotAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir

	$r6 = New-R6CaseTarget
	$r6PsPathAlias = (Get-Item -LiteralPath $r6.Target).PSPath
	Invoke-R6CollisionCase -Label "Provider-qualified PSPath" -AliasKind "SourcePath" -AliasPath $r6PsPathAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir
	Invoke-R6CollisionCase -Label "Provider-qualified PSPath" -AliasKind "DestinationPath" -AliasPath $r6PsPathAlias -TargetPath $r6.Target -ExpectedContent $r6.Content -CaseDir $r6.Dir

	# Deep file ancestor for DestinationPath
	$r6AncestorDir = New-D1Dest
	$r6Blocker = Join-Path -Path $r6AncestorDir -ChildPath "blocker.txt"
	[System.IO.File]::WriteAllText($r6Blocker, "R6_FILE_ANCESTOR_BLOCKER", [System.Text.UTF8Encoding]::new($false))
	$r6BlockerHash = Get-Sha256 -Path $r6Blocker
	$r6BadDest = Join-Path -Path $r6Blocker -ChildPath "nested\sub.as"
	$r6GoodLog = Join-Path -Path $r6AncestorDir -ChildPath "install.log"
	$r6AncestorResult = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = $r6BadDest
		LogPath         = $r6GoodLog
	}
	$r6AncestorText = ConvertTo-PlainResultText -Text $r6AncestorResult.Combined
	$r6AncestorOk = ($r6AncestorResult.ExitCode -ne 0) -and ($r6AncestorText -match "DestinationPathancestorisafile") -and ((Get-Sha256 -Path $r6Blocker) -eq $r6BlockerHash) -and (-not (Test-Path -LiteralPath $r6BadDest -PathType Leaf))
	Add-Result "R6-FileAncestor" "Deep file ancestor blocker.txt\nested\sub.as rejected for DestinationPath without touching blocker" $r6AncestorOk ("exit=$($r6AncestorResult.ExitCode), blockerHashOk=$((Get-Sha256 -Path $r6Blocker) -eq $r6BlockerHash), out=$($r6AncestorResult.Combined)")

	# Sandboxed post-install hash-mismatch rollback tests (upgrade and fresh-install branches)
	$r6RbDir = New-D1Dest
	$r6RbUpgradeDir = Join-Path -Path $r6RbDir -ChildPath "upgrade-dest"
	$r6RbFreshDir = Join-Path -Path $r6RbDir -ChildPath "fresh-dest"
	[System.IO.Directory]::CreateDirectory($r6RbUpgradeDir) | Out-Null
	[System.IO.Directory]::CreateDirectory($r6RbFreshDir) | Out-Null

	$r6SandboxScript = Join-Path -Path $r6RbDir -ChildPath "install_openrouter_translator.sandbox.ps1"
	$r6InstallText = [System.IO.File]::ReadAllText($InstallScript)
	$r6HashNeedle = '$installedHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $DestinationPath).Hash'
	$r6HashOccurrences = ([regex]::Matches($r6InstallText, [regex]::Escape($r6HashNeedle))).Count
	$r6SandboxOk = ($r6HashOccurrences -eq 2)
	if ($r6SandboxOk) {
		$r6InjectedText = $r6InstallText.Replace($r6HashNeedle, '$installedHash = ("0" * 64)')
		[System.IO.File]::WriteAllText($r6SandboxScript, $r6InjectedText, [System.Text.UTF8Encoding]::new($false))
	}
	Add-Result "R6-Rollback" "Sandbox script replaces exactly 2 post-install hash checks" $r6SandboxOk ("occurrences=$r6HashOccurrences")

	if ($r6SandboxOk) {
		$r6RoSource = Join-Path -Path $r6RbDir -ChildPath "readonly-upgrade-source.as"
		[System.IO.File]::Copy($sampleSrc, $r6RoSource, $true)
		[System.IO.File]::SetAttributes($r6RoSource, [System.IO.FileAttributes]::ReadOnly)
		$r6UpgradeDest = Join-Path -Path $r6RbUpgradeDir -ChildPath "SubtitleTranslate - OpenRouter.as"
		$r6UpgradeLog = Join-Path -Path $r6RbDir -ChildPath "upgrade-rollback.log"
		$r6OrigContent = "// previous good plugin before simulated post-install corruption`n"
		[System.IO.File]::WriteAllText($r6UpgradeDest, $r6OrigContent, [System.Text.UTF8Encoding]::new($false))
		$r6OrigBytes = [System.IO.File]::ReadAllBytes($r6UpgradeDest)
		$r6OrigHash = Get-Sha256 -Path $r6UpgradeDest

		$r6UpgradeResult = Invoke-ScriptIsolated -ScriptPath $r6SandboxScript -Params @{
			SourcePath      = $r6RoSource
			DestinationPath = $r6UpgradeDest
			LogPath         = $r6UpgradeLog
		} -TimeoutMs 120000
		$r6UpgradeText = ConvertTo-PlainResultText -Text $r6UpgradeResult.Combined
		$r6UpgradeBaks = @(Get-ChildItem -LiteralPath $r6RbUpgradeDir -Force | Where-Object { $_.Name -like "*.bak-codex-*" })
		$r6UpgradeRestored = ($r6UpgradeResult.ExitCode -ne 0) -and ($r6UpgradeText -match "Installedfileverificationfailed") -and ($r6UpgradeText -match "previousstatewasrestored") -and (Test-Path -LiteralPath $r6UpgradeDest -PathType Leaf) -and ((Get-Sha256 -Path $r6UpgradeDest) -eq $r6OrigHash) -and ([System.IO.File]::ReadAllBytes($r6UpgradeDest).Length -eq $r6OrigBytes.Length) -and ($r6UpgradeBaks.Count -eq 1) -and ((Get-Sha256 -Path $r6UpgradeBaks[0].FullName) -eq $r6OrigHash) -and (Test-Path -LiteralPath $r6UpgradeLog -PathType Leaf) -and ((Get-Content -LiteralPath $r6UpgradeLog -First 1) -eq "ERROR")
		Add-Result "R6-Rollback" "Upgrade post-install hash mismatch restores previous destination and preserves backup/log" $r6UpgradeRestored ("exit=$($r6UpgradeResult.ExitCode), backups=$($r6UpgradeBaks.Count), out=$($r6UpgradeResult.Combined)")

		$r6FreshDest = Join-Path -Path $r6RbFreshDir -ChildPath "SubtitleTranslate - OpenRouter.as"
		$r6FreshLog = Join-Path -Path $r6RbDir -ChildPath "fresh-rollback.log"
		$r6FreshResult = Invoke-ScriptIsolated -ScriptPath $r6SandboxScript -Params @{
			SourcePath      = $sampleSrc
			DestinationPath = $r6FreshDest
			LogPath         = $r6FreshLog
		} -TimeoutMs 120000
		$r6FreshText = ConvertTo-PlainResultText -Text $r6FreshResult.Combined
		$r6FreshDirItems = @(Get-ChildItem -LiteralPath $r6RbFreshDir -Force)
		$r6FreshOk = ($r6FreshResult.ExitCode -ne 0) -and ($r6FreshText -match "Installedfileverificationfailed") -and ($r6FreshText -match "unverifieddestinationfilewasremoved") -and (-not (Test-Path -LiteralPath $r6FreshDest)) -and ($r6FreshDirItems.Count -eq 0) -and (Test-Path -LiteralPath $r6FreshLog -PathType Leaf) -and ((Get-Content -LiteralPath $r6FreshLog -First 1) -eq "ERROR")
		Add-Result "R6-Rollback" "Fresh-install post-install hash mismatch removes unverified destination and logs ERROR" $r6FreshOk ("exit=$($r6FreshResult.ExitCode), dirItems=$($r6FreshDirItems.Count), out=$($r6FreshResult.Combined)")
	}

	# ========================================================================
	# 10. Round 9: PSDrive CurrentLocation Collision & ReadOnly Backup/Rollback
	# ========================================================================
	$r9PsDriveRoot = New-D1Dest
	$r9PsDriveSub = Join-Path -Path $r9PsDriveRoot -ChildPath "sub"
	[System.IO.Directory]::CreateDirectory($r9PsDriveSub) | Out-Null
	$r9LogSentinel = "R9_PSDRIVE_CURRENTLOCATION_SENTINEL"
	$r9LogFile = Join-Path -Path $r9PsDriveSub -ChildPath "install.log"
	[System.IO.File]::WriteAllText($r9LogFile, $r9LogSentinel, [System.Text.UTF8Encoding]::new($false))
	$r9OutDest = Join-Path -Path $r9PsDriveSub -ChildPath "out.as"
	$r9RootLiteral = $r9PsDriveRoot.Replace("'", "''")
	$r9Prelude = "New-PSDrive -Name TestDrv -PSProvider FileSystem -Root '$r9RootLiteral' -Scope Global | Out-Null; Set-Location -LiteralPath 'TestDrv:\sub'"

	$r9ColAds = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "TestDrv:install.log:ads"
		DestinationPath = $r9OutDest
		LogPath         = $r9LogFile
	} -Prelude $r9Prelude
	$r9ColAdsText = ConvertTo-PlainResultText -Text $r9ColAds.Combined
	$r9ColAdsIntact = ([System.IO.File]::ReadAllText($r9LogFile) -eq $r9LogSentinel)
	$r9ColAdsOk = ($r9ColAds.ExitCode -ne 0) -and ($r9ColAdsText -match "LogPathmustnotpointtothesourceordestinationfile") -and $r9ColAdsIntact -and (-not (Test-Path -LiteralPath $r9OutDest -PathType Leaf))
	Add-Result "R9-PSDrive" "Drive-relative TestDrv:install.log:ads under TestDrv:\sub rejects collision with sub\install.log without overwriting sentinel" $r9ColAdsOk ("exit=$($r9ColAds.ExitCode), intact=$r9ColAdsIntact, out=$($r9ColAds.Combined)")

	$r9ColPlain = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = "TestDrv:install.log"
		DestinationPath = $r9OutDest
		LogPath         = $r9LogFile
	} -Prelude $r9Prelude
	$r9ColPlainText = ConvertTo-PlainResultText -Text $r9ColPlain.Combined
	$r9ColPlainIntact = ([System.IO.File]::ReadAllText($r9LogFile) -eq $r9LogSentinel)
	$r9ColPlainOk = ($r9ColPlain.ExitCode -ne 0) -and ($r9ColPlainText -match "LogPathmustnotpointtothesourceordestinationfile") -and $r9ColPlainIntact -and (-not (Test-Path -LiteralPath $r9OutDest -PathType Leaf))
	Add-Result "R9-PSDrive" "Drive-relative TestDrv:install.log under TestDrv:\sub rejects collision with sub\install.log without overwriting sentinel" $r9ColPlainOk ("exit=$($r9ColPlain.ExitCode), intact=$r9ColPlainIntact, out=$($r9ColPlain.Combined)")

	# Custom single-letter FileSystem PSDrive collision check (isolated per invocation, guarded by finally cleanup)
	$r9UsedDrives = @(Get-PSDrive | ForEach-Object { $_.Name.ToUpperInvariant() })
	$r9SingleLetter = $null
	foreach ($candChar in [char[]]([int][char]'Z'..[int][char]'G')) {
		$cand = [string]$candChar
		if ($r9UsedDrives -notcontains $cand) {
			$r9SingleLetter = $cand
			break
		}
	}
	$r9SingleLetterFound = -not [string]::IsNullOrEmpty($r9SingleLetter)
	Add-Result "R9-PSDrive" "Found free single-letter drive name in Z..G for custom FileSystem PSDrive test" $r9SingleLetterFound ("letter=$r9SingleLetter, used=$($r9UsedDrives -join ',')")
	if ($r9SingleLetterFound) {
		$r9SingleRoot = New-D1Dest
		$r9SingleSub = Join-Path -Path $r9SingleRoot -ChildPath "sub"
		[System.IO.Directory]::CreateDirectory($r9SingleSub) | Out-Null
		$r9SingleSentinel = "R9_SINGLE_LETTER_PSDRIVE_SENTINEL"
		$r9SingleLogFile = Join-Path -Path $r9SingleSub -ChildPath "install.log"
		[System.IO.File]::WriteAllText($r9SingleLogFile, $r9SingleSentinel, [System.Text.UTF8Encoding]::new($false))
		$r9SingleOutDest = Join-Path -Path $r9SingleSub -ChildPath "out.as"
		$r9SingleRootLiteral = $r9SingleRoot.Replace("'", "''")
		$r9SinglePrelude = "New-PSDrive -Name $r9SingleLetter -PSProvider FileSystem -Root '$r9SingleRootLiteral' -Scope Global | Out-Null; Set-Location -LiteralPath '${r9SingleLetter}:\sub'"
		try {
			$r9SingleAds = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
				SourcePath      = "${r9SingleLetter}:install.log:ads"
				DestinationPath = $r9SingleOutDest
				LogPath         = $r9SingleLogFile
			} -Prelude $r9SinglePrelude
			$r9SingleAdsText = ConvertTo-PlainResultText -Text $r9SingleAds.Combined
			$r9SingleAdsIntact = ([System.IO.File]::ReadAllText($r9SingleLogFile) -eq $r9SingleSentinel)
			$r9SingleAdsOk = ($r9SingleAds.ExitCode -ne 0) -and ($r9SingleAdsText -match "LogPathmustnotpointtothesourceordestinationfile") -and $r9SingleAdsIntact -and (-not (Test-Path -LiteralPath $r9SingleOutDest -PathType Leaf))
			Add-Result "R9-PSDrive" "Custom single-letter ${r9SingleLetter}:install.log:ads under ${r9SingleLetter}:\sub rejects collision with sub\install.log without overwriting sentinel" $r9SingleAdsOk ("exit=$($r9SingleAds.ExitCode), intact=$r9SingleAdsIntact, out=$($r9SingleAds.Combined)")

			$r9SinglePlain = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
				SourcePath      = "${r9SingleLetter}:install.log"
				DestinationPath = $r9SingleOutDest
				LogPath         = $r9SingleLogFile
			} -Prelude $r9SinglePrelude
			$r9SinglePlainText = ConvertTo-PlainResultText -Text $r9SinglePlain.Combined
			$r9SinglePlainIntact = ([System.IO.File]::ReadAllText($r9SingleLogFile) -eq $r9SingleSentinel)
			$r9SinglePlainOk = ($r9SinglePlain.ExitCode -ne 0) -and ($r9SinglePlainText -match "LogPathmustnotpointtothesourceordestinationfile") -and $r9SinglePlainIntact -and (-not (Test-Path -LiteralPath $r9SingleOutDest -PathType Leaf))
			Add-Result "R9-PSDrive" "Custom single-letter ${r9SingleLetter}:install.log under ${r9SingleLetter}:\sub rejects collision with sub\install.log without overwriting sentinel" $r9SinglePlainOk ("exit=$($r9SinglePlain.ExitCode), intact=$r9SinglePlainIntact, out=$($r9SinglePlain.Combined)")
		}
		finally {
			if ($null -ne (Get-PSDrive -Name $r9SingleLetter -ErrorAction SilentlyContinue)) {
				Remove-PSDrive -Name $r9SingleLetter -Force -ErrorAction SilentlyContinue
			}
		}
	}

	$r9RoDir = New-D1Dest
	$r9RoDest = Join-Path -Path $r9RoDir -ChildPath "SubtitleTranslate - OpenRouter.as"
	$r9RoLog = Join-Path -Path $r9RoDir -ChildPath "install.log"
	[System.IO.File]::WriteAllText($r9RoDest, "// previous readonly plugin`n", [System.Text.UTF8Encoding]::new($false))
	$r9RoOrigHash = Get-Sha256 -Path $r9RoDest
	[System.IO.File]::SetAttributes($r9RoDest, [System.IO.FileAttributes]::ReadOnly)
	$r9RoResult = Invoke-ScriptIsolated -ScriptPath $InstallScript -Params @{
		SourcePath      = $sampleSrc
		DestinationPath = $r9RoDest
		LogPath         = $r9RoLog
	}
	$r9RoBaks = @(Get-ChildItem -LiteralPath $r9RoDir -Force | Where-Object { $_.Name -like "*.bak-codex-*" })
	$r9RoBakReadOnly = ($r9RoBaks.Count -eq 1) -and (([System.IO.File]::GetAttributes($r9RoBaks[0].FullName) -band [System.IO.FileAttributes]::ReadOnly) -ne 0)
	$r9RoOk = ($r9RoResult.ExitCode -eq 0) -and ($r9RoBaks.Count -eq 1) -and $r9RoBakReadOnly -and ((Get-Sha256 -Path $r9RoBaks[0].FullName) -eq $r9RoOrigHash) -and ((Get-Sha256 -Path $r9RoDest) -eq (Get-Sha256 -Path $sampleSrc))
	Add-Result "R9-ReadOnlyBackup" "Replacing ReadOnly destination preserves ReadOnly attribute on .bak-codex-* backup" $r9RoOk ("exit=$($r9RoResult.ExitCode), backups=$($r9RoBaks.Count), bakReadOnly=$r9RoBakReadOnly, out=$($r9RoResult.Combined)")

	if ($r6SandboxOk) {
		$r9RoRbDir = New-D1Dest
		$r9RoRbDest = Join-Path -Path $r9RoRbDir -ChildPath "SubtitleTranslate - OpenRouter.as"
		$r9RoRbLog = Join-Path -Path $r9RoRbDir -ChildPath "rollback.log"
		[System.IO.File]::WriteAllText($r9RoRbDest, "// previous readonly plugin before rollback`n", [System.Text.UTF8Encoding]::new($false))
		$r9RoRbOrigHash = Get-Sha256 -Path $r9RoRbDest
		[System.IO.File]::SetAttributes($r9RoRbDest, [System.IO.FileAttributes]::ReadOnly)
		$r9RoRbResult = Invoke-ScriptIsolated -ScriptPath $r6SandboxScript -Params @{
			SourcePath      = $sampleSrc
			DestinationPath = $r9RoRbDest
			LogPath         = $r9RoRbLog
		} -TimeoutMs 120000
		$r9RoRbText = ConvertTo-PlainResultText -Text $r9RoRbResult.Combined
		$r9RoRbBaks = @(Get-ChildItem -LiteralPath $r9RoRbDir -Force | Where-Object { $_.Name -like "*.bak-codex-*" })
		$r9RoRbDestRo = (Test-Path -LiteralPath $r9RoRbDest -PathType Leaf) -and (([System.IO.File]::GetAttributes($r9RoRbDest) -band [System.IO.FileAttributes]::ReadOnly) -ne 0)
		$r9RoRbBakRo = ($r9RoRbBaks.Count -eq 1) -and (([System.IO.File]::GetAttributes($r9RoRbBaks[0].FullName) -band [System.IO.FileAttributes]::ReadOnly) -ne 0)
		$r9RoRbLogError = (Test-Path -LiteralPath $r9RoRbLog -PathType Leaf) -and ((Get-Content -LiteralPath $r9RoRbLog -First 1) -eq "ERROR")
		$r9RoRbOk = ($r9RoRbResult.ExitCode -ne 0) -and ($r9RoRbText -match "Installedfileverificationfailed") -and ($r9RoRbText -match "previousstatewasrestored") -and $r9RoRbDestRo -and $r9RoRbBakRo -and ((Get-Sha256 -Path $r9RoRbDest) -eq $r9RoRbOrigHash) -and ((Get-Sha256 -Path $r9RoRbBaks[0].FullName) -eq $r9RoRbOrigHash) -and $r9RoRbLogError
		Add-Result "R9-ReadOnlyBackup" "Post-replace rollback preserves ReadOnly attribute on both backup and restored destination" $r9RoRbOk ("exit=$($r9RoRbResult.ExitCode), destRo=$r9RoRbDestRo, bakRo=$r9RoRbBakRo, logError=$r9RoRbLogError, out=$($r9RoRbResult.Combined)")
	}

	# Custom multi-letter FileSystem PSDrive for build_release.ps1 -OutputDir
	$r9BuildDrvRoot = New-D1Dest
	$r9BuildDrvRootLiteral = $r9BuildDrvRoot.Replace("'", "''")
	$r9BuildDrvPrelude = "New-PSDrive -Name AuditDrv -PSProvider FileSystem -Root '$r9BuildDrvRootLiteral' -Scope Global | Out-Null"
	try {
		$r9BuildDrvZip = Join-Path -Path $r9BuildDrvRoot -ChildPath "out\potplayer-openrouter-translate.zip"
		$r9BuildDrvOkResult = Invoke-ScriptIsolated -ScriptPath $BuildScript -Params @{
			OutputDir = "AuditDrv:\out"
		} -Prelude $r9BuildDrvPrelude
		$r9BuildDrvZipExists = Test-Path -LiteralPath $r9BuildDrvZip -PathType Leaf
		Add-Result "R9-BuildPSDrive" "Build succeeds with multi-letter custom FileSystem PSDrive AuditDrv:\out and creates zip in backing directory" (
			($r9BuildDrvOkResult.ExitCode -eq 0) -and $r9BuildDrvZipExists
		) ("exit=$($r9BuildDrvOkResult.ExitCode), zipExists=$r9BuildDrvZipExists, out=$($r9BuildDrvOkResult.Combined)")

		$r9BuildDrvAdsResult = Invoke-ScriptIsolated -ScriptPath $BuildScript -Params @{
			OutputDir = "AuditDrv:\out:ads"
		} -Prelude $r9BuildDrvPrelude
		$r9BuildDrvAdsText = ConvertTo-PlainResultText -Text $r9BuildDrvAdsResult.Combined
		$r9BuildDrvAdsRejected = ($r9BuildDrvAdsResult.ExitCode -ne 0) -and ($r9BuildDrvAdsText -match "mustnotcontaincolonsoutsideadriveprefix|alternatedatastream")
		Add-Result "R9-BuildPSDrive" "Build still rejects NTFS ADS path AuditDrv:\out:ads on multi-letter FileSystem PSDrive" $r9BuildDrvAdsRejected (
			"exit=$($r9BuildDrvAdsResult.ExitCode), out=$($r9BuildDrvAdsResult.Combined)"
		)
	}
	finally {
		if ($null -ne (Get-PSDrive -Name "AuditDrv" -ErrorAction SilentlyContinue)) {
			Remove-PSDrive -Name "AuditDrv" -Force -ErrorAction SilentlyContinue
		}
		Remove-TempTreeSafe -RootPath $r9BuildDrvRoot
	}

	# Verify repo remained untouched
	$repoClean = ((Test-Path -LiteralPath (Join-Path $RepoDir "dist")) -eq $RepoDistExisted) -and ((Test-Path -LiteralPath (Join-Path $RepoDir "install_openrouter_translator.log")) -eq $RepoLogExisted)
	Add-Result "Hygiene" "Repository dist/ and install_openrouter_translator.log untouched" $repoClean "repo state changed during verification"
}
finally {
	Remove-TempTreeSafe -RootPath $TempRoot
}

$passed = @($Results | Where-Object { $_.Passed }).Count
$failed = @($Results | Where-Object { -not $_.Passed }).Count

if ($failed -gt 0) {
	Write-Output "=== FAILURES ==="
	foreach ($item in $Results) {
		if (-not $item.Passed) {
			Write-Output ("FAIL [{0}] {1}: {2}" -f $item.Group, $item.Name, $item.Detail)
		}
	}
	Write-Output ""
}

Write-Output ("PASSED: {0}, FAILED: {1}" -f $passed, $failed)
if ($failed -gt 0) { exit 1 } else { exit 0 }
