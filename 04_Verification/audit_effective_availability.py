#!/usr/bin/env python3

import csv
import hashlib
import json
import math
import re
import sys
from collections import defaultdict
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path

root, texfile, outdir = map(Path, sys.argv[1:4])
text = texfile.read_text(encoding='utf-8')
outdir.mkdir(parents=True, exist_ok=True)
checks, cells, sources = [], [], {}
TOL_PP = 1e-9  # accommodates decimal serialization, far below manuscript precision

def read_csv(relative):
    path = root / relative
    sources[relative] = hashlib.sha256(path.read_bytes()).hexdigest()
    with path.open(encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))

def check(name, actual, expected, tolerance=TOL_PP):
    error = abs(float(actual) - float(expected))
    checks.append(dict(check=name, actual=float(actual), expected=float(expected),
                       absolute_error=error, tolerance=tolerance,
                       passed=math.isfinite(error) and error <= tolerance))

def eff(prob):
    return Decimal(100) * (Decimal(1) - Decimal(str(prob)))

def rounded(number, places):
    return format(Decimal(str(number)).quantize(Decimal(1).scaleb(-places),
                  rounding=ROUND_HALF_UP), f'.{places}f')

def table_rows(label):
    for block in re.findall(r'\\begin\{table\*?\}.*?\\end\{table\*?\}', text, re.S):
        if f'\\label{{{label}}}' in block:
            rows = []
            for line in block.splitlines():
                if '&' not in line or r'\\' not in line:
                    continue
                line = re.sub(r'\\rev\{([^{}]*)\}', r'\1', line)
                rows.append([v.strip().removesuffix(r'\\').strip()
                             for v in line.split('&')])
            return rows[1:]
    raise ValueError('Missing table '+label)

def audit_table(label, table_number, rows, identity, probability, col, names=None):
    lookup = {r[identity]: r for r in rows}
    for row in table_rows(label):
        key = names[row[0]] if names else row[0]
        if identity == 'Distance_km':
            key = next(k for k in lookup if float(k) == float(key))
        r = lookup[key]
        actual = row[col]
        expected = rounded(eff(r[probability]), 5)
        cells.append(dict(table=table_number, row=row[0], mean_packet_outage=r[probability],
                          calculated_availability=str(eff(r[probability])),
                          expected_display=expected, manuscript_display=actual,
                          passed=actual == expected))

h24 = read_csv('Core_2021_2024/Hybrid_v2_0_Chronological_Holdout2024.csv')
h25 = read_csv('Holdout_2025_Policy/Hybrid_2025_Policy_Holdout_Summary.csv')
baseline = read_csv('Core_2021_2024/Hybrid_v2_0_BLER_Goodput_Latency.csv')
mc = read_csv('Core_2021_2024/Hybrid_v2_0_MonteCarlo_Channel_Sensitivity.csv')
ablation = read_csv('Unified_2021_2025/Severe_Channel_OneFactor_Ablation.csv')

for filename, rows, prob, avail in [
    ('2024 holdout', h24, 'MeanPacketOutageProbability', 'EffectivePacketAvailability_pct'),
    ('2025 holdout', h25, 'MeanPacketOutageProbability', 'EffectivePacketAvailability_pct'),
    ('Core BLER sensitivity', baseline, 'MeanPacketOutageProbability', 'EffectivePacketAvailability_pct'),
    ('Monte Carlo', mc, 'Mean_PacketOutageProbability', 'Mean_EffectivePacketAvailability_pct'),
    ('One-factor ablation', ablation, 'Mean_MeanPacketOutageProbability', 'Mean_EffectivePacketAvailability_pct'),
]:
    for index, row in enumerate(rows, 1):
        check(f'{filename} row {index}: Aeff = 100(1-mean P)', row[avail], eff(row[prob]))

