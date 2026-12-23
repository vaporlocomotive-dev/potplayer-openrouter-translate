param(
	[string]$OutputDir = ""
)

$ErrorActionPreference = "Stop"

function Remove-TrailingDirectorySeparators {
	param(
		[string]$Path
	)

	if ([string]::IsNullOrEmpty($Path)) {
		return $Path
	}

	$trimmed = $Path.TrimEnd('\', '/')
	if ([string]::IsNullOrEmpty($trimmed)) {
		return $Path
	}

	if ($trimmed -match '^[A-Za-z]:$') {
		return "$trimmed\"
	}

	if ($trimmed -match '^\\\\[^\\]+\\[^\\]+$') {
		return $trimmed
	}

	return $trimmed
}

function Assert-SafePathSyntax {
	param(
		[string]$Candidate,
		[string]$OriginalPath,
		[string]$Name
	)

	if ([string]::IsNullOrWhiteSpace($Candidate)) {
		throw "$Name must not be empty."
	}

	if ($Candidate -match '[\x00-\x1F\x7F]') {
		throw "$Name contains invalid control characters: $OriginalPath"
	}

	$invalidPathChars = [System.IO.Path]::GetInvalidPathChars()
	if ($Candidate.IndexOfAny($invalidPathChars) -ge 0) {
		throw "$Name contains invalid path characters: $OriginalPath"
	}

	$slashNormalized = $Candidate.Replace('/', '\')
	if ($slashNormalized.StartsWith('\\?\', [System.StringComparison]::OrdinalIgnoreCase) -or
		$slashNormalized.StartsWith('\\.\', [System.StringComparison]::OrdinalIgnoreCase) -or
		$slashNormalized -ieq '\\?' -or
		$slashNormalized -ieq '\\.') {
		throw "$Name must not use a Windows device or extended path prefix: $OriginalPath"
	}

	if ($Candidate.IndexOf('*') -ge 0 -or $Candidate.IndexOf('?') -ge 0) {
		throw "$Name must not contain wildcard characters: $OriginalPath"
	}

	$colonSearchStart = 0
	if ($Candidate -match '^([A-Za-z0-9_.-]+):(.*)$') {
		$driveName = $Matches[1]
		if ($driveName -match '^[A-Za-z]$') {
			$colonSearchStart = 2
		}
		else {
			$psDrive = $null
			try {
				$psDrive = $ExecutionContext.SessionState.Drive.Get($driveName)
			}
			catch {
				$psDrive = $null
			}
			if ($null -ne $psDrive -and $null -ne $psDrive.Provider -and $psDrive.Provider.Name -eq "FileSystem") {
				$colonSearchStart = $driveName.Length + 1
			}
		}
	}
	if ($Candidate.IndexOf(':', $colonSearchStart) -ge 0) {
		throw "$Name must not contain colons outside a drive prefix (NTFS alternate data streams are not allowed): $OriginalPath"
	}

	$segments = $Candidate.Split([char[]]@('\', '/'))
	for ($i = 0; $i -lt $segments.Length; $i++) {
		$segment = $segments[$i]
		if ([string]::IsNullOrEmpty($segment)) {
			continue
		}
		if ($i -eq 0 -and $colonSearchStart -gt 0 -and $segment.Length -ge $colonSearchStart) {
			$segment = $segment.Substring($colonSearchStart)
			if ([string]::IsNullOrEmpty($segment)) {
				continue
			}
		}
		if ($segment -eq "." -or $segment -eq "..") {
			continue
		}
		if ($segment.EndsWith(".") -or $segment.EndsWith(" ")) {
			throw "$Name contains a path segment ending with a dot or space: $OriginalPath"
		}
		if ($segment -match '^(CON|PRN|AUX|NUL|COM[1-9\u00B9\u00B2\u00B3]|LPT[1-9\u00B9\u00B2\u00B3]|CONIN\$|CONOUT\$)([ ]*\..*)?$') {
			throw "$Name contains a Windows reserved device name: $OriginalPath"
		}
	}
}

function Resolve-FileSystemPath {
	param(
		[string]$Path,
		[string]$Name
	)

	if ([string]::IsNullOrWhiteSpace($Path)) {
		throw "$Name must not be empty."
	}

	$trimmed = $Path.Trim()
	Assert-SafePathSyntax -Candidate $trimmed -OriginalPath $Path -Name $Name

	[System.Management.Automation.ProviderInfo]$provider = $null
	[System.Management.Automation.PSDriveInfo]$drive = $null
	$resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($trimmed, [ref]$provider, [ref]$drive)
	if ($null -eq $provider -or $provider.Name -ne "FileSystem" -or [string]::IsNullOrWhiteSpace($resolved)) {
		throw "$Name must use a FileSystem path: $Path"
	}

	Assert-SafePathSyntax -Candidate $resolved -OriginalPath $Path -Name $Name

	$canonical = [System.IO.Path]::GetFullPath($resolved)
	Assert-SafePathSyntax -Candidate $canonical -OriginalPath $Path -Name $Name

	return Remove-TrailingDirectorySeparators -Path $canonical
}

function Assert-NoReparsePoint {
	param(
		[string]$Path,
		[string]$Name
	)

	$cur = Remove-TrailingDirectorySeparators -Path $Path
	while (-not [string]::IsNullOrWhiteSpace($cur)) {
		$attrs = $null
		if (Test-Path -LiteralPath $cur) {
			$attrs = [System.IO.File]::GetAttributes($cur)
		}
		else {
			try {
				$attrs = [System.IO.File]::GetAttributes($cur)
			}
			catch [System.IO.FileNotFoundException], [System.IO.DirectoryNotFoundException] {
				$attrs = $null
			}
		}

		if ($null -ne $attrs -and (($attrs -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)) {
			throw "$Name must not traverse or target a reparse point (symlink/junction): $cur"
		}

		$parent = [System.IO.Path]::GetDirectoryName($cur)
		if ([string]::IsNullOrWhiteSpace($parent) -or [System.StringComparer]::OrdinalIgnoreCase.Equals($parent, $cur)) {
			break
		}
		$cur = $parent
	}
}

function Assert-NoFileAncestor {
	param(
		[string]$Path,
		[string]$Name
	)

	$cur = [System.IO.Path]::GetDirectoryName((Remove-TrailingDirectorySeparators -Path $Path))
	while (-not [string]::IsNullOrWhiteSpace($cur)) {
		if (Test-Path -LiteralPath $cur -PathType Leaf) {
			throw "$Name ancestor is a file, not a directory: $cur"
		}

		$parent = [System.IO.Path]::GetDirectoryName($cur)
		if ([string]::IsNullOrWhiteSpace($parent) -or [System.StringComparer]::OrdinalIgnoreCase.Equals($parent, $cur)) {
			break
		}
		$cur = $parent
	}
}

if ([string]::IsNullOrWhiteSpace($OutputDir)) {
	$OutputDir = Resolve-FileSystemPath -Path (Join-Path -Path $PSScriptRoot -ChildPath "dist") -Name "OutputDir"
}
else {
	$OutputDir = Resolve-FileSystemPath -Path $OutputDir -Name "OutputDir"
}

if (Test-Path -LiteralPath $OutputDir -PathType Leaf) {
	throw "OutputDir must be a directory path, not a file: $OutputDir"
}

Assert-NoFileAncestor -Path $OutputDir -Name "OutputDir"
Assert-NoReparsePoint -Path $OutputDir -Name "OutputDir"

$packageName = "potplayer-openrouter-translate"
$zipPath = Join-Path -Path $OutputDir -ChildPath "$packageName.zip"

if (Test-Path -LiteralPath $zipPath -PathType Container) {
	throw "Release zip destination must be a file path, not a directory: $zipPath"
}

Assert-NoReparsePoint -Path $zipPath -Name "Release zip destination"

if (Test-Path -LiteralPath $zipPath -PathType Leaf) {
	$existingZipAttrs = [System.IO.File]::GetAttributes($zipPath)
	if ((($existingZipAttrs -band [System.IO.FileAttributes]::Hidden) -ne 0) -or (($existingZipAttrs -band [System.IO.FileAttributes]::System) -ne 0)) {
		throw "Refusing to overwrite Hidden or System release archive: $zipPath"
	}
}

$files = @(
	(Join-Path -Path $PSScriptRoot -ChildPath "SubtitleTranslate - OpenRouter.as"),
	(Join-Path -Path $PSScriptRoot -ChildPath "install_openrouter_translator.ps1"),
	(Join-Path -Path $PSScriptRoot -ChildPath "build_release.ps1"),
	(Join-Path -Path $PSScriptRoot -ChildPath "README.md"),
	(Join-Path -Path $PSScriptRoot -ChildPath "README.ko.md"),
	(Join-Path -Path $PSScriptRoot -ChildPath "LICENSE")
)

foreach ($file in $files) {
	Assert-NoReparsePoint -Path $file -Name "Source file"
	if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
		throw "Required file not found: $file"
	}
}

[System.IO.Directory]::CreateDirectory($OutputDir) | Out-Null
$temporaryZipPath = Join-Path -Path $OutputDir -ChildPath (".{0}.tmp-{1}.zip" -f $packageName, ([guid]::NewGuid().ToString("N")))
$createArchive = $null
$archive = $null

try {
	Add-Type -AssemblyName System.IO.Compression
	Add-Type -AssemblyName System.IO.Compression.FileSystem
	$createArchive = [System.IO.Compression.ZipFile]::Open($temporaryZipPath, [System.IO.Compression.ZipArchiveMode]::Create)
	foreach ($file in $files) {
		[System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
			$createArchive,
			$file,
			[System.IO.Path]::GetFileName($file),
			[System.IO.Compression.CompressionLevel]::Optimal
		) | Out-Null
	}
	$createArchive.Dispose()
	$createArchive = $null

	$archive = [System.IO.Compression.ZipFile]::OpenRead($temporaryZipPath)
	[string[]]$actualEntries = @($archive.Entries | ForEach-Object { $_.FullName })
	[string[]]$expectedEntries = @($files | ForEach-Object { [System.IO.Path]::GetFileName($_) })
	[System.Array]::Sort($actualEntries, [System.StringComparer]::Ordinal)
	[System.Array]::Sort($expectedEntries, [System.StringComparer]::Ordinal)
	if ($actualEntries.Length -ne $expectedEntries.Length) {
		throw "Release archive verification failed: unexpected file count."
	}
	for ($i = 0; $i -lt $expectedEntries.Length; $i++) {
		if ($actualEntries[$i] -cne $expectedEntries[$i]) {
			throw "Release archive verification failed: unexpected file list."
		}
	}
	$sha256 = [System.Security.Cryptography.SHA256]::Create()
	try {
		foreach ($entry in $archive.Entries) {
			$sourceFile = $null
			foreach ($file in $files) {
				if ([System.IO.Path]::GetFileName($file) -ceq $entry.FullName) {
					$sourceFile = $file
					break
				}
			}
			if ($null -eq $sourceFile) {
				throw "Release archive verification failed: no source file for entry '$($entry.FullName)'."
			}
			$expectedHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $sourceFile).Hash
			$stream = $entry.Open()
			try {
				$entryHash = [System.BitConverter]::ToString($sha256.ComputeHash($stream)).Replace("-", "")
			}
			finally {
				$stream.Dispose()
			}
			if ($entryHash -ine $expectedHash) {
				throw "Release archive verification failed: SHA-256 mismatch for '$($entry.FullName)'."
			}
		}
	}
	finally {
		$sha256.Dispose()
	}
	$archive.Dispose()
	$archive = $null

	if (Test-Path -LiteralPath $zipPath -PathType Container) {
		throw "Release zip destination must be a file path, not a directory: $zipPath"
	}

	if (Test-Path -LiteralPath $zipPath -PathType Leaf) {
		Assert-NoReparsePoint -Path $zipPath -Name "Release zip destination"
		$zipAttrs = [System.IO.File]::GetAttributes($zipPath)
		if ((($zipAttrs -band [System.IO.FileAttributes]::Hidden) -ne 0) -or (($zipAttrs -band [System.IO.FileAttributes]::System) -ne 0)) {
			throw "Refusing to overwrite Hidden or System release archive: $zipPath"
		}
		$clearedReadOnly = $false
		if (($zipAttrs -band [System.IO.FileAttributes]::ReadOnly) -ne 0) {
			[System.IO.File]::SetAttributes($zipPath, ($zipAttrs -band (-bnot [System.IO.FileAttributes]::ReadOnly)))
			$clearedReadOnly = $true
		}
		try {
			[System.IO.File]::Replace($temporaryZipPath, $zipPath, [NullString]::Value)
			$temporaryZipPath = ""
		}
		catch {
			if ($clearedReadOnly) {
				try { [System.IO.File]::SetAttributes($zipPath, $zipAttrs) } catch {}
			}
			throw
		}
	}
	else {
		[System.IO.File]::Move($temporaryZipPath, $zipPath)
		$temporaryZipPath = ""
	}
}
finally {
	if ($null -ne $createArchive) {
		try {
			$createArchive.Dispose()
		}
		catch {}
	}
	if ($null -ne $archive) {
		try {
			$archive.Dispose()
		}
		catch {}
	}
	if (-not [string]::IsNullOrWhiteSpace($temporaryZipPath) -and (Test-Path -LiteralPath $temporaryZipPath -PathType Leaf)) {
		try {
			Remove-Item -LiteralPath $temporaryZipPath -Force
		}
		catch {
			Write-Warning "Could not remove temporary archive '$temporaryZipPath': $($_.Exception.Message)"
		}
	}
}

Get-Item -LiteralPath $zipPath -Force | Select-Object FullName, Length, LastWriteTime
