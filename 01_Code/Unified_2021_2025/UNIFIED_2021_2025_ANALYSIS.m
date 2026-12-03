function R = UNIFIED_2021_2025_ANALYSIS(referenceStateFile, holdout2025StateFile, configFile, outDir)
% UNIFIED_2021_2025_ANALYSIS
% Unified five-year replay and reporting for the Iraqi Hybrid FSO/RF study.
%
% MATLAB R2024a; base MATLAB only.
%
% SCIENTIFIC DESIGN
% -----------------
% 2021-2023 : development period used previously for policy selection
% 2024      : retrospective chronological holdout 1, independent of selection
% 2025      : retrospective chronological holdout 2, independent of selection
%
% Final selected controller used for ALL unified reporting:
%   FSO exit margin     = 6 dB
%   FSO re-entry margin = 8 dB
%   re-entry confirmation = 2 consecutive contiguous hourly states
%
% Original comparator:
%   E10/R12/N2
%
% IMPORTANT
% ---------
% - No policy selection or retuning is performed here.
% - The 2021-2024 physical state is read only.
% - The 2025 physical state is read only.
% - Stored controller decisions from the source files are ignored and the
%   selected E6/R8/N2 policy is replayed independently.
% - The 2024 manuscript reference values are reproduced internally before the
%   unified results are accepted.
% - The 2021-2025 aggregate is DESCRIPTIVE, not an independent validation
%   result, because 2021-2023 contributed to policy selection.
%
% DEFAULT INPUTS
% --------------
% Hybrid_v1_6_1_MultiDistance_State.csv
% holdout_2025_extension_results/Hybrid_2025_Holdout_MultiDistance_State.csv
% Hybrid_v1_6_1_Controller_Config.mat
%
% EXAMPLE
% -------
% clear; clc; close all;
% R = UNIFIED_2021_2025_ANALYSIS;
%
% OUTPUT FOLDER
% -------------
% unified_2021_2025_results
%
% Main outputs:
%   Unified_Annual_5km_Baghdad_Basrah.csv
%   Unified_Annual_BySite_5km.csv
%   Unified_AllDistances_ByYear.csv
%   Unified_Period_Summary.csv
%   Unified_Holdout_Policy_Comparison_2024_2025.csv
%   Unified_Holdout_Selected_vs_Original_Deltas.csv
%   Unified_2024_Reproduction_Check.csv
%   Unified_Data_Audit.csv
%   Unified_Run_Config.mat
%   Figure_Annual_RFResidence.png
%   Figure_Annual_SwitchRate.png
%   Figure_Annual_PHYGoodput.png
%   Figure_Annual_PacketOutage.png
%   README_RESULTS.txt

if nargin < 1 || isempty(referenceStateFile)
    referenceStateFile = 'Hybrid_v1_6_1_MultiDistance_State.csv';
end
if nargin < 2 || isempty(holdout2025StateFile)
    holdout2025StateFile = fullfile('holdout_2025_extension_results', ...
        'Hybrid_2025_Holdout_MultiDistance_State.csv');
end
if nargin < 3 || isempty(configFile)
    configFile = 'Hybrid_v1_6_1_Controller_Config.mat';
end
if nargin < 4 || isempty(outDir)
    outDir = 'unified_2021_2025_results';
end

assert(isfile(referenceStateFile), ...
    'Reference 2021-2024 state file not found: %s',referenceStateFile);
assert(isfile(holdout2025StateFile), ...
    '2025 state file not found: %s',holdout2025StateFile);
assert(isfile(configFile), ...
    'Reference configuration not found: %s',configFile);

if ~isfolder(outDir), mkdir(outDir); end

% =========================================================================
% Fixed analytical protocol.
P = struct;
P.mcsImplementationGap_dB = 3;
P.rfServiceFloorSNR_dB = 10;
P.fsoUsableMargin_dB = 0;
P.contiguousStep_hours = 1;
P.packetPayload_bytes = 1500;
P.maxTransmissionAttempts = 4;
P.retransmissionFeedback_ms = 4;
P.fsoReferenceBER = 1e-3;
P.primaryBLERSlope_per_dB = 1.2;

selected = P;
selected.name = "SELECTED_E6_R8_N2";
selected.fsoExitMargin_dB = 6;
selected.fsoReentryMargin_dB = 8;
selected.reentryConsecutiveHours = 2;

original = P;
original.name = "ORIGINAL_E10_R12_N2";
original.fsoExitMargin_dB = 10;
original.fsoReentryMargin_dB = 12;
original.reentryConsecutiveHours = 2;

% =========================================================================
% Load configuration.
L = load(configFile);
assert(isfield(L,'cfg') && isfield(L,'sourceCfg'), ...
    'Config MAT must contain cfg and sourceCfg.');
v161Cfg = L.cfg;
sourceCfg = L.sourceCfg;

assert(string(v161Cfg.version)=="v1.6.1", ...
    'Expected v1.6.1 source config, found %s.',string(v161Cfg.version));
assert(abs(sourceCfg.fso.receiverRate_bps-1e9)<1, ...
    'Unexpected FSO receiver rate.');
