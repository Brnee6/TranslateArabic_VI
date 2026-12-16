$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$envelope=Get-Content -LiteralPath incoming/channel.json -Raw|ConvertFrom-Json
$bytes=[Convert]::FromBase64String($envelope.payload)
$rsa=[Security.Cryptography.RSA]::Create()
try {
    $rsa.FromXmlString((Get-Content -LiteralPath public.xml -Raw))
    if(!$rsa.VerifyData($bytes,[Convert]::FromBase64String($envelope.signature),[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.RSASignaturePadding]::Pkcs1)){throw 'Invalid signature'}
}finally{$rsa.Dispose()}
$data=[Text.Encoding]::UTF8.GetString($bytes)|ConvertFrom-Json
if($data.product -cne 'TranslateArabic_VI' -or $data.schema -ne 1 -or $data.version -notmatch '^\d+\.\d+(\.\d+)?$'){throw 'Invalid channel'}
$zip='incoming/TranslateArabic_VI.zip'
if((Get-FileHash -LiteralPath $zip).Hash -cne $data.zipSha256){throw 'ZIP mismatch'}
$archive=[IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $zip).Path)
try {
    $entry=$archive.GetEntry('TranslateArabic_VI.exe')
    if($archive.Entries.Count -ne 2 -or $entry.Length -ne $data.size -or $entry.Length -gt 100000000){throw 'Bundle mismatch'}
    [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,"$PWD\TranslateArabic_VI.exe",$false)
}finally{$archive.Dispose()}
if((Get-FileHash -LiteralPath TranslateArabic_VI.exe).Hash -cne $data.sha256){throw 'EXE mismatch'}
$tag='v'+$data.version
$notes=(($data.notes|ForEach-Object {"- $_"}) -join [char]10)+[char]10+[char]10+'SHA-256 (ZIP)  '+$data.zipSha256
$recent=gh release list --limit 1 --exclude-drafts --exclude-pre-releases --json tagName --jq '.[0].tagName // empty'
if($LASTEXITCODE){throw 'Release lookup failed'}
if($recent -and [version]($recent.TrimStart('v')) -ge [version]$data.version){throw 'Version already published or stale'}
gh release create $tag $zip TranslateArabic_VI.exe incoming/channel.json --target $env:GITHUB_SHA --title "TranslateArabic_VI $tag by brnee6" --notes "$notes" --latest
if($LASTEXITCODE){throw 'Publish failed'}