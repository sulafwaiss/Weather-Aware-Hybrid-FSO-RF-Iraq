function R = VERIFY_2024_FIXED_POLICY(stateFile, configFile, outDir)
% VERIFY_2024_FIXED_POLICY
% Independent reproduction check for the 2024 retrospective chronological
% holdout metrics reported in the Hybrid FSO/RF manuscript.
%
% MATLAB R2024a; base MATLAB only.
%
% PURPOSE
% -------
% This verifier does NOT rerun the full Q1 extension, does NOT search the
% 2021-2023 policy grid, and does NOT modify any previous result.
%
% It reads only:
%   1) Hybrid_v1_6_1_MultiDistance_State.csv
%   2) Hybrid_v1_6_1_Controller_Config.mat
%
% Then it:
%   - selects Baghdad + Basrah, year 2024, distance 5 km;
%   - independently replays the previously selected policy E6/R8/N2;
%   - also replays the original comparator E10/R12/N2;
%   - recomputes the analytical BLER/goodput/outage/latency metrics using the
%     same documented formulas and constants;
%   - compares the recomputed values against the manuscript reference values;
%   - prints PASS/FAIL for every metric.
%
% IMPORTANT
% ---------
% This checks reproducibility of the 2024 holdout table from the stored
% physical state. It does not re-select E6/R8/N2 from 2021-2023.
%
% EXAMPLE
% -------
% clear; clc; close all;
% R = VERIFY_2024_FIXED_POLICY( ...
%     'Hybrid_v1_6_1_MultiDistance_State.csv', ...
%     'Hybrid_v1_6_1_Controller_Config.mat');
%
% OUTPUTS
% -------
% verify_2024_selected_policy_results/
%   VERIFY_2024_Recomputed.csv
%   VERIFY_2024_Reference_Checks.csv
%   VERIFY_2024_Report.txt

if nargin < 1 || isempty(stateFile)
    stateFile = 'Hybrid_v1_6_1_MultiDistance_State.csv';
end
if nargin < 2 || isempty(configFile)
    configFile = 'Hybrid_v1_6_1_Controller_Config.mat';
end
if nargin < 3 || isempty(outDir)
    outDir = 'verify_2024_selected_policy_results';
end

assert(isfile(stateFile), 'State file not found: %s', stateFile);
assert(isfile(configFile), 'Config file not found: %s', configFile);

% -------------------------------------------------------------------------
% Documented analytical protocol constants used by the study.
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

% Selected policy obtained from the 2021-2023 development analysis.
selected = P;
selected.name = "SELECTED_E6_R8_N2";
selected.fsoExitMargin_dB = 6;
selected.fsoReentryMargin_dB = 8;
selected.reentryConsecutiveHours = 2;

% Original prespecified comparator.
original = P;
original.name = "ORIGINAL_E10_R12_N2";
original.fsoExitMargin_dB = 10;
original.fsoReentryMargin_dB = 12;
original.reentryConsecutiveHours = 2;

% -------------------------------------------------------------------------
% Load and validate reference physical state/configuration.
L = load(configFile);
assert(isfield(L,'cfg') && isfield(L,'sourceCfg'), ...
    'Config MAT must contain cfg and sourceCfg.');

v161Cfg = L.cfg;
sourceCfg = L.sourceCfg;

assert(string(v161Cfg.version)=="v1.6.1", ...
    'Expected v1.6.1 config, found %s.', string(v161Cfg.version));
assert(abs(sourceCfg.fso.receiverRate_bps-1e9)<1, ...
    'Unexpected FSO receiver rate.');
assert(abs(sourceCfg.rf.bandwidth_Hz-100e6)<1, ...
    'Unexpected RF bandwidth.');

required = ["Nominal_Hour_UTC","Site","SourceRow","Distance_km", ...
    "FSO_LinkMargin_dB","RF_SNR_dB","RF_MCS_Index", ...
    "RF_MCSRequiredSNR_dB","RF_NominalRate_Mbps"];

opts = detectImportOptions(stateFile,'FileType','text', ...
    'VariableNamingRule','preserve');
vars = string(opts.VariableNames);
missing = required(~ismember(required,vars));
assert(isempty(missing),'State file is missing: %s',strjoin(missing,', '));

% Read only required columns to reduce memory.
opts.SelectedVariableNames = cellstr(required);
T = readtable(stateFile,opts);

