function R = EVALUATE_2025_FIXED_POLICY(mode,stateFile,outDir)
% EVALUATE_2025_FIXED_POLICY
% Later-year retrospective temporal evaluation of two fixed policies:
%   selected on 2021--2023: exit 6 dB, re-entry 8 dB, N=2
%   original prespecified:  exit 10 dB, re-entry 12 dB, N=2
%
% The input is the audited 2025 multi-distance state created by
% BUILD_2025_PHYSICAL_STATE. No weather record, physical
% parameter, RF MCS map, or controller threshold is fitted or retuned here.
%
% Packet metrics are analytical calibrated surrogates. They are not field
% BLER, measured throughput, or implementation-specific latency.
%
% MATLAB R2024a; base MATLAB only.
%
% MODES
%   selftest | audit | run
%
% EXAMPLE
% R = EVALUATE_2025_FIXED_POLICY('run', ...
%     fullfile('holdout_2025_extension_results', ...
%     'Hybrid_2025_Holdout_MultiDistance_State.csv'));

if nargin<1 || isempty(mode), mode='selftest'; end
if nargin<2, stateFile=''; end
if nargin<3 || isempty(outDir), outDir='holdout_2025_policy_results'; end

cfg=analysisConfig();
mode=lower(string(mode));

switch mode
    case "selftest"
        R=selftest(cfg);
    case "audit"
        requireInput(stateFile);
        Q=loadAndAuditState(stateFile,cfg);
        R=struct('Config',cfg,'Rows',height(Q),'Status','PASS');
    case "run"
        requireInput(stateFile);
        Q=loadAndAuditState(stateFile,cfg);
        R=runAnalysis(Q,cfg,stateFile,outDir);
    otherwise
        error('Use selftest, audit, or run.');
end
end

% -------------------------------------------------------------------------
function cfg=analysisConfig()
cfg.holdoutYear=2025;
cfg.sites=["Baghdad";"Basrah"];
cfg.distance_km=5;
cfg.expectedAllDistanceRows=101555;
cfg.expectedPrimaryRows=16778;
cfg.expectedRowsBySite=[8528;8250];

cfg.selectedPolicy=policy(6,8,2);
cfg.originalPolicy=policy(10,12,2);

cfg.packet.mcsImplementationGap_dB=3;
cfg.packet.rfBLERSlope_per_dB=1.2;
cfg.packet.packetPayload_bytes=1500;
cfg.packet.maxTransmissionAttempts=4;
cfg.packet.retransmissionFeedback_ms=4;
cfg.packet.fsoReferenceBER=1e-3;
cfg.packet.scope=[ ...
    'Analytical calibrated PHY/link-layer surrogate; not field BLER, ' ...
    'measured throughput, or implementation-specific latency.'];
cfg.design=[ ...
    'Later-year retrospective temporal holdout; both policies and all ' ...
    'model parameters were fixed before evaluating 2025.'];
end

% -------------------------------------------------------------------------
function p=policy(exitMargin,reentryMargin,nConfirm)
p=struct;
p.fsoUsableMargin_dB=0;
p.fsoExitMargin_dB=exitMargin;
p.fsoReentryMargin_dB=reentryMargin;
p.rfServiceFloorSNR_dB=10;
p.reentryConsecutiveHours=nConfirm;
p.contiguousStep_hours=1;
end

% -------------------------------------------------------------------------
function requireInput(stateFile)
if strlength(string(stateFile))==0
    error('A 2025 multi-distance state CSV is required.');
end
assert(isfile(stateFile),'2025 state file not found: %s',stateFile);
end

% -------------------------------------------------------------------------
function Q=loadAndAuditState(stateFile,cfg)
required=["Nominal_Hour_UTC","Site","SourceRow","Distance_km", ...
    "Visibility_km","FSO_LinkMargin_dB","RF_SNR_dB", ...
    "RF_MCS_Index","RF_MCSRequiredSNR_dB","RF_NominalRate_Mbps"];

