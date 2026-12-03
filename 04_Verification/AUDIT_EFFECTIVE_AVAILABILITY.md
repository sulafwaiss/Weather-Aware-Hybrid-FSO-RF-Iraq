# Effective packet availability audit

Manuscript JOC.2026.0518 

Overall result: PASS.

## Scope

Saved-output arithmetic, aggregation, manuscript rounding and MATLAB source inspection. No MATLAB execution or regeneration of the 500 Monte Carlo realizations.

All calculations use saved CSV precision before manuscript rounding. The numerical identity tolerance is 1e-9 percentage points to accommodate CSV serialization. Figure 11 was visually compared with its archived means and percentile endpoints; the raster was not digitized and was not altered.

## Manuscript availability cells

|Table|Row|Mean packet-outage probability|Calculated availability (%)|Display (%)|Result|
|-|-|-:|-:|-:|-|
|15|Original prespecified policy|4.58064820794334e-07|99.999954193517920566600|99.99995|PASS|
|15|Selected on 2021--2023|3.50414179518287e-07|99.999964958582048171300|99.99996|PASS|
|16|Original prespecified policy|1.15634201140095e-06|99.99988436579885990500|99.99988|PASS|
|16|Selected on 2021--2023|9.12313407962835e-07|99.999908768659203716500|99.99991|PASS|
|21|0.5|0|100|100.00000|PASS|
|21|1.0|1.22437343587354e-14|99.99999999999877562656412646|100.00000|PASS|
|21|2.0|3.85472299939442e-07|99.999961452770006055800|99.99996|PASS|
|21|3.0|2.57096468774988e-07|99.999974290353122501200|99.99997|PASS|
|21|5.0|8.18313620513031e-07|99.999918168637948696900|99.99992|PASS|
|22|Nominal weather state|3.50414179518e-07|99.999964958582048200|99.99996|PASS|
|22|Turbulence only|1.16652313261e-06|99.99988334768673900|99.99988|PASS|
|22|Pointing jitter only|3.65721046659e-07|99.999963427895334100|99.99996|PASS|
|22|Rician RF fading only|0.00124776982418|99.87522301758200|99.87522|PASS|
|22|Joint severe|0.00132703724691|99.86729627530900|99.86730|PASS|

## Correction

Table 22, nominal weather state: 99.99997% was corrected to 99.99996%. The archived value is 99.9999649586%, consistent with Table 15. This is a last-digit display correction, not a change to model outputs.

## Source and averaging review

* Core extension: `policyMetrics`, `monteCarloAnalysis`, `blerGoodputAnalysis`, `linkPerformance` and `deliveryModel`.
* 2025 evaluation: `summaryRow` and the archived row-level controller state.
* Causal/temporal audit: `rowPerformance`, `summarize` and `channelAblation`.
* Each row probability is computed before arithmetic row averaging; outage rows have probability 1.
* Combined-site means use row counts. Monte Carlo and non-nominal ablation summaries average realization-level metrics. Percentile endpoints are also realization-level.
* The nominal ablation is one replay, not 500 independent realizations.

## Reproduce this check

```text
python audit\_effective\_availability.py <extracted-code-package>/03\_Results <manuscript>/paper.tex <audit-output-directory>
```

Source hashes and every numerical check are recorded in effective\_availability\_audit.json.