assert(abs(sourceCfg.rf.bandwidth_Hz-100e6)<1, ...
    'Unexpected RF bandwidth.');

% =========================================================================
% Load only the physical/MCS columns needed for independent replay.
required = ["Nominal_Hour_UTC","Site","SourceRow","Distance_km", ...
    "FSO_LinkMargin_dB","RF_SNR_dB","RF_MCS_Index", ...
    "RF_MCSRequiredSNR_dB","RF_NominalRate_Mbps"];

Tref = readState(referenceStateFile,required);
T25  = readState(holdout2025StateFile,required);

assert(height(Tref)==394190, ...
    'Expected 394190 rows in the 2021-2024 state; found %d.',height(Tref));
assert(height(T25)==101555, ...
    'Expected 101555 rows in the 2025 state; found %d.',height(T25));

assert(all(ismember(unique(year(Tref.Nominal_Hour_UTC)),(2021:2024)')), ...
    'Reference state contains years outside 2021-2024.');
assert(all(year(T25.Nominal_Hour_UTC)==2025), ...
    '2025 state contains a year other than 2025.');

% Validate distance set and sites independently.
expectedDistances = [0.5 1 2 3 5]';
assert(isequal(sort(unique(Tref.Distance_km)),expectedDistances), ...
    'Unexpected reference distance set.');
assert(isequal(sort(unique(T25.Distance_km)),expectedDistances), ...
    'Unexpected 2025 distance set.');

expectedSites = sort(["Baghdad";"Basrah";"Mosul";"Rutbah"]);
assert(isequal(sort(unique(Tref.Site)),expectedSites), ...
    'Unexpected reference site set.');
assert(isequal(sort(unique(T25.Site)),expectedSites), ...
    'Unexpected 2025 site set.');

% Independent MCS-map replay for both periods.
validateMCSReplay(Tref,P,sourceCfg,'2021-2024');
validateMCSReplay(T25,P,sourceCfg,'2025');

T = [Tref; T25];
clear Tref T25

assert(height(T)==495745, ...
    'Expected 495745 combined distance-state rows; found %d.',height(T));

% =========================================================================
% Data audit.
years = (2021:2025)';
Audit = table;
for iy=1:numel(years)
    yy=years(iy);
    Qy = T(year(T.Nominal_Hour_UTC)==yy,:);
    for isite=1:numel(expectedSites)
        site=expectedSites(isite);
        q=Qy(Qy.Site==site & abs(Qy.Distance_km-5)<1e-12,:);
        row=table;
        row.Year=yy;
        row.Site=site;
        row.ObservedHours_5km=height(q);
        row.Role=roleForYear(yy);
        Audit=[Audit;row]; %#ok<AGROW>
    end
end

% Primary dynamic evaluation sites.
primarySites = ["Baghdad","Basrah"];

% Required headline row-count checks.
Qprimary = T(ismember(T.Site,primarySites) & abs(T.Distance_km-5)<1e-12,:);
assert(height(Qprimary)==79868, ...
    'Expected 79,868 Baghdad+Basrah 5-km rows across 2021-2025; found %d.', ...
    height(Qprimary));

Q24 = Qprimary(year(Qprimary.Nominal_Hour_UTC)==2024,:);
Q25 = Qprimary(year(Qprimary.Nominal_Hour_UTC)==2025,:);
assert(height(Q24)==16397,'Expected 16,397 primary-site rows in 2024.');
assert(height(Q25)==16778,'Expected 16,778 primary-site rows in 2025.');

% =========================================================================
% 1) Annual selected-policy table at primary sites, 5 km.
Annual5 = table;
for yy=2021:2025
    q = Qprimary(year(Qprimary.Nominal_Hour_UTC)==yy,:);
    q = sortrows(q,{'Site','Nominal_Hour_UTC','SourceRow'});
    s = evaluatePolicy(q,selected,sourceCfg,true);
    s.Year=yy;
    s.Role=roleForYear(yy);
    Annual5=[Annual5;s]; %#ok<AGROW>
end
Annual5 = movevars(Annual5,{'Year','Role'},'Before',1);

% =========================================================================
% 2) Annual selected-policy by site at 5 km.
AnnualBySite5 = table;
for yy=2021:2025
    for isite=1:numel(primarySites)
        site=primarySites(isite);
        q = Qprimary(year(Qprimary.Nominal_Hour_UTC)==yy & Qprimary.Site==site,:);
        q = sortrows(q,{'Site','Nominal_Hour_UTC','SourceRow'});
        s = evaluatePolicy(q,selected,sourceCfg,true);
        s.Year=yy;
        s.Role=roleForYear(yy);
        s.Site=site;
        AnnualBySite5=[AnnualBySite5;s]; %#ok<AGROW>
    end
end
AnnualBySite5 = movevars(AnnualBySite5,{'Year','Role','Site'},'Before',1);

