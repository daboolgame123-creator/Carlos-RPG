param([string]$EvidenceDirectory = $PSScriptRoot)
$ErrorActionPreference = 'Stop'
$baselineDir = Join-Path (Split-Path $EvidenceDirectory) 'godot06ff2'
& (Join-Path $baselineDir 'summarize.ps1') -EvidenceDirectory $EvidenceDirectory
$current = Get-Content -Raw -Encoding UTF8 (Join-Path $EvidenceDirectory 'summary.json') | ConvertFrom-Json
$baseline = Get-Content -Raw -Encoding UTF8 (Join-Path $baselineDir 'summary.json') | ConvertFrom-Json
$rows = foreach ($row in $current) {
    $prior = @($baseline | Where-Object { $_.scenario -eq $row.scenario -and $_.day -eq $row.day })[0]
    $raw = Get-Content -Raw -Encoding UTF8 (Join-Path $EvidenceDirectory ($row.scenario+'-90.json')) | ConvertFrom-Json
    $old = Get-Content -Raw -Encoding UTF8 (Join-Path $baselineDir ($row.scenario+'-90.json')) | ConvertFrom-Json
    $metrics = @($row.common_metrics.PSObject.Properties | Where-Object Name -Like 'exported:*')
    [ordered]@{
        scenario = $row.scenario; day = $row.day
        meals = @($prior.meals,$row.meals)
        last7_meals = @($prior.meals_last7,$row.meals_last7)
        last7_resident_peak = @($prior.resident_hunger_max_last7,$row.resident_hunger_max_last7)
        last7_hourly_food_min_oak = @($prior.common_stock.oak.hourly_min_last7,$row.common_stock.oak.hourly_min_last7)
        last7_hourly_food_min_willow = @($prior.common_stock.willow.hourly_min_last7,$row.common_stock.willow.hourly_min_last7)
        ending_bread_oak = @($prior.common_stock.oak.ending.bread,$row.common_stock.oak.ending.bread)
        ending_bread_willow = @($prior.common_stock.willow.ending.bread,$row.common_stock.willow.ending.bread)
        paid_production_wages = @($prior.paid_wages,$row.paid_wages)
        caravan_purchase_events_all_purposes = @($old.daily[$row.day].facts.caravan_buy,$raw.daily[$row.day].facts.caravan_buy)
        caravan_sale_events = @($old.daily[$row.day].facts.caravan_sale,$raw.daily[$row.day].facts.caravan_sale)
        common_export_units = ($metrics.Value | Measure-Object -Sum).Sum
        common_cash_oak = @($prior.common_stock.oak.copper,$row.common_stock.oak.copper)
        common_cash_willow = @($prior.common_stock.willow.copper,$row.common_stock.willow.copper)
        copper = $row.copper; complete = $row.complete; errors = $row.errors
    }
}
$rows | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $EvidenceDirectory 'comparison.json') -Encoding UTF8
$natural = foreach ($directory in @($baselineDir,$EvidenceDirectory)) {
    $run = Get-Content -Raw -Encoding UTF8 (Join-Path $directory 'ci-legacy/fresh-90.json') | ConvertFrom-Json
    $last = $run.daily[-1]
    $caravans = @($last.caravans.PSObject.Properties.Value)
    [ordered]@{
        evidence_directory = Split-Path $directory -Leaf
        day = $last.day; meals = $last.economy.meals; paid_production_wages = $last.economy.wages
        purchased_units = ($caravans.purchases | Measure-Object -Sum).Sum
        sold_units = ($caravans.sales | Measure-Object -Sum).Sum
        journeys = ($caravans.journeys | Measure-Object -Sum).Sum
        caravan_cash = ($caravans.copper | Measure-Object -Sum).Sum
        guild_cash_and_escrow = $last.guild_escrow_and_purses.copper
        willow_merchant_cash = $last.market.willow.merchant_copper
        player_assets_unchanged = $run.player_assets_unchanged
        violations = $run.violations; checkpoints = $run.checkpoints
    }
}
$natural | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $EvidenceDirectory 'natural-comparison.json') -Encoding UTF8
$rows | ForEach-Object {
    [pscustomobject]@{scenario=$_.scenario; day=$_.day; meals=($_.meals -join ' -> ');
        wages=($_.paid_production_wages -join ' -> '); export=$_.common_export_units;
        minOak=($_.last7_hourly_food_min_oak -join ' -> '); minWillow=($_.last7_hourly_food_min_willow -join ' -> ')}
} | Format-Table -AutoSize
