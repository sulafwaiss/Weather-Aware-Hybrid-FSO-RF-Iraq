function R = HYBRID_FSO_RF_POLICY_BENCHMARK_v1_7( ...
    mode, stateFile, sourceConfigFile, outDir)
% HYBRID_FSO_RF_POLICY_BENCHMARK_v1_7
% Policy benchmarks and switching-threshold sensitivity for frozen v1.6.1.
% MATLAB R2024a; base MATLAB only.
%
% MODES:
%   selftest | audit | run
%
% REQUIRED FROZEN INPUTS:
%   Hybrid_v1_6_1_MultiDistance_State.csv
%   Hybrid_v1_6_1_Controller_Config.mat
%
% v1.7 PURPOSE:
%   - Compare the frozen hysteresis controller with four transparent
%     deterministic baselines.
%   - Quantify availability, RF use, nominal-rate proxy, low-margin
%     protection, and switching burden on identical observed rows.
%   - Test switching-policy sensitivity without modifying frozen v1.6.1.
%
% SCIENTIFIC BOUNDARY:
%   These are rule-based counterfactual benchmarks evaluated on the same
%   synchronized hourly states. They are not measured network trials.
%   Nominal rate remains a coded-rate proxy. BLER, HARQ, scheduling,
%   protocol goodput, missing-hour availability, and causal forecasting are
%   outside this version.

if nargin<1 || isempty(mode), mode='selftest'; end
if nargin<2, stateFile=''; end
if nargin<3, sourceConfigFile=''; end
if nargin<4 || isempty(outDir), outDir='controller_benchmark_v1_7_results'; end

cfg=benchmarkConfig();
mode=lower(string(mode));
switch mode
    case "selftest"
        R=selftest(cfg);
    case "audit"
        requireInputs(stateFile,sourceConfigFile,mode);
        R=auditInputs(cfg,stateFile,sourceConfigFile);
    case "run"
        requireInputs(stateFile,sourceConfigFile,mode);
        R=runBenchmark(cfg,stateFile,sourceConfigFile,outDir);
    otherwise
        error('Use selftest, audit, or run.');
end
end

% -------------------------------------------------------------------------
function cfg=benchmarkConfig()
cfg.version='v1.7';
cfg.sourceVersion='v1.6.1';
cfg.expectedRows=394190;
cfg.expectedStateSHA256= ...
    '2a2bc46941479c6793569a35f146f8fcf1069a298259c3ba968d7ed40f13bffa';
cfg.expectedConfigSHA256= ...
    '6315c7fe5e1ba3e203a49362a43ca829bb5acd500c5177bdfe1977e4bd451aa9';
cfg.distances_km=[0.5 1 2 3 5];

cfg.primary.fsoUsableMargin_dB=0;
cfg.primary.fsoExitMargin_dB=10;
cfg.primary.fsoReentryMargin_dB=12;
cfg.primary.rfServiceFloorSNR_dB=10;
cfg.primary.reentryConsecutiveHours=2;
cfg.primary.contiguousStep_hours=1;
cfg.primary.fsoNominalRate_Mbps=1000;

cfg.policyNames=[ ...
    "FSO_ONLY"; ...
    "RF_ONLY_ADAPTIVE_MCS"; ...
    "MAX_RATE_NO_HYSTERESIS"; ...
    "MARGIN_AWARE_NO_HYSTERESIS"; ...
    "FROZEN_HYSTERESIS_V161"];

cfg.sensitivity.exitMargin_dB=[8 10 12];
cfg.sensitivity.reentryDelta_dB=[1 2 4];
cfg.sensitivity.reentryConsecutiveHours=[1 2 3];
cfg.dynamicInferenceMinCoverage_pct=80;
cfg.dynamicInferenceMinContiguous_pct=80;

cfg.requiredFields=[ ...
    "Nominal_Hour_UTC","Site","SourceRow","Distance_km", ...
    "Visibility_km","Potential_UpperLimit_Cluster", ...
    "ERA5_RainRate_mm_h_1hMean","FSO_LinkMargin_dB", ...
    "RF_SNR_dB","RF_ServiceUsable","RF_MCS_Index", ...
    "RF_MCS_Label","RF_MCSHeadroom_dB","RF_NominalRate_Mbps", ...
    "Controller_SegmentReset","Controller_Action", ...
    "Controller_SwitchEvent","Controller_Reason", ...
    "Controller_FSO_ReentryCounter","Controller_SelectedHeadroom_dB", ...
    "Controller_SelectedNominalRate_Mbps"];

cfg.locks.sourceV161ReadOnly=true;
cfg.locks.exactSourceHashesEnforced=true;
cfg.locks.primaryPolicyReadOnly=true;
cfg.locks.noBestPolicyClaim=true;
cfg.locks.finalBLERDisabled=true;
cfg.locks.protocolThroughputDisabled=true;
cfg.locks.missingHoursAvailabilityDisabled=true;
cfg.locks.causalForecastClaimDisabled=true;
end

% -------------------------------------------------------------------------
function requireInputs(stateFile,sourceConfigFile,mode)
if strlength(string(stateFile))==0
    error('%s requires stateFile.',mode);
end
if strlength(string(sourceConfigFile))==0
    error('%s requires sourceConfigFile.',mode);
end
end

