HYBRID FSO/RF UNIFIED 2021-2025 RESULTS
========================================

Scientific design
-----------------
2021-2023 : development / policy-selection period
2024      : retrospective chronological holdout 1, excluded from selection
2025      : retrospective chronological holdout 2, excluded from selection
2021-2025 : descriptive aggregate only

Final selected policy: E6/R8/N2
Original comparator  : E10/R12/N2
Retuning in 2024/2025: NO
Primary dynamic sites: Baghdad + Basrah
Primary distance     : 5 km

Row-count audit
---------------
2021-2024 distance-state rows : 394190
2025 distance-state rows      : 101555
2021-2025 total rows          : 495745
Primary 5-km rows, 2021-2025 : 79868
Primary 5-km rows, 2024      : 16397
Primary 5-km rows, 2025      : 16778

2024 reproduction gate
----------------------
PASS: all 2024 manuscript reference values reproduced.

Annual selected-policy results @ 5 km, Baghdad + Basrah
--------------------------------------------------------
2021 | DEVELOPMENT            | rows=15857 | RF residence=0.258561 % | switches/1000=1.294102 | PHY goodput=998.326439 Mbps | effective availability=99.999987815 % | outage=1.21847453912e-07
2022 | DEVELOPMENT            | rows=15613 | RF residence=3.112791 % | switches/1000=9.954112 | PHY goodput=979.974495 Mbps | effective availability=99.999841727 % | outage=1.58273482333e-06
2023 | DEVELOPMENT            | rows=15223 | RF residence=1.872167 % | switches/1000=7.295052 | PHY goodput=987.954811 Mbps | effective availability=99.999905270 % | outage=9.47304539796e-07
2024 | HOLDOUT_1              | rows=16397 | RF residence=0.701348 % | switches/1000=3.109211 | PHY goodput=995.483798 Mbps | effective availability=99.999964959 % | outage=3.50414179518e-07
2025 | HOLDOUT_2              | rows=16778 | RF residence=1.853618 % | switches/1000=7.761413 | PHY goodput=988.059184 Mbps | effective availability=99.999908769 % | outage=9.12313407963e-07

Holdout comparison
------------------
2024 | switching reduction selected vs original = 23.809524 % | goodput change = 1.412624 Mbps | RF residence change = -0.219552 pp
2025 | switching reduction selected vs original = 18.589744 % | goodput change = 3.153238 Mbps | RF residence change = -0.488735 pp

Pareto-endpoint and reliability audit
-------------------------------------
Policy_Endpoint_Holdout_Comparison.csv replays, without holdout selection,
the selected knee, the original reference, the development minimum-RF /
maximum-goodput Pareto endpoint E6/R8/N1, and the development minimum-switch
Pareto endpoint E6/R10/N3. It also reports observed-row fractions satisfying
analytical packet-outage targets of 1e-3, 1e-5, and 1e-6. Physical service
availability and packet-reliability qualification are intentionally distinct.

Causal and temporal robustness audit
------------------------------------
Delayed_Input_Holdout_Replay.csv evaluates 0--3 h input delays. Decisions use
the lagged FSO/RF state, while physical service and packet performance are
evaluated on the contemporaneous state. At one hour, physical availability is
99.857494% in 2024 and 99.682210% in 2025, showing that the nominal zero-delay
replay is not a real-time guarantee.

Severe_Channel_OneFactor_Ablation.csv separates the severe turbulence,
pointing-jitter, and Rician-fading contributions. Rician RF fading produces
the largest physical-availability loss, whereas turbulence produces the
largest isolated increase in RF residence and switching. The joint row
reproduces the adverse direction and scale of the original severe scenario.

Holdout_WeeklyBlock_Bootstrap.csv reports paired 95% calendar-week cluster
bootstrap intervals. The switching-reduction intervals remain positive:
11.11--39.39% in 2024 and 11.03--26.92% in 2025.

Interpretation rule
-------------------
The 2021-2025 aggregate is descriptive and must not be presented as an independent validation statistic because 2021-2023 contributed to policy selection. Retrospective temporal evidence independent of policy selection is provided by 2024 and 2025 separately.

Terminology note
----------------
In the revised manuscript, `PHYGoodput_Mbps` is reported as analytical PHY goodput.
Legacy fields named `ConditionalLatency_ms` are reported more precisely as the
conditional serialization-and-retry delay proxy. The proxy excludes propagation,
processing, scheduling, queueing, and higher-layer delays. Archived filenames and
column names are intentionally unchanged so that the supplied outputs remain exactly
traceable to the MATLAB implementation.
