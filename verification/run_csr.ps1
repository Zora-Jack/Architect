param([string]$IcarusBin = 'C:\iverilog\bin')
$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    & (Join-Path $IcarusBin 'iverilog.exe') -g2012 -s tb_csr -o csr.vvp tb_csr.sv ..\myCPU\csr.v
    if ($LASTEXITCODE -ne 0) { throw 'CSR compile failed' }
    & (Join-Path $IcarusBin 'vvp.exe') csr.vvp | Tee-Object -FilePath csr.log
    if ($LASTEXITCODE -ne 0) { throw 'CSR simulation failed' }
} finally {
    Pop-Location
}