% =========================================================================
% 3) Annual selected-policy results at all five distances, primary sites.
AllDistYear = table;
for yy=2021:2025
    for id=1:numel(expectedDistances)
        d=expectedDistances(id);
        q = T(year(T.Nominal_Hour_UTC)==yy & ...
            ismember(T.Site,primarySites) & abs(T.Distance_km-d)<1e-12,:);
        q = sortrows(q,{'Site','Nominal_Hour_UTC','SourceRow'});
        s = evaluatePolicy(q,selected,sourceCfg,true);
        s.Year=yy;
        s.Role=roleForYear(yy);
        s.Distance_km=d;
        AllDistYear=[AllDistYear;s]; %#ok<AGROW>
    end
end
AllDistYear = movevars(AllDistYear,{'Year','Role','Distance_km'},'Before',1);

% =========================================================================
% 4) Period summary.
PeriodSummary = table;

qDev = Qprimary(ismember(year(Qprimary.Nominal_Hour_UTC),2021:2023),:);
qDev = sortrows(qDev,{'Site','Nominal_Hour_UTC','SourceRow'});
sDev = evaluatePolicy(qDev,selected,sourceCfg,true);
sDev.Period="2021-2023";
sDev.Role="DEVELOPMENT / POLICY-SELECTION PERIOD";
PeriodSummary=[PeriodSummary;sDev];

q24 = sortrows(Q24,{'Site','Nominal_Hour_UTC','SourceRow'});
s24 = evaluatePolicy(q24,selected,sourceCfg,true);
s24.Period="2024";
s24.Role="INDEPENDENT HOLDOUT 1";
PeriodSummary=[PeriodSummary;s24];

q25 = sortrows(Q25,{'Site','Nominal_Hour_UTC','SourceRow'});
s25 = evaluatePolicy(q25,selected,sourceCfg,true);
s25.Period="2025";
s25.Role="INDEPENDENT HOLDOUT 2";
PeriodSummary=[PeriodSummary;s25];

% Five-year descriptive aggregate. Year boundaries are reset deliberately,
% so this row is exactly consistent with the annual independent replays.
qAll = sortrows(Qprimary,{'Site','Nominal_Hour_UTC','SourceRow'});
sAll = evaluatePolicy(qAll,selected,sourceCfg,true);
sAll.Period="2021-2025";
sAll.Role="DESCRIPTIVE FIVE-YEAR AGGREGATE";
PeriodSummary=[PeriodSummary;sAll];

PeriodSummary = movevars(PeriodSummary,{'Period','Role'},'Before',1);

% =========================================================================
% 5) Holdout policy comparison: selected vs original, 2024 and 2025.
HoldoutPolicy = table;
for yy=[2024 2025]
    q = Qprimary(year(Qprimary.Nominal_Hour_UTC)==yy,:);
    q = sortrows(q,{'Site','Nominal_Hour_UTC','SourceRow'});
    so = evaluatePolicy(q,original,sourceCfg,true);
    so.Year=yy;
    so.Role=roleForYear(yy);
    ss = evaluatePolicy(q,selected,sourceCfg,true);
    ss.Year=yy;
    ss.Role=roleForYear(yy);
    HoldoutPolicy=[HoldoutPolicy;so;ss]; %#ok<AGROW>
end
HoldoutPolicy = movevars(HoldoutPolicy,{'Year','Role'},'Before',1);

HoldoutDelta = table;
for yy=[2024 2025]
    a=HoldoutPolicy(HoldoutPolicy.Year==yy & ...
        HoldoutPolicy.Policy=="ORIGINAL_E10_R12_N2",:);
    b=HoldoutPolicy(HoldoutPolicy.Year==yy & ...
        HoldoutPolicy.Policy=="SELECTED_E6_R8_N2",:);
    row=table;
    row.Year=yy;
    row.Role=roleForYear(yy);
    row.ObservedRows=b.ObservedRows;
    row.Original_RFResidence_pct=a.RFResidence_pct;
    row.Selected_RFResidence_pct=b.RFResidence_pct;
    row.Delta_RFResidence_pp=b.RFResidence_pct-a.RFResidence_pct;
    row.Original_SwitchesPer1000=a.SwitchesPer1000ContiguousTransitions;
    row.Selected_SwitchesPer1000=b.SwitchesPer1000ContiguousTransitions;
    row.SwitchingReduction_pct=100*(a.SwitchesPer1000ContiguousTransitions- ...
        b.SwitchesPer1000ContiguousTransitions)/a.SwitchesPer1000ContiguousTransitions;
    row.Original_MeanPHYGoodput_Mbps=a.MeanPHYGoodput_Mbps;
    row.Selected_MeanPHYGoodput_Mbps=b.MeanPHYGoodput_Mbps;
    row.Delta_MeanPHYGoodput_Mbps=b.MeanPHYGoodput_Mbps-a.MeanPHYGoodput_Mbps;
    row.RelativeGoodputChange_pct=100*row.Delta_MeanPHYGoodput_Mbps/ ...
        a.MeanPHYGoodput_Mbps;
    row.Original_MeanPacketOutageProbability=a.MeanPacketOutageProbability;
    row.Selected_MeanPacketOutageProbability=b.MeanPacketOutageProbability;
    row.PacketOutageReduction_pct=100*(a.MeanPacketOutageProbability- ...
        b.MeanPacketOutageProbability)/a.MeanPacketOutageProbability;
    row.Original_EffectivePacketAvailability_pct=a.EffectivePacketAvailability_pct;
    row.Selected_EffectivePacketAvailability_pct=b.EffectivePacketAvailability_pct;
    HoldoutDelta=[HoldoutDelta;row]; %#ok<AGROW>