opts=detectImportOptions(stateFile,'VariableNamingRule','preserve');
vars=string(opts.VariableNames);
missing=required(~ismember(required,vars));
if ~isempty(missing)
    error('2025 state is missing: %s',strjoin(missing,', '));
end
opts.SelectedVariableNames=cellstr(required);
T=readtable(stateFile,opts);
T.Site=string(T.Site);
T.Nominal_Hour_UTC=normalizeTime(T.Nominal_Hour_UTC);

assert(height(T)==cfg.expectedAllDistanceRows, ...
    'Expected %d 2025 distance-state rows; found %d.', ...
    cfg.expectedAllDistanceRows,height(T));
assert(all(year(T.Nominal_Hour_UTC)==cfg.holdoutYear), ...
    'The state file contains a year other than 2025.');
assert(~any(isnat(T.Nominal_Hour_UTC)) && ~any(ismissing(T.Site)), ...
    'Invalid site or timestamp.');
assert(~any(isnan(T.Visibility_km)) && all(T.Visibility_km>=0), ...
    'Visibility must be non-negative and non-missing.');
assert(~any(isnan(T.FSO_LinkMargin_dB)) && ...
    ~any(isinf(T.FSO_LinkMargin_dB) & T.FSO_LinkMargin_dB>0), ...
    'Invalid FSO margin. Negative infinity is permitted only for zero visibility.');
assert(all(~isinf(T.FSO_LinkMargin_dB) | T.Visibility_km==0), ...
    'Infinite FSO margin is inconsistent with visibility.');
assert(all(isfinite(T.RF_SNR_dB)), 'RF SNR must be finite.');

key=table(T.Site,T.Nominal_Hour_UTC,T.Distance_km, ...
    'VariableNames',{'Site','Nominal_Hour_UTC','Distance_km'});
assert(height(unique(key,'rows'))==height(T), ...
    'Duplicate Site/time/distance keys were found.');

