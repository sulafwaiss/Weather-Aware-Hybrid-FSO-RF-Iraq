function R = HYBRID_FSO_RF_ROBUSTNESS_ANALYSIS_v1_8( ...
    mode, stateFile, v161ConfigFile, commonFile, outDir)
% HYBRID_FSO_RF_ROBUSTNESS_ANALYSIS_v1_8
% Deterministic FSO added-loss and year-wise robustness extension for the
% prespecified Iraq Hybrid FSO/RF analysis chain.
% MATLAB R2024a; base MATLAB only.
%
% MODES:
%   selftest | audit | run
%
% REQUIRED PRESPECIFIED INPUTS:
%   Hybrid_v1_6_1_MultiDistance_State.csv
%   Hybrid_v1_6_1_Controller_Config.mat
%   Iraqi_Hourly_FSO_RF_CommonObserved_2021_2024.csv
%
% PRIMARY ROBUSTNESS TESTS:
%   1) Deterministic additional FSO loss L_add = 0, 3, 6, and 10 dB.
%   2) Independent 2021, 2022, 2023, and 2024 controller runs for the
%      dynamically eligible Baghdad and Basrah records.
%
% SCIENTIFIC BOUNDARY:
%   L_add is a deterministic system-loss reserve. It is NOT a stochastic
%   pointing-error, building-sway, scintillation, ambient-light, or hardware
%   impairment model. The analysis preserves the RF physical state and MCS
%   mapping prespecified in v1.6.1. Availability is conditional on synchronized
%   observed rows and must not be interpreted as complete-study availability.

if nargin<1 || isempty(mode), mode='selftest'; end
if nargin<2, stateFile=''; end
if nargin<3, v161ConfigFile=''; end
if nargin<4, commonFile=''; end
if nargin<5 || isempty(outDir), outDir='robustness_analysis_v1_8_results'; end

cfg=candidateConfig();
mode=lower(string(mode));
switch mode
    case "selftest"
        R=selftest(cfg);
    case "audit"
        requireInputs(stateFile,v161ConfigFile,commonFile,mode);
        R=auditInputs(cfg,stateFile,v161ConfigFile,commonFile);
    case "run"
        requireInputs(stateFile,v161ConfigFile,commonFile,mode);
        R=runAnalysis(cfg,stateFile,v161ConfigFile,commonFile,outDir);
    otherwise
        error('Use selftest, audit, or run.');
end
end

% -------------------------------------------------------------------------
function cfg=candidateConfig()
cfg.version='v1.8';
cfg.sourceControllerVersion='v1.6.1';
cfg.expectedStateRows=394190;
cfg.expectedCommonRows=78838;
cfg.expectedStateSHA256= ...
    '2a2bc46941479c6793569a35f146f8fcf1069a298259c3ba968d7ed40f13bffa';
cfg.expectedV161ConfigSHA256= ...
    '6315c7fe5e1ba3e203a49362a43ca829bb5acd500c5177bdfe1977e4bd451aa9';
cfg.expectedCommonSHA256= ...
    '9574ef9506e07d9c379c7575a18fc12c745096d8d050dda0575485c498598600';

cfg.distanceSweep_km=[0.5 1 2 3 5];
cfg.addedFSOSystemLoss_dB=[0 3 6 10];
cfg.annualYears=(2021:2024)';
cfg.dynamicSites=["Baghdad";"Basrah"];
cfg.studyExpectedHours=35064;

% Prespecified v1.6.1 policy. The loaded configuration must match exactly.
cfg.policy.fsoUsableMargin_dB=0;
cfg.policy.fsoExitMargin_dB=10;
cfg.policy.fsoReentryMargin_dB=12;
cfg.policy.rfServiceFloorSNR_dB=10;
cfg.policy.reentryConsecutiveHours=2;
cfg.policy.contiguousStep_hours=1;

cfg.allowedQualityCodes=["1";"4"];
cfg.maxNOAAObservationOffset_min=30;
cfg.acceptedReportTypes=["FM12";"FM15";"FM16"];
cfg.data.noaaDataset='NOAA Global Historical Climatology Network-hourly (GHCNh) v1';
cfg.data.noaaDOI='10.25921/jp3d-3v19';
cfg.data.noaaDocumentationURL=[ ...
    'https://www.ncei.noaa.gov/oa/global-historical-climatology-network/' ...
    'hourly/doc/ghcnh_DOCUMENTATION.pdf'];
cfg.data.era5Dataset='ERA5 hourly data on single levels';
cfg.data.era5DOI='10.24381/cds.adbb2d47';
cfg.data.visibilityAlignment= ...
    'nearest nominal UTC hour; maximum absolute offset 30 min; no interpolation or forward filling';
cfg.data.rainCollocation= ...
    'bilinear interpolation of ERA5 total precipitation at reference NOAA/GHCNh station coordinates';
cfg.data.rainConversion='one-hour accumulated tp [m] multiplied by 1000 to mm/h';
cfg.data.qualityInterpretation= ...
    '1=passed all quality-control checks; 4=passed gross limits and originates from an NCEI source';

cfg.expectedStations=expectedStationMetadata();
cfg.requiredStateFields=["Nominal_Hour_UTC","Site","SourceRow", ...
    "Distance_km","Visibility_km","Potential_UpperLimit_Cluster", ...
    "FSO_Pr_dBm","FSO_LinkMargin_dB","RF_SNR_dB", ...
    "RF_ServiceUsable","RF_MCS_Index","RF_NominalRate_Mbps", ...
    "Controller_SegmentReset","Controller_Action", ...
    "Controller_SwitchEvent","Controller_SelectedNominalRate_Mbps"];
cfg.requiredCommonFields=["Nominal_Hour_UTC","Site", ...
    "NOAA_GHCNh_Station_ID","NOAA_GHCNh_Station_Name", ...
    "Latitude_N","Longitude_E","Visibility_km","Visibility_Valid", ...
    "Potential_UpperLimit_Cluster","Visibility_Quality_Code", ...
    "Visibility_Report_Type","NOAA_Observation_Time_UTC", ...
    "NOAA_Observation_Offset_min","ERA5_RainRate_mm_h_1hMean", ...
    "ERA5_Rain_Valid","Common_FSO_RF_Observed", ...
    "Visibility_Source","Rain_Source"];

cfg.locks.v161StateReadOnly=true;
cfg.locks.v161MCSReadOnly=true;
cfg.locks.v161PolicyReadOnly=true;
cfg.locks.exactInputHashesEnforced=true;
cfg.locks.stochasticFSOImpairmentClaimDisabled=true;
cfg.locks.fullStudyAvailabilityClaimDisabled=true;
cfg.locks.finalBLERDisabled=true;
cfg.locks.protocolThroughputDisabled=true;
end

% -------------------------------------------------------------------------
function S=expectedStationMetadata()
S=table;
S.Site=["Baghdad";"Basrah";"Mosul";"Rutbah"];
S.NOAA_GHCNh_Station_ID=["IZI0000ORBI";"IZI0000ORMM"; ...
    "IZI0000ORBM";"IZM00040642"];