end

% =========================================================================
% 6) Mandatory 2024 manuscript-value reproduction gate.
reference24 = table;
reference24.Policy=["ORIGINAL_E10_R12_N2";"SELECTED_E6_R8_N2"];
reference24.ObservedRows=[16397;16397];
reference24.RFResidence_pct=[0.921;0.701];
reference24.SwitchesPer1000=[4.081;3.109];
reference24.MeanPHYGoodput_Mbps=[994.071;995.484];
reference24.EffectivePacketAvailability_pct=[99.999954;99.999965];
reference24.MeanPacketOutageProbability=[4.581e-7;3.504e-7];
reference24.MeanConditionalLatency_ms=[0.015529;0.014695];

Repro24 = table;
for i=1:height(reference24)
    rr=HoldoutPolicy(HoldoutPolicy.Year==2024 & ...
        HoldoutPolicy.Policy==reference24.Policy(i),:);
    checks = [
        checkMetric(reference24.Policy(i),"ObservedRows", ...
            rr.ObservedRows,reference24.ObservedRows(i),0);
        checkMetric(reference24.Policy(i),"RFResidence_pct", ...
            rr.RFResidence_pct,reference24.RFResidence_pct(i),5e-4);
        checkMetric(reference24.Policy(i),"SwitchesPer1000", ...
            rr.SwitchesPer1000ContiguousTransitions, ...
            reference24.SwitchesPer1000(i),5e-4);
        checkMetric(reference24.Policy(i),"MeanPHYGoodput_Mbps", ...
            rr.MeanPHYGoodput_Mbps,reference24.MeanPHYGoodput_Mbps(i),5e-4);
        checkMetric(reference24.Policy(i),"EffectivePacketAvailability_pct", ...
            rr.EffectivePacketAvailability_pct, ...
            reference24.EffectivePacketAvailability_pct(i),5e-7);
        checkMetric(reference24.Policy(i),"MeanPacketOutageProbability", ...
            rr.MeanPacketOutageProbability, ...
            reference24.MeanPacketOutageProbability(i),5e-11);
        checkMetric(reference24.Policy(i),"MeanConditionalLatency_ms", ...
            rr.MeanConditionalLatency_ms, ...
            reference24.MeanConditionalLatency_ms(i),5e-7)
        ];
    Repro24=[Repro24;checks]; %#ok<AGROW>
end

assert(all(Repro24.Pass), ...
    ['2024 reference-value reproduction FAILED. ', ...
     'Do not use unified 2021-2025 results until the mismatch is resolved.']);

% =========================================================================
% Write tables.
fAnnual5 = fullfile(outDir,'Unified_Annual_5km_Baghdad_Basrah.csv');
fAnnualSite = fullfile(outDir,'Unified_Annual_BySite_5km.csv');
fAllDist = fullfile(outDir,'Unified_AllDistances_ByYear.csv');
fPeriod = fullfile(outDir,'Unified_Period_Summary.csv');
fHoldout = fullfile(outDir,'Unified_Holdout_Policy_Comparison_2024_2025.csv');
fDelta = fullfile(outDir,'Unified_Holdout_Selected_vs_Original_Deltas.csv');
fRepro = fullfile(outDir,'Unified_2024_Reproduction_Check.csv');
fAudit = fullfile(outDir,'Unified_Data_Audit.csv');

writetable(Annual5,fAnnual5);
writetable(AnnualBySite5,fAnnualSite);
writetable(AllDistYear,fAllDist);
writetable(PeriodSummary,fPeriod);
writetable(HoldoutPolicy,fHoldout);
writetable(HoldoutDelta,fDelta);
writetable(Repro24,fRepro);
writetable(Audit,fAudit);

runConfig = struct;
runConfig.selectedPolicy=selected;
runConfig.originalPolicy=original;
runConfig.design=struct( ...
    'development',"2021-2023", ...
    'holdout1',"2024 retrospective chronological holdout", ...
    'holdout2',"2025 retrospective chronological holdout", ...
    'aggregateLabel',"descriptive only", ...
    'primaryDynamicSites',primarySites, ...
    'primaryDistance_km',5, ...
    'annualBoundaryReset',true);
runConfig.inputFiles=struct( ...
    'referenceState',referenceStateFile, ...
    'holdout2025State',holdout2025StateFile, ...
    'config',configFile);
runConfig.rowCounts=struct( ...
    'referenceDistanceStateRows',394190, ...
    'holdout2025DistanceStateRows',101555, ...
    'combinedDistanceStateRows',495745, ...
    'primary5kmRows2021_2025',79868, ...
    'primary5kmRows2024',16397, ...
    'primary5kmRows2025',16778);
save(fullfile(outDir,'Unified_Run_Config.mat'),'runConfig');

% =========================================================================
% Reproducible figures.
makeAnnualFigures(Annual5,outDir);

