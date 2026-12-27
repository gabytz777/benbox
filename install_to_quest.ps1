# Installs and launches benbox on a Quest connected by USB (Developer Mode on, USB debugging allowed).
$adb = 'C:\Users\Acer\VRTools\android-sdk\platform-tools\adb.exe'
$apk = Join-Path $PSScriptRoot 'build\benbox-quest.apk'
& $adb devices -l
& $adb install -r $apk
if ($LASTEXITCODE -eq 0) {
    & $adb shell monkey -p com.sandbox.vrsandbox -c android.intent.category.LAUNCHER 1 | Out-Null
    Write-Host 'Installed and launched. Put on the headset.'
}
