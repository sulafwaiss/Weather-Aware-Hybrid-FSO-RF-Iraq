function R = HYBRID_FSO_RF_DISTANCE_MCS_CONTROLLER_v1_6_1( ...
    mode, hourlyFile, sourceConfigFile, v15ConfigFile, outDir)
% HYBRID_FSO_RF_DISTANCE_MCS_CONTROLLER_v1_6_1
% Corrected multi-distance hourly FSO/RF controller with a 256QAM NR MCS layer.
% MATLAB R2024a; base MATLAB only.
%
% MODES:
%   selftest | audit | run
%
% REQUIRED FROZEN INPUTS:
%   Hybrid_v1_4_1_CommonHourly_State_1km.csv
%   Hybrid_v1_4_1_Frozen_Config.mat
%   Hybrid_v1_5_Controller_Config.mat
%
% v1.6.1 SCOPE:
%   - Reconstruct the frozen v1.4.1 physical budgets at 0.5, 1, 2, 3,
%     and 5 km from synchronized hourly source states.
%   - Inherit the frozen v1.5 switching policy without retuning it.
%   - Map RF SNR to 3GPP NR PDSCH MCS table 2 (qam256, indices 0--27).
%   - Convert standardized spectral efficiency to an explicit model SNR
%     threshold using Shannon inversion plus an implementation gap.
%
% SCIENTIFIC BOUNDARY:
%   3GPP TS 38.214 specifies MCS index, modulation order, target code rate,
%   and spectral efficiency; it does not prescribe a universal SNR threshold.
%   The SNR thresholds in this code are reproducible analytical assumptions,
%   not standardized BLER thresholds. Output rates are nominal coded-rate
%   proxies before scheduling, pilots, retransmission, and protocol overhead.

if nargin<1 || isempty(mode), mode='selftest'; end
if nargin<2, hourlyFile=''; end
if nargin<3, sourceConfigFile=''; end
if nargin<4, v15ConfigFile=''; end
if nargin<5 || isempty(outDir), outDir='distance_mcs_controller_v1_6_1_results'; end

cfg=candidateConfig();
mode=lower(string(mode));

switch mode
    case "selftest"
        R=selftest(cfg);
    case "audit"
        requireInputs(hourlyFile,sourceConfigFile,v15ConfigFile,mode);
        R=auditInputs(cfg,hourlyFile,sourceConfigFile,v15ConfigFile);
    case "run"
        requireInputs(hourlyFile,sourceConfigFile,v15ConfigFile,mode);
        R=runController(cfg,hourlyFile,sourceConfigFile,v15ConfigFile,outDir);
    otherwise
        error('Use selftest, audit, or run.');
end
end

% -------------------------------------------------------------------------
function cfg=candidateConfig()
cfg.version='v1.6.1';
cfg.sourceModelVersion='v1.4.1';
cfg.sourceControllerVersion='v1.5';
cfg.expectedSourceRows=78838;
cfg.expectedSourceHourlySHA256= ...
    'b635c8092138df99d73ef2f9e3719eb29a38642eb31572c2adae17c92b7f1a70';
cfg.expectedSourceConfigSHA256= ...
    'd41b42e05255dd28612ea88463e81b8631055ff6674c5d3a085ee44c80e2f491';
cfg.expectedV15ConfigSHA256= ...
    '8e25686ddaa2247c90439d379e37253735b9c13cad37fe730f3bd2f655bee901';

cfg.distanceSweep_km=[0.5 1 2 3 5];
cfg.primaryDistance_km=1;

% Frozen v1.5 policy values. The loaded v1.5 configuration must match them.
cfg.policy.fsoUsableMargin_dB=0;
cfg.policy.fsoExitMargin_dB=10;
cfg.policy.fsoReentryMargin_dB=12;
cfg.policy.rfServiceFloorSNR_dB=10;
cfg.policy.reentryConsecutiveHours=2;
cfg.policy.contiguousStep_hours=1;

cfg.mcs.table=mcsTable2QAM256();
cfg.mcs.primaryImplementationGap_dB=3;
cfg.mcs.implementationGapSensitivity_dB=[1.5 3 4.5];
cfg.mcs.standard='3GPP TS 38.214 V17.11.0, Table 5.1.3.1-2 (qam256)';
cfg.mcs.standardURL=[ ...
    'https://www.etsi.org/deliver/etsi_ts/138200_138299/138214/' ...
    '17.11.00_60/ts_138214v171100p.pdf'];
cfg.mcs.thresholdModel='10*log10(2^spectralEfficiency-1) + implementationGap_dB';
cfg.mcs.thresholdReferenceDOI='10.1002/j.1538-7305.1948.tb01338.x';

cfg.dynamicCoverageWarningThreshold_pct=80;
cfg.upperLimitWarningThreshold_pct=50;
cfg.allowedActions=["FSO_PRIMARY","RF_BACKUP","SERVICE_OUTAGE"];
cfg.requiredHourlyFields=["Nominal_Hour_UTC","Site","Model_Input_Valid", ...
    "Visibility_km","Potential_UpperLimit_Cluster", ...
    "ERA5_RainRate_mm_h_1hMean","FSO_Gamma_dB_per_km", ...
    "FSO_LinkMargin_1km_dB","RF_GammaRain_dB_per_km","RF_SNR_1km_dB"];

cfg.locks.sourceV141ReadOnly=true;
cfg.locks.sourceV15PolicyReadOnly=true;
cfg.locks.exactSourceHashesEnforced=true;
cfg.locks.standardSNRThresholdClaimDisabled=true;
cfg.locks.finalBLERDisabled=true;
cfg.locks.protocolThroughputDisabled=true;
cfg.locks.missingHoursAvailabilityDisabled=true;
end

% -------------------------------------------------------------------------
function T=mcsTable2QAM256()
% Non-reserved rows of 3GPP TS 38.214 Table 5.1.3.1-2.
idx=(0:27)';
qm=[repmat(2,5,1);repmat(4,6,1);repmat(6,9,1);repmat(8,8,1)];
rate=[120;193;308;449;602; ...
      378;434;490;553;616;658; ...
      466;517;567;616;666;719;772;822;873; ...
      682.5;711;754;797;841;885;916.5;948];
se=[0.2344;0.3770;0.6016;0.8770;1.1758; ...
    1.4766;1.6953;1.9141;2.1602;2.4063;2.5703; ...
    2.7305;3.0293;3.3223;3.6094;3.9023;4.2129;4.5234; ...
    4.8164;5.1152;5.3320;5.5547;5.8906;6.2266;6.5703; ...
    6.9141;7.1602;7.4063];
modulation=strings(numel(idx),1);
modulation(qm==2)="QPSK";
modulation(qm==4)="16QAM";
modulation(qm==6)="64QAM";
modulation(qm==8)="256QAM";
T=table(idx,qm,rate,se,modulation, ...
    'VariableNames',{'MCS_Index','ModulationOrder_Qm', ...
    'TargetCodeRate_x1024','SpectralEfficiency_bit_s_Hz','Modulation'});