% =========================================================================
% README/results report.
reportFile = fullfile(outDir,'README_RESULTS.txt');
fid=fopen(reportFile,'w');
assert(fid>0,'Could not create README_RESULTS.txt.');
c=onCleanup(@()fclose(fid)); %#ok<NASGU>

fprintf(fid,'HYBRID FSO/RF UNIFIED 2021-2025 RESULTS\n');
fprintf(fid,'========================================\n\n');
fprintf(fid,'Scientific design\n');
fprintf(fid,'-----------------\n');
fprintf(fid,'2021-2023 : development / policy-selection period\n');
fprintf(fid,'2024      : retrospective chronological holdout 1, independent of selection\n');
fprintf(fid,'2025      : retrospective chronological holdout 2, independent of selection\n');
fprintf(fid,'2021-2025 : descriptive aggregate only\n\n');
fprintf(fid,'Final selected policy: E6/R8/N2\n');
fprintf(fid,'Original comparator  : E10/R12/N2\n');
fprintf(fid,'Retuning in 2024/2025: NO\n');
fprintf(fid,'Primary dynamic sites: Baghdad + Basrah\n');
fprintf(fid,'Primary distance     : 5 km\n\n');

fprintf(fid,'Row-count audit\n');
fprintf(fid,'---------------\n');
fprintf(fid,'2021-2024 distance-state rows : 394190\n');
fprintf(fid,'2025 distance-state rows      : 101555\n');
fprintf(fid,'2021-2025 total rows          : 495745\n');
fprintf(fid,'Primary 5-km rows, 2021-2025 : 79868\n');
fprintf(fid,'Primary 5-km rows, 2024      : 16397\n');
fprintf(fid,'Primary 5-km rows, 2025      : 16778\n\n');

fprintf(fid,'2024 reproduction gate\n');
fprintf(fid,'----------------------\n');
fprintf(fid,'PASS: all 2024 manuscript reference values reproduced.\n\n');

fprintf(fid,'Annual selected-policy results @ 5 km, Baghdad + Basrah\n');
fprintf(fid,'--------------------------------------------------------\n');
for i=1:height(Annual5)
    fprintf(fid,['%d | %-22s | rows=%d | RF residence=%.6f %% | ', ...
        'switches/1000=%.6f | PHY goodput=%.6f Mbps | ', ...
        'effective availability=%.9f %% | outage=%.12g\n'], ...
        Annual5.Year(i),char(Annual5.Role(i)),Annual5.ObservedRows(i), ...
        Annual5.RFResidence_pct(i), ...
        Annual5.SwitchesPer1000ContiguousTransitions(i), ...
        Annual5.MeanPHYGoodput_Mbps(i), ...
        Annual5.EffectivePacketAvailability_pct(i), ...
        Annual5.MeanPacketOutageProbability(i));
end

fprintf(fid,'\nHoldout comparison\n');
fprintf(fid,'------------------\n');
for i=1:height(HoldoutDelta)
    fprintf(fid,['%d | switching reduction selected vs original = %.6f %% | ', ...
        'goodput change = %.6f Mbps | RF residence change = %.6f pp\n'], ...
        HoldoutDelta.Year(i),HoldoutDelta.SwitchingReduction_pct(i), ...
        HoldoutDelta.Delta_MeanPHYGoodput_Mbps(i), ...
        HoldoutDelta.Delta_RFResidence_pp(i));
end

fprintf(fid,'\nInterpretation rule\n');
fprintf(fid,'-------------------\n');
fprintf(fid,['The 2021-2025 aggregate is descriptive and must not be presented as ', ...
    'an independent validation statistic because 2021-2023 contributed ', ...
    'to policy selection. Independent temporal evidence is provided by ', ...
    '2024 and 2025 separately.\n']);

% =========================================================================
% Console report.
fprintf('\n============================================================\n');
fprintf('HYBRID FSO/RF UNIFIED 2021-2025 FINAL\n');
fprintf('============================================================\n');
fprintf('Selected policy               : E6/R8/N2\n');
fprintf('2021-2023                     : development / policy selection\n');
fprintf('2024                          : retrospective holdout 1\n');
fprintf('2025                          : retrospective holdout 2\n');
fprintf('Retuning in holdouts          : NO\n');
fprintf('Combined distance-state rows  : %d\n',height(T));
fprintf('Primary 5-km rows 2021-2025  : %d\n',height(Qprimary));
fprintf('2024 reproduction             : PASS\n\n');

fprintf('ANNUAL SELECTED POLICY @ 5 km, BAGHDAD + BASRAH\n');
disp(Annual5);

fprintf('HOLDOUT SELECTED-vs-ORIGINAL DELTAS\n');
disp(HoldoutDelta);

fprintf('PERIOD SUMMARY\n');
disp(PeriodSummary);

fprintf(['PASS: unified 2021-2025 outputs created. 2024 manuscript results ', ...
    'were reproduced before acceptance.\n']);
fprintf(['NOTE: use 2024 and 2025 as retrospective temporal holdouts; ', ...
    'label 2021-2025 only as a descriptive aggregate.\n']);
