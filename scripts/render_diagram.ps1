$ErrorActionPreference = 'Stop'
$root = 'D:/core_z7'
$mmd = "$root/docs/fpga_architecture.mmd"
$outPng = "$root/docs/fpga_architecture.png"
$outSvg = "$root/docs/fpga_architecture.svg"

if (Get-Command mmdc -ErrorAction SilentlyContinue) {
    mmdc -i $mmd -o $outPng
    mmdc -i $mmd -o $outSvg
    Write-Output "Rendered: $outPng"
    Write-Output "Rendered: $outSvg"
} else {
    Write-Output "mmdc not found. Install Mermaid CLI: npm i -g @mermaid-js/mermaid-cli"
    Write-Output "Then run: powershell -ExecutionPolicy Bypass -File D:/core_z7/scripts/render_diagram.ps1"
}