end

% -------------------------------------------------------------------------
function requireInputs(hourlyFile,sourceConfigFile,v15ConfigFile,mode)
if strlength(string(hourlyFile))==0, error('%s requires hourlyFile.',mode); end
if strlength(string(sourceConfigFile))==0, error('%s requires sourceConfigFile.',mode); end
if strlength(string(v15ConfigFile))==0, error('%s requires v15ConfigFile.',mode); end
end

% -------------------------------------------------------------------------
function R=selftest(cfg)
sourceCfg=testPhysicalConfig();
[kH,aH]=itu838Horizontal(sourceCfg.rf.fc_GHz);
gammaF=17/13.1*(0.55/sourceCfg.fso.lambda_um)^1.3;
gammaR=kH*10^aH;
[~,~,~,mf,~,~,~,snr]=linkBudget(sourceCfg,gammaF,gammaR,1);
assert(abs(gammaF-0.3374569)<1e-6,'FSO gamma regression failed.');
assert(abs(mf-43.974343)<1e-6,'FSO 1-km margin regression failed.');
assert(abs(gammaR-1.904684)<1e-6,'RF rain gamma regression failed.');
assert(abs(snr-27.098959)<1e-6,'RF 1-km SNR regression failed.');

M=cfg.mcs.table;
assert(height(M)==28 && M.MCS_Index(1)==0 && M.MCS_Index(end)==27, ...
    'MCS index table size regression failed.');
assert(M.ModulationOrder_Qm(1)==2 && M.TargetCodeRate_x1024(1)==120 && ...
    abs(M.SpectralEfficiency_bit_s_Hz(1)-0.2344)<1e-12, ...
    'MCS-0 table regression failed.');
assert(M.ModulationOrder_Qm(end)==8 && M.TargetCodeRate_x1024(end)==948 && ...
    abs(M.SpectralEfficiency_bit_s_Hz(end)-7.4063)<1e-12 && ...
    M.Modulation(end)=="256QAM", ...
    'MCS-27 256QAM table regression failed.');
assert(all(diff(M.SpectralEfficiency_bit_s_Hz)>0) && ...
    isequal(unique(M.Modulation,'stable'), ...
    ["QPSK";"16QAM";"64QAM";"256QAM"]), ...
    'MCS modulation coverage or ordering regression failed.');
Z=table(datetime(2024,1,1,0,0,0,'TimeZone','UTC'),"TEST",1,1,20,10, ...
    'VariableNames',{'Nominal_Hour_UTC','Site','SourceRow','Distance_km', ...
    'FSO_LinkMargin_dB','RF_SNR_dB'});
Z=assignMCS(Z,cfg,sourceCfg,cfg.mcs.primaryImplementationGap_dB);
assert(Z.RF_MCS_Index==10 && Z.RF_MCS_Label=="MCS10_16QAM", ...
    '10-dB MCS threshold boundary regression failed.');
Z256=Z;
Z256.RF_SNR_dB(:)=30;
Z256=assignMCS(Z256(:,1:6),cfg,sourceCfg, ...
    cfg.mcs.primaryImplementationGap_dB);
assert(Z256.RF_MCS_Index==27 && Z256.RF_MCS_Label=="MCS27_256QAM" && ...
    Z256.RF_ModulationOrder_Qm==8, ...
    '256QAM MCS selection regression failed.');