fprintf('Results folder: %s\n\n',char(outDir));

R=struct;
R.Annual5km=Annual5;
R.AnnualBySite5km=AnnualBySite5;
R.AllDistancesByYear=AllDistYear;
R.PeriodSummary=PeriodSummary;
R.HoldoutPolicyComparison=HoldoutPolicy;
R.HoldoutDeltas=HoldoutDelta;
R.Reproduction2024=Repro24;
R.Audit=Audit;
R.AllPass=true;
R.OutputDirectory=string(outDir);
end

% =========================================================================
function T = readState(file,required)
opts=detectImportOptions(file,'FileType','text','VariableNamingRule','preserve');
vars=string(opts.VariableNames);
missing=required(~ismember(required,vars));
assert(isempty(missing),'%s is missing columns: %s',file,strjoin(missing,', '));
opts.SelectedVariableNames=cellstr(required);
T=readtable(file,opts);
T.Nominal_Hour_UTC=normalizeTime(T.Nominal_Hour_UTC);
T.Site=string(T.Site);
end

% =========================================================================
function validateMCSReplay(T,p,sourceCfg,label)
M=mcsTable2QAM256();
threshold=mcsThresholds(M,p.mcsImplementationGap_dB);
[idx,required,rate]=mapMCSVector(T.RF_SNR_dB,M,threshold, ...
    p.rfServiceFloorSNR_dB,sourceCfg.rf.bandwidth_Hz);

assert(isequal(idx,T.RF_MCS_Index), ...
    'MCS-index replay mismatch in %s.',label);
assertNumericMatch(required,T.RF_MCSRequiredSNR_dB,1e-9, ...
    sprintf('%s required-SNR replay',label));
assertNumericMatch(rate,T.RF_NominalRate_Mbps,1e-9, ...
    sprintf('%s nominal-rate replay',label));
end

% =========================================================================
function role = roleForYear(yy)
switch yy
    case {2021,2022,2023}
        role="DEVELOPMENT";
    case 2024
        role="HOLDOUT_1";
    case 2025
        role="HOLDOUT_2";
    otherwise
        role="UNDEFINED";
end
end

% =========================================================================
function S = evaluatePolicy(Q,p,sourceCfg,forceYearReset)
if nargin<4, forceYearReset=false; end

[action,reset,switchEvent]=controllerVectors( ...
    Q,Q.FSO_LinkMargin_dB,Q.RF_SNR_dB,Q.RF_MCS_Index,p,forceYearReset);

Perf=linkPerformance(action,Q.FSO_LinkMargin_dB,Q.RF_SNR_dB, ...
    Q.RF_MCSRequiredSNR_dB,Q.RF_NominalRate_Mbps,p,sourceCfg);

n=height(Q);
contiguous=nnz(~reset);

S=table;
S.Policy=string(p.name);
S.ExitMargin_dB=p.fsoExitMargin_dB;
S.ReentryMargin_dB=p.fsoReentryMargin_dB;
S.ReentryConsecutiveHours=p.reentryConsecutiveHours;
S.ObservedRows=n;
S.ObservedPhysicalAvailability_pct=100*mean(action~=3);
S.ServiceOutageHours=nnz(action==3);
S.FSOResidence_pct=100*mean(action==1);
S.RFResidence_pct=100*mean(action==2);
S.Switches=nnz(switchEvent);
S.ContiguousTransitions=contiguous;
if contiguous>0
    S.SwitchesPer1000ContiguousTransitions=1000*nnz(switchEvent)/contiguous;
else
    S.SwitchesPer1000ContiguousTransitions=NaN;
end
S.MeanPHYGoodput_Mbps=mean(Perf.PHYGoodput_Mbps);
S.EffectivePacketAvailability_pct=100*(1-mean(Perf.PacketOutageProbability));
S.MeanPacketOutageProbability=mean(Perf.PacketOutageProbability);
S.MeanConditionalLatency_ms=mean(Perf.ConditionalLatency_ms,'omitnan');
S.P95ConditionalLatency_ms=pctl(Perf.ConditionalLatency_ms,95);
S.SelectedFSOBelow10dB_Hours=nnz(action==1 & Q.FSO_LinkMargin_dB<10);
end

% =========================================================================
function [action,reset,switchEvent] = controllerVectors(Q,mf,sr,mcs,p,forceYearReset)
n=height(Q);
reset=segmentResetVector(Q,p.contiguousStep_hours,forceYearReset);
action=zeros(n,1);
switchEvent=false(n,1);
counter=0;
previous=0;

