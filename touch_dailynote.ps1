$noteRoot = $env:NOTEPATH
if ([string]::IsNullOrWhiteSpace($noteRoot)) {
	throw 'NOTEPATH is not set.'
}

$today = Get-Date -Format 'yyyy-MM-dd'
$dailyDirectory = Join-Path $noteRoot 'daily'
$dailyFilePath = Join-Path $dailyDirectory "$today.md"

New-Item -ItemType Directory -Path $dailyDirectory -Force | Out-Null

if (-not (Test-Path -LiteralPath $dailyFilePath)) {
	@(
		"# $today"
		'---'
	) | Set-Content -LiteralPath $dailyFilePath -Encoding UTF8
}

code -r $noteRoot -g $dailyFilePath