n=13;
hourOffset=[(0:10)';12;13];
Q=table;
Q.Nominal_Hour_UTC=datetime(2024,1,1,0,0,0,'TimeZone','UTC')+hours(hourOffset);
Q.Site=repmat("TEST",n,1);
Q.SourceRow=(1:n)';
Q.Distance_km=ones(n,1);
Q.FSO_LinkMargin_dB=[20;9;8;13;13;20;-1;13;13;-1;5;9;5];
Q.RF_SNR_dB=[20;20;20;20;20;20;20;20;20;5;5;20;5];
Q=assignMCS(Q,cfg,sourceCfg,cfg.mcs.primaryImplementationGap_dB);
O=controllerCore(Q,cfg.policy,sourceCfg.fso.receiverRate_bps);
expected=["FSO_PRIMARY";"RF_BACKUP";"RF_BACKUP";"RF_BACKUP"; ...
    "FSO_PRIMARY";"FSO_PRIMARY";"RF_BACKUP";"RF_BACKUP"; ...
    "FSO_PRIMARY";"SERVICE_OUTAGE";"FSO_PRIMARY";"RF_BACKUP"; ...
    "FSO_PRIMARY"];
assert(isequal(O.Controller_Action,expected),'Controller sequence regression failed.');
assert(nnz(O.Controller_SwitchEvent)==7,'Controller switch-count regression failed.');
assert(nnz(O.Controller_SegmentReset)==2,'Controller time-gap reset regression failed.');
assert(O.Controller_Reason(5)=="fso_reentry_confirmed", ...
    'Two-hour FSO re-entry regression failed.');
assert(O.Controller_Reason(13)=="rf_unusable_fso_usable", ...
    'Forced RF-to-FSO recovery regression failed.');
assert(all(O.RF_MCS_Index(O.RF_SNR_dB>=cfg.policy.rfServiceFloorSNR_dB)>=0), ...
    'RF MCS assignment regression failed.');
assertControllerOutput(O,cfg.policy);

fprintf('\nHYBRID FSO/RF DISTANCE + MCS CONTROLLER %s SELFTEST\n',cfg.version);
fprintf('FSO gamma @1550 nm              : %.6f dB/km\n',gammaF);
fprintf('FSO margin @1 km                : %.6f dB\n',mf);
fprintf('RF rain gamma @28 GHz           : %.6f dB/km\n',gammaR);
fprintf('RF SNR @1 km                    : %.6f dB\n',snr);
fprintf('NR MCS table entries            : %d\n',height(M));
fprintf('Maximum modeled modulation      : %s\n',char(M.Modulation(end)));
fprintf('Primary implementation gap      : %.1f dB\n',cfg.mcs.primaryImplementationGap_dB);
fprintf('PASS: physics, MCS table, MCS mapping, hysteresis, gap reset, outage, and recovery.\n');
fprintf('LOCKED: 3GPP does not define the modeled SNR thresholds; final BLER remains disabled.\n\n');

R=struct('Config',cfg,'SyntheticState',O,'Status','PASS');
end

% -------------------------------------------------------------------------
function R=auditInputs(cfg,hourlyFile,sourceConfigFile,v15ConfigFile)
[T,sourceCfg,v15Cfg,provenance]=loadAndValidate( ...
    cfg,hourlyFile,sourceConfigFile,v15ConfigFile);
A=sourceAuditTable(T,sourceCfg,cfg);
warn=A.ContiguousTransition_pct<cfg.dynamicCoverageWarningThreshold_pct;
clusterWarn=A.UpperLimitCluster_pct>cfg.upperLimitWarningThreshold_pct;

fprintf('\nHYBRID FSO/RF DISTANCE + MCS CONTROLLER %s INPUT AUDIT\n',cfg.version);
fprintf('Hourly source          : %s\n',hourlyFile);
fprintf('v1.4.1 config          : %s\n',sourceConfigFile);
fprintf('v1.5 controller config : %s\n',v15ConfigFile);
fprintf('Rows                   : %d\n',height(T));
fprintf('Hourly SHA-256         : %s\n',provenance.hourlySHA256);
fprintf('v1.4.1 config SHA-256  : %s\n',provenance.sourceConfigSHA256);
fprintf('v1.5 config SHA-256    : %s\n',provenance.v15ConfigSHA256);
fprintf('Distances (km)         : %s\n',strjoin(string(cfg.distanceSweep_km),', '));
fprintf('MCS source             : %s\n',cfg.mcs.standard);
fprintf('Threshold model        : %s\n',cfg.mcs.thresholdModel);
fprintf('Primary gap            : %.1f dB\n\n',cfg.mcs.primaryImplementationGap_dB);
disp(A);
if any(warn)
    fprintf('WARNING: stateful coverage is below %.1f%% for the listed sites.\n', ...
        cfg.dynamicCoverageWarningThreshold_pct);
    fprintf('Their link states remain snapshots; switch-rate comparison is not representative.\n');
    disp(A(warn,{'Site','Segments','ContiguousTransition_pct'}));
end
if any(clusterWarn)
    fprintf('WARNING: visibility upper-limit clustering exceeds %.1f%% at the listed sites.\n', ...
        cfg.upperLimitWarningThreshold_pct);
    fprintf('Do not rank sites by median visibility or median FSO margin alone.\n');
    disp(A(clusterWarn,{'Site','UpperLimitCluster_pct'}));
end
fprintf('PASS: hashes, versions, policy inheritance, source validity, uniqueness, and 1-km reconstruction.\n');
fprintf('LOCK: MCS SNR thresholds are analytical assumptions, not standardized BLER thresholds.\n\n');

R=struct('Config',cfg,'SourceConfig',sourceCfg,'V15Config',v15Cfg, ...
    'Provenance',provenance,'SourceAudit',A, ...
    'Status',warningStatus([warn;clusterWarn]));
end

% -------------------------------------------------------------------------
function R=runController(cfg,hourlyFile,sourceConfigFile,v15ConfigFile,outDir)
[T,sourceCfg,v15Cfg,provenance]=loadAndValidate( ...
    cfg,hourlyFile,sourceConfigFile,v15ConfigFile);
if ~isfolder(outDir), mkdir(outDir); end
A=sourceAuditTable(T,sourceCfg,cfg);

nd=numel(cfg.distanceSweep_km);
stateParts=cell(nd,1); summaryParts=cell(nd,1);
eventParts=cell(nd,1); distributionParts=cell(nd,1);
for j=1:nd
    d=cfg.distanceSweep_km(j);
    Q=deriveDistanceState(T,sourceCfg,d);
    Q=assignMCS(Q,cfg,sourceCfg,cfg.mcs.primaryImplementationGap_dB);
    O=controllerCore(Q,cfg.policy,sourceCfg.fso.receiverRate_bps);
    assertControllerOutput(O,cfg.policy);
    stateParts{j}=O;
    summaryParts{j}=summarizeDistance(O,sourceCfg,cfg.policy);
    E=O(O.Controller_SwitchEvent | O.Controller_Action=="SERVICE_OUTAGE",:);
    E.Controller_EventType=repmat("OUTAGE_STATE",height(E),1);
    E.Controller_EventType(E.Controller_SwitchEvent)="SWITCH";
    E=movevars(E,'Controller_EventType','Before','Controller_Action');
    eventParts{j}=E;
    distributionParts{j}=mcsDistribution(O,cfg,sourceCfg);
end
O=vertcat(stateParts{:});
S=vertcat(summaryParts{:});
E=vertcat(eventParts{:});
D=vertcat(distributionParts{:});
G=mcsGapSensitivity(O,cfg,sourceCfg);

stateOut=fullfile(outDir,'Hybrid_v1_6_1_MultiDistance_State.csv');
summaryOut=fullfile(outDir,'Hybrid_v1_6_1_Distance_Controller_Summary.csv');
eventsOut=fullfile(outDir,'Hybrid_v1_6_1_Controller_Events.csv');
distributionOut=fullfile(outDir,'Hybrid_v1_6_1_RF_MCS_Distribution.csv');
gapOut=fullfile(outDir,'Hybrid_v1_6_1_MCS_Gap_Sensitivity.csv');
configOut=fullfile(outDir,'Hybrid_v1_6_1_Controller_Config.mat');
writetable(O,stateOut);
writetable(S,summaryOut);
writetable(E,eventsOut);
writetable(D,distributionOut);
writetable(G,gapOut);
runProvenance=provenance;
runProvenance.generatedUTC=datetime('now','TimeZone','UTC');
runProvenance.outputDirectory=char(outDir);
save(configOut,'cfg','sourceCfg','v15Cfg','runProvenance');

allRows=S.Site=="ALL";
siteWarn=S.Site~="ALL" & ...
    S.ContiguousTransition_pct<cfg.dynamicCoverageWarningThreshold_pct;
clusterWarn=A.UpperLimitCluster_pct>cfg.upperLimitWarningThreshold_pct;
fprintf('\nHYBRID FSO/RF DISTANCE + MCS CONTROLLER %s RUN COMPLETE\n',cfg.version);
fprintf('Frozen source rows             : %d\n',height(T));
fprintf('Expanded distance-state rows   : %d\n',height(O));
fprintf('Distances (km)                 : %s\n',strjoin(string(cfg.distanceSweep_km),', '));
fprintf('Inherited FSO exit/re-entry    : %.1f / %.1f dB\n', ...
    cfg.policy.fsoExitMargin_dB,cfg.policy.fsoReentryMargin_dB);
fprintf('Inherited RF service floor     : %.1f dB\n',cfg.policy.rfServiceFloorSNR_dB);
fprintf('Primary MCS implementation gap : %.1f dB\n',cfg.mcs.primaryImplementationGap_dB);
fprintf('Output directory               : %s\n\n',outDir);
disp(S(allRows,:));
if any(siteWarn)
    fprintf('WARNING: Mosul/Rutbah-style low-contiguity rows must not support switch-rate ranking.\n');
end
if any(clusterWarn)
    fprintf('WARNING: visibility upper-limit clustering prevents median-only site ranking.\n');
end
fprintf('PASS: multi-distance physics, controller, MCS, events, and summary invariants completed.\n');
fprintf('LOCKED: observed-row availability is not full-study availability; final BLER is disabled.\n');
fprintf('NEXT: audit the six v1.6.1 files before freezing.\n\n');

files=struct('State',stateOut,'Summary',summaryOut,'Events',eventsOut, ...
    'MCSDistribution',distributionOut,'GapSensitivity',gapOut,'Config',configOut);
R=struct('Config',cfg,'SourceConfig',sourceCfg,'V15Config',v15Cfg, ...
    'Provenance',provenance,'SourceAudit',A,'Summary',S,'Events',E, ...
    'MCSDistribution',D,'GapSensitivity',G,'OutputFiles',files, ...
    'Status',warningStatus([siteWarn;clusterWarn]));
end

% -------------------------------------------------------------------------
function [T,sourceCfg,v15Cfg,P]=loadAndValidate( ...
    cfg,hourlyFile,sourceConfigFile,v15ConfigFile)
if ~isfile(hourlyFile), error('Hourly source not found: %s',hourlyFile); end
if ~isfile(sourceConfigFile), error('v1.4.1 config not found: %s',sourceConfigFile); end
if ~isfile(v15ConfigFile), error('v1.5 config not found: %s',v15ConfigFile); end

hourlyHash=sha256File(hourlyFile);
sourceConfigHash=sha256File(sourceConfigFile);
v15ConfigHash=sha256File(v15ConfigFile);
assertHash(hourlyHash,cfg.expectedSourceHourlySHA256,'v1.4.1 hourly source');
assertHash(sourceConfigHash,cfg.expectedSourceConfigSHA256,'v1.4.1 config');
assertHash(v15ConfigHash,cfg.expectedV15ConfigSHA256,'v1.5 controller config');

L=load(sourceConfigFile);
if ~isfield(L,'cfg'), error('v1.4.1 MAT file does not contain cfg.'); end
sourceCfg=L.cfg;
V=load(v15ConfigFile);
if ~isfield(V,'cfg'), error('v1.5 MAT file does not contain cfg.'); end
v15Cfg=V.cfg;
if string(sourceCfg.version)~=string(cfg.sourceModelVersion)
    error('Expected source model %s but found %s.',cfg.sourceModelVersion,string(sourceCfg.version));
end
if string(v15Cfg.version)~=string(cfg.sourceControllerVersion)
    error('Expected source controller %s but found %s.',cfg.sourceControllerVersion,string(v15Cfg.version));
end
if ~isequal(double(sourceCfg.distanceSweep_km(:))',cfg.distanceSweep_km)
    error('v1.4.1 distance sweep does not match the v1.6.1 distance set.');
end
assertInheritedPolicy(cfg,v15Cfg);

T=readtable(hourlyFile,'VariableNamingRule','preserve');
vars=string(T.Properties.VariableNames);
missing=cfg.requiredHourlyFields(~ismember(cfg.requiredHourlyFields,vars));
if ~isempty(missing), error('Missing hourly fields: %s',strjoin(missing,', ')); end
if height(T)~=cfg.expectedSourceRows
    error('Expected %d source rows but found %d.',cfg.expectedSourceRows,height(T));
end
T=normalizeSourceTime(T);
if any(~logical(T.Model_Input_Valid)), error('Source contains model-invalid rows.'); end
if any(isnat(T.Nominal_Hour_UTC)), error('Source contains invalid timestamps.'); end
site=string(T.Site);
if any(ismissing(site) | strlength(strtrim(site))==0)
    error('Source contains an empty site identifier.');
end
if any(isnan(T.FSO_Gamma_dB_per_km)) || any(isnan(T.RF_GammaRain_dB_per_km))
    error('Source contains NaN attenuation coefficients.');
end
if any(~isfinite(T.RF_GammaRain_dB_per_km))
    error('Source contains non-finite RF rain attenuation.');
end
key=table(site,T.Nominal_Hour_UTC,'VariableNames',{'Site','Nominal_Hour_UTC'});
if height(unique(key,'rows'))~=height(key)
    error('Source contains duplicate Site + Nominal_Hour_UTC rows.');
end
T.SourceRow=(1:height(T))';

Q1=deriveDistanceState(T,sourceCfg,cfg.primaryDistance_km);
T1=sortrows(T,{'Site','Nominal_Hour_UTC','SourceRow'});
assertNumericMatch(Q1.FSO_LinkMargin_dB,T1.FSO_LinkMargin_1km_dB,1e-9, ...
    '1-km FSO margin reconstruction');
assertNumericMatch(Q1.RF_SNR_dB,T1.RF_SNR_1km_dB,1e-9, ...
    '1-km RF SNR reconstruction');

P=struct('hourlyFile',char(hourlyFile),'hourlySHA256',hourlyHash, ...
    'sourceConfigFile',char(sourceConfigFile),'sourceConfigSHA256',sourceConfigHash, ...
    'v15ConfigFile',char(v15ConfigFile),'v15ConfigSHA256',v15ConfigHash, ...
    'verifiedUTC',datetime('now','TimeZone','UTC'));
end

% -------------------------------------------------------------------------
function assertInheritedPolicy(cfg,v15)
checks=[ ...
    v15.fso.usableMargin_dB==cfg.policy.fsoUsableMargin_dB, ...
    v15.fso.exitToRFMargin_dB==cfg.policy.fsoExitMargin_dB, ...
    v15.fso.reentryMargin_dB==cfg.policy.fsoReentryMargin_dB, ...
    v15.rf.serviceSNRThreshold_dB==cfg.policy.rfServiceFloorSNR_dB, ...
    v15.reentryConsecutiveHours==cfg.policy.reentryConsecutiveHours, ...
    v15.contiguousStep_hours==cfg.policy.contiguousStep_hours];
if ~all(checks), error('Loaded v1.5 switching policy does not match the v1.6.1 inheritance.'); end
end

% -------------------------------------------------------------------------
function T=normalizeSourceTime(T)
if ~isdatetime(T.Nominal_Hour_UTC)
    s=strtrim(string(T.Nominal_Hour_UTC));
    s=regexprep(s,'\+00:00$','');
    s=regexprep(s,'Z$','');
    T.Nominal_Hour_UTC=datetime(s,'InputFormat','yyyy-MM-dd HH:mm:ss','TimeZone','UTC');
else
    T.Nominal_Hour_UTC.TimeZone='UTC';
end
end

% -------------------------------------------------------------------------
function A=sourceAuditTable(T,sourceCfg,cfg)
T=sortrows(T,{'Site','Nominal_Hour_UTC','SourceRow'});
sites=unique(string(T.Site),'stable'); m=numel(sites);
A=table;
A.Site=sites;
A.Rows=zeros(m,1);
A.StudyExpectedHours=repmat(sourceCfg.studyExpectedHours,m,1);
A.Coverage_pct=zeros(m,1);
A.MissingExpectedHours=zeros(m,1);
A.StartUTC=NaT(m,1,'TimeZone','UTC');
A.EndUTC=NaT(m,1,'TimeZone','UTC');
A.Segments=zeros(m,1);
A.ContiguousTransition_pct=zeros(m,1);
A.UpperLimitCluster_pct=zeros(m,1);
for i=1:m
    idx=string(T.Site)==sites(i); Ti=T(idx,:); n=height(Ti);
    if n>1
        dh=hours(diff(Ti.Nominal_Hour_UTC));
        segments=1+nnz(dh~=cfg.policy.contiguousStep_hours);
        contiguous=nnz(dh==cfg.policy.contiguousStep_hours);
        possible=n-1;
    else
        segments=n; contiguous=0; possible=0;
    end
    A.Rows(i)=n;
    A.Coverage_pct(i)=pct(n,sourceCfg.studyExpectedHours);
    A.MissingExpectedHours(i)=max(sourceCfg.studyExpectedHours-n,0);
    if n>0
        A.StartUTC(i)=Ti.Nominal_Hour_UTC(1);
        A.EndUTC(i)=Ti.Nominal_Hour_UTC(end);
    end
    A.Segments(i)=segments;
    A.ContiguousTransition_pct(i)=pct(contiguous,possible);
    A.UpperLimitCluster_pct(i)=pct(nnz(logical(Ti.Potential_UpperLimit_Cluster)),n);
end
end

% -------------------------------------------------------------------------
function Q=deriveDistanceState(T,sourceCfg,d)
[geoLoss,prFgeo]=fsoGeometry(sourceCfg,d);
af=T.FSO_Gamma_dB_per_km*d;
prF=prFgeo-af-sourceCfg.fso.systemLoss_dB-sourceCfg.fso.scintillationLoss_dB;
mf=prF-sourceCfg.fso.receiverSensitivity_dBm;
rainLoss=T.RF_GammaRain_dB_per_km*d;
fspl=fsplDb(sourceCfg.rf.fc_GHz,d);
noise=sourceCfg.rf.thermalNoisePSD_dBm_Hz+ ...
    10*log10(sourceCfg.rf.bandwidth_Hz)+sourceCfg.rf.noiseFigure_dB;
prR=sourceCfg.rf.Pt_dBm+sourceCfg.rf.Gt_dBi+sourceCfg.rf.Gr_dBi-fspl- ...
    sourceCfg.rf.frontEndLoss_dB-sourceCfg.rf.gasGamma_dB_per_km*d-rainLoss;
snr=prR-noise;

Q=table;
Q.Nominal_Hour_UTC=T.Nominal_Hour_UTC;
Q.Site=string(T.Site);
Q.SourceRow=T.SourceRow;
Q.Distance_km=repmat(d,height(T),1);
Q.Visibility_km=T.Visibility_km;
Q.Potential_UpperLimit_Cluster=logical(T.Potential_UpperLimit_Cluster);
Q.ERA5_RainRate_mm_h_1hMean=T.ERA5_RainRate_mm_h_1hMean;
Q.FSO_Gamma_dB_per_km=T.FSO_Gamma_dB_per_km;
Q.FSO_AtmosphericLoss_dB=af;
Q.FSO_GeometryLoss_dB=repmat(geoLoss,height(T),1);
Q.FSO_Pr_dBm=prF;
Q.FSO_LinkMargin_dB=mf;
Q.RF_GammaRain_dB_per_km=T.RF_GammaRain_dB_per_km;
Q.RF_RainLoss_dB=rainLoss;
Q.RF_Pr_dBm=prR;
Q.RF_Noise_dBm=repmat(noise,height(T),1);
Q.RF_SNR_dB=snr;
Q=sortrows(Q,{'Site','Nominal_Hour_UTC','SourceRow'});
end

% -------------------------------------------------------------------------
function Q=assignMCS(Q,cfg,sourceCfg,gap)
M=cfg.mcs.table;
threshold=10*log10(2.^M.SpectralEfficiency_bit_s_Hz-1)+gap;
n=height(Q);
idx=-ones(n,1); qm=zeros(n,1); rate=zeros(n,1); se=zeros(n,1);
label=repmat("UNSUPPORTED",n,1); required=nan(n,1);
nominal=nan(n,1); mcsHeadroom=nan(n,1);
service=Q.RF_SNR_dB>=cfg.policy.rfServiceFloorSNR_dB;
for k=1:height(M)
    supported=service & Q.RF_SNR_dB>=threshold(k);
    % Select the supported row with maximum spectral efficiency. 
    better=supported & M.SpectralEfficiency_bit_s_Hz(k)>se;
    idx(better)=M.MCS_Index(k);
    qm(better)=M.ModulationOrder_Qm(k);
    rate(better)=M.TargetCodeRate_x1024(k);
    se(better)=M.SpectralEfficiency_bit_s_Hz(k);
    label(better)="MCS"+string(M.MCS_Index(k))+"_"+M.Modulation(k);
    required(better)=threshold(k);
end
good=idx>=0;
nominal(good)=se(good)*sourceCfg.rf.bandwidth_Hz/1e6;
mcsHeadroom(good)=Q.RF_SNR_dB(good)-required(good);

Q.RF_ServiceUsable=service;
Q.RF_MCS_ImplementationGap_dB=repmat(gap,n,1);
Q.RF_MCS_Index=idx;
Q.RF_MCS_Label=label;
Q.RF_ModulationOrder_Qm=qm;
Q.RF_TargetCodeRate_x1024=rate;
Q.RF_SpectralEfficiency_bit_s_Hz=se;
Q.RF_MCSRequiredSNR_dB=required;
Q.RF_MCSHeadroom_dB=mcsHeadroom;
Q.RF_NominalRate_Mbps=nominal;
end

% -------------------------------------------------------------------------
function O=controllerCore(Q,policy,fsoRate_bps)
n=height(Q);
action=strings(n,1); selected=strings(n,1); reason=strings(n,1);
switchEvent=false(n,1); switchDirection=repmat("NONE",n,1);
segmentReset=false(n,1); serviceAvailable=false(n,1);
fsoUsable=false(n,1); fsoRobust=false(n,1);
reentryCounter=zeros(n,1); selectedHeadroom=nan(n,1);
selectedRate=zeros(n,1);

previousAction=""; previousSite=""; previousDistance=NaN;
previousTime=NaT(1,1,'TimeZone','UTC'); counter=0;
for i=1:n
    site=string(Q.Site(i)); d=Q.Distance_km(i); now=Q.Nominal_Hour_UTC(i);
    mf=Q.FSO_LinkMargin_dB(i); sr=Q.RF_SNR_dB(i);
    fu=mf>=policy.fsoUsableMargin_dB;
    fr=mf>=policy.fsoExitMargin_dB;
    fe=mf>=policy.fsoReentryMargin_dB;
    ru=sr>=policy.rfServiceFloorSNR_dB && Q.RF_MCS_Index(i)>=0;

    reset=i==1 || site~=previousSite || d~=previousDistance;
    if ~reset
        reset=hours(now-previousTime)~=policy.contiguousStep_hours;
    end
    if reset
        counter=0;
        [current,why]=initialAction(fr,fu,ru);
        changed=false; direction="NONE";
    else
        old=previousAction;
        switch old
            case "FSO_PRIMARY"
                counter=0;
                if ~fr && ru
                    current="RF_BACKUP"; why="fso_below_exit_rf_usable";
                elseif fu
                    current="FSO_PRIMARY"; why="stay_fso";
                elseif ru
                    current="RF_BACKUP"; why="fso_unusable_rf_usable";
                else
                    current="SERVICE_OUTAGE"; why="both_unusable";
                end
            case "RF_BACKUP"
                if ~ru
                    counter=0;
                    if fu
                        current="FSO_PRIMARY"; why="rf_unusable_fso_usable";
                    else
                        current="SERVICE_OUTAGE"; why="both_unusable";
                    end
                elseif fe
                    counter=counter+1;
                    if counter>=policy.reentryConsecutiveHours
                        current="FSO_PRIMARY"; why="fso_reentry_confirmed"; counter=0;
                    else
                        current="RF_BACKUP"; why="fso_reentry_pending";
                    end
                else
                    counter=0; current="RF_BACKUP"; why="stay_rf";
                end
            case "SERVICE_OUTAGE"
                counter=0;
                if fr
                    current="FSO_PRIMARY"; why="recover_fso_robust";
                elseif ru
                    current="RF_BACKUP"; why="recover_rf";
                elseif fu
                    current="FSO_PRIMARY"; why="recover_fso_only";
                else
                    current="SERVICE_OUTAGE"; why="stay_outage";
                end
            otherwise
                error('Unexpected previous controller action: %s',old);
        end
        changed=current~=old;
        if changed, direction=old+"->"+current; else, direction="NONE"; end
    end

    if current=="FSO_PRIMARY"
        link="FSO"; headroom=mf; nominalRate=fsoRate_bps/1e6;
    elseif current=="RF_BACKUP"
        link="RF"; headroom=sr-policy.rfServiceFloorSNR_dB;
        nominalRate=Q.RF_NominalRate_Mbps(i);
    else
        link="NONE"; headroom=NaN; nominalRate=0;
    end

    action(i)=current; selected(i)=link; reason(i)=why;
    switchEvent(i)=changed; switchDirection(i)=direction;
    segmentReset(i)=reset; serviceAvailable(i)=current~="SERVICE_OUTAGE";
    fsoUsable(i)=fu; fsoRobust(i)=fr;
    reentryCounter(i)=counter; selectedHeadroom(i)=headroom;
    selectedRate(i)=nominalRate;
    previousAction=current; previousSite=site; previousDistance=d; previousTime=now;
end

O=Q;
O.Controller_SegmentReset=segmentReset;
O.Controller_FSO_Usable=fsoUsable;
O.Controller_FSO_Robust=fsoRobust;
O.Controller_Action=action;
O.Controller_SelectedLink=selected;
O.Controller_ServiceAvailable=serviceAvailable;
O.Controller_SwitchEvent=switchEvent;
O.Controller_SwitchDirection=switchDirection;
O.Controller_Reason=reason;
O.Controller_FSO_ReentryCounter=reentryCounter;
O.Controller_SelectedHeadroom_dB=selectedHeadroom;
O.Controller_SelectedNominalRate_Mbps=selectedRate;
end

% -------------------------------------------------------------------------
function [action,reason]=initialAction(fsoRobust,fsoUsable,rfUsable)
if fsoRobust
    action="FSO_PRIMARY"; reason="segment_init_fso_robust";
elseif rfUsable
    action="RF_BACKUP"; reason="segment_init_rf";
elseif fsoUsable
    action="FSO_PRIMARY"; reason="segment_init_fso_only";
else
    action="SERVICE_OUTAGE"; reason="segment_init_outage";
end
end

% -------------------------------------------------------------------------
function S=summarizeDistance(O,sourceCfg,policy)
sites=unique(string(O.Site),'stable'); groups=[sites;"ALL"];
m=numel(groups); d=O.Distance_km(1);
S=table;
S.Site=groups; S.Distance_km=repmat(d,m,1);
S.Rows=zeros(m,1); S.StudyExpectedHours=zeros(m,1);
S.Coverage_pct=zeros(m,1); S.MissingExpectedHours=zeros(m,1);
S.Segments=zeros(m,1); S.ContiguousTransition_pct=zeros(m,1);
S.FSO_Primary_Hours=zeros(m,1); S.FSO_Primary_pct=zeros(m,1);
S.RF_Backup_Hours=zeros(m,1); S.RF_Backup_pct=zeros(m,1);
S.ServiceOutage_Hours=zeros(m,1); S.ObservedAvailability_pct=zeros(m,1);
S.SwitchEvents=zeros(m,1); S.FSO_to_RF_Switches=zeros(m,1);
S.RF_to_FSO_Switches=zeros(m,1); S.ProtectedFSOLowMargin_Hours=zeros(m,1);
S.MedianSelectedNominalRate_Mbps=zeros(m,1);
S.P05SelectedNominalRate_Mbps=zeros(m,1); S.MinSelectedNominalRate_Mbps=zeros(m,1);
S.MedianSelectedHeadroom_dB=zeros(m,1); S.P05SelectedHeadroom_dB=zeros(m,1);
S.MinSelectedHeadroom_dB=zeros(m,1); S.MedianEligibleRF_MCS=zeros(m,1);
S.P05EligibleRF_MCS=zeros(m,1); S.MinEligibleRF_MCS=zeros(m,1);

for i=1:m
    if groups(i)=="ALL", idx=true(height(O),1); else, idx=string(O.Site)==groups(i); end
    n=nnz(idx); siteCount=numel(unique(string(O.Site(idx))));
    expected=sourceCfg.studyExpectedHours*siteCount;
    resets=nnz(O.Controller_SegmentReset(idx));
    possible=max(n-siteCount,0); contiguous=n-resets;
    a=O.Controller_Action(idx); dir=O.Controller_SwitchDirection(idx);
    selectedRate=O.Controller_SelectedNominalRate_Mbps(idx);
    head=O.Controller_SelectedHeadroom_dB(idx); head=head(~isnan(head));
    mcs=O.RF_MCS_Index(idx); mcs=mcs(mcs>=0);
    S.Rows(i)=n; S.StudyExpectedHours(i)=expected;
    S.Coverage_pct(i)=pct(n,expected); S.MissingExpectedHours(i)=max(expected-n,0);
    S.Segments(i)=resets; S.ContiguousTransition_pct(i)=pct(contiguous,possible);
    S.FSO_Primary_Hours(i)=nnz(a=="FSO_PRIMARY");
    S.FSO_Primary_pct(i)=pct(S.FSO_Primary_Hours(i),n);
    S.RF_Backup_Hours(i)=nnz(a=="RF_BACKUP");
    S.RF_Backup_pct(i)=pct(S.RF_Backup_Hours(i),n);
    S.ServiceOutage_Hours(i)=nnz(a=="SERVICE_OUTAGE");
    S.ObservedAvailability_pct(i)=pct(n-S.ServiceOutage_Hours(i),n);
    S.SwitchEvents(i)=nnz(O.Controller_SwitchEvent(idx));
    S.FSO_to_RF_Switches(i)=nnz(dir=="FSO_PRIMARY->RF_BACKUP");
    S.RF_to_FSO_Switches(i)=nnz(dir=="RF_BACKUP->FSO_PRIMARY");
    S.ProtectedFSOLowMargin_Hours(i)=nnz(a=="RF_BACKUP" & ...
        O.FSO_LinkMargin_dB(idx)<policy.fsoExitMargin_dB);
    S.MedianSelectedNominalRate_Mbps(i)=pctl(selectedRate,50);
    S.P05SelectedNominalRate_Mbps(i)=pctl(selectedRate,5);
    S.MinSelectedNominalRate_Mbps(i)=pctl(selectedRate,0);
    S.MedianSelectedHeadroom_dB(i)=pctl(head,50);
    S.P05SelectedHeadroom_dB(i)=pctl(head,5);
    S.MinSelectedHeadroom_dB(i)=pctl(head,0);
    S.MedianEligibleRF_MCS(i)=pctl(mcs,50);
    S.P05EligibleRF_MCS(i)=pctl(mcs,5);
    S.MinEligibleRF_MCS(i)=pctl(mcs,0);
end
end

% -------------------------------------------------------------------------
function D=mcsDistribution(O,cfg,sourceCfg)
M=cfg.mcs.table; sites=unique(string(O.Site),'stable'); groups=[sites;"ALL"];
n=numel(groups)*height(M); D=table;
D.ImplementationGap_dB=zeros(n,1); D.Site=strings(n,1);
D.Distance_km=zeros(n,1); D.MCS_Index=zeros(n,1);
D.Modulation=strings(n,1); D.ModulationOrder_Qm=zeros(n,1);
D.TargetCodeRate_x1024=zeros(n,1); D.SpectralEfficiency_bit_s_Hz=zeros(n,1);
D.RequiredSNR_dB=zeros(n,1); D.NominalRate_Mbps=zeros(n,1);
D.EligibleRF_Hours=zeros(n,1); D.EligibleRF_pct=zeros(n,1);
D.SelectedRF_Hours=zeros(n,1); D.SelectedRF_pct=zeros(n,1);
threshold=10*log10(2.^M.SpectralEfficiency_bit_s_Hz-1)+ ...
    cfg.mcs.primaryImplementationGap_dB;
row=0; d=O.Distance_km(1);
for i=1:numel(groups)
    if groups(i)=="ALL", idx=true(height(O),1); else, idx=string(O.Site)==groups(i); end
    eligibleTotal=nnz(O.RF_MCS_Index(idx)>=0);
    selectedTotal=nnz(O.Controller_Action(idx)=="RF_BACKUP");
    for k=1:height(M)
        row=row+1; mk=M.MCS_Index(k);
        D.ImplementationGap_dB(row)=cfg.mcs.primaryImplementationGap_dB;
        D.Site(row)=groups(i); D.Distance_km(row)=d; D.MCS_Index(row)=mk;
        D.Modulation(row)=M.Modulation(k); D.ModulationOrder_Qm(row)=M.ModulationOrder_Qm(k);
        D.TargetCodeRate_x1024(row)=M.TargetCodeRate_x1024(k);
        D.SpectralEfficiency_bit_s_Hz(row)=M.SpectralEfficiency_bit_s_Hz(k);
        D.RequiredSNR_dB(row)=threshold(k);
        D.NominalRate_Mbps(row)=M.SpectralEfficiency_bit_s_Hz(k)* ...
            sourceCfg.rf.bandwidth_Hz/1e6;
        selectedIdx=idx & O.RF_MCS_Index==mk;
        D.EligibleRF_Hours(row)=nnz(selectedIdx);
        D.EligibleRF_pct(row)=pct(D.EligibleRF_Hours(row),eligibleTotal);
        chosen=selectedIdx & O.Controller_Action=="RF_BACKUP";
        D.SelectedRF_Hours(row)=nnz(chosen);
        D.SelectedRF_pct(row)=pct(D.SelectedRF_Hours(row),selectedTotal);
    end
end
end

% -------------------------------------------------------------------------
function G=mcsGapSensitivity(O,cfg,sourceCfg)
gaps=cfg.mcs.implementationGapSensitivity_dB;
dist=unique(O.Distance_km,'stable'); sites=unique(string(O.Site),'stable');
groups=[sites;"ALL"]; n=numel(gaps)*numel(dist)*numel(groups);
G=table;
G.ImplementationGap_dB=zeros(n,1); G.Site=strings(n,1); G.Distance_km=zeros(n,1);
G.Rows=zeros(n,1); G.RF_ServiceEligible_Hours=zeros(n,1);
G.RF_ServiceIneligible_Hours=zeros(n,1); G.MedianEligibleMCS=zeros(n,1);
G.P05EligibleMCS=zeros(n,1); G.MinEligibleMCS=zeros(n,1);
G.MedianEligibleNominalRate_Mbps=zeros(n,1);
G.P05EligibleNominalRate_Mbps=zeros(n,1); G.MinEligibleNominalRate_Mbps=zeros(n,1);
G.MedianSelectedRF_MCS=zeros(n,1); G.MedianSelectedRFRate_Mbps=zeros(n,1);
row=0;
for g=1:numel(gaps)
    for j=1:numel(dist)
        base=O(O.Distance_km==dist(j),:);
        Q=assignMCS(base,cfg,sourceCfg,gaps(g));
        for i=1:numel(groups)
            row=row+1;
            if groups(i)=="ALL", idx=true(height(Q),1); else, idx=string(Q.Site)==groups(i); end
            mcs=Q.RF_MCS_Index(idx); rate=Q.RF_NominalRate_Mbps(idx);
            good=mcs>=0; selected=Q.Controller_Action(idx)=="RF_BACKUP" & good;
            G.ImplementationGap_dB(row)=gaps(g); G.Site(row)=groups(i);
            G.Distance_km(row)=dist(j); G.Rows(row)=nnz(idx);
            G.RF_ServiceEligible_Hours(row)=nnz(good);
            G.RF_ServiceIneligible_Hours(row)=nnz(~good);
            G.MedianEligibleMCS(row)=pctl(mcs(good),50);
            G.P05EligibleMCS(row)=pctl(mcs(good),5);
            G.MinEligibleMCS(row)=pctl(mcs(good),0);
            G.MedianEligibleNominalRate_Mbps(row)=pctl(rate(good),50);
            G.P05EligibleNominalRate_Mbps(row)=pctl(rate(good),5);
            G.MinEligibleNominalRate_Mbps(row)=pctl(rate(good),0);
            G.MedianSelectedRF_MCS(row)=pctl(mcs(selected),50);
            G.MedianSelectedRFRate_Mbps(row)=pctl(rate(selected),50);
        end
    end
end
end

% -------------------------------------------------------------------------
function assertControllerOutput(O,policy)
a=O.Controller_Action;
if any(~ismember(a,["FSO_PRIMARY","RF_BACKUP","SERVICE_OUTAGE"]))
    error('Controller emitted an action outside the frozen action set.');
end
if any(a=="FSO_PRIMARY" & O.FSO_LinkMargin_dB<policy.fsoUsableMargin_dB)
    error('Controller selected unusable FSO.');
end
if any(a=="RF_BACKUP" & ...
        (O.RF_SNR_dB<policy.rfServiceFloorSNR_dB | O.RF_MCS_Index<0))
    error('Controller selected RF below its service/MCS floor.');
end
if any(a=="SERVICE_OUTAGE" & ...
        (O.FSO_LinkMargin_dB>=policy.fsoUsableMargin_dB | ...
         (O.RF_SNR_dB>=policy.rfServiceFloorSNR_dB & O.RF_MCS_Index>=0)))
    error('Controller declared outage while at least one link was usable.');
end
if any(O.Controller_SwitchEvent & O.Controller_SegmentReset)
    error('A segment reset was incorrectly counted as a physical switch.');
end
if any(O.Controller_ServiceAvailable~=(a~="SERVICE_OUTAGE"))
    error('Controller service flag is inconsistent.');
end
confirmed=O.Controller_Reason=="fso_reentry_confirmed";
rows=find(confirmed);
for i=1:numel(rows)
    j=rows(i); first=j-policy.reentryConsecutiveHours+1;
    if first<1, error('Confirmed re-entry has an incomplete hysteresis window.'); end
    window=first:j;
    sameSite=all(string(O.Site(window))==string(O.Site(j)));
    sameDistance=all(O.Distance_km(window)==O.Distance_km(j));
    contiguous=all(hours(diff(O.Nominal_Hour_UTC(window)))==policy.contiguousStep_hours);
    marginOK=all(O.FSO_LinkMargin_dB(window)>=policy.fsoReentryMargin_dB);
    priorRF=all(O.Controller_Action(window(1:end-1))=="RF_BACKUP");
    if ~(sameSite && sameDistance && contiguous && marginOK && priorRF)
        error('Confirmed FSO re-entry violated its hysteresis window.');
    end
end
end

% -------------------------------------------------------------------------
function [geoLoss,prFgeo,af,mf,rainLoss,prR,noise,snr]= ...
    linkBudget(sourceCfg,gammaF,gammaR,d)
[geoLoss,prFgeo]=fsoGeometry(sourceCfg,d);
af=gammaF*d;
prF=prFgeo-af-sourceCfg.fso.systemLoss_dB-sourceCfg.fso.scintillationLoss_dB;
mf=prF-sourceCfg.fso.receiverSensitivity_dBm;
rainLoss=gammaR*d;
noise=sourceCfg.rf.thermalNoisePSD_dBm_Hz+10*log10(sourceCfg.rf.bandwidth_Hz)+ ...
    sourceCfg.rf.noiseFigure_dB;
prR=sourceCfg.rf.Pt_dBm+sourceCfg.rf.Gt_dBi+sourceCfg.rf.Gr_dBi- ...
    fsplDb(sourceCfg.rf.fc_GHz,d)-sourceCfg.rf.frontEndLoss_dB- ...
    sourceCfg.rf.gasGamma_dB_per_km*d-rainLoss;
snr=prR-noise;
end

function sourceCfg=testPhysicalConfig()
sourceCfg.fso.lambda_um=1.55;
sourceCfg.fso.Pt_dBm=15;
sourceCfg.fso.divergence_rad=2.5e-3;
sourceCfg.fso.rxApertureDiameter_m=0.20;
sourceCfg.fso.receiverSensitivity_dBm=-51.25;
sourceCfg.fso.receiverRate_bps=1e9;
sourceCfg.fso.systemLoss_dB=0;
sourceCfg.fso.scintillationLoss_dB=0;
sourceCfg.rf.fc_GHz=28;
sourceCfg.rf.bandwidth_Hz=100e6;
sourceCfg.rf.Pt_dBm=30;
sourceCfg.rf.Gt_dBi=20;
sourceCfg.rf.Gr_dBi=16.5;
sourceCfg.rf.noiseFigure_dB=8;
sourceCfg.rf.frontEndLoss_dB=2;
sourceCfg.rf.thermalNoisePSD_dBm_Hz=-174;
sourceCfg.rf.gasGamma_dB_per_km=0.10541224944920777;
end

function [kH,aH]=itu838Horizontal(f)
x=log10(f);
a=[-5.33980 -0.35351 -0.23789 -0.94158];
b=[-0.10008 1.26970 0.86036 0.64552];
c=[1.13098 0.45400 0.15354 0.16817];
kH=10^(sum(a.*exp(-((x-b)./c).^2))-0.18961*x+0.71147);
a=[-0.14318 0.29591 0.32177 -5.37610 16.1721];
b=[1.82442 0.77564 0.63773 -0.96230 -3.29980];
c=[-0.55187 0.19822 0.13164 1.47828 3.43990];
aH=sum(a.*exp(-((x-b)./c).^2))+0.67849*x-1.95537;
end

function [L,Pr]=fsoGeometry(sourceCfg,d_km)
d=d_km*1000; beam=sourceCfg.fso.divergence_rad*d;
h=min(1,(sourceCfg.fso.rxApertureDiameter_m/beam)^2);
L=-10*log10(h); Pr=sourceCfg.fso.Pt_dBm-L;
end

function L=fsplDb(fGHz,dKm)
c=299792458;
L=20*log10(4*pi*(dKm*1000)*(fGHz*1e9)/c);
end

function assertNumericMatch(actual,expected,tol,label)
if ~isequal(size(actual),size(expected)), error('%s size mismatch.',label); end
sameInf=isinf(actual)&isinf(expected)&sign(actual)==sign(expected);
finite=isfinite(actual)&isfinite(expected);
bad=~(sameInf|finite);
if any(bad) || any(abs(actual(finite)-expected(finite))>tol)
    error('%s failed.',label);
end
end

function assertHash(actual,expected,label)
if ~strcmpi(actual,expected)
    error('%s SHA-256 mismatch. Expected %s but found %s.',label,expected,actual);
end
end

function p=pctl(x,pctile)
x=sort(x(~isnan(x))); if isempty(x), p=NaN; return; end
if numel(x)==1, p=x(1); return; end
r=1+(numel(x)-1)*(pctile/100); lo=floor(r); hi=ceil(r);
if lo==hi || x(lo)==x(hi), p=x(lo); return; end
if isinf(x(lo)), p=x(lo); return; end
if isinf(x(hi)), p=x(hi); return; end
p=x(lo)+(r-lo)*(x(hi)-x(lo));
end

function y=pct(a,b)
if b<=0, y=NaN; else, y=100*a/b; end
end

function status=warningStatus(warn)
if any(warn), status='PASS_WITH_DYNAMIC_COVERAGE_WARNINGS'; else, status='PASS'; end
end

function hash=sha256File(filePath)
fid=fopen(filePath,'rb');
if fid<0, error('Cannot open file for SHA-256: %s',filePath); end
cleanup=onCleanup(@() fclose(fid));
md=java.security.MessageDigest.getInstance('SHA-256');
while true
    block=fread(fid,1024*1024,'*uint8');
    if isempty(block), break; end
    md.update(typecast(block,'int8'));
end
digest=typecast(md.digest(),'uint8');
hash=lower(reshape(dec2hex(digest,2).',1,[]));
clear cleanup
end