for i=1:n
    fu=mf(i)>=p.fsoUsableMargin_dB;
    fr=mf(i)>=p.fsoExitMargin_dB;
    fe=mf(i)>=p.fsoReentryMargin_dB;
    ru=sr(i)>=p.rfServiceFloorSNR_dB && mcs(i)>=0;

    if reset(i)
        counter=0;
        current=initialActionCode(fr,fu,ru);
    else
        switch previous
            case 1
                counter=0;
                if ~fr && ru
                    current=2;
                elseif fu
                    current=1;
                elseif ru
                    current=2;
                else
                    current=3;
                end
            case 2
                if ~ru
                    counter=0;
                    if fu, current=1; else, current=3; end
                elseif fe
                    counter=counter+1;
                    if counter>=p.reentryConsecutiveHours
                        current=1;
                        counter=0;
                    else
                        current=2;
                    end
                else
                    counter=0;
                    current=2;
                end
            case 3
                counter=0;
                if fr
                    current=1;
                elseif ru
                    current=2;
                elseif fu
                    current=1;
                else
                    current=3;
                end
            otherwise
                error('Unexpected previous controller state.');
        end
        switchEvent(i)=current~=previous;
    end
    action(i)=current;
    previous=current;
end
end

% =========================================================================
function reset = segmentResetVector(Q,stepHours,forceYearReset)
n=height(Q);
reset=true(n,1);
if n<=1, return; end

sameSite=Q.Site(2:end)==Q.Site(1:end-1);
sameDistance=Q.Distance_km(2:end)==Q.Distance_km(1:end-1);
sameStep=hours(Q.Nominal_Hour_UTC(2:end)-Q.Nominal_Hour_UTC(1:end-1))==stepHours;

if forceYearReset
    sameYear=year(Q.Nominal_Hour_UTC(2:end))==year(Q.Nominal_Hour_UTC(1:end-1));
else
    sameYear=true(n-1,1);
end

reset(2:end)=~(sameSite & sameDistance & sameStep & sameYear);
end

% =========================================================================
function action = initialActionCode(fsoRobust,fsoUsable,rfUsable)
if fsoRobust
    action=1;
elseif rfUsable
    action=2;
elseif fsoUsable
    action=1;
else
    action=3;
end
end

% =========================================================================
function Perf = linkPerformance(action,fsoMargin,rfSNR,rfRequired,rfRate,p,sourceCfg)
n=numel(action);
packetBits=8*p.packetPayload_bytes;

fsoBLER=fsoPacketBLER(fsoMargin,p.fsoReferenceBER,packetBits);
rfCurve=rfBLER(rfSNR,rfRequired,p.primaryBLERSlope_per_dB);
rfCurve(~isfinite(rfRequired))=1;

bler=ones(n,1);
nominal=zeros(n,1);
fso=action==1;
rf=action==2;
service=fso|rf;

bler(fso)=fsoBLER(fso);
nominal(fso)=sourceCfg.fso.receiverRate_bps/1e6;

bler(rf)=rfCurve(rf);
nominal(rf)=rfRate(rf);
bler=min(max(bler,0),1);

[delivery,attempts]=deliveryModel(bler,p.maxTransmissionAttempts);
packetOutage=1-delivery;
goodput=nominal.*(1-bler);

serialization=packetBits./max(nominal*1e6,realmin)*1e3;
latency=attempts.*serialization+(attempts-1)*p.retransmissionFeedback_ms;
latency(~service)=NaN;

Perf=struct('SelectedBLER',bler, ...
    'PHYGoodput_Mbps',goodput, ...
    'PacketOutageProbability',packetOutage, ...
    'ConditionalLatency_ms',latency);
end

% =========================================================================
function [delivery,conditionalAttempts] = deliveryModel(bler,maxAttempts)
bler=min(max(bler,0),1);
delivery=1-bler.^maxAttempts;
conditionalAttempts=zeros(size(bler));
for k=1:maxAttempts
    conditionalAttempts=conditionalAttempts + ...
        k.*bler.^(k-1).*(1-bler);
end
conditionalAttempts=conditionalAttempts./delivery;
conditionalAttempts(delivery==0)=NaN;
end

% =========================================================================
function b = rfBLER(snr,required,slope)
b=1./(1+9*exp(slope.*(snr-required)));
b=min(max(b,0),1);
end

% =========================================================================
function b = fsoPacketBLER(margin,referenceBER,packetBits)
gammaRef=erfcinv(2*referenceBER)^2;
ber=0.5*erfc(sqrt(gammaRef.*10.^(margin/10)));
ber=min(max(ber,0),0.5);
b=-expm1(packetBits.*log1p(-ber));
b=min(max(b,0),1);
end

% =========================================================================
function M = mcsTable2QAM256()
idx=(0:27)';
qm=[repmat(2,5,1);repmat(4,6,1);repmat(6,9,1);repmat(8,8,1)];
rate=[120;193;308;449;602;378;434;490;553;616;658;466;517;567;616; ...
    666;719;772;822;873;682.5;711;754;797;841;885;916.5;948];
se=[0.2344;0.3770;0.6016;0.8770;1.1758;1.4766;1.6953;1.9141; ...
    2.1602;2.4063;2.5703;2.7305;3.0293;3.3223;3.6094;3.9023; ...
    4.2129;4.5234;4.8164;5.1152;5.3320;5.5547;5.8906;6.2266; ...
    6.5703;6.9141;7.1602;7.4063];
M=table(idx,qm,rate,se, ...
    'VariableNames',{'MCS_Index','ModulationOrder_Qm', ...
    'TargetCodeRate_x1024','SpectralEfficiency_bit_s_Hz'});
end

