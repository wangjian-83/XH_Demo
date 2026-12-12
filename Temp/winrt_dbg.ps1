param([string]$Path)
$ErrorActionPreference = 'Stop'
try {
  Add-Type -AssemblyName System.Runtime.WindowsRuntime
  $null = [Windows.Storage.StorageFile,Windows.Storage,ContentType=WindowsRuntime]
  $m = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -like 'IAsyncOperation*' })[0]
  Write-Output ($m.ToString())
  $t = $m.MakeGenericMethod([Windows.Storage.StorageFile]).Invoke($null, @([Windows.Storage.StorageFile]::GetFileFromPathAsync($Path)))
  $t.Wait(-1) | Out-Null
  Write-Output ("OPEN_OK " + $t.Result.Path)
} catch {
  Write-Output ("ERR1 " + $_.Exception.Message)
  if ($_.Exception.InnerException) { Write-Output ("ERR2 " + $_.Exception.InnerException.Message) }
  if ($_.Exception.InnerException.InnerException) { Write-Output ("ERR3 " + $_.Exception.InnerException.InnerException.Message) }
}
