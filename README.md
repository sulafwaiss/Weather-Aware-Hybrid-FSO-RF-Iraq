# Weather-Aware Stateful Hybrid FSO/RF Switching with RF MCS Adaptation

This package supports the manuscript **“Weather-Aware Stateful Hybrid FSO/RF Switching with RF MCS Adaptation: A Multi-Site Study Using Synchronized Atmospheric Data from Iraq.”**

## Which code should be used?

Run only the master script at the package root:

```matlab
RUN\_ALL\_HYBRID\_FSO\_RF\_2021\_2025
```

The master script calls the six current analysis functions in `01\_Code/Unified\_2021\_2025`:

1. `BUILD\_2025\_PHYSICAL\_STATE.m`
2. `VERIFY\_2024\_FIXED\_POLICY.m`
3. `EVALUATE\_2025\_FIXED\_POLICY.m`
4. `UNIFIED\_2021\_2025\_ANALYSIS.m`
5. `POLICY\_ENDPOINT\_RELIABILITY\_AUDIT.m`
6. `CAUSAL\_TEMPORAL\_ROBUSTNESS\_AUDIT.m`

Earlier scripts are retained under `01\_Code/Core\_2021\_2024` only to document the analysis history. They are not the recommended entry point for reproducing the final five-year results.

With `runCoreReproduction=true` (the default), the master script also runs the
portable benchmark, deterministic robustness, chronological-selection,
corrected Gamma--Gamma Monte Carlo, and analytical BLER/goodput analyses from
`01\_Code/Core\_2021\_2024`. The Iraqi rain-gauge workbooks cannot be redistributed;
therefore the gauge cross-check and the limitation-analysis outputs that depend
on those workbooks are supplied as audited reference outputs in `03\_Results`.

## Scientific chronology

|Period|Role|
|-|-|
|2021–2023|Development and policy selection|
|2024|First retrospective chronological holdout; excluded from selection|
|2025|Second retrospective chronological holdout; excluded from selection and retuning|
|2021–2025|Descriptive aggregate only|

The selected policy is E6/R8/N2: a 6-dB FSO exit margin, an 8-dB re-entry margin, and two contiguous hours of re-entry confirmation. The original comparator is E10/R12/N2.

The endpoint audit additionally replays two policies identified only from the
2021--2023 Pareto table: E6/R8/N1 (minimum-RF / maximum-goodput endpoint) and
E6/R10/N3 (minimum-switch endpoint). Neither 2024 nor 2025 is used to choose
these comparators. The audit also reports the observed-row fractions satisfying
analytical packet-outage targets of $10^{-3}$, $10^{-5}$, and $10^{-6}$.

The causal/temporal audit adds three holdout-only checks without retuning:
0--3 h delayed-input replay, severe-channel one-factor ablation, and paired
168-h block-bootstrap intervals. The delayed replay makes decisions from the
lagged FSO/RF state and evaluates service on the contemporaneous state; the
first lag hours of each contiguous segment are excluded as warm-up. The
one-factor audit separates severe turbulence, pointing jitter, and Rician RF
fading using common counter-based random numbers.

## Package contents

* `01\_Code` — MATLAB analysis code.
* `02\_Inputs` — reference 2021–2024 state/configuration and raw 2025 NOAA/ERA5 archives.
* `03\_Results` — audited reference outputs used by the manuscript.
* `MANUSCRIPT\_SCOPE\_NOTE.txt` — scope boundaries synchronized with the Q1-strengthened manuscript.
* The manuscript PDF and complete LaTeX source are supplied separately for journal upload and are not duplicated inside this Additional File 1 archive.
* `05\_Reproduced\_Results` — created when the master script is run.

## Reproduction

1. Extract the archive without changing the directory structure.
2. Open MATLAB R2024a or a compatible later release.
3. Set the current folder to the extracted package root.
4. Run `RUN\_ALL\_HYBRID\_FSO\_RF\_2021\_2025`.

The default run rebuilds the 2025 physical state from the raw NOAA and ERA5 archives, reproduces the distributable 2021--2024 analyses, replays the two headline policies, and completes the Pareto-endpoint/reliability and causal/temporal audits. To save time, set `rebuild2025FromRaw=false` and/or `runCoreReproduction=false` at the top of the master script; the included audited reference outputs will then be used.

The Gamma--Gamma implementation uses the Al-Habash plane-wave form. Because
the stored variable is the Rytov variance `sigmaR2 = sigma\_R^2`, the denominator
term is implemented as `sigmaR2^(6/5)`, which is equivalent to
`sigma\_R^(12/5)`. Corrected Monte Carlo variates are drawn by inverse-CDF
sampling from a fixed MT19937 uniform stream.

## Interpretation boundaries

* The 2024 and 2025 tests are retrospective chronological holdouts, not prospective field trials.
* The pooled 2021–2025 values are descriptive because 2021–2023 contributed to policy selection.
* BLER, packet outage, analytical PHY goodput, and the conditional serialization-and-retry delay proxy are analytical comparison metrics rather than receiver or field measurements.
* The primary operational improvement is reduced switching. The goodput improvements are smaller: approximately 0.142% in 2024 and 0.320% in 2025.
* Physical service availability and packet-reliability qualification are reported separately. A non-negative optical power margin is not interpreted as a packet-reliability guarantee.
* The 5-km RF baseline is a free-space reference case. The included 3-dB and 6-dB RF penalties expose the limited long-hop reserve; they do not establish an urban path-loss model.
* The delayed-input results are causal stress replays, not a model of a specific operational telemetry system. The weekly block bootstrap quantifies sensitivity to temporal clustering in the observed holdouts but does not replace field-channel measurements.



## Terminology synchronization with the revised manuscript

The revised manuscript uses **analytical PHY goodput** for the quantity computed as `R\*(1-BLER)` and uses **conditional serialization-and-retry delay proxy** for the quantity that combines packet serialization time with retry-feedback waiting time. The delay proxy is not presented as end-to-end latency because propagation, processing, scheduling, queueing, and higher-layer delays are outside the analytical model.

For backward compatibility and exact reproduction of the archived numerical outputs, several MATLAB structures, CSV columns, and filenames retain legacy labels such as `ConditionalLatency\_ms` or `BLER\_Goodput\_Latency`. These names refer to the same delay-proxy quantity reported in the revised manuscript; no numerical values, controller decisions, or archived result tables were changed.

## 

