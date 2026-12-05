param([string]$EvidenceDirectory = $PSScriptRoot)
$ErrorActionPreference = 'Stop'
function Value($Object, [string]$Key) {
    $property = $Object.PSObject.Properties[$Key]
    if ($null -eq $property) { return 0 }
    return $property.Value
}
function Difference($After, $Before) {
    $result = [ordered]@{}
    foreach ($property in $After.PSObject.Properties) {
        $result[$property.Name] = $property.Value - (Value $Before $property.Name)
    }
    return $result
}
$rows = @()
foreach ($file in Get-ChildItem -LiteralPath $EvidenceDirectory -Filter '*-90.json' -File) {
    $run = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($day in @(30, 90)) {
        if ($run.daily.Count -le $day) { continue }
        $current = $run.daily[$day]
        $previous = $run.daily[$day - 7]
        $week = @($run.daily[($day - 6)..$day])
        $labor = [ordered]@{}
        foreach ($person in $current.people.PSObject.Properties.Name) {
            $labor[$person] = [ordered]@{}
            foreach ($kind in @('work','walk','home_rest','merchant_present')) {
                $hours = @($week | ForEach-Object { $_.duty.$person.$kind })
                $labor[$person][$kind] = [math]::Round(($hours | Measure-Object -Sum).Sum, 4)
            }
        }
        $stock = [ordered]@{}
        foreach ($village in @('oak','willow')) {
            $endpoints = @($week | ForEach-Object { $_.commons.villages.$village.inventory.bread })
            $hourly = @($week | Where-Object { $_.PSObject.Properties.Name -contains 'food_min_hourly' } | ForEach-Object { $_.food_min_hourly.$village })
            $stock[$village] = [ordered]@{
                ending = $current.commons.villages.$village.inventory
                daily_end_min_last7 = ($endpoints | Measure-Object -Minimum).Minimum
                daily_end_max_last7 = ($endpoints | Measure-Object -Maximum).Maximum
                hourly_min_last7 = if ($hourly.Count) { ($hourly | Measure-Object -Minimum).Minimum } else { $null }
                copper = $current.commons.villages.$village.copper
            }
        }
        $peaks = @($week | ForEach-Object { $_.peak.PSObject.Properties.Value })
        $rest = @($week | ForEach-Object { $_.duty.PSObject.Properties.Value.home_rest })
        $hungerEpisodes = @(foreach ($sample in $run.daily[1..$day]) {
            foreach ($person in $sample.peak.PSObject.Properties) {
                if ($person.Value -ge 24) {
                    [ordered]@{day=$sample.day; person=$person.Name; peak=$person.Value}
                }
            }
        })
        $rows += [ordered]@{
            scenario = $run.scenario; day = $day; checks = $run.checks; errors = $run.errors
            complete = ($run.daily.Count -eq $run.days + 1)
            copper = $current.world.explained.copper
            world_valid = $current.world.valid
            meals = $current.economy.meals
            resident_meals = Value $current.facts 'meal'
            driver_meals = Value $current.facts 'caravan_meal'
            meals_last7 = $current.economy.meals - $previous.economy.meals
            facts_last7 = Difference $current.facts $previous.facts
            production_total = $current.economy.produced
            production_last7 = Difference $current.economy.produced $previous.economy.produced
            common_metrics = $current.commons.metrics
            common_last7 = Difference $current.commons.metrics $previous.commons.metrics
            natural_harvest_total = $current.commons.created
            resident_hunger_max_last7 = ($peaks | Measure-Object -Maximum).Maximum
            resident_home_rest_min_last7 = ($rest | Measure-Object -Minimum).Minimum
            resident_daily_peak_ge24 = $hungerEpisodes
            common_stock = $stock
            labor_hours_last7 = $labor
            people = $current.people
            caravans = $current.caravans
            paid_completed = $current.economy.completed
            paid_completed_last7 = Difference $current.economy.completed $previous.economy.completed
            paid_wages = $current.economy.wages
            paid_wages_last7 = $current.economy.wages - $previous.economy.wages
        }
    }
}
$rows | ConvertTo-Json -Depth 14 | Set-Content -LiteralPath (Join-Path $EvidenceDirectory 'summary.json') -Encoding UTF8
$rows | ForEach-Object {
    [pscustomobject]@{scenario=$_.scenario; day=$_.day; meals=$_.meals; last7=$_.meals_last7;
        oak=$_.common_stock.oak.ending.bread; willow=$_.common_stock.willow.ending.bread;
        hunger7=[math]::Round($_.resident_hunger_max_last7,3); copper=$_.copper; errors=$_.errors.Count}
} | Format-Table -AutoSize
