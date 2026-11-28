param(
    [string]$Out = "zig-out/look/compare.png",
    [Parameter(Mandatory = $true, ValueFromRemainingArguments = $true)]
    [string[]]$Columns
)

Add-Type -AssemblyName System.Drawing

$items = @()
foreach ($col in $Columns) {
    $parts = $col -split '=', 2
    if ($parts.Count -ne 2) { throw "Expected 'Label=Path', got: $col" }
    $label = $parts[0]
    $path = (Resolve-Path $parts[1]).Path
    $bmp = [System.Drawing.Bitmap]::FromFile($path)
    $items += [PSCustomObject]@{ Label = $label; Bitmap = $bmp }
}

$pad = 4
$headerH = 34
[int]$totalW = ($items | ForEach-Object { $_.Bitmap.Width } | Measure-Object -Sum).Sum + $pad * ($items.Count - 1)
[int]$maxH = ($items | ForEach-Object { $_.Bitmap.Height } | Measure-Object -Maximum).Maximum + $headerH

$canvas = New-Object System.Drawing.Bitmap($totalW, $maxH)
$g = [System.Drawing.Graphics]::FromImage($canvas)
$g.Clear([System.Drawing.Color]::FromArgb(18, 22, 26))
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit

$font = New-Object System.Drawing.Font("Segoe UI", 14, [System.Drawing.FontStyle]::Bold)
$brush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(235, 238, 240))
$fmt = New-Object System.Drawing.StringFormat
$fmt.Alignment = [System.Drawing.StringAlignment]::Center
$fmt.LineAlignment = [System.Drawing.StringAlignment]::Center

$x = 0
foreach ($item in $items) {
    $rect = New-Object System.Drawing.RectangleF($x, 0, $item.Bitmap.Width, $headerH)
    $g.DrawString($item.Label, $font, $brush, $rect, $fmt)
    $g.DrawImage($item.Bitmap, $x, $headerH, $item.Bitmap.Width, $item.Bitmap.Height)
    $x += $item.Bitmap.Width + $pad
    $item.Bitmap.Dispose()
}

$g.Dispose()
$font.Dispose()
$brush.Dispose()
$fmt.Dispose()

$outFull = [System.IO.Path]::GetFullPath($Out)
$canvas.Save($outFull, [System.Drawing.Imaging.ImageFormat]::Png)
$canvas.Dispose()
Write-Output "$Out ${totalW}x${maxH}"