assert(height(T)==394190, ...
    'Expected 394190 reference rows; found %d.',height(T));

T.Nominal_Hour_UTC = normalizeTime(T.Nominal_Hour_UTC);
T.Site = string(T.Site);

% Independent MCS replay check.
M = mcsTable2QAM256();
threshold = mcsThresholds(M,P.mcsImplementationGap_dB);
[mcsReplay, requiredReplay, rateReplay] = mapMCSVector( ...
    T.RF_SNR_dB,M,threshold,P.rfServiceFloorSNR_dB,sourceCfg.rf.bandwidth_Hz);

assert(isequal(mcsReplay,T.RF_MCS_Index), ...
    'MCS replay does not match the stored state.');
assertNumericMatch(requiredReplay,T.RF_MCSRequiredSNR_dB,1e-9, ...
    'RF required-SNR replay');
assertNumericMatch(rateReplay,T.RF_NominalRate_Mbps,1e-9, ...
    'RF nominal-rate replay');

% -------------------------------------------------------------------------
% Independent 2024 holdout subset: Baghdad + Basrah, 5 km.
keep = ismember(T.Site,["Baghdad","Basrah"]) & ...
       year(T.Nominal_Hour_UTC)==2024 & ...
       abs(T.Distance_km-5)<1e-12;

Q = sortrows(T(keep,:),{'Site','Nominal_Hour_UTC','SourceRow'});

assert(height(Q)==16397, ...
    'Expected 16,397 combined 2024 holdout rows; found %d.',height(Q));

% Verify the holdout is exactly the intended two sites.
assert(isequal(sort(unique(Q.Site)),sort(["Baghdad";"Basrah"])), ...
    'Unexpected 2024 holdout site set.');

% -------------------------------------------------------------------------
% Recompute both manuscript policies independently.
metricsOriginal = evaluatePolicy(Q,original,sourceCfg);
metricsSelected = evaluatePolicy(Q,selected,sourceCfg);

Results = [metricsOriginal; metricsSelected];

% -------------------------------------------------------------------------
% Manuscript reference values.
Targets = table;
Targets.Policy = ["ORIGINAL_E10_R12_N2";"SELECTED_E6_R8_N2"];
Targets.ObservedRows = [16397;16397];
Targets.RFResidence_pct = [0.921;0.701];
Targets.SwitchesPer1000ContiguousTransitions = [4.081;3.109];
Targets.MeanPHYGoodput_Mbps = [994.071;995.484];
Targets.EffectivePacketAvailability_pct = [99.999954;99.999965];
Targets.MeanPacketOutageProbability = [4.581e-7;3.504e-7];
Targets.MeanConditionalLatency_ms = [0.015529;0.014695];

% Reference values are rounded. Compare at the manuscript precision.
Checks = table;
row = 0;
for i=1:height(Targets)
    row = row+1;
    Checks = [Checks; checkRow(Targets.Policy(i),"ObservedRows", ...
        Results.ObservedRows(i),Targets.ObservedRows(i),0)]; %#ok<AGROW>

    row = row+1;
    Checks = [Checks; checkRow(Targets.Policy(i),"RFResidence_pct", ...
        Results.RFResidence_pct(i),Targets.RFResidence_pct(i),5e-4)]; %#ok<AGROW>

    row = row+1;
    Checks = [Checks; checkRow(Targets.Policy(i),"SwitchesPer1000ContiguousTransitions", ...
        Results.SwitchesPer1000ContiguousTransitions(i), ...
        Targets.SwitchesPer1000ContiguousTransitions(i),5e-4)]; %#ok<AGROW>

    row = row+1;
    Checks = [Checks; checkRow(Targets.Policy(i),"MeanPHYGoodput_Mbps", ...
        Results.MeanPHYGoodput_Mbps(i),Targets.MeanPHYGoodput_Mbps(i),5e-4)]; %#ok<AGROW>

    row = row+1;
    Checks = [Checks; checkRow(Targets.Policy(i),"EffectivePacketAvailability_pct", ...
        Results.EffectivePacketAvailability_pct(i), ...
        Targets.EffectivePacketAvailability_pct(i),5e-7)]; %#ok<AGROW>

    row = row+1;
    Checks = [Checks; checkRow(Targets.Policy(i),"MeanPacketOutageProbability", ...
        Results.MeanPacketOutageProbability(i), ...
        Targets.MeanPacketOutageProbability(i),5e-11)]; %#ok<AGROW>

    row = row+1;
    Checks = [Checks; checkRow(Targets.Policy(i),"MeanConditionalLatency_ms", ...
        Results.MeanConditionalLatency_ms(i), ...
        Targets.MeanConditionalLatency_ms(i),5e-7)]; %#ok<AGROW>