S.NOAA_GHCNh_Station_Name=["BAGHDAD INTL AIRPORT";"BASRAH INTL"; ...
    "MOSUL";"RUTBAH"];
% These are the prespecified coordinates used for ERA5 extraction in the common
% dataset. They are intentionally not replaced by a later station-list revision.
S.Latitude_N=[33.2625;30.5491;36.3058;33.0333];
S.Longitude_E=[44.2346;47.6621;43.1474;40.2833];
S.ExpectedCommonRows=[33840;29250;9891;5857];
S.DynamicInferenceEligible=[true;true;false;false];
end

% -------------------------------------------------------------------------
function requireInputs(stateFile,v161ConfigFile,commonFile,mode)
if strlength(string(stateFile))==0, error('%s requires stateFile.',mode); end
if strlength(string(v161ConfigFile))==0
    error('%s requires v161ConfigFile.',mode);
end
if strlength(string(commonFile))==0, error('%s requires commonFile.',mode); end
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
Q.FSO_Pr_dBm=[20;9;8;13;13;20;-1;13;13;-1;5;9;5]-10;
Q.FSO_LinkMargin_dB=[20;9;8;13;13;20;-1;13;13;-1;5;9;5];
Q.RF_SNR_dB=[20;20;20;20;20;20;20;20;20;5;5;20;5];
Q.RF_ServiceUsable=Q.RF_SNR_dB>=cfg.policy.rfServiceFloorSNR_dB;
Q.RF_MCS_Index=10*double(Q.RF_ServiceUsable)-double(~Q.RF_ServiceUsable);
Q.RF_NominalRate_Mbps=300*double(Q.RF_ServiceUsable);
Q.Controller_SegmentReset=false(n,1);
Q.Controller_Action=repmat("",n,1);
Q.Controller_SwitchEvent=false(n,1);
Q.Controller_SelectedNominalRate_Mbps=zeros(n,1);

O0=applyAddedLoss(Q,0,cfg.policy,1e9,false);
expected=["FSO_PRIMARY";"RF_BACKUP";"RF_BACKUP";"RF_BACKUP"; ...
    "FSO_PRIMARY";"FSO_PRIMARY";"RF_BACKUP";"RF_BACKUP"; ...
    "FSO_PRIMARY";"SERVICE_OUTAGE";"FSO_PRIMARY";"RF_BACKUP"; ...
    "FSO_PRIMARY"];
assert(isequal(O0.Controller_Action,expected), ...
    'Zero-loss controller regression failed.');
assert(nnz(O0.Controller_SwitchEvent)==7, ...
    'Zero-loss switch-count regression failed.');
assert(nnz(O0.Controller_SegmentReset)==2, ...
    'Time-gap reset regression failed.');

O3=applyAddedLoss(Q,3,cfg.policy,1e9,false);
assertNumericMatch(O3.FSO_LinkMargin_dB,Q.FSO_LinkMargin_dB-3,1e-12, ...
    'Added-loss margin transformation');
assertNumericMatch(O3.FSO_Pr_dBm,Q.FSO_Pr_dBm-3,1e-12, ...
    'Added-loss received-power transformation');
assert(isequal(O3.RF_MCS_Index,Q.RF_MCS_Index), ...
    'FSO added loss changed the prespecified RF MCS state.');

Y=Q(1:2,:);
Y.Nominal_Hour_UTC=[datetime(2023,12,31,23,0,0,'TimeZone','UTC'); ...
    datetime(2024,1,1,0,0,0,'TimeZone','UTC')];
Y.FSO_LinkMargin_dB=[9;9]; Y.FSO_Pr_dBm=[-1;-1];
Y.RF_SNR_dB=[20;20]; Y.RF_ServiceUsable=[true;true];
Y.RF_MCS_Index=[10;10]; Y.RF_NominalRate_Mbps=[300;300];
Y0=applyAddedLoss(Y,0,cfg.policy,1e9,false);
Y1=applyAddedLoss(Y,0,cfg.policy,1e9,true);
assert(~Y0.Controller_SegmentReset(2) && Y1.Controller_SegmentReset(2), ...
    'Independent year-boundary reset regression failed.');
assert(~Y1.Controller_SwitchEvent(2), ...
    'Year-boundary reset was incorrectly counted as a switch.');

assertControllerOutput(O0,cfg.policy);
assertControllerOutput(O3,cfg.policy);
fprintf('\nHYBRID FSO/RF ROBUSTNESS ANALYSIS %s SELFTEST\n',cfg.version);
fprintf('Added FSO system losses       : %s dB\n', ...
    strjoin(string(cfg.addedFSOSystemLoss_dB),', '));