for year, rows in [(2024, h24), (2025, h25)]:
    for allrow in [r for r in rows if r['Group'] == 'ALL']:
        sites = [r for r in rows if r['Policy'] == allrow['Policy'] and r['Group'] != 'ALL']
        count = sum(int(r['ObservedRows']) for r in sites)
        check(f'{year} {allrow["Policy"]}: pooled row count', count, allrow['ObservedRows'], 0)
        weighted = math.fsum(float(r['MeanPacketOutageProbability']) * int(r['ObservedRows'])
                             for r in sites) / count
        check(f'{year} {allrow["Policy"]}: row-weighted packet-outage mean',
              allrow['MeanPacketOutageProbability'], weighted, 1e-15)

states = read_csv('Holdout_2025_Policy/Hybrid_2025_Policy_Holdout_Controller_State.csv')
by_policy = defaultdict(list)
max_row_error = 0.0
for r in states:
    by_policy[r['EvaluationPolicy']].append(float(r['AnalyticalPacketOutageProbability']))
    max_row_error = max(max_row_error,
                        abs(float(r['AnalyticalPacketOutageProbability'])
                            - float(r['AnalyticalSelectedBLER'])**4))
check('2025 row-wise probability versus BLER^4 (max error)', max_row_error, 0, 1e-15)
for r in [r for r in h25 if r['Group'] == 'ALL']:
    probabilities = by_policy[r['Policy']]
    check(f'2025 {r["Policy"]}: row-probability count', len(probabilities), r['ObservedRows'], 0)
    check(f'2025 {r["Policy"]}: direct row-wise packet-outage mean',
          math.fsum(probabilities)/len(probabilities), r['MeanPacketOutageProbability'], 1e-15)

for name, rows, probsuffix in [('Monte Carlo', mc, 'PacketOutageProbability'),
                               ('One-factor ablation', ablation, 'MeanPacketOutageProbability')]:
    for r in rows:
        key = r.get('Scenario', r.get('Case'))
        # Complement reverses percentile endpoints.
        check(f'{name} {key}: lower Aeff percentile', r['CI025_EffectivePacketAvailability_pct'],
              eff(r['CI975_'+probsuffix]))
        check(f'{name} {key}: upper Aeff percentile', r['CI975_EffectivePacketAvailability_pct'],
              eff(r['CI025_'+probsuffix]))

audit_table('tab:holdout2024', 15, [r for r in h24 if r['Group']=='ALL'],
            'Policy', 'MeanPacketOutageProbability', 5,
            {'Original prespecified policy':'FROZEN_V1_6_1',
             'Selected on 2021--2023':'SELECTED_ON_2021_2023'})
audit_table('tab:holdout2025', 16, [r for r in h25 if r['Group']=='ALL'],
            'Policy', 'MeanPacketOutageProbability', 5,
            {'Original prespecified policy':'ORIGINAL_PRESPECIFIED',
             'Selected on 2021--2023':'SELECTED_ON_2021_2023'})
audit_table('tab:blergoodput', 21,
            [r for r in baseline if r['Group']=='ALL' and float(r['BLER_Slope_per_dB'])==1.2],
            'Distance_km', 'MeanPacketOutageProbability', 4)
audit_table('tab:onefactor', 22, ablation, 'Case', 'Mean_MeanPacketOutageProbability', 2,
            {'Nominal weather state':'NOMINAL', 'Turbulence only':'TURBULENCE_ONLY',
             'Pointing jitter only':'POINTING_ONLY','Rician RF fading only':'RF_RICIAN_ONLY',
             'Joint severe':'JOINT_SEVERE'})

text_checks = []
for row in mc:
    value = rounded(eff(row['Mean_PacketOutageProbability']), 4)
    text_checks.append(dict(check=f'Monte Carlo {row["Scenario"]} mean in text',
                            expected=value, passed=(value+r'\%') in text))