% =========================================================================
function threshold = mcsThresholds(M,gap)
threshold=10*log10(2.^M.SpectralEfficiency_bit_s_Hz-1)+gap;
end

% =========================================================================
function [idx,required,rate] = mapMCSVector(snr,M,threshold,serviceFloor,bwHz)
n=numel(snr);
idx=-ones(n,1);
required=nan(n,1);
rate=nan(n,1);
service=snr>=serviceFloor;
bestSE=-inf(n,1);

for k=1:height(M)
    supported=service & snr>=threshold(k);
    better=supported & M.SpectralEfficiency_bit_s_Hz(k)>bestSE;
    idx(better)=M.MCS_Index(k);
    required(better)=threshold(k);
    rate(better)=M.SpectralEfficiency_bit_s_Hz(k)*bwHz/1e6;
    bestSE(better)=M.SpectralEfficiency_bit_s_Hz(k);
end
end

% =========================================================================
function dt = normalizeTime(x)
if isdatetime(x)
    dt=x;
    dt.TimeZone='UTC';
    return;
end

s=strtrim(string(x));
s=regexprep(s,'\+00:00$','');
s=regexprep(s,'Z$','');

dt=NaT(size(s),'TimeZone','UTC');
formats={ ...
    'yyyy-MM-dd HH:mm:ss', ...
    'dd-MMM-yyyy HH:mm:ss', ...
    'yyyy-MM-dd''T''HH:mm:ss', ...
    'dd-MMM-yyyy HH:mm:ss.SSS', ...
    'yyyy-MM-dd HH:mm:ss.SSS'};

for k=1:numel(formats)
    mask=isnat(dt);
    if ~any(mask), break; end
    try
        tmp=datetime(s(mask),'InputFormat',formats{k},'TimeZone','UTC');
        dt(mask)=tmp;
    catch
    end
end

assert(~any(isnat(dt)),'Could not parse one or more timestamps.');
end

% =========================================================================
function T = checkMetric(policy,metric,recomputed,referenceValue,tolerance)
T=table;
T.Policy=string(policy);
T.Metric=string(metric);
T.Recomputed=recomputed;
T.ReferenceValue=referenceValue;
T.AbsoluteDifference=abs(recomputed-referenceValue);
T.Tolerance=tolerance;
T.Pass=T.AbsoluteDifference<=tolerance;
end

% =========================================================================
function assertNumericMatch(a,b,tol,label)
same=(isinf(a)&isinf(b)&sign(a)==sign(b)) | ...
     (isnan(a)&isnan(b)) | ...
     (isfinite(a)&isfinite(b)&abs(a-b)<=tol);

if ~all(same)
    finiteMask=isfinite(a)&isfinite(b);
    if any(finiteMask)
        maxErr=max(abs(a(finiteMask)-b(finiteMask)));
    else
        maxErr=Inf;
    end
    error('%s failed; max finite error = %.12g.',label,maxErr);
end
end

% =========================================================================
function p = pctl(x,pctile)
x=sort(x(isfinite(x)));
if isempty(x), p=NaN; return; end
if numel(x)==1, p=x(1); return; end
r=1+(numel(x)-1)*(pctile/100);
lo=floor(r); hi=ceil(r);
if lo==hi
    p=x(lo);
else
    p=x(lo)+(r-lo)*(x(hi)-x(lo));
end
end

% =========================================================================
function makeAnnualFigures(A,outDir)
x=A.Year;

f=figure('Visible','off');
plot(x,A.RFResidence_pct,'-o','LineWidth',1.25);
grid on; xlabel('Year'); ylabel('RF residence (%)');
title('Selected E6/R8/N2: annual RF residence at 5 km');
xticks(x);
exportgraphics(f,fullfile(outDir,'Figure_Annual_RFResidence.png'),'Resolution',300);
close(f);

f=figure('Visible','off');
plot(x,A.SwitchesPer1000ContiguousTransitions,'-o','LineWidth',1.25);
grid on; xlabel('Year'); ylabel('Switches per 1000 contiguous transitions');
title('Selected E6/R8/N2: annual switching rate at 5 km');
xticks(x);
exportgraphics(f,fullfile(outDir,'Figure_Annual_SwitchRate.png'),'Resolution',300);
close(f);

f=figure('Visible','off');
plot(x,A.MeanPHYGoodput_Mbps,'-o','LineWidth',1.25);
grid on; xlabel('Year'); ylabel('Mean analytical PHY goodput (Mbps)');
title('Selected E6/R8/N2: annual analytical PHY goodput at 5 km');
xticks(x);
exportgraphics(f,fullfile(outDir,'Figure_Annual_PHYGoodput.png'),'Resolution',300);
close(f);

f=figure('Visible','off');
semilogy(x,A.MeanPacketOutageProbability,'-o','LineWidth',1.25);
grid on; xlabel('Year'); ylabel('Mean analytical packet-outage probability');
title('Selected E6/R8/N2: annual analytical packet outage at 5 km');
xticks(x);
exportgraphics(f,fullfile(outDir,'Figure_Annual_PacketOutage.png'),'Resolution',300);
close(f);
end