expectedDistances=[0.5 1 2 3 5];
assert(isequal(double(unique(T.Distance_km,'sorted'))',expectedDistances), ...
    'The expected distance set is 0.5, 1, 2, 3, and 5 km.');
for d=expectedDistances
    assert(nnz(T.Distance_km==d)==cfg.expectedAllDistanceRows/5, ...
        'Distance %.1f km has an unexpected row count.',d);
end

keep=ismember(T.Site,cfg.sites) & T.Distance_km==cfg.distance_km;
Q=sortrows(T(keep,:),{'Site','Nominal_Hour_UTC','SourceRow'});
assert(height(Q)==cfg.expectedPrimaryRows, ...
    'Expected %d Baghdad/Basrah rows at 5 km; found %d.', ...
    cfg.expectedPrimaryRows,height(Q));
for k=1:numel(cfg.sites)
    assert(nnz(Q.Site==cfg.sites(k))==cfg.expectedRowsBySite(k), ...
        '%s row count is not the audited 2025 value.',cfg.sites(k));
end

assertMCSIdentity(Q,cfg);

fprintf('\nHYBRID FSO/RF 2025 POLICY HOLDOUT INPUT AUDIT\n');
fprintf('Design                        : later-year retrospective temporal holdout\n');
fprintf('Retuning                      : NO\n');
fprintf('All-site distance-state rows  : %d\n',height(T));
fprintf('Baghdad/Basrah rows at 5 km   : %d\n',height(Q));
fprintf('Selected policy               : exit 6 dB, re-entry 8 dB, N=2\n');
fprintf('Original policy               : exit 10 dB, re-entry 12 dB, N=2\n');
fprintf('PASS: time, identity, row counts, uniqueness, distance set, and MCS map.\n\n');
end

% -------------------------------------------------------------------------
function assertMCSIdentity(Q,cfg)
M=mcsTable2QAM256();
threshold=10*log10(2.^M.SpectralEfficiency_bit_s_Hz-1)+ ...
    cfg.packet.mcsImplementationGap_dB;

n=height(Q); idx=-ones(n,1); required=nan(n,1); nominal=nan(n,1);
bestSE=zeros(n,1); service=Q.RF_SNR_dB>=cfg.originalPolicy.rfServiceFloorSNR_dB;
for k=1:height(M)
    supported=service & Q.RF_SNR_dB>=threshold(k);
    better=supported & M.SpectralEfficiency_bit_s_Hz(k)>bestSE;
    idx(better)=M.MCS_Index(k);
    required(better)=threshold(k);
    nominal(better)=M.SpectralEfficiency_bit_s_Hz(k)*100;
    bestSE(better)=M.SpectralEfficiency_bit_s_Hz(k);
end

assert(isequal(idx,Q.RF_MCS_Index),'RF MCS-index replay failed.');
assertNumericSame(required,Q.RF_MCSRequiredSNR_dB,1e-9, ...
    'RF required-SNR replay');
assertNumericSame(nominal,Q.RF_NominalRate_Mbps,1e-9, ...
    'RF nominal-rate replay');
end

% -------------------------------------------------------------------------
function R=selftest(cfg)
n=6;
Q=table;
Q.Nominal_Hour_UTC=datetime(2025,1,1,0,0,0,'TimeZone','UTC')+hours((0:n-1)');
Q.Site=repmat("TEST",n,1);
Q.SourceRow=(1:n)';
Q.Distance_km=5*ones(n,1);
Q.FSO_LinkMargin_dB=[20;5;7;9;9;20];
Q.RF_SNR_dB=20*ones(n,1);
Q.RF_MCS_Index=ones(n,1);
Q.RF_MCSRequiredSNR_dB=10*ones(n,1);
Q.RF_NominalRate_Mbps=500*ones(n,1);

[a,reset,sw]=controllerVectors(Q,cfg.selectedPolicy);
assert(isequal(a,[1;2;2;2;1;1]),'Selected-policy controller selftest failed.');
assert(nnz(reset)==1 && nnz(sw)==2,'Controller transition selftest failed.');

anchor=rfBLER(10,10,cfg.packet.rfBLERSlope_per_dB);
assert(abs(anchor-0.1)<1e-12,'Analytical RF BLER anchor failed.');

fprintf('\nHYBRID FSO/RF 2025 POLICY HOLDOUT SELFTEST\n');
fprintf('PASS: selected-policy sequence, reset handling, and analytical BLER anchor.\n');
fprintf('LOCKED: 6/8/N2 selected policy and 10/12/N2 original policy.\n\n');
R=struct('Config',cfg,'Status','PASS');
end

% -------------------------------------------------------------------------
function R=runAnalysis(Q,cfg,stateFile,outDir)
if ~isfolder(outDir), mkdir(outDir); end

policies={cfg.selectedPolicy,cfg.originalPolicy};
names=["SELECTED_ON_2021_2023";"ORIGINAL_PRESPECIFIED"];
groups=[cfg.sites;"ALL"];

summaryParts=cell(numel(policies)*numel(groups),1);
stateParts=cell(numel(policies),1);
eventParts=cell(numel(policies),1);
row=0;

for pidx=1:numel(policies)
    p=policies{pidx};
    [action,reset,switchEvent]=controllerVectors(Q,p);
    perf=linkPerformance(action,Q,cfg);

    X=Q;
    X.EvaluationPolicy=repmat(names(pidx),height(Q),1);
    X.ControllerAction=actionStrings(action);
    X.SegmentReset=reset;
    X.SwitchEvent=switchEvent;
    X.SelectedNominalRate_Mbps=selectedRate(action,Q.RF_NominalRate_Mbps);
    X.AnalyticalSelectedBLER=perf.SelectedBLER;
    X.AnalyticalPHYGoodput_Mbps=perf.PHYGoodput_Mbps;
    X.AnalyticalPacketOutageProbability=perf.PacketOutageProbability;
    X.AnalyticalConditionalLatency_ms=perf.ConditionalLatency_ms;
    stateParts{pidx}=X;
    eventParts{pidx}=X(switchEvent | action==3,:);

    for g=1:numel(groups)
        row=row+1;
        if groups(g)=="ALL"
            keep=true(height(Q),1);
        else
            keep=Q.Site==groups(g);
        end
        summaryParts{row}=summaryRow(Q(keep,:),action(keep),reset(keep), ...
            switchEvent(keep),perf,keep,names(pidx),groups(g),p,cfg);
    end
end

S=vertcat(summaryParts{:});
State=vertcat(stateParts{:});
Events=vertcat(eventParts{:});
C=comparePolicies(S,cfg);

summaryOut=fullfile(outDir,'Hybrid_2025_Policy_Holdout_Summary.csv');
comparisonOut=fullfile(outDir,'Hybrid_2025_Policy_Holdout_Comparison.csv');
stateOut=fullfile(outDir,'Hybrid_2025_Policy_Holdout_Controller_State.csv');
eventsOut=fullfile(outDir,'Hybrid_2025_Policy_Holdout_Controller_Events.csv');
configOut=fullfile(outDir,'Hybrid_2025_Policy_Holdout_Config.mat');

writetable(S,summaryOut);
writetable(C,comparisonOut);
writetable(State,stateOut);
writetable(Events,eventsOut);

runInfo=struct;
runInfo.generatedUTC=datetime('now','TimeZone','UTC');
runInfo.inputStateFile=char(stateFile);
runInfo.holdoutYear=cfg.holdoutYear;
runInfo.retuningPerformed=false;
runInfo.design=cfg.design;
runInfo.packetMetricScope=cfg.packet.scope;
save(configOut,'cfg','runInfo');

fprintf('\nHYBRID FSO/RF 2025 POLICY HOLDOUT RUN COMPLETE\n');
fprintf('2025 status                   : later-year retrospective temporal holdout\n');
fprintf('Retuning performed            : NO\n');
fprintf('Packet metrics                : analytical; not field measurements\n\n');
disp(S(S.Group=="ALL",{'Policy','ObservedRows','RFResidence_pct', ...
    'SwitchesPer1000ContiguousTransitions','MeanPHYGoodput_Mbps', ...
    'EffectivePacketAvailability_pct'}));
fprintf('SELECTED POLICY CHANGE RELATIVE TO ORIGINAL @ 5 km\n');
disp(C(C.Group=="ALL",:));

files=struct('Summary',summaryOut,'Comparison',comparisonOut, ...
    'ControllerState',stateOut,'Events',eventsOut,'Config',configOut);
R=struct('Config',cfg,'Summary',S,'Comparison',C,'State',State, ...
    'Events',Events,'OutputFiles',files,'Status','PASS');
end

% -------------------------------------------------------------------------
function S=summaryRow(Q,action,reset,switchEvent,perf,keep,policyName,group,p,cfg)
n=height(Q); contiguous=nnz(~reset); nominal=selectedRate(action,Q.RF_NominalRate_Mbps);
lat=perf.ConditionalLatency_ms(keep);

S=table;
S.Policy=string(policyName);
S.Group=string(group);
S.HoldoutYear=cfg.holdoutYear;
S.Distance_km=cfg.distance_km;
S.FSO_ExitMargin_dB=p.fsoExitMargin_dB;
S.FSO_ReentryMargin_dB=p.fsoReentryMargin_dB;
S.ReentryConsecutiveHours=p.reentryConsecutiveHours;
S.ObservedRows=n;
S.ContiguousTransitions=contiguous;
S.ObservedAvailability_pct=100*nnz(action~=3)/max(n,1);
S.OutageHours=nnz(action==3);
S.RFResidence_pct=100*nnz(action==2)/max(n,1);
S.Switches=nnz(switchEvent);
S.SwitchesPer1000ContiguousTransitions=1000*nnz(switchEvent)/max(contiguous,1);
if contiguous==0, S.SwitchesPer1000ContiguousTransitions=NaN; end
S.MeanNominalRate_Mbps=mean(nominal);
S.MeanPHYGoodput_Mbps=mean(perf.PHYGoodput_Mbps(keep));
S.MeanPacketOutageProbability=mean(perf.PacketOutageProbability(keep));
S.EffectivePacketAvailability_pct=100*(1-S.MeanPacketOutageProbability);
S.MeanConditionalLatency_ms=mean(lat,'omitnan');
S.P95ConditionalLatency_ms=pctl(lat,95);
S.SelectedFSOBelow10dB_Hours=nnz(action==1 & Q.FSO_LinkMargin_dB<10);
S.RetuningPerformed=false;
S.HoldoutDesign=string(cfg.design);
S.PacketMetricScope=string(cfg.packet.scope);
end

% -------------------------------------------------------------------------
function C=comparePolicies(S,cfg)
groups=[cfg.sites;"ALL"];
parts=cell(numel(groups),1);
for g=1:numel(groups)
    a=find(S.Policy=="ORIGINAL_PRESPECIFIED" & S.Group==groups(g),1);
    b=find(S.Policy=="SELECTED_ON_2021_2023" & S.Group==groups(g),1);
    T=table;
    T.Group=groups(g);
    T.ObservedRows=S.ObservedRows(b);
    T.Original_RFResidence_pct=S.RFResidence_pct(a);
    T.Selected_RFResidence_pct=S.RFResidence_pct(b);
    T.Delta_RFResidence_pp=S.RFResidence_pct(b)-S.RFResidence_pct(a);
    T.Original_SwitchesPer1000=S.SwitchesPer1000ContiguousTransitions(a);
    T.Selected_SwitchesPer1000=S.SwitchesPer1000ContiguousTransitions(b);
    T.SwitchingReduction_pct=100*( ...
        S.SwitchesPer1000ContiguousTransitions(a)- ...
        S.SwitchesPer1000ContiguousTransitions(b))/ ...
        S.SwitchesPer1000ContiguousTransitions(a);
    T.Original_MeanPHYGoodput_Mbps=S.MeanPHYGoodput_Mbps(a);
    T.Selected_MeanPHYGoodput_Mbps=S.MeanPHYGoodput_Mbps(b);
    T.Delta_MeanPHYGoodput_Mbps=S.MeanPHYGoodput_Mbps(b)-S.MeanPHYGoodput_Mbps(a);
    T.RelativeGoodputChange_pct=100*(S.MeanPHYGoodput_Mbps(b)/ ...
        S.MeanPHYGoodput_Mbps(a)-1);
    T.Original_EffectivePacketAvailability_pct=S.EffectivePacketAvailability_pct(a);
    T.Selected_EffectivePacketAvailability_pct=S.EffectivePacketAvailability_pct(b);
    T.Delta_EffectivePacketAvailability_pp=S.EffectivePacketAvailability_pct(b)- ...
        S.EffectivePacketAvailability_pct(a);
    T.Original_MeanPacketOutageProbability=S.MeanPacketOutageProbability(a);
    T.Selected_MeanPacketOutageProbability=S.MeanPacketOutageProbability(b);
    T.SelectedFSOBelow10dB_Hours=S.SelectedFSOBelow10dB_Hours(b);
    T.RetuningPerformed=false;
    T.HoldoutDesign=string(cfg.design);
    T.PacketMetricScope=string(cfg.packet.scope);
    parts{g}=T;
end
C=vertcat(parts{:});
end

% -------------------------------------------------------------------------
function [action,reset,switchEvent]=controllerVectors(Q,p)
n=height(Q); reset=segmentResetVector(Q,p.contiguousStep_hours);
action=zeros(n,1); switchEvent=false(n,1); counter=0; previous=0;
for i=1:n
    mf=Q.FSO_LinkMargin_dB(i); sr=Q.RF_SNR_dB(i);
    fu=mf>=p.fsoUsableMargin_dB; fr=mf>=p.fsoExitMargin_dB;
    fe=mf>=p.fsoReentryMargin_dB;
    ru=sr>=p.rfServiceFloorSNR_dB && Q.RF_MCS_Index(i)>=0;
    if reset(i)
        counter=0; current=initialActionCode(fr,fu,ru);
    else
        switch previous
            case 1
                counter=0;
                if ~fr && ru, current=2;
                elseif fu, current=1;
                elseif ru, current=2;
                else, current=3;
                end
            case 2
                if ~ru
                    counter=0;
                    if fu, current=1; else, current=3; end
                elseif fe
                    counter=counter+1;
                    if counter>=p.reentryConsecutiveHours
                        current=1; counter=0;
                    else
                        current=2;
                    end
                else
                    counter=0; current=2;
                end
            case 3
                counter=0;
                if fr, current=1;
                elseif ru, current=2;
                elseif fu, current=1;
                else, current=3;
                end
            otherwise
                error('Unexpected previous controller state.');
        end
        switchEvent(i)=current~=previous;
    end
    action(i)=current; previous=current;
end
end

% -------------------------------------------------------------------------
function reset=segmentResetVector(Q,stepHours)
n=height(Q); reset=true(n,1);
if n<=1, return; end
sameSite=Q.Site(2:end)==Q.Site(1:end-1);
sameDistance=Q.Distance_km(2:end)==Q.Distance_km(1:end-1);
sameStep=hours(Q.Nominal_Hour_UTC(2:end)-Q.Nominal_Hour_UTC(1:end-1))==stepHours;
reset(2:end)=~(sameSite & sameDistance & sameStep);
end

% -------------------------------------------------------------------------
function action=initialActionCode(fsoRobust,fsoUsable,rfUsable)
if fsoRobust, action=1;
elseif rfUsable, action=2;
elseif fsoUsable, action=1;
else, action=3;
end
end

% -------------------------------------------------------------------------
function rate=selectedRate(action,rfRate)
rate=zeros(size(action));
rate(action==1)=1000;
rate(action==2)=rfRate(action==2);
end

% -------------------------------------------------------------------------
function s=actionStrings(action)
s=strings(size(action));
s(action==1)="FSO_PRIMARY";
s(action==2)="RF_BACKUP";
s(action==3)="SERVICE_OUTAGE";
end

% -------------------------------------------------------------------------
function P=linkPerformance(action,Q,cfg)
n=numel(action); packetBits=8*cfg.packet.packetPayload_bytes;
fsoBLER=fsoPacketBLER(Q.FSO_LinkMargin_dB, ...
    cfg.packet.fsoReferenceBER,packetBits);
rfCurve=rfBLER(Q.RF_SNR_dB,Q.RF_MCSRequiredSNR_dB, ...
    cfg.packet.rfBLERSlope_per_dB);
rfCurve(~isfinite(Q.RF_MCSRequiredSNR_dB))=1;

bler=ones(n,1); nominal=zeros(n,1);
fso=action==1; rf=action==2; service=fso|rf;
bler(fso)=fsoBLER(fso); nominal(fso)=1000;
bler(rf)=rfCurve(rf); nominal(rf)=Q.RF_NominalRate_Mbps(rf);
bler=min(max(bler,0),1);

[delivery,attempts]=deliveryModel(bler,cfg.packet.maxTransmissionAttempts);
packetOutage=1-delivery;
goodput=nominal.*(1-bler);
serialization=packetBits./max(nominal*1e6,realmin)*1e3;
latency=attempts.*serialization+(attempts-1)*cfg.packet.retransmissionFeedback_ms;
latency(~service)=NaN;

P=struct('SelectedBLER',bler,'PHYGoodput_Mbps',goodput, ...
    'PacketOutageProbability',packetOutage,'ConditionalLatency_ms',latency);
end

% -------------------------------------------------------------------------
function [delivery,conditionalAttempts]=deliveryModel(bler,maxAttempts)
bler=min(max(bler,0),1);
delivery=1-bler.^maxAttempts;
conditionalAttempts=zeros(size(bler));
for k=1:maxAttempts
    conditionalAttempts=conditionalAttempts+k.*bler.^(k-1).*(1-bler);
end
conditionalAttempts=conditionalAttempts./delivery;
conditionalAttempts(delivery==0)=NaN;
end

% -------------------------------------------------------------------------
function b=rfBLER(snr,required,slope)
b=1./(1+9*exp(slope.*(snr-required)));
b=min(max(b,0),1);
end

% -------------------------------------------------------------------------
function b=fsoPacketBLER(margin,referenceBER,packetBits)
gammaRef=erfcinv(2*referenceBER)^2;
ber=0.5*erfc(sqrt(gammaRef.*10.^(margin/10)));
ber=min(max(ber,0),0.5);
b=-expm1(packetBits.*log1p(-ber));
b=min(max(b,0),1);
end

% -------------------------------------------------------------------------
function M=mcsTable2QAM256()
idx=(0:27)';
qm=[repmat(2,5,1);repmat(4,6,1);repmat(6,9,1);repmat(8,8,1)];
rate=[120;193;308;449;602;378;434;490;553;616;658;466;517;567;616; ...
    666;719;772;822;873;682.5;711;754;797;841;885;916.5;948];
se=[0.2344;0.3770;0.6016;0.8770;1.1758;1.4766;1.6953;1.9141; ...
    2.1602;2.4063;2.5703;2.7305;3.0293;3.3223;3.6094;3.9023; ...
    4.2129;4.5234;4.8164;5.1152;5.3320;5.5547;5.8906;6.2266; ...
    6.5703;6.9141;7.1602;7.4063];
M=table(idx,qm,rate,se,'VariableNames',{'MCS_Index','ModulationOrder_Qm', ...
    'TargetCodeRate_x1024','SpectralEfficiency_bit_s_Hz'});
end

% -------------------------------------------------------------------------
function t=normalizeTime(x)
if isdatetime(x)
    t=x; t.TimeZone='UTC'; return;
end
s=strtrim(string(x)); s=regexprep(s,'Z$',''); s=regexprep(s,'\+00:00$','');
formats={'dd-MMM-yyyy HH:mm:ss','yyyy-MM-dd HH:mm:ss', ...
    'yyyy-MM-dd''T''HH:mm:ss','MM/dd/yyyy HH:mm:ss'};
lastError=[];
for k=1:numel(formats)
    try
        t=datetime(s,'InputFormat',formats{k},'Locale','en_US','TimeZone','UTC');
        if ~any(isnat(t)), return; end
    catch ME
        lastError=ME;
    end
end
if isempty(lastError), error('Unable to parse timestamps.'); else, rethrow(lastError); end
end

% -------------------------------------------------------------------------
function assertNumericSame(actual,expected,tol,label)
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
function y=pctl(x,pctile)
x=sort(x(~isnan(x)));
if isempty(x), y=NaN; return; end
if numel(x)==1, y=x(1); return; end
r=1+(numel(x)-1)*(pctile/100); lo=floor(r); hi=ceil(r);
if lo==hi || x(lo)==x(hi), y=x(lo); return; end
if isinf(x(lo)), y=x(lo); return; end
if isinf(x(hi)), y=x(hi); return; end
y=x(lo)+(r-lo)*(x(hi)-x(lo));
end