fprintf('Annual robustness years       : %s\n', ...
    strjoin(string(cfg.annualYears'),', '));
fprintf('Dynamic sites                 : %s\n',strjoin(cfg.dynamicSites,', '));
fprintf('PASS: loss transformation, prespecified RF state, controller hysteresis, gap reset, and year reset.\n');
fprintf('LOCKED: L_add is deterministic reserve, not a stochastic FSO impairment model.\n\n');
R=struct('Config',cfg,'ZeroLossState',O0,'ThreeDecibelState',O3,'Status','PASS');
end

% -------------------------------------------------------------------------
function R=auditInputs(cfg,stateFile,v161ConfigFile,commonFile)
[T,C,sourceCfg,v161Cfg,P,M]=loadAndValidate( ...
    cfg,stateFile,v161ConfigFile,commonFile);

fprintf('\nHYBRID FSO/RF ROBUSTNESS ANALYSIS %s INPUT AUDIT\n',cfg.version);
fprintf('v1.6.1 state                  : %s\n',stateFile);
fprintf('v1.6.1 config                 : %s\n',v161ConfigFile);
fprintf('Common-time dataset           : %s\n',commonFile);
fprintf('Distance-state rows           : %d\n',height(T));
fprintf('Unique common station-hours   : %d\n',height(C));
fprintf('State SHA-256                 : %s\n',P.stateSHA256);
fprintf('v1.6.1 config SHA-256         : %s\n',P.v161ConfigSHA256);
fprintf('Common dataset SHA-256        : %s\n',P.commonSHA256);
fprintf('Added FSO losses (dB)         : %s\n', ...
    strjoin(string(cfg.addedFSOSystemLoss_dB),', '));
fprintf('Independent annual years      : %s\n', ...
    strjoin(string(cfg.annualYears'),', '));
fprintf('Exact-hour NOAA observations  : %d / %d (%.3f%%)\n', ...
    nnz(C.NOAA_Observation_Offset_min==0),height(C), ...
    pct(nnz(C.NOAA_Observation_Offset_min==0),height(C)));
fprintf('Maximum absolute NOAA offset  : %.0f min\n', ...
    max(abs(C.NOAA_Observation_Offset_min)));
fprintf('Visibility quality codes      : %s\n', ...
    strjoin(unique(qualityCodeStrings(C.Visibility_Quality_Code),'stable'),', '));
fprintf('ERA5 spatial method           : bilinear at reference NOAA coordinates\n\n');
disp(M);
fprintf('PASS: hashes, row keys, prespecified station coordinates, quality codes, temporal offsets, policy inheritance, and zero-loss controller replay.\n');
fprintf('LOCK: no raw-hour imputation and no full-study availability claim.\n\n');

R=struct('Config',cfg,'SourceConfig',sourceCfg,'V161Config',v161Cfg, ...
    'Provenance',P,'StationMetadata',M,'Status','PASS');
end

% -------------------------------------------------------------------------
function R=runAnalysis(cfg,stateFile,v161ConfigFile,commonFile,outDir)
[T,C,sourceCfg,v161Cfg,P,M]=loadAndValidate( ...
    cfg,stateFile,v161ConfigFile,commonFile);
if ~isfolder(outDir), mkdir(outDir); end

fsoRate_bps=sourceCfg.fso.receiverRate_bps;
nLoss=numel(cfg.addedFSOSystemLoss_dB);
summaryParts=cell(nLoss,1); annualParts=cell(nLoss,1);
eventParts=cell(nLoss,1); annualEventParts=cell(nLoss,1);

referenceAction=string(T.Controller_Action);
referenceSwitch=toLogical(T.Controller_SwitchEvent);
referenceReset=toLogical(T.Controller_SegmentReset);
referenceRate=T.Controller_SelectedNominalRate_Mbps;

for k=1:nLoss
    addedLoss=cfg.addedFSOSystemLoss_dB(k);
    O=applyAddedLoss(T,addedLoss,cfg.policy,fsoRate_bps,false);
    assertControllerOutput(O,cfg.policy);
    if addedLoss==0
        assert(isequal(O.Controller_Action,referenceAction), ...
            'Zero-loss replay does not match the prespecified v1.6.1 actions.');
        assert(isequal(O.Controller_SwitchEvent,referenceSwitch), ...
            'Zero-loss replay does not match prespecified v1.6.1 switch events.');
        assert(isequal(O.Controller_SegmentReset,referenceReset), ...
            'Zero-loss replay does not match prespecified v1.6.1 segment resets.');
        assertNumericMatch(O.Controller_SelectedNominalRate_Mbps, ...
            referenceRate,1e-9,'Zero-loss selected-rate replay');
    end
    summaryParts{k}=summarizePooled(O,sourceCfg,cfg,addedLoss);
    eventParts{k}=selectEvents(O,"POOLED_2021_2024");
    clear O

    OY=applyAddedLoss(T,addedLoss,cfg.policy,fsoRate_bps,true);
    assertControllerOutput(OY,cfg.policy);
    annualParts{k}=summarizeAnnual(OY,cfg,addedLoss);
    annualEventParts{k}=selectAnnualEvents(OY,cfg);
    clear OY
end

S=addBaselineDeltas(vertcat(summaryParts{:}));
A=vertcat(annualParts{:});
E=vertcat(eventParts{:});
EY=vertcat(annualEventParts{:});

metadataOut=fullfile(outDir,'Hybrid_v1_8_Station_Metadata.csv');
summaryOut=fullfile(outDir,'Hybrid_v1_8_FSO_AddedLoss_Sensitivity.csv');
annualOut=fullfile(outDir,'Hybrid_v1_8_Annual_Robustness.csv');
eventsOut=fullfile(outDir,'Hybrid_v1_8_AddedLoss_Controller_Events.csv');
annualEventsOut=fullfile(outDir,'Hybrid_v1_8_Annual_Controller_Events.csv');
configOut=fullfile(outDir,'Hybrid_v1_8_Robustness_Config.mat');
manifestOut=fullfile(outDir,'Hybrid_v1_8_SHA256_Manifest.csv');

writetable(M,metadataOut);
writetable(S,summaryOut);
writetable(A,annualOut);
writetable(E,eventsOut);
writetable(EY,annualEventsOut);
runProvenance=P;
runProvenance.generatedUTC=datetime('now','TimeZone','UTC');
runProvenance.outputDirectory=char(outDir);
save(configOut,'cfg','sourceCfg','v161Cfg','runProvenance');

artifactFiles={metadataOut;summaryOut;annualOut;eventsOut;annualEventsOut;configOut};
codePath=[mfilename('fullpath') '.m'];
if isfile(codePath), artifactFiles=[{codePath};artifactFiles]; end %#ok<AGROW>
H=buildManifest(artifactFiles);
writetable(H,manifestOut);

primary=S(S.Group=="DYNAMIC_ELIGIBLE",:);
fprintf('\nHYBRID FSO/RF ROBUSTNESS ANALYSIS %s RUN COMPLETE\n',cfg.version);
fprintf('Prespecified distance-state rows     : %d\n',height(T));
fprintf('Prespecified common station-hours    : %d\n',height(C));
fprintf('Added-loss settings            : %s dB\n', ...
    strjoin(string(cfg.addedFSOSystemLoss_dB),', '));
fprintf('Annual controller resets       : enabled at each year boundary\n');
fprintf('Annual inference sites         : %s\n',strjoin(cfg.dynamicSites,', '));
fprintf('Output directory               : %s\n\n',outDir);
disp(primary(:,{'AddedFSOSystemLoss_dB','Distance_km','ObservedRows', ...
    'FSO_Only_ObservedAvailability_pct','RF_Only_ObservedAvailability_pct', ...
    'Hybrid_ObservedAvailability_pct','RF_Backup_pct', ...
    'SwitchesPer1000ContiguousTransitions','MeanSelectedNominalRate_Mbps'}));
fprintf('PASS: deterministic loss sweep, zero-loss replay, annual reset, events, summaries, and manifests completed.\n');
fprintf('LOCKED: results remain conditional on observed synchronized rows; L_add is not a stochastic impairment model.\n');
fprintf('NEXT: audit the seven v1.8 outputs before updating the manuscript.\n\n');

files=struct('StationMetadata',metadataOut,'AddedLossSummary',summaryOut, ...
    'AnnualRobustness',annualOut,'AddedLossEvents',eventsOut, ...
    'AnnualEvents',annualEventsOut,'Config',configOut,'Manifest',manifestOut);
R=struct('Config',cfg,'SourceConfig',sourceCfg,'V161Config',v161Cfg, ...
    'Provenance',P,'StationMetadata',M,'AddedLossSummary',S, ...
    'AnnualRobustness',A,'AddedLossEvents',E,'AnnualEvents',EY, ...
    'OutputFiles',files,'Status','PASS');
end

% -------------------------------------------------------------------------
function [T,C,sourceCfg,v161Cfg,P,M]=loadAndValidate( ...
    cfg,stateFile,v161ConfigFile,commonFile)
if ~isfile(stateFile), error('v1.6.1 state not found: %s',stateFile); end
if ~isfile(v161ConfigFile), error('v1.6.1 config not found: %s',v161ConfigFile); end
if ~isfile(commonFile), error('Common-time dataset not found: %s',commonFile); end

stateHash=sha256File(stateFile);
configHash=sha256File(v161ConfigFile);
commonHash=sha256File(commonFile);
assertHash(stateHash,cfg.expectedStateSHA256,'v1.6.1 multi-distance state');
assertHash(configHash,cfg.expectedV161ConfigSHA256,'v1.6.1 controller config');
assertHash(commonHash,cfg.expectedCommonSHA256,'common-time dataset');

L=load(v161ConfigFile);
if ~isfield(L,'cfg') || ~isfield(L,'sourceCfg')
    error('v1.6.1 MAT file must contain cfg and sourceCfg.');
end
v161Cfg=L.cfg; sourceCfg=L.sourceCfg;
if string(v161Cfg.version)~=string(cfg.sourceControllerVersion)
    error('Expected source controller %s but found %s.', ...
        cfg.sourceControllerVersion,string(v161Cfg.version));
end
assertInheritedPolicy(cfg,v161Cfg);
if ~isequal(double(v161Cfg.distanceSweep_km(:))',cfg.distanceSweep_km)
    error('The v1.6.1 distance sweep does not match the v1.8 prespecified set.');
end

T=readSelectedTable(stateFile,cfg.requiredStateFields);
if height(T)~=cfg.expectedStateRows
    error('Expected %d distance-state rows but found %d.', ...
        cfg.expectedStateRows,height(T));
end
T=normalizeTime(T,'Nominal_Hour_UTC');
T.Site=string(T.Site);
T.Controller_Action=string(T.Controller_Action);
T.Potential_UpperLimit_Cluster=toLogical(T.Potential_UpperLimit_Cluster);
T.RF_ServiceUsable=toLogical(T.RF_ServiceUsable);
T.Controller_SegmentReset=toLogical(T.Controller_SegmentReset);
T.Controller_SwitchEvent=toLogical(T.Controller_SwitchEvent);
if any(isnat(T.Nominal_Hour_UTC)) || any(ismissing(T.Site))
    error('The v1.6.1 state contains invalid time or site values.');
end
if any(~ismember(T.Controller_Action, ...
        ["FSO_PRIMARY","RF_BACKUP","SERVICE_OUTAGE"]))
    error('The v1.6.1 state contains an unknown prespecified action.');
end
actualDistances=double(unique(T.Distance_km,'sorted'))';
if ~isequal(actualDistances,cfg.distanceSweep_km)
    error('Unexpected distance values in the v1.6.1 state.');
end
key=table(T.Site,T.Nominal_Hour_UTC,T.Distance_km, ...
    'VariableNames',{'Site','Nominal_Hour_UTC','Distance_km'});
if height(unique(key,'rows'))~=height(key)
    error('Duplicate Site + Nominal_Hour_UTC + Distance_km rows were found.');
end
for d=cfg.distanceSweep_km
    idx=T.Distance_km==d;
    if nnz(idx)~=cfg.expectedCommonRows
        error('Distance %.1f km has %d rows; expected %d.', ...
            d,nnz(idx),cfg.expectedCommonRows);
    end
end
T=sortrows(T,{'Distance_km','Site','Nominal_Hour_UTC','SourceRow'});

C=readSelectedTable(commonFile,cfg.requiredCommonFields);
if height(C)~=cfg.expectedCommonRows
    error('Expected %d common rows but found %d.',cfg.expectedCommonRows,height(C));
end
C=normalizeTime(C,'Nominal_Hour_UTC');
C.Site=string(C.Site);
C.NOAA_GHCNh_Station_ID=string(C.NOAA_GHCNh_Station_ID);
C.NOAA_GHCNh_Station_Name=string(C.NOAA_GHCNh_Station_Name);
C.Visibility_Report_Type=string(C.Visibility_Report_Type);
C.Visibility_Source=string(C.Visibility_Source);
C.Rain_Source=string(C.Rain_Source);
C.Visibility_Valid=toLogical(C.Visibility_Valid);
C.ERA5_Rain_Valid=toLogical(C.ERA5_Rain_Valid);
C.Common_FSO_RF_Observed=toLogical(C.Common_FSO_RF_Observed);
C.Potential_UpperLimit_Cluster=toLogical(C.Potential_UpperLimit_Cluster);

if any(isnat(C.Nominal_Hour_UTC)) || any(ismissing(C.Site))
    error('The common dataset contains invalid time or site values.');
end
if any(~C.Visibility_Valid | ~C.ERA5_Rain_Valid | ~C.Common_FSO_RF_Observed)
    error('The common dataset contains a row outside its validity mask.');
end
if any(~isfinite(C.Visibility_km) | C.Visibility_km<0) || ...
        any(~isfinite(C.ERA5_RainRate_mm_h_1hMean) | ...
        C.ERA5_RainRate_mm_h_1hMean<0)
    error('The common dataset contains an invalid physical weather value.');
end
if any(~isfinite(C.NOAA_Observation_Offset_min)) || ...
        any(abs(C.NOAA_Observation_Offset_min)>cfg.maxNOAAObservationOffset_min)
    error('NOAA observation offset exceeds the prespecified +/-30-minute window.');
end
q=qualityCodeStrings(C.Visibility_Quality_Code);
if any(~ismember(q,cfg.allowedQualityCodes))
    error('Common data contain a visibility quality code outside the prespecified accepted set.');
end
if any(~ismember(C.Visibility_Report_Type,cfg.acceptedReportTypes))
    error('Common data contain an unexpected GHCNh report type.');
end
if any(~contains(lower(C.Rain_Source),'bilinear'))
    error('Rain-source metadata does not confirm bilinear station collocation.');
end
commonKey=table(C.Site,C.Nominal_Hour_UTC, ...
    'VariableNames',{'Site','Nominal_Hour_UTC'});
if height(unique(commonKey,'rows'))~=height(commonKey)
    error('Duplicate synchronized Site + Nominal_Hour_UTC rows were found.');
end
oneKm=T(T.Distance_km==1,{'Site','Nominal_Hour_UTC'});
oneKm=sortrows(oneKm,{'Site','Nominal_Hour_UTC'});
commonKey=sortrows(commonKey,{'Site','Nominal_Hour_UTC'});
if ~isequal(oneKm,commonKey)
    error('The v1.6.1 state keys do not match the common-time dataset keys.');
end

M=stationMetadata(C,cfg);
assertStationMetadata(M,cfg.expectedStations);

% Full zero-loss controller replay proves that v1.8 starts exactly at v1.6.1.
O0=applyAddedLoss(T,0,cfg.policy,sourceCfg.fso.receiverRate_bps,false);
if ~isequal(O0.Controller_Action,string(T.Controller_Action)) || ...
        ~isequal(O0.Controller_SwitchEvent,toLogical(T.Controller_SwitchEvent)) || ...
        ~isequal(O0.Controller_SegmentReset,toLogical(T.Controller_SegmentReset))
    error('Zero-loss controller replay failed against the prespecified v1.6.1 state.');
end
assertNumericMatch(O0.Controller_SelectedNominalRate_Mbps, ...
    T.Controller_SelectedNominalRate_Mbps,1e-9, ...
    'Zero-loss selected nominal-rate replay');
assertControllerOutput(O0,cfg.policy);
clear O0

P=struct('stateFile',char(stateFile),'stateSHA256',stateHash, ...
    'v161ConfigFile',char(v161ConfigFile),'v161ConfigSHA256',configHash, ...
    'commonFile',char(commonFile),'commonSHA256',commonHash, ...
    'verifiedUTC',datetime('now','TimeZone','UTC'));
end

% -------------------------------------------------------------------------
function T=readSelectedTable(file,required)
opts=detectImportOptions(file,'VariableNamingRule','preserve');
names=string(opts.VariableNames);
missing=required(~ismember(required,names));
if ~isempty(missing), error('Missing fields in %s: %s',file,strjoin(missing,', ')); end
opts.SelectedVariableNames=cellstr(required);
T=readtable(file,opts);
end

% -------------------------------------------------------------------------
function T=normalizeTime(T,varName)
v=string(varName);
if ~isdatetime(T.(v))
    s=strtrim(string(T.(v)));
    s=regexprep(s,'\+00:00$',''); s=regexprep(s,'Z$','');
    T.(v)=datetime(s,'InputFormat','yyyy-MM-dd HH:mm:ss','TimeZone','UTC');
else
    x=T.(v); x.TimeZone='UTC'; T.(v)=x;
end
end

% -------------------------------------------------------------------------
function assertInheritedPolicy(cfg,v161)
p=v161.policy;
checks=[p.fsoUsableMargin_dB==cfg.policy.fsoUsableMargin_dB, ...
    p.fsoExitMargin_dB==cfg.policy.fsoExitMargin_dB, ...
    p.fsoReentryMargin_dB==cfg.policy.fsoReentryMargin_dB, ...
    p.rfServiceFloorSNR_dB==cfg.policy.rfServiceFloorSNR_dB, ...
    p.reentryConsecutiveHours==cfg.policy.reentryConsecutiveHours, ...
    p.contiguousStep_hours==cfg.policy.contiguousStep_hours];
if ~all(checks), error('Loaded v1.6.1 policy does not match the prespecified v1.8 inheritance.'); end
end

% -------------------------------------------------------------------------
function M=stationMetadata(C,cfg)
sites=cfg.expectedStations.Site; n=numel(sites);
M=table;
M.Site=sites;
M.NOAA_GHCNh_Station_ID=strings(n,1);
M.NOAA_GHCNh_Station_Name=strings(n,1);
M.Reference_Latitude_N=zeros(n,1); M.Reference_Longitude_E=zeros(n,1);
M.ObservedCommonRows=zeros(n,1);
M.StudyExpectedHours=repmat(cfg.studyExpectedHours,n,1);
M.CommonCoverage_pct=zeros(n,1);
M.ExactNominalHourRows=zeros(n,1); M.ExactNominalHour_pct=zeros(n,1);
M.MinObservationOffset_min=zeros(n,1); M.MaxObservationOffset_min=zeros(n,1);
M.MaxAbsObservationOffset_min=zeros(n,1);
M.VisibilityQualityCodes=strings(n,1); M.VisibilityReportTypes=strings(n,1);
M.UpperLimitCluster_pct=zeros(n,1); M.DynamicInferenceEligible=false(n,1);
M.VisibilitySource=strings(n,1); M.RainSource=strings(n,1);
for i=1:n
    Ci=C(C.Site==sites(i),:); rows=height(Ci);
    ids=unique(Ci.NOAA_GHCNh_Station_ID); names=unique(Ci.NOAA_GHCNh_Station_Name);
    lat=unique(Ci.Latitude_N); lon=unique(Ci.Longitude_E);
    if numel(ids)~=1 || numel(names)~=1 || numel(lat)~=1 || numel(lon)~=1
        error('Station metadata are not unique for %s.',sites(i));
    end
    M.NOAA_GHCNh_Station_ID(i)=ids; M.NOAA_GHCNh_Station_Name(i)=names;
    M.Reference_Latitude_N(i)=lat; M.Reference_Longitude_E(i)=lon;
    M.ObservedCommonRows(i)=rows; M.CommonCoverage_pct(i)=pct(rows,cfg.studyExpectedHours);
    exact=nnz(Ci.NOAA_Observation_Offset_min==0);
    M.ExactNominalHourRows(i)=exact; M.ExactNominalHour_pct(i)=pct(exact,rows);
    M.MinObservationOffset_min(i)=min(Ci.NOAA_Observation_Offset_min);
    M.MaxObservationOffset_min(i)=max(Ci.NOAA_Observation_Offset_min);
    M.MaxAbsObservationOffset_min(i)=max(abs(Ci.NOAA_Observation_Offset_min));
    M.VisibilityQualityCodes(i)=strjoin(unique( ...
        qualityCodeStrings(Ci.Visibility_Quality_Code),'stable'),';');
    M.VisibilityReportTypes(i)=strjoin(unique(Ci.Visibility_Report_Type,'stable'),';');
    M.UpperLimitCluster_pct(i)=pct(nnz(Ci.Potential_UpperLimit_Cluster),rows);
    M.DynamicInferenceEligible(i)=ismember(sites(i),cfg.dynamicSites);
    M.VisibilitySource(i)=strjoin(unique(Ci.Visibility_Source,'stable'),';');
    M.RainSource(i)=strjoin(unique(Ci.Rain_Source,'stable'),';');
end
end

% -------------------------------------------------------------------------
function assertStationMetadata(actual,expected)
for i=1:height(expected)
    idx=actual.Site==expected.Site(i);
    if nnz(idx)~=1, error('Missing or duplicate station metadata for %s.',expected.Site(i)); end
    if actual.NOAA_GHCNh_Station_ID(idx)~=expected.NOAA_GHCNh_Station_ID(i) || ...
            actual.NOAA_GHCNh_Station_Name(idx)~=expected.NOAA_GHCNh_Station_Name(i) || ...
            abs(actual.Reference_Latitude_N(idx)-expected.Latitude_N(i))>1e-9 || ...
            abs(actual.Reference_Longitude_E(idx)-expected.Longitude_E(i))>1e-9 || ...
            actual.ObservedCommonRows(idx)~=expected.ExpectedCommonRows(i) || ...
            actual.DynamicInferenceEligible(idx)~=expected.DynamicInferenceEligible(i)
        error('Reference station metadata mismatch for %s.',expected.Site(i));
    end
end
end

% -------------------------------------------------------------------------
function O=applyAddedLoss(T,addedLoss,policy,fsoRate_bps,resetAtYearBoundary)
if ~isscalar(addedLoss) || ~isfinite(addedLoss) || addedLoss<0
    error('Added FSO system loss must be a finite non-negative scalar.');
end
Q=T;
Q.FSO_BaselinePr_dBm=Q.FSO_Pr_dBm;
Q.FSO_BaselineLinkMargin_dB=Q.FSO_LinkMargin_dB;
Q.AddedFSOSystemLoss_dB=repmat(addedLoss,height(Q),1);
Q.FSO_Pr_dBm=Q.FSO_BaselinePr_dBm-addedLoss;
Q.FSO_LinkMargin_dB=Q.FSO_BaselineLinkMargin_dB-addedLoss;
O=controllerCore(Q,policy,fsoRate_bps,resetAtYearBoundary);
end

% -------------------------------------------------------------------------
function O=controllerCore(Q,policy,fsoRate_bps,resetAtYearBoundary)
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
    if ~reset && resetAtYearBoundary
        reset=year(now)~=year(previousTime);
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
    previousAction=current; previousSite=site;
    previousDistance=d; previousTime=now;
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
function S=summarizePooled(O,sourceCfg,cfg,addedLoss)
sites=cfg.expectedStations.Site;
groups=[sites;"DYNAMIC_ELIGIBLE";"ALL"];
dist=cfg.distanceSweep_km;
n=numel(groups)*numel(dist); S=emptySummaryTable(n);
row=0;
for d=dist
    for g=1:numel(groups)
        row=row+1; group=groups(g);
        if group=="ALL"
            idx=O.Distance_km==d;
        elseif group=="DYNAMIC_ELIGIBLE"
            idx=O.Distance_km==d & ismember(O.Site,cfg.dynamicSites);
        else
            idx=O.Distance_km==d & O.Site==group;
        end
        siteCount=numel(unique(O.Site(idx)));
        expected=sourceCfg.studyExpectedHours*siteCount;
        dynamicEligible=group=="DYNAMIC_ELIGIBLE" || ismember(group,cfg.dynamicSites);
        if group=="ALL", dynamicEligible=false; end
        values=summaryValues(O,idx,expected,dynamicEligible,cfg.policy);
        S=assignSummaryRow(S,row,group,d,addedLoss,values);
    end
end
end

% -------------------------------------------------------------------------
function S=emptySummaryTable(n)
S=table;
S.Group=strings(n,1); S.Distance_km=zeros(n,1);
S.AddedFSOSystemLoss_dB=zeros(n,1); S.ObservedRows=zeros(n,1);
S.StudyExpectedHours=zeros(n,1); S.Coverage_pct=zeros(n,1);
S.MissingExpectedHours=zeros(n,1); S.DynamicInferenceEligible=false(n,1);
S.Segments=zeros(n,1); S.ContiguousTransition_pct=zeros(n,1);
S.FSO_Only_Outage_Hours=zeros(n,1);
S.FSO_Only_ObservedAvailability_pct=zeros(n,1);
S.RF_Only_Outage_Hours=zeros(n,1);
S.RF_Only_ObservedAvailability_pct=zeros(n,1);
S.FSO_Primary_Hours=zeros(n,1); S.FSO_Primary_pct=zeros(n,1);
S.RF_Backup_Hours=zeros(n,1); S.RF_Backup_pct=zeros(n,1);
S.Hybrid_Outage_Hours=zeros(n,1);
S.Hybrid_ObservedAvailability_pct=zeros(n,1);
S.JointPhysicalUnusable_Hours=zeros(n,1);
S.AvoidedFSOOutage_Hours=zeros(n,1);
S.ProtectedFSOLowMargin_Hours=zeros(n,1);
S.SwitchEvents=zeros(n,1); S.FSO_to_RF_Switches=zeros(n,1);
S.RF_to_FSO_Switches=zeros(n,1);
S.SwitchesPer1000ContiguousTransitions=zeros(n,1);
S.MeanSelectedNominalRate_Mbps=zeros(n,1);
S.P05SelectedNominalRate_Mbps=zeros(n,1);
S.MinSelectedNominalRate_Mbps=zeros(n,1);
end

% -------------------------------------------------------------------------
function v=summaryValues(O,idx,expected,dynamicEligible,policy)
n=nnz(idx); sites=unique(O.Site(idx)); siteCount=numel(sites);
segments=nnz(O.Controller_SegmentReset(idx));
possible=max(n-siteCount,0); contiguous=n-segments;
margin=O.FSO_LinkMargin_dB(idx); rfUsable= ...
    O.RF_SNR_dB(idx)>=policy.rfServiceFloorSNR_dB & O.RF_MCS_Index(idx)>=0;
action=O.Controller_Action(idx); service=O.Controller_ServiceAvailable(idx);
direction=O.Controller_SwitchDirection(idx);
rate=O.Controller_SelectedNominalRate_Mbps(idx);
v=struct;
v.ObservedRows=n; v.StudyExpectedHours=expected;
v.Coverage_pct=pct(n,expected); v.MissingExpectedHours=max(expected-n,0);
v.DynamicInferenceEligible=dynamicEligible; v.Segments=segments;
v.ContiguousTransition_pct=pct(contiguous,possible);
v.FSO_Only_Outage_Hours=nnz(margin<policy.fsoUsableMargin_dB);
v.FSO_Only_ObservedAvailability_pct=pct(n-v.FSO_Only_Outage_Hours,n);
v.RF_Only_Outage_Hours=nnz(~rfUsable);
v.RF_Only_ObservedAvailability_pct=pct(n-v.RF_Only_Outage_Hours,n);
v.FSO_Primary_Hours=nnz(action=="FSO_PRIMARY");
v.FSO_Primary_pct=pct(v.FSO_Primary_Hours,n);
v.RF_Backup_Hours=nnz(action=="RF_BACKUP");
v.RF_Backup_pct=pct(v.RF_Backup_Hours,n);
v.Hybrid_Outage_Hours=nnz(action=="SERVICE_OUTAGE");
v.Hybrid_ObservedAvailability_pct=pct(n-v.Hybrid_Outage_Hours,n);
v.JointPhysicalUnusable_Hours=nnz(margin<policy.fsoUsableMargin_dB & ~rfUsable);
v.AvoidedFSOOutage_Hours=nnz(margin<policy.fsoUsableMargin_dB & service);
v.ProtectedFSOLowMargin_Hours=nnz(action=="RF_BACKUP" & ...
    margin<policy.fsoExitMargin_dB);
v.SwitchEvents=nnz(O.Controller_SwitchEvent(idx));
v.FSO_to_RF_Switches=nnz(direction=="FSO_PRIMARY->RF_BACKUP");
v.RF_to_FSO_Switches=nnz(direction=="RF_BACKUP->FSO_PRIMARY");
v.SwitchesPer1000ContiguousTransitions=1000*v.SwitchEvents/max(contiguous,1);
if contiguous==0, v.SwitchesPer1000ContiguousTransitions=NaN; end
v.MeanSelectedNominalRate_Mbps=mean(rate);
v.P05SelectedNominalRate_Mbps=pctl(rate,5);
v.MinSelectedNominalRate_Mbps=pctl(rate,0);
end

% -------------------------------------------------------------------------
function S=assignSummaryRow(S,row,group,d,addedLoss,v)
S.Group(row)=group; S.Distance_km(row)=d;
S.AddedFSOSystemLoss_dB(row)=addedLoss;
names=fieldnames(v);
for k=1:numel(names), S.(names{k})(row)=v.(names{k}); end
end

% -------------------------------------------------------------------------
function S=addBaselineDeltas(S)
n=height(S);
S.Delta_FSO_Only_Availability_pp_vs_0dB=zeros(n,1);
S.Delta_Hybrid_Availability_pp_vs_0dB=zeros(n,1);
S.Delta_RF_Backup_Hours_vs_0dB=zeros(n,1);
S.Delta_RF_Backup_pct_pp_vs_0dB=zeros(n,1);
S.Delta_MeanNominalRate_Mbps_vs_0dB=zeros(n,1);
for i=1:n
    base=S.Group==S.Group(i) & S.Distance_km==S.Distance_km(i) & ...
        S.AddedFSOSystemLoss_dB==0;
    if nnz(base)~=1, error('Missing or duplicate zero-loss baseline summary row.'); end
    S.Delta_FSO_Only_Availability_pp_vs_0dB(i)= ...
        S.FSO_Only_ObservedAvailability_pct(i)- ...
        S.FSO_Only_ObservedAvailability_pct(base);
    S.Delta_Hybrid_Availability_pp_vs_0dB(i)= ...
        S.Hybrid_ObservedAvailability_pct(i)- ...
        S.Hybrid_ObservedAvailability_pct(base);
    S.Delta_RF_Backup_Hours_vs_0dB(i)= ...
        S.RF_Backup_Hours(i)-S.RF_Backup_Hours(base);
    S.Delta_RF_Backup_pct_pp_vs_0dB(i)= ...
        S.RF_Backup_pct(i)-S.RF_Backup_pct(base);
    S.Delta_MeanNominalRate_Mbps_vs_0dB(i)= ...
        S.MeanSelectedNominalRate_Mbps(i)- ...
        S.MeanSelectedNominalRate_Mbps(base);
end
end

% -------------------------------------------------------------------------
function A=summarizeAnnual(O,cfg,addedLoss)
years=cfg.annualYears; sites=cfg.dynamicSites; dist=cfg.distanceSweep_km;
n=numel(years)*numel(sites)*numel(dist); A=table;
A.Year=zeros(n,1); A.Site=strings(n,1); A.Distance_km=zeros(n,1);
A.AddedFSOSystemLoss_dB=zeros(n,1); A.ObservedRows=zeros(n,1);
A.YearExpectedHours=zeros(n,1); A.Coverage_pct=zeros(n,1);
A.MissingExpectedHours=zeros(n,1); A.StartUTC=NaT(n,1,'TimeZone','UTC');
A.EndUTC=NaT(n,1,'TimeZone','UTC'); A.Segments=zeros(n,1);
A.ContiguousTransition_pct=zeros(n,1);
A.FSO_Only_ObservedAvailability_pct=zeros(n,1);
A.RF_Only_ObservedAvailability_pct=zeros(n,1);
A.FSO_Primary_Hours=zeros(n,1); A.FSO_Primary_pct=zeros(n,1);
A.RF_Backup_Hours=zeros(n,1); A.RF_Backup_pct=zeros(n,1);
A.Hybrid_Outage_Hours=zeros(n,1);
A.Hybrid_ObservedAvailability_pct=zeros(n,1);
A.AvoidedFSOOutage_Hours=zeros(n,1); A.SwitchEvents=zeros(n,1);
A.SwitchesPer1000ContiguousTransitions=zeros(n,1);
A.MeanSelectedNominalRate_Mbps=zeros(n,1);
A.P05SelectedNominalRate_Mbps=zeros(n,1);
A.MinSelectedNominalRate_Mbps=zeros(n,1);
A.ControllerResetAtYearBoundary=true(n,1);
row=0;
for y=years'
    expected=expectedHoursInYear(y);
    for s=1:numel(sites)
        for d=dist
            row=row+1;
            idx=year(O.Nominal_Hour_UTC)==y & O.Site==sites(s) & O.Distance_km==d;
            v=summaryValues(O,idx,expected,true,cfg.policy);
            A.Year(row)=y; A.Site(row)=sites(s); A.Distance_km(row)=d;
            A.AddedFSOSystemLoss_dB(row)=addedLoss;
            A.ObservedRows(row)=v.ObservedRows;
            A.YearExpectedHours(row)=expected; A.Coverage_pct(row)=v.Coverage_pct;
            A.MissingExpectedHours(row)=v.MissingExpectedHours;
            times=O.Nominal_Hour_UTC(idx);
            if ~isempty(times), A.StartUTC(row)=min(times); A.EndUTC(row)=max(times); end
            A.Segments(row)=v.Segments;
            A.ContiguousTransition_pct(row)=v.ContiguousTransition_pct;
            A.FSO_Only_ObservedAvailability_pct(row)=v.FSO_Only_ObservedAvailability_pct;
            A.RF_Only_ObservedAvailability_pct(row)=v.RF_Only_ObservedAvailability_pct;
            A.FSO_Primary_Hours(row)=v.FSO_Primary_Hours;
            A.FSO_Primary_pct(row)=v.FSO_Primary_pct;
            A.RF_Backup_Hours(row)=v.RF_Backup_Hours;
            A.RF_Backup_pct(row)=v.RF_Backup_pct;
            A.Hybrid_Outage_Hours(row)=v.Hybrid_Outage_Hours;
            A.Hybrid_ObservedAvailability_pct(row)=v.Hybrid_ObservedAvailability_pct;
            A.AvoidedFSOOutage_Hours(row)=v.AvoidedFSOOutage_Hours;
            A.SwitchEvents(row)=v.SwitchEvents;
            A.SwitchesPer1000ContiguousTransitions(row)= ...
                v.SwitchesPer1000ContiguousTransitions;
            A.MeanSelectedNominalRate_Mbps(row)=v.MeanSelectedNominalRate_Mbps;
            A.P05SelectedNominalRate_Mbps(row)=v.P05SelectedNominalRate_Mbps;
            A.MinSelectedNominalRate_Mbps(row)=v.MinSelectedNominalRate_Mbps;
        end
    end
end
end

% -------------------------------------------------------------------------
function E=selectEvents(O,analysisMode)
idx=O.Controller_SwitchEvent | O.Controller_Action=="SERVICE_OUTAGE";
vars={'Nominal_Hour_UTC','Site','SourceRow','Distance_km', ...
    'AddedFSOSystemLoss_dB','FSO_BaselineLinkMargin_dB', ...
    'FSO_LinkMargin_dB','RF_SNR_dB','RF_MCS_Index', ...
    'Controller_SegmentReset','Controller_Action','Controller_SelectedLink', ...
    'Controller_ServiceAvailable','Controller_SwitchEvent', ...
    'Controller_SwitchDirection','Controller_Reason', ...
    'Controller_SelectedNominalRate_Mbps'};
E=O(idx,vars);
E.AnalysisMode=repmat(string(analysisMode),height(E),1);
E=movevars(E,'AnalysisMode','Before','Nominal_Hour_UTC');
end

% -------------------------------------------------------------------------
function E=selectAnnualEvents(O,cfg)
idx=ismember(O.Site,cfg.dynamicSites) & ...
    (O.Controller_SwitchEvent | O.Controller_Action=="SERVICE_OUTAGE");
vars={'Nominal_Hour_UTC','Site','SourceRow','Distance_km', ...
    'AddedFSOSystemLoss_dB','FSO_BaselineLinkMargin_dB', ...
    'FSO_LinkMargin_dB','RF_SNR_dB','RF_MCS_Index', ...
    'Controller_SegmentReset','Controller_Action','Controller_SelectedLink', ...
    'Controller_ServiceAvailable','Controller_SwitchEvent', ...
    'Controller_SwitchDirection','Controller_Reason', ...
    'Controller_SelectedNominalRate_Mbps'};
E=O(idx,vars);
E.Year=year(E.Nominal_Hour_UTC);
E.AnalysisMode=repmat("INDEPENDENT_ANNUAL_RESET",height(E),1);
E=movevars(E,{'AnalysisMode','Year'},'Before','Nominal_Hour_UTC');
end

% -------------------------------------------------------------------------
function H=buildManifest(files)
n=numel(files); H=table;
H.Artifact=strings(n,1); H.SHA256=strings(n,1); H.Bytes=zeros(n,1);
for i=1:n
    [~,name,ext]=fileparts(files{i}); H.Artifact(i)=string(name)+string(ext);
    H.SHA256(i)=sha256File(files{i}); info=dir(files{i}); H.Bytes(i)=info.bytes;
end
end

% -------------------------------------------------------------------------
function assertControllerOutput(O,policy)
a=O.Controller_Action;
if any(~ismember(a,["FSO_PRIMARY","RF_BACKUP","SERVICE_OUTAGE"]))
    error('Controller emitted an action outside the prespecified action set.');
end
if any(a=="FSO_PRIMARY" & O.FSO_LinkMargin_dB<policy.fsoUsableMargin_dB)
    error('Controller selected unusable FSO.');
end
if any(a=="RF_BACKUP" & ...
        (O.RF_SNR_dB<policy.rfServiceFloorSNR_dB | O.RF_MCS_Index<0))
    error('Controller selected RF below its prespecified service/MCS floor.');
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
confirmed=find(O.Controller_Reason=="fso_reentry_confirmed");
for r=1:numel(confirmed)
    j=confirmed(r); first=j-policy.reentryConsecutiveHours+1;
    if first<1, error('Confirmed re-entry has an incomplete hysteresis window.'); end
    window=first:j;
    sameSite=all(O.Site(window)==O.Site(j));
    sameDistance=all(O.Distance_km(window)==O.Distance_km(j));
    contiguous=all(hours(diff(O.Nominal_Hour_UTC(window)))== ...
        policy.contiguousStep_hours);
    marginOK=all(O.FSO_LinkMargin_dB(window)>=policy.fsoReentryMargin_dB);
    priorRF=all(O.Controller_Action(window(1:end-1))=="RF_BACKUP");
    if ~(sameSite && sameDistance && contiguous && marginOK && priorRF)
        error('Confirmed FSO re-entry violated its hysteresis window.');
    end
end
end

% -------------------------------------------------------------------------
function q=qualityCodeStrings(x)
if isnumeric(x)
    q=strings(size(x));
    good=isfinite(x); q(good)=compose('%g',x(good)); q(~good)=string(missing);
else
    q=strtrim(string(x));
    q=regexprep(q,'\.0$','');
end
end

% -------------------------------------------------------------------------
function x=toLogical(x)
if islogical(x), return; end
if isnumeric(x)
    if any(isfinite(x) & x~=0 & x~=1), error('Numeric logical field is not binary.'); end
    x=isfinite(x) & x==1;
else
    s=lower(strtrim(string(x)));
    yes=s=="true" | s=="1" | s=="yes";
    no=s=="false" | s=="0" | s=="no" | strlength(s)==0 | ismissing(s);
    if any(~yes & ~no), error('Text logical field contains an unrecognized value.'); end
    x=yes;
end
end

% -------------------------------------------------------------------------
function h=expectedHoursInYear(y)
start=datetime(y,1,1,0,0,0,'TimeZone','UTC');
finish=datetime(y+1,1,1,0,0,0,'TimeZone','UTC');
h=hours(finish-start);
end

% -------------------------------------------------------------------------
function assertNumericMatch(actual,expected,tol,label)
if ~isequal(size(actual),size(expected)), error('%s size mismatch.',label); end
sameNaN=isnan(actual)&isnan(expected);
sameInf=isinf(actual)&isinf(expected)&sign(actual)==sign(expected);
finite=isfinite(actual)&isfinite(expected);
bad=~(sameNaN|sameInf|finite);
if any(bad) || any(abs(actual(finite)-expected(finite))>tol)
    error('%s failed.',label);
end
end

% -------------------------------------------------------------------------
function assertHash(actual,expected,label)
if ~strcmpi(actual,expected)
    error('%s SHA-256 mismatch. Expected %s but found %s.',label,expected,actual);
end
end

% -------------------------------------------------------------------------
function p=pctl(x,pctile)
x=sort(x(~isnan(x))); if isempty(x), p=NaN; return; end
if numel(x)==1, p=x(1); return; end
r=1+(numel(x)-1)*(pctile/100); lo=floor(r); hi=ceil(r);
if lo==hi || x(lo)==x(hi), p=x(lo); return; end
if isinf(x(lo)), p=x(lo); return; end
if isinf(x(hi)), p=x(hi); return; end
p=x(lo)+(r-lo)*(x(hi)-x(lo));
end

% -------------------------------------------------------------------------
function y=pct(a,b)
if b<=0, y=NaN; else, y=100*a/b; end
end

% -------------------------------------------------------------------------
function hash=sha256File(filePath)
fid=fopen(filePath,'rb');
if fid<0, error('Cannot open file for SHA-256: %s',filePath); end
cleanup=onCleanup(@() fclose(fid)); %#ok<NASGU>
md=java.security.MessageDigest.getInstance('SHA-256');
while true
    block=fread(fid,1024*1024,'*uint8');
    if isempty(block), break; end
    md.update(typecast(block,'int8'));
end
raw=typecast(md.digest(),'uint8');
hash=lower(reshape(dec2hex(raw,2).',1,[]));
end