% -------------------------------------------------------------------------
function R=selftest(cfg)
n=13;
hourOffset=[(0:10)';12;13];
Q=table;
Q.Nominal_Hour_UTC=datetime(2024,1,1,0,0,0,'TimeZone','UTC')+hours(hourOffset);
Q.Site=repmat("TEST",n,1);
Q.SourceRow=(1:n)';
Q.Distance_km=ones(n,1);
Q.Visibility_km=repmat(10,n,1);
Q.Potential_UpperLimit_Cluster=false(n,1);
Q.ERA5_RainRate_mm_h_1hMean=zeros(n,1);
Q.FSO_LinkMargin_dB=[20;9;8;13;13;20;-1;13;13;-1;5;9;5];
Q.RF_SNR_dB=[20;20;20;20;20;20;20;20;20;5;5;20;5];
Q.RF_ServiceUsable=Q.RF_SNR_dB>=cfg.primary.rfServiceFloorSNR_dB;
Q.RF_MCS_Index=repmat(21,n,1);
Q.RF_MCS_Index(~Q.RF_ServiceUsable)=-1;
Q.RF_MCS_Label=repmat("MCS21_256QAM",n,1);
Q.RF_MCS_Label(~Q.RF_ServiceUsable)="UNSUPPORTED";
Q.RF_MCSHeadroom_dB=repmat(2,n,1);
Q.RF_MCSHeadroom_dB(~Q.RF_ServiceUsable)=NaN;
Q.RF_NominalRate_Mbps=repmat(555.47,n,1);
Q.RF_NominalRate_Mbps(~Q.RF_ServiceUsable)=NaN;
Q.Controller_SegmentReset=segmentResetVector(Q,cfg.primary.contiguousStep_hours);

P=cell(numel(cfg.policyNames),1);
for k=1:numel(cfg.policyNames)
    P{k}=runPolicy(Q,cfg.policyNames(k),cfg.primary);
end

assert(isequal(P{1}.Action,["FSO_PRIMARY";"FSO_PRIMARY";"FSO_PRIMARY"; ...
    "FSO_PRIMARY";"FSO_PRIMARY";"FSO_PRIMARY";"SERVICE_OUTAGE"; ...
    "FSO_PRIMARY";"FSO_PRIMARY";"SERVICE_OUTAGE";"FSO_PRIMARY"; ...
    "FSO_PRIMARY";"FSO_PRIMARY"]),'FSO-only regression failed.');
assert(isequal(P{2}.Action,[repmat("RF_BACKUP",9,1); ...
    "SERVICE_OUTAGE";"SERVICE_OUTAGE";"RF_BACKUP";"SERVICE_OUTAGE"]), ...
    'RF-only regression failed.');
assert(isequal(P{3}.Action,[repmat("FSO_PRIMARY",6,1);"RF_BACKUP"; ...
    "FSO_PRIMARY";"FSO_PRIMARY";"SERVICE_OUTAGE";"FSO_PRIMARY"; ...
    "FSO_PRIMARY";"FSO_PRIMARY"]),'Maximum-rate regression failed.');
assert(isequal(P{4}.Action,["FSO_PRIMARY";"RF_BACKUP";"RF_BACKUP"; ...
    "FSO_PRIMARY";"FSO_PRIMARY";"FSO_PRIMARY";"RF_BACKUP"; ...
    "FSO_PRIMARY";"FSO_PRIMARY";"SERVICE_OUTAGE";"FSO_PRIMARY"; ...
    "RF_BACKUP";"FSO_PRIMARY"]),'Memoryless margin policy regression failed.');
expectedFrozen=["FSO_PRIMARY";"RF_BACKUP";"RF_BACKUP";"RF_BACKUP"; ...
    "FSO_PRIMARY";"FSO_PRIMARY";"RF_BACKUP";"RF_BACKUP"; ...
    "FSO_PRIMARY";"SERVICE_OUTAGE";"FSO_PRIMARY";"RF_BACKUP"; ...
    "FSO_PRIMARY"];
assert(isequal(P{5}.Action,expectedFrozen),'Frozen hysteresis regression failed.');
assert(nnz(P{5}.SwitchEvent)==7,'Frozen switch-count regression failed.');
assert(nnz(P{5}.SegmentReset)==2,'Segment-reset regression failed.');

p=cfg.primary;
Ps=statefulPolicy(Q,p);
assert(isequal(Ps.Action,P{5}.Action), ...
    'Primary sensitivity point must equal the frozen controller.');

fprintf('\nHYBRID FSO/RF POLICY BENCHMARK %s SELFTEST\n',cfg.version);
disp(table(cfg.policyNames,'VariableNames',{'Policy'}));
fprintf('Sensitivity configurations      : %d\n', ...
    numel(cfg.sensitivity.exitMargin_dB)* ...
    numel(cfg.sensitivity.reentryDelta_dB)* ...
    numel(cfg.sensitivity.reentryConsecutiveHours));
fprintf('PASS: five policies, time-gap resets, switching, outage, recovery, and primary sensitivity.\n');
fprintf('LOCKED: frozen v1.6.1 remains read-only; no best-policy or final BLER claim.\n\n');

R=struct('Config',cfg,'SyntheticPolicies',{P},'Status','PASS');
end

% -------------------------------------------------------------------------
function R=auditInputs(cfg,stateFile,sourceConfigFile)
[T,v161Cfg,physicalCfg,provenance]=loadAndValidate( ...
    cfg,stateFile,sourceConfigFile);
A=sourceAuditTable(T,physicalCfg,cfg);

fprintf('\nHYBRID FSO/RF POLICY BENCHMARK %s INPUT AUDIT\n',cfg.version);
fprintf('Frozen state file       : %s\n',stateFile);
fprintf('Frozen config file      : %s\n',sourceConfigFile);
fprintf('State rows              : %d\n',height(T));
fprintf('State SHA-256           : %s\n',provenance.stateSHA256);
fprintf('Config SHA-256          : %s\n',provenance.configSHA256);
fprintf('Source version          : %s\n',v161Cfg.version);
fprintf('Distances (km)          : %s\n',strjoin(string(cfg.distances_km),', '));
fprintf('Benchmark policies      : %d\n',numel(cfg.policyNames));
fprintf('Sensitivity settings    : %d\n\n', ...
    numel(cfg.sensitivity.exitMargin_dB)* ...
    numel(cfg.sensitivity.reentryDelta_dB)* ...
    numel(cfg.sensitivity.reentryConsecutiveHours));
disp(A);
printInferenceWarnings(A,cfg);
fprintf('PASS: hashes, versions, MCS identity, uniqueness, ordering, and frozen-policy reconstruction.\n');
fprintf('LOCK: benchmark availability is restricted to observed synchronized rows.\n\n');

R=struct('Config',cfg,'SourceConfig',v161Cfg, ...
    'PhysicalConfig',physicalCfg,'Provenance',provenance, ...
    'SourceAudit',A,'Status',warningStatus(A,cfg));
end

% -------------------------------------------------------------------------
function R=runBenchmark(cfg,stateFile,sourceConfigFile,outDir)
[T,v161Cfg,physicalCfg,provenance]=loadAndValidate( ...
    cfg,stateFile,sourceConfigFile);
if ~isfolder(outDir), mkdir(outDir); end
A=sourceAuditTable(T,physicalCfg,cfg);
D=policyDefinitions();

benchmarkParts=cell(numel(cfg.distances_km),1);
criticalParts=cell(numel(cfg.distances_km),1);
for j=1:numel(cfg.distances_km)
    d=cfg.distances_km(j);
    Q=T(T.Distance_km==d,:);
    P=cell(numel(cfg.policyNames),1);
    S=cell(numel(cfg.policyNames),1);
    for k=1:numel(cfg.policyNames)
        P{k}=runPolicy(Q,cfg.policyNames(k),cfg.primary);
        S{k}=summarizePolicy(Q,P{k},cfg.policyNames(k), ...
            physicalCfg,cfg.primary,cfg);
    end
    benchmarkParts{j}=vertcat(S{:});
    criticalParts{j}=criticalHours(Q,P,cfg.policyNames);
end
B=vertcat(benchmarkParts{:});
C=vertcat(criticalParts{:});
G=policySensitivity(T,physicalCfg,cfg);
assertPrimarySensitivity(B,G);
assertOutputInvariants(B,C,G,cfg);

definitionsOut=fullfile(outDir,'Hybrid_v1_7_Policy_Definitions.csv');
benchmarkOut=fullfile(outDir,'Hybrid_v1_7_Policy_Benchmark_Summary.csv');
criticalOut=fullfile(outDir,'Hybrid_v1_7_Dynamic_Critical_Hours.csv');
sensitivityOut=fullfile(outDir,'Hybrid_v1_7_Switching_Policy_Sensitivity.csv');
configOut=fullfile(outDir,'Hybrid_v1_7_Config.mat');
writetable(D,definitionsOut);
writetable(B,benchmarkOut);
writetable(C,criticalOut);
writetable(G,sensitivityOut);
runProvenance=provenance;
runProvenance.generatedUTC=datetime('now','TimeZone','UTC');
runProvenance.outputDirectory=char(outDir);
save(configOut,'cfg','v161Cfg','physicalCfg','runProvenance');

allRows=B.Site=="ALL";
displayVars={'Policy','Distance_km','FSO_Hours','RF_Hours','Outage_Hours', ...
    'ObservedAvailability_pct','AnyActionChangeEvents','LinkSwitchEvents', ...
    'SwitchesPer1000ContiguousTransitions','MeanSelectedNominalRate_Mbps', ...
    'ProtectedFSOLowMargin_Hours','AvoidedFSOOutage_Hours'};
fprintf('\nHYBRID FSO/RF POLICY BENCHMARK %s RUN COMPLETE\n',cfg.version);
fprintf('Frozen input rows               : %d\n',height(T));
fprintf('Benchmark summary rows          : %d\n',height(B));
fprintf('Dynamic critical-hour rows      : %d\n',height(C));
fprintf('Sensitivity summary rows        : %d\n',height(G));
fprintf('Output directory                : %s\n\n',outDir);
disp(B(allRows,displayVars));
printInferenceWarnings(A,cfg);
fprintf('PASS: policy baselines, dynamic comparison, and switching sensitivity completed.\n');
fprintf('LOCKED: no scalar best-policy, full-study availability, causal, or final BLER claim.\n');
fprintf('NEXT: audit the five v1.7 output files before freezing.\n\n');

files=struct('Definitions',definitionsOut,'Benchmark',benchmarkOut, ...
    'CriticalHours',criticalOut,'Sensitivity',sensitivityOut, ...
    'Config',configOut);
R=struct('Config',cfg,'SourceConfig',v161Cfg, ...
    'PhysicalConfig',physicalCfg,'Provenance',provenance, ...
    'SourceAudit',A,'PolicyDefinitions',D,'BenchmarkSummary',B, ...
    'CriticalHours',C,'Sensitivity',G,'OutputFiles',files, ...
    'Status',warningStatus(A,cfg));
end

% -------------------------------------------------------------------------
function [T,v161Cfg,physicalCfg,P]=loadAndValidate( ...
    cfg,stateFile,sourceConfigFile)
if ~isfile(stateFile), error('Frozen v1.6.1 state not found: %s',stateFile); end
if ~isfile(sourceConfigFile), error('Frozen v1.6.1 config not found: %s',sourceConfigFile); end

stateHash=sha256File(stateFile);
configHash=sha256File(sourceConfigFile);
assertHash(stateHash,cfg.expectedStateSHA256,'v1.6.1 state');
assertHash(configHash,cfg.expectedConfigSHA256,'v1.6.1 config');

L=load(sourceConfigFile);
if ~isfield(L,'cfg') || ~isfield(L,'sourceCfg')
    error('v1.6.1 config MAT must contain cfg and sourceCfg.');
end
v161Cfg=L.cfg;
physicalCfg=L.sourceCfg;
if string(v161Cfg.version)~=string(cfg.sourceVersion)
    error('Expected source %s but found %s.',cfg.sourceVersion,string(v161Cfg.version));
end
assertPrimaryPolicy(v161Cfg,physicalCfg,cfg.primary);
M=v161Cfg.mcs.table;
if height(M)~=28 || M.MCS_Index(1)~=0 || M.MCS_Index(end)~=27 || ...
        M.ModulationOrder_Qm(end)~=8 || string(M.Modulation(end))~="256QAM"
    error('Frozen v1.6.1 MCS table identity failed.');
end

T=readtable(stateFile,'VariableNamingRule','preserve');
vars=string(T.Properties.VariableNames);
missing=cfg.requiredFields(~ismember(cfg.requiredFields,vars));
if ~isempty(missing), error('Missing state fields: %s',strjoin(missing,', ')); end
if height(T)~=cfg.expectedRows
    error('Expected %d state rows but found %d.',cfg.expectedRows,height(T));
end
T=normalizeSourceTime(T);
if any(isnat(T.Nominal_Hour_UTC)), error('State contains invalid timestamps.'); end
if any(~ismember(T.Distance_km,cfg.distances_km))
    error('State contains a distance outside the frozen sweep.');
end
counts=groupcounts(T.Distance_km);
if numel(counts)~=numel(cfg.distances_km) || any(counts~=cfg.expectedRows/numel(cfg.distances_km))
    error('Distance row counts do not match the frozen state.');
end
key=table(string(T.Site),T.SourceRow,T.Distance_km, ...
    'VariableNames',{'Site','SourceRow','Distance_km'});
if height(unique(key,'rows'))~=height(key)
    error('State contains duplicate Site + SourceRow + Distance rows.');
end
T=sortrows(T,{'Distance_km','Site','Nominal_Hour_UTC','SourceRow'});
reset=segmentResetVector(T,cfg.primary.contiguousStep_hours);
if ~isequal(reset,logical(T.Controller_SegmentReset))
    error('Frozen segment-reset reconstruction failed.');
end
Pf=statefulPolicy(T,cfg.primary);
if ~isequal(Pf.Action,string(T.Controller_Action)) || ...
        ~isequal(Pf.Reason,string(T.Controller_Reason)) || ...
        ~isequal(Pf.SwitchEvent,logical(T.Controller_SwitchEvent)) || ...
        ~isequal(Pf.ReentryCounter,T.Controller_FSO_ReentryCounter) || ...
        ~sameNumeric(Pf.SelectedServiceHeadroom_dB, ...
            T.Controller_SelectedHeadroom_dB,1e-9) || ...
        ~sameNumeric(Pf.SelectedNominalRate_Mbps, ...
            T.Controller_SelectedNominalRate_Mbps,1e-9)
    error('Frozen v1.6.1 controller reconstruction failed.');
end

P=struct('stateFile',char(stateFile),'stateSHA256',stateHash, ...
    'configFile',char(sourceConfigFile),'configSHA256',configHash, ...
    'verifiedUTC',datetime('now','TimeZone','UTC'));
end

% -------------------------------------------------------------------------
function assertPrimaryPolicy(v161,physicalCfg,p)
checks=[ ...
    v161.policy.fsoUsableMargin_dB==p.fsoUsableMargin_dB, ...
    v161.policy.fsoExitMargin_dB==p.fsoExitMargin_dB, ...
    v161.policy.fsoReentryMargin_dB==p.fsoReentryMargin_dB, ...
    v161.policy.rfServiceFloorSNR_dB==p.rfServiceFloorSNR_dB, ...
    v161.policy.reentryConsecutiveHours==p.reentryConsecutiveHours, ...
    v161.policy.contiguousStep_hours==p.contiguousStep_hours, ...
    physicalCfg.fso.receiverRate_bps/1e6==p.fsoNominalRate_Mbps];
if ~all(checks), error('v1.6.1 primary policy does not match v1.7 inheritance.'); end
end

% -------------------------------------------------------------------------
function T=normalizeSourceTime(T)
if ~isdatetime(T.Nominal_Hour_UTC)
    s=strtrim(string(T.Nominal_Hour_UTC));
    s=regexprep(s,'\+00:00$','');
    s=regexprep(s,'Z$','');
    T.Nominal_Hour_UTC=datetime(s,'InputFormat','yyyy-MM-dd HH:mm:ss', ...
        'TimeZone','UTC');
else
    T.Nominal_Hour_UTC.TimeZone='UTC';
end
end

% -------------------------------------------------------------------------
function reset=segmentResetVector(Q,stepHours)
n=height(Q); reset=false(n,1);
if n==0, return; end
reset(1)=true;
for i=2:n
    reset(i)=string(Q.Site(i))~=string(Q.Site(i-1)) || ...
        Q.Distance_km(i)~=Q.Distance_km(i-1) || ...
        hours(Q.Nominal_Hour_UTC(i)-Q.Nominal_Hour_UTC(i-1))~=stepHours;
end
end

% -------------------------------------------------------------------------
function P=runPolicy(Q,policyName,p)
policyName=string(policyName);
n=height(Q); fu=Q.FSO_LinkMargin_dB>=p.fsoUsableMargin_dB;
ru=Q.RF_SNR_dB>=p.rfServiceFloorSNR_dB & Q.RF_MCS_Index>=0;
action=repmat("SERVICE_OUTAGE",n,1); reason=strings(n,1);

switch policyName
    case "FSO_ONLY"
        action(fu)="FSO_PRIMARY";
        reason(fu)="fso_only_usable";
        reason(~fu)="fso_only_outage";
        P=decoratePolicy(Q,action,reason,p);
    case "RF_ONLY_ADAPTIVE_MCS"
        action(ru)="RF_BACKUP";
        reason(ru)="rf_only_usable";
        reason(~ru)="rf_only_outage";
        P=decoratePolicy(Q,action,reason,p);
    case "MAX_RATE_NO_HYSTERESIS"
        rfRate=Q.RF_NominalRate_Mbps;
        chooseF=fu & (~ru | p.fsoNominalRate_Mbps>=rfRate);
        chooseR=ru & ~chooseF;
        action(chooseF)="FSO_PRIMARY";
        action(chooseR)="RF_BACKUP";
        reason(chooseF)="instant_max_rate_fso";
        reason(chooseR)="instant_max_rate_rf";
        reason(~chooseF & ~chooseR)="instant_max_rate_outage";
        P=decoratePolicy(Q,action,reason,p);
    case "MARGIN_AWARE_NO_HYSTERESIS"
        robust=Q.FSO_LinkMargin_dB>=p.fsoExitMargin_dB;
        chooseF=robust | (fu & ~ru);
        chooseR=~robust & ru;
        action(chooseF)="FSO_PRIMARY";
        action(chooseR)="RF_BACKUP";
        reason(robust)="instant_fso_robust";
        reason(~robust & chooseR)="instant_rf_protection";
        reason(~robust & ~chooseR & chooseF)="instant_fso_only";
        reason(~chooseF & ~chooseR)="instant_both_unusable";
        P=decoratePolicy(Q,action,reason,p);
    case "FROZEN_HYSTERESIS_V161"
        P=statefulPolicy(Q,p);
    otherwise
        error('Unknown policy: %s',policyName);
end
P.Policy=repmat(policyName,n,1);
P=movevars(P,'Policy','Before','Action');
end

% -------------------------------------------------------------------------
function P=statefulPolicy(Q,p)
n=height(Q); reset=segmentResetVector(Q,p.contiguousStep_hours);
action=strings(n,1); reason=strings(n,1); counter=zeros(n,1);
previous=""; count=0;
for i=1:n
    mf=Q.FSO_LinkMargin_dB(i); sr=Q.RF_SNR_dB(i);
    fu=mf>=p.fsoUsableMargin_dB;
    fr=mf>=p.fsoExitMargin_dB;
    fe=mf>=p.fsoReentryMargin_dB;
    ru=sr>=p.rfServiceFloorSNR_dB && Q.RF_MCS_Index(i)>=0;
    if reset(i)
        count=0;
        [current,why]=initialAction(fr,fu,ru);
    else
        switch previous
            case "FSO_PRIMARY"
                count=0;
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
                    count=0;
                    if fu
                        current="FSO_PRIMARY"; why="rf_unusable_fso_usable";
                    else
                        current="SERVICE_OUTAGE"; why="both_unusable";
                    end
                elseif fe
                    count=count+1;
                    if count>=p.reentryConsecutiveHours
                        current="FSO_PRIMARY"; why="fso_reentry_confirmed"; count=0;
                    else
                        current="RF_BACKUP"; why="fso_reentry_pending";
                    end
                else
                    count=0; current="RF_BACKUP"; why="stay_rf";
                end
            case "SERVICE_OUTAGE"
                count=0;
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
                error('Unexpected previous action: %s',previous);
        end
    end
    action(i)=current; reason(i)=why; counter(i)=count; previous=current;
end
P=decoratePolicy(Q,action,reason,p);
P.ReentryCounter=counter;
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
function P=decoratePolicy(Q,action,reason,p)
n=height(Q); reset=segmentResetVector(Q,p.contiguousStep_hours);
changed=false(n,1); direction=repmat("NONE",n,1);
for i=2:n
    if ~reset(i) && action(i)~=action(i-1)
        changed(i)=true;
        direction(i)=action(i-1)+"->"+action(i);
    end
end
link=repmat("NONE",n,1); headroom=nan(n,1); rate=zeros(n,1);
f=action=="FSO_PRIMARY"; r=action=="RF_BACKUP";
link(f)="FSO"; link(r)="RF";
headroom(f)=Q.FSO_LinkMargin_dB(f);
headroom(r)=Q.RF_SNR_dB(r)-p.rfServiceFloorSNR_dB;
rate(f)=p.fsoNominalRate_Mbps;
rate(r)=Q.RF_NominalRate_Mbps(r);
P=table;
P.Action=action;
P.SelectedLink=link;
P.Reason=reason;
P.SegmentReset=reset;
P.SwitchEvent=changed;
P.SwitchDirection=direction;
P.ServiceAvailable=action~="SERVICE_OUTAGE";
P.SelectedServiceHeadroom_dB=headroom;
P.SelectedNominalRate_Mbps=rate;
end

% -------------------------------------------------------------------------
function S=summarizePolicy(Q,P,policyName,physicalCfg,p,cfg)
sites=unique(string(Q.Site),'stable'); groups=[sites;"ALL"];
m=numel(groups); d=Q.Distance_km(1);
S=table;
S.Policy=repmat(string(policyName),m,1);
S.Site=groups; S.Distance_km=repmat(d,m,1);
S.Rows=zeros(m,1); S.StudyExpectedHours=zeros(m,1);
S.Coverage_pct=zeros(m,1); S.MissingExpectedHours=zeros(m,1);
S.Segments=zeros(m,1); S.ContiguousTransition_pct=zeros(m,1);
S.DynamicInferenceEligible=false(m,1);
S.FSO_Hours=zeros(m,1); S.RF_Hours=zeros(m,1); S.Outage_Hours=zeros(m,1);
S.ObservedAvailability_pct=zeros(m,1);
S.AnyActionChangeEvents=zeros(m,1); S.LinkSwitchEvents=zeros(m,1);
S.OutageEntryEvents=zeros(m,1); S.RecoveryEvents=zeros(m,1);
S.SwitchesPer1000ContiguousTransitions=zeros(m,1);
S.ProtectedFSOLowMargin_Hours=zeros(m,1);
S.AvoidedFSOOutage_Hours=zeros(m,1);
S.MeanSelectedNominalRate_Mbps=zeros(m,1);
S.MeanAvailableNominalRate_Mbps=zeros(m,1);
S.MedianSelectedNominalRate_Mbps=zeros(m,1);
S.P05SelectedNominalRate_Mbps=zeros(m,1);
S.MinSelectedNominalRate_Mbps=zeros(m,1);
S.MedianSelectedServiceHeadroom_dB=zeros(m,1);
S.P05SelectedServiceHeadroom_dB=zeros(m,1);
S.MinSelectedServiceHeadroom_dB=zeros(m,1);
S.MedianSelectedRF_MCS=zeros(m,1);
S.P05SelectedRF_MCS=zeros(m,1); S.MinSelectedRF_MCS=zeros(m,1);
S.MedianSelectedRFMCSHeadroom_dB=zeros(m,1);
S.P05SelectedRFMCSHeadroom_dB=zeros(m,1);

for i=1:m
    if groups(i)=="ALL", idx=true(height(Q),1); else, idx=string(Q.Site)==groups(i); end
    n=nnz(idx); siteCount=numel(unique(string(Q.Site(idx))));
    expected=physicalCfg.studyExpectedHours*siteCount;
    resets=nnz(P.SegmentReset(idx)); possible=max(n-siteCount,0);
    contiguous=n-resets; a=P.Action(idx); dir=P.SwitchDirection(idx);
    available=a~="SERVICE_OUTAGE"; rates=P.SelectedNominalRate_Mbps(idx);
    availableRate=rates(available);
    head=P.SelectedServiceHeadroom_dB(idx); head=head(~isnan(head));
    rfSelected=a=="RF_BACKUP";
    sourceMCS=Q.RF_MCS_Index(idx); rfMCS=sourceMCS(rfSelected);
    sourceMCSHead=Q.RF_MCSHeadroom_dB(idx); rfMCSHead=sourceMCSHead(rfSelected);
    linkSwitch=dir=="FSO_PRIMARY->RF_BACKUP" | dir=="RF_BACKUP->FSO_PRIMARY";
    outageEntry=endsWith(dir,"->SERVICE_OUTAGE");
    recovery=startsWith(dir,"SERVICE_OUTAGE->");
    margin=Q.FSO_LinkMargin_dB(idx);

    S.Rows(i)=n; S.StudyExpectedHours(i)=expected;
    S.Coverage_pct(i)=pct(n,expected); S.MissingExpectedHours(i)=max(expected-n,0);
    S.Segments(i)=resets; S.ContiguousTransition_pct(i)=pct(contiguous,possible);
    S.DynamicInferenceEligible(i)=S.Coverage_pct(i)>=cfg.dynamicInferenceMinCoverage_pct && ...
        S.ContiguousTransition_pct(i)>=cfg.dynamicInferenceMinContiguous_pct;
    S.FSO_Hours(i)=nnz(a=="FSO_PRIMARY");
    S.RF_Hours(i)=nnz(a=="RF_BACKUP");
    S.Outage_Hours(i)=nnz(a=="SERVICE_OUTAGE");
    S.ObservedAvailability_pct(i)=pct(n-S.Outage_Hours(i),n);
    S.AnyActionChangeEvents(i)=nnz(P.SwitchEvent(idx));
    S.LinkSwitchEvents(i)=nnz(linkSwitch);
    S.OutageEntryEvents(i)=nnz(outageEntry);
    S.RecoveryEvents(i)=nnz(recovery);
    S.SwitchesPer1000ContiguousTransitions(i)=1000*S.LinkSwitchEvents(i)/max(contiguous,1);
    S.ProtectedFSOLowMargin_Hours(i)=nnz(rfSelected & margin>=p.fsoUsableMargin_dB & ...
        margin<p.fsoExitMargin_dB);
    S.AvoidedFSOOutage_Hours(i)=nnz(rfSelected & margin<p.fsoUsableMargin_dB);
    S.MeanSelectedNominalRate_Mbps(i)=mean(rates);
    S.MeanAvailableNominalRate_Mbps(i)=safeMean(availableRate);
    S.MedianSelectedNominalRate_Mbps(i)=pctl(rates,50);
    S.P05SelectedNominalRate_Mbps(i)=pctl(rates,5);
    S.MinSelectedNominalRate_Mbps(i)=pctl(rates,0);
    S.MedianSelectedServiceHeadroom_dB(i)=pctl(head,50);
    S.P05SelectedServiceHeadroom_dB(i)=pctl(head,5);
    S.MinSelectedServiceHeadroom_dB(i)=pctl(head,0);
    S.MedianSelectedRF_MCS(i)=pctl(rfMCS,50);
    S.P05SelectedRF_MCS(i)=pctl(rfMCS,5);
    S.MinSelectedRF_MCS(i)=pctl(rfMCS,0);
    S.MedianSelectedRFMCSHeadroom_dB(i)=pctl(rfMCSHead,50);
    S.P05SelectedRFMCSHeadroom_dB(i)=pctl(rfMCSHead,5);
end
end

% -------------------------------------------------------------------------
function C=criticalHours(Q,P,names)
maxRate=P{3}; memoryless=P{4}; frozen=P{5};
disagree=maxRate.Action~=memoryless.Action | ...
    maxRate.Action~=frozen.Action | memoryless.Action~=frozen.Action;
dynamicOutage=maxRate.Action=="SERVICE_OUTAGE" | ...
    memoryless.Action=="SERVICE_OUTAGE" | frozen.Action=="SERVICE_OUTAGE";
keep=disagree | dynamicOutage | maxRate.SwitchEvent | ...
    memoryless.SwitchEvent | frozen.SwitchEvent;

vars={'Nominal_Hour_UTC','Site','SourceRow','Distance_km','Visibility_km', ...
    'Potential_UpperLimit_Cluster','ERA5_RainRate_mm_h_1hMean', ...
    'FSO_LinkMargin_dB','RF_SNR_dB','RF_MCS_Index','RF_MCS_Label', ...
    'RF_MCSHeadroom_dB','RF_NominalRate_Mbps'};
C=Q(:,vars);
C.FSO_ONLY_Action=P{1}.Action;
C.RF_ONLY_Action=P{2}.Action;
C.MaxRate_Action=maxRate.Action;
C.MarginAware_Action=memoryless.Action;
C.FrozenHysteresis_Action=frozen.Action;
C.MaxRate_SwitchEvent=maxRate.SwitchEvent;
C.MarginAware_SwitchEvent=memoryless.SwitchEvent;
C.FrozenHysteresis_SwitchEvent=frozen.SwitchEvent;
C.FrozenHysteresis_Reason=frozen.Reason;
C.DynamicPolicyDisagreement=disagree;
C.AnyDynamicOutage=dynamicOutage;
C=C(keep,:);
if height(C)==0
    C.PolicySet=repmat(strjoin(names(3:5),'|'),0,1);
else
    C.PolicySet=repmat(strjoin(names(3:5),'|'),height(C),1);
end
C=movevars(C,'PolicySet','After','Distance_km');
end

% -------------------------------------------------------------------------
function G=policySensitivity(T,physicalCfg,cfg)
exitValues=cfg.sensitivity.exitMargin_dB;
deltaValues=cfg.sensitivity.reentryDelta_dB;
confirmValues=cfg.sensitivity.reentryConsecutiveHours;
parts=cell(numel(exitValues)*numel(deltaValues)*numel(confirmValues)* ...
    numel(cfg.distances_km),1);
row=0; configIndex=0;
for e=1:numel(exitValues)
    for h=1:numel(deltaValues)
        for c=1:numel(confirmValues)
            configIndex=configIndex+1;
            p=cfg.primary;
            p.fsoExitMargin_dB=exitValues(e);
            p.fsoReentryMargin_dB=exitValues(e)+deltaValues(h);
            p.reentryConsecutiveHours=confirmValues(c);
            configID="E"+string(p.fsoExitMargin_dB)+"_R"+ ...
                string(p.fsoReentryMargin_dB)+"_N"+string(p.reentryConsecutiveHours);
            isPrimary=p.fsoExitMargin_dB==cfg.primary.fsoExitMargin_dB && ...
                p.fsoReentryMargin_dB==cfg.primary.fsoReentryMargin_dB && ...
                p.reentryConsecutiveHours==cfg.primary.reentryConsecutiveHours;
            for j=1:numel(cfg.distances_km)
                row=row+1; Q=T(T.Distance_km==cfg.distances_km(j),:);
                P=statefulPolicy(Q,p);
                S=summarizePolicy(Q,P,"SENSITIVITY",physicalCfg,p,cfg);
                S=addvars(S,repmat(configIndex,height(S),1), ...
                    repmat(configID,height(S),1),repmat(p.fsoExitMargin_dB,height(S),1), ...
                    repmat(p.fsoReentryMargin_dB,height(S),1), ...
                    repmat(p.reentryConsecutiveHours,height(S),1), ...
                    repmat(isPrimary,height(S),1), ...
                    'Before','Policy','NewVariableNames', ...
                    {'ConfigIndex','ConfigID','FSO_ExitMargin_dB', ...
                    'FSO_ReentryMargin_dB','ReentryConsecutiveHours','IsFrozenPrimary'});
                parts{row}=S;
            end
        end
    end
end
G=vertcat(parts{1:row});
end

% -------------------------------------------------------------------------
function assertPrimarySensitivity(B,G)
b=B(B.Policy=="FROZEN_HYSTERESIS_V161",:);
g=G(G.IsFrozenPrimary,:);
b=sortrows(b,{'Distance_km','Site'}); g=sortrows(g,{'Distance_km','Site'});
if height(b)~=height(g), error('Primary sensitivity row count failed.'); end
if ~isequal(b.Site,g.Site) || ~isequal(b.Distance_km,g.Distance_km)
    error('Primary sensitivity group identity failed.');
end
numericVars={'FSO_Hours','RF_Hours','Outage_Hours','ObservedAvailability_pct', ...
    'AnyActionChangeEvents','LinkSwitchEvents','ProtectedFSOLowMargin_Hours', ...
    'AvoidedFSOOutage_Hours','MeanSelectedNominalRate_Mbps'};
for k=1:numel(numericVars)
    x=b.(numericVars{k}); y=g.(numericVars{k});
    if any(abs(x-y)>1e-9)
        error('Primary sensitivity mismatch: %s',numericVars{k});
    end
end
end

% -------------------------------------------------------------------------
function assertOutputInvariants(B,C,G,cfg)
stationCount=numel(unique(B.Site(B.Site~="ALL")));
groupCount=stationCount+1;
expectedBenchmark=numel(cfg.distances_km)*numel(cfg.policyNames)*groupCount;
expectedSensitivity=numel(cfg.distances_km)*groupCount* ...
    numel(cfg.sensitivity.exitMargin_dB)* ...
    numel(cfg.sensitivity.reentryDelta_dB)* ...
    numel(cfg.sensitivity.reentryConsecutiveHours);
if height(B)~=expectedBenchmark
    error('Expected %d benchmark rows but found %d.',expectedBenchmark,height(B));
end
if height(G)~=expectedSensitivity
    error('Expected %d sensitivity rows but found %d.',expectedSensitivity,height(G));
end
if any(B.FSO_Hours+B.RF_Hours+B.Outage_Hours~=B.Rows) || ...
        any(G.FSO_Hours+G.RF_Hours+G.Outage_Hours~=G.Rows)
    error('Policy-hour conservation failed.');
end
if any(B.ObservedAvailability_pct<0 | B.ObservedAvailability_pct>100) || ...
        any(G.ObservedAvailability_pct<0 | G.ObservedAvailability_pct>100)
    error('Observed availability is outside [0,100] percent.');
end
benchmarkKey=B(:,{'Policy','Site','Distance_km'});
if height(unique(benchmarkKey,'rows'))~=height(benchmarkKey)
    error('Benchmark summary contains duplicate policy-site-distance rows.');
end
sensitivityKey=G(:,{'ConfigID','Site','Distance_km'});
if height(unique(sensitivityKey,'rows'))~=height(sensitivityKey)
    error('Sensitivity summary contains duplicate configuration-site-distance rows.');
end
if nnz(G.IsFrozenPrimary)~=numel(cfg.distances_km)*groupCount
    error('Frozen primary sensitivity point is not unique and complete.');
end
if ~isempty(C)
    criticalKey=C(:,{'Site','SourceRow','Distance_km'});
    if height(unique(criticalKey,'rows'))~=height(criticalKey)
        error('Dynamic critical-hour output contains duplicate physical states.');
    end
end
end

% -------------------------------------------------------------------------
function D=policyDefinitions()
Policy=["FSO_ONLY";"RF_ONLY_ADAPTIVE_MCS";"MAX_RATE_NO_HYSTERESIS"; ...
    "MARGIN_AWARE_NO_HYSTERESIS";"FROZEN_HYSTERESIS_V161"];
Stateful=[false;false;false;false;true];
UsesFSO=[true;false;true;true;true];
UsesRF=[false;true;true;true;true];
Description=[ ...
    "Use FSO whenever margin is nonnegative; otherwise outage."; ...
    "Use RF whenever the inherited 10-dB service floor and an adaptive MCS are available."; ...
    "At each observed hour choose the usable link with larger nominal-rate proxy; ties favor FSO."; ...
    "At each observed hour prefer robust FSO, otherwise usable RF, otherwise usable FSO."; ...
    "Frozen v1.6.1 stateful controller with 10/12-dB FSO hysteresis and two-hour re-entry."];
D=table(Policy,Stateful,UsesFSO,UsesRF,Description);
end

% -------------------------------------------------------------------------
function A=sourceAuditTable(T,physicalCfg,cfg)
Q=T(T.Distance_km==1,:);
sites=unique(string(Q.Site),'stable'); m=numel(sites);
A=table;
A.Site=sites; A.Rows=zeros(m,1);
A.StudyExpectedHours=repmat(physicalCfg.studyExpectedHours,m,1);
A.Coverage_pct=zeros(m,1); A.MissingExpectedHours=zeros(m,1);
A.StartUTC=NaT(m,1,'TimeZone','UTC'); A.EndUTC=NaT(m,1,'TimeZone','UTC');
A.Segments=zeros(m,1); A.ContiguousTransition_pct=zeros(m,1);
A.DynamicInferenceEligible=false(m,1); A.UpperLimitCluster_pct=zeros(m,1);
for i=1:m
    idx=string(Q.Site)==sites(i); Qi=Q(idx,:); n=height(Qi);
    resets=nnz(Qi.Controller_SegmentReset); possible=max(n-1,0);
    A.Rows(i)=n; A.Coverage_pct(i)=pct(n,A.StudyExpectedHours(i));
    A.MissingExpectedHours(i)=max(A.StudyExpectedHours(i)-n,0);
    A.StartUTC(i)=min(Qi.Nominal_Hour_UTC); A.EndUTC(i)=max(Qi.Nominal_Hour_UTC);
    A.Segments(i)=resets; A.ContiguousTransition_pct(i)=pct(n-resets,possible);
    A.DynamicInferenceEligible(i)=A.Coverage_pct(i)>=cfg.dynamicInferenceMinCoverage_pct && ...
        A.ContiguousTransition_pct(i)>=cfg.dynamicInferenceMinContiguous_pct;
    A.UpperLimitCluster_pct(i)=pct(nnz(logical(Qi.Potential_UpperLimit_Cluster)),n);
end
end

% -------------------------------------------------------------------------
function printInferenceWarnings(A,cfg)
bad=~A.DynamicInferenceEligible;
if any(bad)
    fprintf('WARNING: the listed sites fail the %.1f%% coverage/contiguity rule for dynamic inference.\n', ...
        min(cfg.dynamicInferenceMinCoverage_pct,cfg.dynamicInferenceMinContiguous_pct));
    fprintf('Their state snapshots remain usable, but switch-rate ranking is not representative.\n');
    disp(A(bad,{'Site','Coverage_pct','ContiguousTransition_pct'}));
end
if any(A.UpperLimitCluster_pct>50)
    fprintf('WARNING: visibility upper-limit clustering prohibits median-only site ranking.\n');
end
end

% -------------------------------------------------------------------------
function status=warningStatus(A,cfg)
if any(~A.DynamicInferenceEligible) || any(A.UpperLimitCluster_pct>50)
    status='PASS_WITH_COVERAGE_AND_VISIBILITY_WARNINGS';
else
    status='PASS';
end
end

function y=safeMean(x)
if isempty(x), y=NaN; else, y=mean(x); end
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

function tf=sameNumeric(a,b,tolerance)
a=double(a); b=double(b);
tf=isequal(size(a),size(b)) && ...
    all((isnan(a) & isnan(b)) | ...
    (~isnan(a) & ~isnan(b) & abs(a-b)<=tolerance));
end

function assertHash(actual,expected,label)
if ~strcmpi(actual,expected)
    error('%s SHA-256 mismatch. Expected %s but found %s.',label,expected,actual);
end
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