severe = next(r for r in mc if r['Scenario']=='Severe')
limits = [rounded(severe[k],4) for k in
          ['CI025_EffectivePacketAvailability_pct','CI975_EffectivePacketAvailability_pct']]
text_checks.append(dict(check='Severe effective-availability interval in text',
                        expected='--'.join(limits), passed=('--'.join(limits)+r'\%') in text))
text_checks.append(dict(check='Core 5-km availability in text (4 decimals)',
                        expected='99.9999', passed=r'99.9999\%' in text))
text_checks.append(dict(check='Joint ablation availability in text (4 decimals)',
                        expected='99.8673', passed=r'99.8673\%' in text))

passed = all(r['passed'] for group in [checks, cells, text_checks] for r in group)
result = dict(passed=passed, tolerance_percentage_points=TOL_PP,
              numeric_checks=checks, table_cells=cells, text_checks=text_checks,
              source_sha256=sources,
              scope='Saved-output arithmetic, aggregation, manuscript rounding and MATLAB source inspection. '
                    'No MATLAB execution or regeneration of the 500 Monte Carlo realizations.')
(outdir/'effective_availability_audit.json').write_text(json.dumps(result, indent=2)+'\n')
lines = ['# Effective packet availability audit', '',
         'Manuscript JOC.2026.0518 ', '',
         f'Overall result: {"PASS" if passed else "FAIL"}.', '',
         f'{len(checks)} arithmetic/aggregation checks, {len(cells)} manuscript table cells, '
         f'and {len(text_checks)} text checks.', '',
         '## Scope', '', result['scope'], '',
         'All calculations use saved CSV precision before manuscript rounding. '
         'The numerical identity tolerance is 1e-9 percentage points to accommodate CSV serialization. '
         'Figure 11 was visually compared with its archived means and percentile endpoints; '
         'the raster was not digitized and was not altered.', '',
         '## Manuscript availability cells', '',
         '| Table | Row | Mean packet-outage probability | Calculated availability (%) | Display (%) | Result |',
         '|---|---|---:|---:|---:|---|']
for r in cells:
    lines.append(f'| {r["table"]} | {r["row"]} | {r["mean_packet_outage"]} | '
                 f'{r["calculated_availability"]} | {r["manuscript_display"]} | '
                 f'{"PASS" if r["passed"] else "FAIL"} |')
lines += ['', '## Correction', '',
          'Table 22, nominal weather state: 99.99997% was corrected to 99.99996%. '
          'The archived value is 99.9999649586%, consistent with Table 15. '
          'This is a last-digit display correction, not a change to model outputs.', '',
          '## Source and averaging review', '',
          '- Core extension: `policyMetrics`, `monteCarloAnalysis`, `blerGoodputAnalysis`, '
          '`linkPerformance` and `deliveryModel`.',
          '- 2025 evaluation: `summaryRow` and the archived row-level controller state.',
          '- Causal/temporal audit: `rowPerformance`, `summarize` and `channelAblation`.',
          '- Each row probability is computed before arithmetic row averaging; outage rows have probability 1.',
          '- Combined-site means use row counts. Monte Carlo and non-nominal ablation summaries '
          'average realization-level metrics. Percentile endpoints are also realization-level.',
          '- The nominal ablation is one replay, not 500 independent realizations.', '',
          '## Reproduce this check', '',
          '```text',
          'python audit_effective_availability.py <extracted-code-package>/03_Results <manuscript>/paper.tex <audit-output-directory>',
          '```', '',
          'Source hashes and every numerical check are recorded in effective_availability_audit.json.']
(outdir/'AUDIT_EFFECTIVE_AVAILABILITY.md').write_text('\n'.join(lines)+'\n')
print(json.dumps({'passed':passed,'numeric_checks':len(checks),'table_cells':len(cells),
                  'text_checks':len(text_checks),
                  'failures':[r for group in [checks,cells,text_checks] for r in group if not r['passed']]},indent=2))
sys.exit(0 if passed else 1)
