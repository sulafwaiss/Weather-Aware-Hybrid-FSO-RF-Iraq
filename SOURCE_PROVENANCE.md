# Source provenance for the public v1.0.0 publication candidate



## NOAA GHCNh visibility

* Provider: NOAA National Centers for Environmental Information (NCEI), Global Historical Climatology Network-hourly, Version 1.
* Dataset identifier: DOI 10.25921/jp3d-3v19.
* Product page: https://www.ncei.noaa.gov/products/global-historical-climatology-network-hourly
* Source selector: station-year visibility reports for 2021, 2022, 2023, 2024 and 2025 at the following station identifiers.

|Study site|GHCNh station identifier|Reference latitude (N)|Reference longitude (E)|
|-|-|-:|-:|
|Baghdad|IZI0000ORBI|33.2625|44.2346|
|Basrah|IZI0000ORMM|30.5491|47.6621|
|Mosul|IZI0000ORBM|36.3058|43.1474|
|Rutbah|IZM00040642|33.0333|40.2833|

The manuscript records a NOAA access date of **12 September 2026**. This is a bibliographic access record, not independently authenticated evidence that every 2021–2025 file was downloaded on that day. The raw 2025 station files are bundled in `02\_Inputs/NOAA\_GHCNh\_2025.zip` as `GHCNh\_<station-id>\_2025.psv`. Raw 2021–2024 station-year files and original HTTP retrieval logs are not in this package. The processed 2021–2024 common-hour data and multi-distance states are supplied instead.

The code retains visibility quality codes 1 and 4, assigns reports to the nearest UTC hour within 30 minutes, and does not interpolate or forward-fill visibility. The exact raw-column handling, duplicate treatment and validity checks are in `BUILD\_2025\_PHYSICAL\_STATE.m`; earlier-stage state/configuration checks remain in the core code.

## Copernicus/ECMWF ERA5 total precipitation

* Dataset: `reanalysis-era5-single-levels`, hourly single-level reanalysis.
* Dataset DOI: 10.24381/cds.adbb2d47.
* Product page: https://cds.climate.copernicus.eu/datasets/reanalysis-era5-single-levels
* Variable: `total\_precipitation`; NetCDF short name `tp`; source unit metres.
* Study interval: 2021-01-01 00:00 UTC through 2025-12-31 23:00 UTC.
* Collocation: bilinear interpolation of each hourly field to the corresponding GHCNh station coordinate, not to a city centroid.
* Conversion: one-hour accumulated `tp` in metres × 1000 gives mm over one hour, numerically reported as hourly-mean mm/h. This is not an instantaneous peak rain rate.
* The delivered 2025 NetCDF is `data\_stream-oper\_stepType-accum.nc` in `02\_Inputs/ERA5\_Rainfall\_2025.zip`.

The manuscript records an ERA5 dataset access date of **29 August 2026**. The bundled 2025 NetCDF history records GRIB-to-NetCDF conversion at **2026-09-12T04:27**, using cfgrib 0.9.15.1/ecCodes 2.48.0, with stream `oper` and stepType `accum`. This conversion timestamp is not asserted to be the actual source-download time. The 2025 importer checks all 8,760 hourly fields and exact annual endpoints.

**Not recovered from the supplied files:** the original CDS request JSON, request IDs, requested grid/bounding box, exact per-request download timestamps, and original 2021–2024 ERA5 NetCDF files. The original request details must be recovered from the author's CDS download history or explicitly reported as unavailable. The processing selectors above must not be presented as a verbatim copy of an unavailable original CDS request. End-to-end raw-source regeneration for 2021–2024 is not established by this package; downstream replay from the supplied processed states is supported.

## Restricted Iraqi rain-gauge workbooks

Provider attribution in the manuscript: Iraqi Ministry of Agriculture agrometeorological records. These records were used only for the separate daily/monthly rainfall cross-check, not to select controller thresholds or to construct the primary NOAA-coordinate hybrid-link replay.

|Source filename expected by validation code|Agricultural station|
|-|-|
|Baghdad.xlsx|Abu Ghraib|
|Basra.xlsx|Abu Al-Khaseeb|
|Mosul.xlsx|Mosul|
|Anbar.xlsx|Rutba|
|Al-Muthanna.xlsx|Salman|

The code reads rows 8 onward, column B as dates and column C as daily rainfall in mm, restricts dates to 2021–2024, and pairs only finite observed gauge days with station-matched ERA5 daily totals. Missing days are not filled. The wet-day threshold is 0.1 mm, and monthly summaries require at least 80% paired valid days in the calendar month.

The validation function is `rainGaugeValidation` in `HYBRID\_FSO\_RF\_LIMITATION\_ROBUSTNESS\_v1\_9.m`. It expects a separate ERA5 daily table with `Accumulation\_Day\_UTC`, `Station`, and `ERA5\_DailyTotal\_mm`. Neither that paired daily table nor the restricted workbooks is distributed here.

Shareable derived outputs are preserved in:

* `03\_Results/Core\_2021\_2024/Hybrid\_v1\_9\_ERA5\_Gauge\_Validation.csv` (18 summary fields).
* `03\_Results/Core\_2021\_2024/Table\_R10\_ERA5\_vs\_Iraqi\_Gauge\_Validation.csv` (publication summary).

These files permit inspection and table reconciliation, not recalculation of day-level RMSE, correlations or contingency scores without the underlying daily pairs. An authorized data holder can run the supplied validation function. No source-workbook receipt date, provider contact/accession, workbook checksum, agricultural-station coordinate file or permission letter was supplied. The corresponding author must document these before archival publication; this package does not invent them. Shareable paired daily data may be added only if the provider permits their redistribution.

## Configuration, random numbers and integrity

`PROCESSING\_CONFIGURATION.json` gives the portable study settings. Original MATLAB `.mat` configurations and all numerical CSV outputs are retained unchanged. The main stochastic-channel analysis uses 500 realizations per scenario, MT19937 initialized once with seed **20260906**, and inverse-CDF draws. The one-factor analysis uses deterministic common counter-based variates with base **20260926**, incremented by `6\*n` per realization. The 2,000-replicate, within-site 168-hour block bootstrap uses the counter base expression \*\*917531 + (b−1)*4096 + (s−1)1024*. The precise mixer is `counterUniform` in `CAUSAL\_TEMPORAL\_ROBUSTNESS\_AUDIT.m`.

`FILE\_MANIFEST\_SHA256.json` identifies the packaged bytes. `verify\_release.py` checks those files without MATLAB. `RUN\_ALL\_HYBRID\_FSO\_RF\_2021\_2025.m` is the MATLAB R2024a entry point; the default run rebuilds 2025 and replays the portable core, holdouts and audits. The restricted gauge recalculation is outside that default distributable run. A full MATLAB rerun has not been performed in the current editing environment.

