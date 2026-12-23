param(
	[string]$SourcePath = "",
	[string]$DestinationPath = "C:\Program Files\DAUM\PotPlayer\Extension\Subtitle\Translate\SubtitleTranslate - OpenRouter.as",
	[string]$LogPath = ""
)

$ErrorActionPreference = "Stop"

function Initialize-NativePathHelper {
	if (-not ("PotPlayerOpenRouterInstallerNativePath" -as [type])) {
		Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class PotPlayerOpenRouterInstallerNativePath {
	[DllImport("kernel32.dll", EntryPoint = "GetLongPathNameW", CharSet = CharSet.Unicode, SetLastError = true)]
	private static extern uint GetLongPathNameW(string lpszShortPath, StringBuilder lpszLongPath, uint cchBuffer);

	public static string TryGetLongPathName(string path) {
		if (string.IsNullOrEmpty(path)) {
			return path;
		}
		uint needed = GetLongPathNameW(path, null, 0);
		if (needed == 0) {
			return null;
		}
		StringBuilder sb = new StringBuilder((int)needed + 1);
		uint written = GetLongPathNameW(path, sb, (uint)sb.Capacity);
		if (written == 0 || written >= sb.Capacity) {
			return null;
		}
		return sb.ToString();
	}
}
"@
	}
}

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

	if ($Candidate.StartsWith("\\") -or $Candidate.StartsWith("//") -or $slashNormalized.StartsWith("\\")) {
		throw "$Name must not be a UNC or network path: $OriginalPath"
	}

	if ($Candidate.IndexOf('*') -ge 0 -or $Candidate.IndexOf('?') -ge 0) {
		throw "$Name must not contain wildcard characters: $OriginalPath"
	}

	$colonSearchStart = 0
	if ($Candidate -match '^[A-Za-z]:') {
		$colonSearchStart = 2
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
		if ($i -eq 0 -and $segment -match '^[A-Za-z]:(.*)$') {
			$segment = $Matches[1]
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
	if ($trimmed.EndsWith("\") -or $trimmed.EndsWith("/")) {
		throw "$Name must be a file path, not a directory: $Path"
	}

	Assert-SafePathSyntax -Candidate $trimmed -OriginalPath $Path -Name $Name

	[System.Management.Automation.ProviderInfo]$provider = $null
	[System.Management.Automation.PSDriveInfo]$drive = $null
	$resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($trimmed, [ref]$provider, [ref]$drive)
	if ($null -eq $provider -or $provider.Name -ne "FileSystem" -or [string]::IsNullOrWhiteSpace($resolved)) {
		throw "$Name must use the FileSystem provider: $Path"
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

function Get-ComparablePath {
	param(
		[string]$Path
	)

	if ([string]::IsNullOrWhiteSpace($Path)) {
		return ""
	}

	$full = Remove-TrailingDirectorySeparators -Path ([System.IO.Path]::GetFullPath($Path))
	if ($full.StartsWith("\\")) {
		return $full
	}

	Initialize-NativePathHelper

	$tailSegments = New-Object System.Collections.Generic.List[string]
	$cur = $full
	while (-not [string]::IsNullOrWhiteSpace($cur)) {
		$longCur = [PotPlayerOpenRouterInstallerNativePath]::TryGetLongPathName($cur)
		if (-not [string]::IsNullOrEmpty($longCur)) {
			$combined = $longCur
			for ($i = $tailSegments.Count - 1; $i -ge 0; $i--) {
				$combined = [System.IO.Path]::Combine($combined, $tailSegments[$i])
			}
			return Remove-TrailingDirectorySeparators -Path $combined
		}

		$leaf = [System.IO.Path]::GetFileName($cur)
		$parent = [System.IO.Path]::GetDirectoryName($cur)
		if ([string]::IsNullOrWhiteSpace($parent) -or [System.StringComparer]::OrdinalIgnoreCase.Equals($parent, $cur)) {
			break
		}
		$tailSegments.Add($leaf)
		$cur = $parent
	}

	return $full
}

function Get-BestEffortCollisionPath {
	param(
		[string]$Path
	)

	if ([string]::IsNullOrWhiteSpace($Path)) {
		return ""
	}

	$candidate = $Path.Trim()
	$candidate = $candidate.Replace('/', '\')
	if ($candidate -match '^(?:Microsoft\.PowerShell\.Core\\)?FileSystem::(.*)$') {
		$candidate = $Matches[1]
	}

	while ($true) {
		if ($candidate -match '^\\+[?.]\\') {
			$prefixLen = $Matches[0].Length
			$rest = $candidate.Substring($prefixLen)
			if ($rest.StartsWith('UNC\', [System.StringComparison]::OrdinalIgnoreCase) -or
				[string]::Equals($rest, 'UNC', [System.StringComparison]::OrdinalIgnoreCase)) {
				return ""
			}
			$candidate = $rest
			continue
		}
		break
	}

	if ($candidate -match '^[A-Za-z0-9_.\-\\]+::') {
		return ""
	}

	$hasPsDrivePrefix = $false
	if ($candidate -match '^([A-Za-z0-9_.-]+):(.*)$') {
		$driveName = $Matches[1]
		$psDriveRest = $Matches[2]
		$isSingleLetterDrive = ($driveName.Length -eq 1 -and $driveName -match '^[A-Za-z]$')
		$psDriveInfo = $null
		try {
			$psDriveInfo = $ExecutionContext.SessionState.Drive.Get($driveName)
		}
		catch {
			$psDriveInfo = $null
		}
		$isRealOsDrive = $isSingleLetterDrive -and (
			$null -eq $psDriveInfo -or
			(
				$null -ne $psDriveInfo.Provider -and
				$psDriveInfo.Provider.Name -eq "FileSystem" -and
				-not [string]::IsNullOrWhiteSpace($psDriveInfo.Root) -and
				[string]::Equals($psDriveInfo.Root.TrimEnd('\', '/'), ($driveName + ':'), [System.StringComparison]::OrdinalIgnoreCase)
			)
		)
		if ($isRealOsDrive) {
			$hasPsDrivePrefix = $true
			$adsIdx = $candidate.IndexOf(':', 2)
			if ($adsIdx -ge 0) {
				$candidate = $candidate.Substring(0, $adsIdx)
			}
		}
		elseif ($null -ne $psDriveInfo) {
			if ($null -eq $psDriveInfo.Provider -or $psDriveInfo.Provider.Name -ne "FileSystem") {
				return ""
			}
			$hasPsDrivePrefix = $true
			$adsIdx = $psDriveRest.IndexOf(':')
			if ($adsIdx -ge 0) {
				$psDriveRest = $psDriveRest.Substring(0, $adsIdx)
			}
			$resolvedDrivePath = ""
			if (-not [string]::IsNullOrWhiteSpace($psDriveInfo.Root)) {
				$isDriveRooted = $psDriveRest.StartsWith('\') -or $psDriveRest.StartsWith('/')
				try {
					if ($isDriveRooted) {
						$restForRoot = $psDriveRest.TrimStart('\', '/')
						if ([string]::IsNullOrEmpty($restForRoot)) {
							$resolvedDrivePath = [System.IO.Path]::GetFullPath($psDriveInfo.Root)
						}
						else {
							$resolvedDrivePath = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($psDriveInfo.Root, $restForRoot))
						}
					}
					else {
						$baseDir = if (-not [string]::IsNullOrEmpty($psDriveInfo.CurrentLocation)) {
							[System.IO.Path]::Combine($psDriveInfo.Root, $psDriveInfo.CurrentLocation.TrimStart('\', '/'))
						}
						else {
							$psDriveInfo.Root
						}
						if ([string]::IsNullOrEmpty($psDriveRest)) {
							$resolvedDrivePath = [System.IO.Path]::GetFullPath($baseDir)
						}
						else {
							$resolvedDrivePath = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($baseDir, $psDriveRest))
						}
					}
				}
				catch {
					$resolvedDrivePath = ""
				}
			}
			if (-not [string]::IsNullOrWhiteSpace($resolvedDrivePath)) {
				$candidate = $resolvedDrivePath
				$hasPsDrivePrefix = $false
			}
			else {
				$candidate = $driveName + ":" + $psDriveRest
			}
		}
		else {
			$adsIdx = $candidate.IndexOf(':')
			if ($adsIdx -ge 0) {
				$candidate = $candidate.Substring(0, $adsIdx)
			}
		}
	}
	else {
		$adsIdx = $candidate.IndexOf(':')
		if ($adsIdx -ge 0) {
			$candidate = $candidate.Substring(0, $adsIdx)
		}
	}

	$candidate = Remove-TrailingDirectorySeparators -Path $candidate
	if ([string]::IsNullOrWhiteSpace($candidate)) {
		return ""
	}

	if ($candidate.StartsWith("\\")) {
		return ""
	}

	$parts = $candidate.Split('\')
	for ($i = 0; $i -lt $parts.Length; $i++) {
		$part = $parts[$i]
		if ([string]::IsNullOrEmpty($part) -or $part -eq "." -or $part -eq "..") {
			continue
		}
		if ($i -eq 0 -and $hasPsDrivePrefix -and $part -match '^([A-Za-z0-9_.-]+:)(.*)$') {
			$drivePrefix = $Matches[1]
			$rest = $Matches[2]
			if (-not [string]::IsNullOrEmpty($rest) -and $rest -ne "." -and $rest -ne "..") {
				$cleanedRest = $rest.TrimEnd('.', ' ')
				if (-not [string]::IsNullOrEmpty($cleanedRest)) {
					$parts[$i] = $drivePrefix + $cleanedRest
				}
			}
			continue
		}
		$cleaned = $part.TrimEnd('.', ' ')
		if (-not [string]::IsNullOrEmpty($cleaned)) {
			$parts[$i] = $cleaned
		}
	}
	$candidate = Remove-TrailingDirectorySeparators -Path ($parts -join '\')
	if ([string]::IsNullOrWhiteSpace($candidate) -or $candidate.StartsWith("\\")) {
		return ""
	}

	try {
		[System.Management.Automation.ProviderInfo]$provider = $null
		[System.Management.Automation.PSDriveInfo]$drive = $null
		$resolved = $null
		try {
			$resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($candidate, [ref]$provider, [ref]$drive)
		}
		catch {
			$resolved = $null
			$provider = $null
		}

		if ($null -ne $provider) {
			if ($provider.Name -ne "FileSystem") {
				return ""
			}
			if (-not [string]::IsNullOrWhiteSpace($resolved)) {
				$normalizedResolved = $resolved.Replace('/', '\')
				while ($true) {
					if ($normalizedResolved.StartsWith('\\?\UNC\', [System.StringComparison]::OrdinalIgnoreCase) -or
						$normalizedResolved.StartsWith('\\.\UNC\', [System.StringComparison]::OrdinalIgnoreCase)) {
						return ""
					}
					if ($normalizedResolved.StartsWith('\\?\', [System.StringComparison]::OrdinalIgnoreCase) -or
						$normalizedResolved.StartsWith('\\.\', [System.StringComparison]::OrdinalIgnoreCase)) {
						$normalizedResolved = $normalizedResolved.Substring(4)
						continue
					}
					break
				}
				if ([string]::IsNullOrWhiteSpace($normalizedResolved) -or $normalizedResolved.StartsWith("\\")) {
					return ""
				}
				if (-not [System.IO.Path]::IsPathRooted($normalizedResolved)) {
					$cwd = $ExecutionContext.SessionState.Path.CurrentFileSystemLocation.ProviderPath
					if (-not [string]::IsNullOrWhiteSpace($cwd)) {
						$normalizedResolved = [System.IO.Path]::Combine($cwd, $normalizedResolved)
					}
				}
				$full = [System.IO.Path]::GetFullPath($normalizedResolved)
				return Get-ComparablePath -Path (Remove-TrailingDirectorySeparators -Path $full)
			}
		}

		$fallback = $candidate
		if ($fallback -match '^(?:Microsoft\.PowerShell\.Core\\)?FileSystem::(.*)$') {
			$fallback = $Matches[1]
		}
		elseif ($fallback -match '^[A-Za-z0-9_.\-\\]+::') {
			return ""
		}
		$fallback = $fallback.Replace('/', '\')
		while ($true) {
			if ($fallback -match '^\\+[?.]\\') {
				$prefixLen = $Matches[0].Length
				$rest = $fallback.Substring($prefixLen)
				if ($rest.StartsWith('UNC\', [System.StringComparison]::OrdinalIgnoreCase) -or
					[string]::Equals($rest, 'UNC', [System.StringComparison]::OrdinalIgnoreCase)) {
					return ""
				}
				$fallback = $rest
				continue
			}
			break
		}
		$fallback = Remove-TrailingDirectorySeparators -Path $fallback
		if ([string]::IsNullOrWhiteSpace($fallback) -or $fallback.StartsWith("\\")) {
			return ""
		}

		if (-not [System.IO.Path]::IsPathRooted($fallback)) {
			$cwd = $ExecutionContext.SessionState.Path.CurrentFileSystemLocation.ProviderPath
			if (-not [string]::IsNullOrWhiteSpace($cwd)) {
				$fallback = [System.IO.Path]::Combine($cwd, $fallback)
			}
		}
		$full = [System.IO.Path]::GetFullPath($fallback)
		return Get-ComparablePath -Path (Remove-TrailingDirectorySeparators -Path $full)
	}
	catch {
		return $candidate
	}
}

function Write-InstallLog {
	param(
		[string]$Path,
		[string[]]$Lines
	)

	try {
		Assert-NoReparsePoint -Path $Path -Name "LogPath"

		if (Test-Path -LiteralPath $Path -PathType Container) {
			throw "LogPath must be a file path, not a directory: $Path"
		}

		if (Test-Path -LiteralPath $Path -PathType Leaf) {
			$attrs = [System.IO.File]::GetAttributes($Path)
			$blockedMask = [System.IO.FileAttributes]::ReadOnly -bor [System.IO.FileAttributes]::Hidden -bor [System.IO.FileAttributes]::System -bor [System.IO.FileAttributes]::ReparsePoint
			if (($attrs -band $blockedMask) -ne 0) {
				throw "Refusing to overwrite protected log file ($attrs): $Path"
			}
		}

		$logDirectory = [System.IO.Path]::GetDirectoryName($Path)
		if (-not [string]::IsNullOrWhiteSpace($logDirectory) -and -not (Test-Path -LiteralPath $logDirectory -PathType Container)) {
			[System.IO.Directory]::CreateDirectory($logDirectory) | Out-Null
		}
		Set-Content -LiteralPath $Path -Value $Lines -Encoding UTF8
	}
	catch {
		Write-Warning "Could not write install log '$Path': $($_.Exception.Message)"
	}
}

$temporaryPath = ""
$backupPath = ""
$destinationExisted = $false
$logPathValidated = $false
$pathComparer = [System.StringComparer]::OrdinalIgnoreCase

try {
	if ([string]::IsNullOrWhiteSpace($LogPath)) {
		$LogPath = Resolve-FileSystemPath -Path (Join-Path -Path $PSScriptRoot -ChildPath "install_openrouter_translator.log") -Name "LogPath"
	}
	else {
		$LogPath = Resolve-FileSystemPath -Path $LogPath -Name "LogPath"
	}

	if (Test-Path -LiteralPath $LogPath -PathType Container) {
		throw "LogPath must be a file path, not a directory: $LogPath"
	}

	Assert-NoFileAncestor -Path $LogPath -Name "LogPath"
	Assert-NoReparsePoint -Path $LogPath -Name "LogPath"

	if (Test-Path -LiteralPath $LogPath -PathType Leaf) {
		$logAttrs = [System.IO.File]::GetAttributes($LogPath)
		$blockedLogMask = [System.IO.FileAttributes]::ReadOnly -bor [System.IO.FileAttributes]::Hidden -bor [System.IO.FileAttributes]::System -bor [System.IO.FileAttributes]::ReparsePoint
		if (($logAttrs -band $blockedLogMask) -ne 0) {
			throw "Refusing to overwrite protected log file ($logAttrs): $LogPath"
		}
	}

	$comparableLogPath = Get-ComparablePath -Path $LogPath

	$rawSourcePath = $SourcePath
	$rawDestinationPath = $DestinationPath
	$sourceError = $null
	$destinationError = $null
	$resolvedSourcePath = ""
	$resolvedDestinationPath = ""

	try {
		if ([string]::IsNullOrWhiteSpace($SourcePath)) {
			$resolvedSourcePath = Resolve-FileSystemPath -Path (Join-Path -Path $PSScriptRoot -ChildPath "SubtitleTranslate - OpenRouter.as") -Name "SourcePath"
		}
		else {
			$resolvedSourcePath = Resolve-FileSystemPath -Path $SourcePath -Name "SourcePath"
		}
	}
	catch {
		$sourceError = $_.Exception.Message
	}

	try {
		if ([string]::IsNullOrWhiteSpace($DestinationPath)) {
			throw "DestinationPath must not be empty."
		}
		$resolvedDestinationPath = Resolve-FileSystemPath -Path $DestinationPath -Name "DestinationPath"
	}
	catch {
		$destinationError = $_.Exception.Message
	}

	$sourceCollisionCandidate = if (-not [string]::IsNullOrWhiteSpace($resolvedSourcePath)) { Get-ComparablePath -Path $resolvedSourcePath } else { Get-BestEffortCollisionPath -Path $rawSourcePath }
	$destinationCollisionCandidate = if (-not [string]::IsNullOrWhiteSpace($resolvedDestinationPath)) { Get-ComparablePath -Path $resolvedDestinationPath } else { Get-BestEffortCollisionPath -Path $rawDestinationPath }

	if ((-not [string]::IsNullOrWhiteSpace($sourceCollisionCandidate) -and $pathComparer.Equals($sourceCollisionCandidate, $comparableLogPath)) -or
		(-not [string]::IsNullOrWhiteSpace($destinationCollisionCandidate) -and $pathComparer.Equals($destinationCollisionCandidate, $comparableLogPath))) {
		$logPathValidated = $false
		throw "LogPath must not point to the source or destination file."
	}

	$logPathValidated = $true

	if ($null -ne $sourceError) {
		throw $sourceError
	}

	if ($null -ne $destinationError) {
		throw $destinationError
	}

	$SourcePath = $resolvedSourcePath
	$DestinationPath = $resolvedDestinationPath

	Assert-NoReparsePoint -Path $SourcePath -Name "SourcePath"
	Assert-NoFileAncestor -Path $DestinationPath -Name "DestinationPath"
	Assert-NoReparsePoint -Path $DestinationPath -Name "DestinationPath"

	if (Test-Path -LiteralPath $DestinationPath -PathType Container) {
		throw "DestinationPath must be a file path, not a directory: $DestinationPath"
	}

	if ([System.IO.Path]::GetExtension($DestinationPath) -ine ".as") {
		throw "DestinationPath must end with .as: $DestinationPath"
	}

	$destinationDirectory = [System.IO.Path]::GetDirectoryName($DestinationPath)
	if ([string]::IsNullOrWhiteSpace($destinationDirectory) -or -not (Test-Path -LiteralPath $destinationDirectory -PathType Container)) {
		throw "PotPlayer translation extension directory not found: $destinationDirectory"
	}

	$comparableSourcePath = Get-ComparablePath -Path $SourcePath
	$comparableDestinationPath = Get-ComparablePath -Path $DestinationPath
	if ($pathComparer.Equals($comparableSourcePath, $comparableDestinationPath)) {
		throw "SourcePath and DestinationPath must be different files."
	}

	if (-not (Test-Path -LiteralPath $SourcePath -PathType Leaf)) {
		throw "Source file not found: $SourcePath"
	}

	$sourceAttrs = [System.IO.File]::GetAttributes($SourcePath)
	if ((($sourceAttrs -band [System.IO.FileAttributes]::Hidden) -ne 0) -or (($sourceAttrs -band [System.IO.FileAttributes]::System) -ne 0)) {
		throw "Refusing to read Hidden or System source file: $SourcePath"
	}

	$destinationExisted = Test-Path -LiteralPath $DestinationPath -PathType Leaf
	if ($destinationExisted) {
		$destAttrsInitial = [System.IO.File]::GetAttributes($DestinationPath)
		if ((($destAttrsInitial -band [System.IO.FileAttributes]::Hidden) -ne 0) -or (($destAttrsInitial -band [System.IO.FileAttributes]::System) -ne 0)) {
			throw "Refusing to overwrite Hidden or System destination file: $DestinationPath"
		}
	}

	$temporaryName = ".{0}.tmp-codex-{1}" -f ([System.IO.Path]::GetFileName($DestinationPath)), ([guid]::NewGuid().ToString("N"))
	$temporaryPath = Join-Path -Path $destinationDirectory -ChildPath $temporaryName
	[System.IO.File]::Copy($SourcePath, $temporaryPath, $false)
	$tempAttrs = [System.IO.File]::GetAttributes($temporaryPath)
	if (($tempAttrs -band [System.IO.FileAttributes]::ReadOnly) -ne 0) {
		[System.IO.File]::SetAttributes($temporaryPath, ($tempAttrs -band (-bnot [System.IO.FileAttributes]::ReadOnly)))
	}

	$sourceHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $SourcePath).Hash
	$temporaryHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $temporaryPath).Hash
	if ($sourceHash -ne $temporaryHash) {
		throw "Temporary copy verification failed."
	}

	if ($destinationExisted) {
		Assert-NoReparsePoint -Path $DestinationPath -Name "DestinationPath"
		$destAttrs = [System.IO.File]::GetAttributes($DestinationPath)
		if ((($destAttrs -band [System.IO.FileAttributes]::Hidden) -ne 0) -or (($destAttrs -band [System.IO.FileAttributes]::System) -ne 0)) {
			throw "Refusing to overwrite Hidden or System destination file: $DestinationPath"
		}
		$clearedReadOnly = $false
		if (($destAttrs -band [System.IO.FileAttributes]::ReadOnly) -ne 0) {
			[System.IO.File]::SetAttributes($DestinationPath, ($destAttrs -band (-bnot [System.IO.FileAttributes]::ReadOnly)))
			$clearedReadOnly = $true
		}

		$timestamp = Get-Date -Format "yyyyMMdd-HHmmssfff"
		$backupSuffix = [guid]::NewGuid().ToString("N").Substring(0, 8)
		$candidateBackupPath = "$DestinationPath.bak-codex-$timestamp-$backupSuffix"

		try {
			[System.IO.File]::Replace($temporaryPath, $DestinationPath, $candidateBackupPath)
		}
		catch {
			if ($clearedReadOnly) {
				try { [System.IO.File]::SetAttributes($DestinationPath, $destAttrs) } catch {}
			}
			throw
		}

		$temporaryPath = ""
		$backupPath = $candidateBackupPath
		if ($clearedReadOnly) {
			try { [System.IO.File]::SetAttributes($backupPath, $destAttrs) } catch {}
		}

		try {
			$installedHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $DestinationPath).Hash
			if ($sourceHash -ne $installedHash) {
				throw "Installed file verification failed."
			}
		}
		catch {
			$verifyError = $_.Exception.Message
			try {
				if (Test-Path -LiteralPath $DestinationPath -PathType Leaf) {
					$rollbackDestAttrs = [System.IO.File]::GetAttributes($DestinationPath)
					if (($rollbackDestAttrs -band [System.IO.FileAttributes]::ReadOnly) -ne 0) {
						[System.IO.File]::SetAttributes($DestinationPath, ($rollbackDestAttrs -band (-bnot [System.IO.FileAttributes]::ReadOnly)))
					}
				}
				[System.IO.File]::Copy($backupPath, $DestinationPath, $true)
				if ($clearedReadOnly) {
					try { [System.IO.File]::SetAttributes($DestinationPath, $destAttrs) } catch {}
				}
			}
			catch {
				throw "Install failed: $verifyError Rollback also failed: $($_.Exception.Message)"
			}
			throw "Install failed and the previous state was restored from ${backupPath}: $verifyError"
		}
	}
	else {
		[System.IO.File]::Move($temporaryPath, $DestinationPath)
		$temporaryPath = ""

		try {
			$installedHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $DestinationPath).Hash
			if ($sourceHash -ne $installedHash) {
				throw "Installed file verification failed."
			}
		}
		catch {
			$verifyError = $_.Exception.Message
			try {
				if (Test-Path -LiteralPath $DestinationPath -PathType Leaf) {
					Remove-Item -LiteralPath $DestinationPath -Force
				}
			}
			catch {
				throw "Install failed: $verifyError Rollback also failed: $($_.Exception.Message)"
			}
			throw "Install failed and the unverified destination file was removed: $verifyError"
		}
	}

	$installed = Get-Item -LiteralPath $DestinationPath -Force
	$lines = @(
		"OK",
		"Installed=$($installed.FullName)",
		"InstalledLength=$($installed.Length)",
		"InstalledLastWriteTime=$($installed.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss'))"
	)

	if (-not [string]::IsNullOrWhiteSpace($backupPath)) {
		$backup = Get-Item -LiteralPath $backupPath -Force
		$lines += @(
			"Backup=$($backup.FullName)",
			"BackupLength=$($backup.Length)",
			"BackupLastWriteTime=$($backup.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss'))"
		)
	}
	else {
		$lines += "Backup=none (new installation)"
	}

	Write-InstallLog -Path $LogPath -Lines $lines
	Write-Output ($lines -join [Environment]::NewLine)
	exit 0
}
catch {
	$errorMessage = $_.Exception.Message
	if (-not [string]::IsNullOrWhiteSpace($temporaryPath) -and (Test-Path -LiteralPath $temporaryPath -PathType Leaf)) {
		try {
			Remove-Item -LiteralPath $temporaryPath -Force
		}
		catch {
			Write-Warning "Could not remove temporary file '$temporaryPath': $($_.Exception.Message)"
		}
	}

	$lines = @(
		"ERROR",
		$errorMessage
	)

	if ($logPathValidated) {
		Write-InstallLog -Path $LogPath -Lines $lines
	}
	else {
		Write-Warning "Install log was not written because LogPath validation did not complete."
	}
	Write-Error $errorMessage
	exit 1
}