end

% Derived headline comparisons from the paper.
switchReduction_pct = 100*( ...
    metricsOriginal.SwitchesPer1000ContiguousTransitions - ...
    metricsSelected.SwitchesPer1000ContiguousTransitions) / ...
    metricsOriginal.SwitchesPer1000ContiguousTransitions;

goodputGain_Mbps = metricsSelected.MeanPHYGoodput_Mbps - ...
    metricsOriginal.MeanPHYGoodput_Mbps;

goodputGain_pct = 100*goodputGain_Mbps / metricsOriginal.MeanPHYGoodput_Mbps;

packetOutageReduction_pct = 100*( ...
    metricsOriginal.MeanPacketOutageProbability - ...
    metricsSelected.MeanPacketOutageProbability) / ...
    metricsOriginal.MeanPacketOutageProbability;

Headline = table;
Headline.Metric = [ ...
    "Switch-rate reduction (%)"; ...
    "PHY-goodput gain (Mbps)"; ...
    "PHY-goodput gain (%)"; ...
    "Mean packet-outage reduction (%)"];
Headline.Recomputed = [ ...
    switchReduction_pct; ...
    goodputGain_Mbps; ...
    goodputGain_pct; ...
    packetOutageReduction_pct];
Headline.ReferenceApprox = [23.81;1.413;0.142;23.50];
Headline.AbsoluteDifference = abs(Headline.Recomputed-Headline.ReferenceApprox);

allPass = all(Checks.Pass);

% -------------------------------------------------------------------------
% Save outputs.
if ~isfolder(outDir), mkdir(outDir); end
resultsFile = fullfile(outDir,'VERIFY_2024_Recomputed.csv');
checksFile  = fullfile(outDir,'VERIFY_2024_Reference_Checks.csv');
headlineFile= fullfile(outDir,'VERIFY_2024_Headline_Comparison.csv');
reportFile  = fullfile(outDir,'VERIFY_2024_Report.txt');

writetable(Results,resultsFile);
writetable(Checks,checksFile);
writetable(Headline,headlineFile);

fid=fopen(reportFile,'w');
cleanup=onCleanup(@()fclose(fid)); %#ok<NASGU>
fprintf(fid,'2024 SELECTED-POLICY INDEPENDENT REPRODUCTION CHECK\n');
fprintf(fid,'===================================================\n\n');
fprintf(fid,'Input state: %s\n',stateFile);
fprintf(fid,'Input config: %s\n',configFile);
fprintf(fid,'Holdout: Baghdad + Basrah, 2024, 5 km\n');
fprintf(fid,'Rows: %d\n\n',height(Q));
fprintf(fid,'Selected policy: E6/R8/N2\n');
fprintf(fid,'Original comparator: E10/R12/N2\n');
fprintf(fid,'BLER slope: %.1f per dB\n',P.primaryBLERSlope_per_dB);
fprintf(fid,'Packet payload: %d bytes\n',P.packetPayload_bytes);
fprintf(fid,'Max attempts: %d\n\n',P.maxTransmissionAttempts);

for i=1:height(Results)
    fprintf(fid,'%s\n',Results.Policy(i));
    fprintf(fid,'  RF residence             : %.9f %%\n',Results.RFResidence_pct(i));
    fprintf(fid,'  Switches/1000 contiguous : %.9f\n', ...
        Results.SwitchesPer1000ContiguousTransitions(i));
    fprintf(fid,'  Mean PHY goodput         : %.9f Mbps\n',Results.MeanPHYGoodput_Mbps(i));
    fprintf(fid,'  Effective availability   : %.9f %%\n', ...
        Results.EffectivePacketAvailability_pct(i));
    fprintf(fid,'  Mean packet outage       : %.12g\n', ...
        Results.MeanPacketOutageProbability(i));
    fprintf(fid,'  Mean latency             : %.9f ms\n\n', ...
        Results.MeanConditionalLatency_ms(i));
end

fprintf(fid,'Headline reproduction:\n');
fprintf(fid,'  Switch-rate reduction    : %.6f %%\n',switchReduction_pct);
fprintf(fid,'  Goodput gain             : %.6f Mbps (%.6f %%)\n', ...
    goodputGain_Mbps,goodputGain_pct);
fprintf(fid,'  Packet-outage reduction  : %.6f %%\n\n',packetOutageReduction_pct);

if allPass
    fprintf(fid,'FINAL STATUS: PASS\n');
    fprintf(fid,'All 2024 metrics reproduce the manuscript reference values.\n');
else
    fprintf(fid,'FINAL STATUS: FAIL\n');
    fprintf(fid,'At least one 2024 metric differs beyond manuscript rounding tolerance.\n');
end

% -------------------------------------------------------------------------
% Console report.
fprintf('\nVERIFY 2024 SELECTED POLICY E6/R8/N2\n');
fprintf('Holdout rows                    : %d\n',height(Q));
fprintf('Sites / distance                : Baghdad + Basrah / 5 km\n');
fprintf('Policy selection rerun          : NO\n');
fprintf('2021--2023 data used            : NO\n');
fprintf('2024 policy replay              : YES\n\n');

fprintf('RECOMPUTED 2024 RESULTS\n');
disp(Results);

fprintf('REFERENCE-VALUE CHECKS\n');
disp(Checks);

fprintf('HEADLINE COMPARISON\n');
disp(Headline);

if allPass
    fprintf('PASS: independent replay reproduces the 2024 manuscript values.\n');
    fprintf('The E6/R8/N2 policy can now be carried unchanged into the 2025 holdout.\n\n');
else
    fprintf('FAIL: do NOT use the 2025 E6/R8/N2 extension yet.\n');
    fprintf('Resolve the mismatched 2024 metric(s) first.\n\n');
end

R=struct;
R.Results=Results;
R.Targets=Targets;
R.Checks=Checks;
R.Headline=Headline;
R.AllPass=allPass;
R.OutputFiles=struct('Results',resultsFile,'Checks',checksFile, ...
    'Headline',headlineFile,'Report',reportFile);
end

% =========================================================================
function S = evaluatePolicy(Q,p,sourceCfg)
[action,reset,switchEvent] = controllerVectors( ...
    Q,Q.FSO_LinkMargin_dB,Q.RF_SNR_dB,Q.RF_MCS_Index,p);

Perf = linkPerformance(action,Q.FSO_LinkMargin_dB,Q.RF_SNR_dB, ...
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
S.RFResidence_pct=100*mean(action==2);
S.Switches=nnz(switchEvent);
S.ContiguousTransitions=contiguous;
S.SwitchesPer1000ContiguousTransitions=1000*nnz(switchEvent)/contiguous;
S.MeanPHYGoodput_Mbps=mean(Perf.PHYGoodput_Mbps);
S.EffectivePacketAvailability_pct=100*(1-mean(Perf.PacketOutageProbability));
S.MeanPacketOutageProbability=mean(Perf.PacketOutageProbability);
S.MeanConditionalLatency_ms=mean(Perf.ConditionalLatency_ms,'omitnan');
S.P95ConditionalLatency_ms=pctl(Perf.ConditionalLatency_ms,95);
S.SelectedFSOBelow10dB_Hours=nnz(action==1 & Q.FSO_LinkMargin_dB<10);
end

% =========================================================================
function [action,reset,switchEvent] = controllerVectors(Q,mf,sr,mcs,p)
n=height(Q);
reset=segmentResetVector(Q,p.contiguousStep_hours);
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
function reset = segmentResetVector(Q,stepHours)
n=height(Q);
reset=true(n,1);
if n<=1, return; end

sameSite=Q.Site(2:end)==Q.Site(1:end-1);
sameDistance=Q.Distance_km(2:end)==Q.Distance_km(1:end-1);
sameStep=hours(Q.Nominal_Hour_UTC(2:end)-Q.Nominal_Hour_UTC(1:end-1))==stepHours;
reset(2:end)=~(sameSite & sameDistance & sameStep);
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
dt=datetime(s,'InputFormat','yyyy-MM-dd HH:mm:ss','TimeZone','UTC');
end

% =========================================================================
function T = checkRow(policy,metric,recomputed,referenceValue,tolerance)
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
