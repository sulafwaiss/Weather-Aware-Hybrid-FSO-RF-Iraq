function R = POLICY_ENDPOINT_RELIABILITY_AUDIT(state2024File,state2025File,outDir)
% POLICY_ENDPOINT_RELIABILITY_AUDIT
% Replays two development-selected Pareto endpoints, the selected knee, and
% the original reference on the 2024 and 2025 retrospective holdouts.
% It also reports row-wise analytical packet-reliability qualification.
%
% This audit does not reselect a policy on either holdout.  The additional
% comparators were identified from the frozen 2021--2023 development table:
%   E6/R8/N1  : minimum-RF / maximum-goodput Pareto endpoint
%   E6/R10/N3 : minimum-switch Pareto endpoint

% The packet quantities are analytical comparison metrics, not measured
% receiver curves or deployment-level reliability guarantees.

arguments
    state2024File (1,1) string
    state2025File (1,1) string
    outDir (1,1) string
end

assert(isfile(state2024File),'Missing 2021--2024 state file: %s',state2024File);
assert(isfile(state2025File),'Missing 2025 state file: %s',state2025File);
if ~isfolder(outDir), mkdir(outDir); end

Q24 = loadHoldout(state2024File,2024);
Q25 = loadHoldout(state2025File,2025);

P(1) = makePolicy("SELECTED_KNEE_E6_R8_N2",6,8,2);
P(2) = makePolicy("MIN_RF_PARETO_E6_R8_N1",6,8,1);
P(3) = makePolicy("MIN_SWITCH_PARETO_E6_R10_N3",6,10,3);
P(4) = makePolicy("ORIGINAL_REFERENCE_E10_R12_N2",10,12,2);

rows = cell(2*numel(P),1);
k = 0;
for yy = [2024 2025]
    if yy==2024, Q=Q24; else, Q=Q25; end
    for j=1:numel(P)
        k=k+1;
        rows{k}=evaluatePolicy(Q,yy,P(j));
    end
end
T = vertcat(rows{:});

% Regression checks against the manuscript-rounded selected/reference values.
checkMetric(T,2024,"SELECTED_KNEE_E6_R8_N2", ...
    "RFResidence_pct",0.701348,5e-6);
checkMetric(T,2024,"SELECTED_KNEE_E6_R8_N2", ...
    "SwitchesPer1000",3.109211,5e-6);
checkMetric(T,2024,"SELECTED_KNEE_E6_R8_N2", ...
    "MeanPHYGoodput_Mbps",995.483798,5e-6);
checkMetric(T,2024,"ORIGINAL_REFERENCE_E10_R12_N2", ...
    "MeanPacketOutageProbability",4.580648e-7,5e-13);
checkMetric(T,2025,"SELECTED_KNEE_E6_R8_N2", ...
    "RFResidence_pct",1.853618,5e-6);
checkMetric(T,2025,"SELECTED_KNEE_E6_R8_N2", ...
    "SwitchesPer1000",7.761413,5e-6);
checkMetric(T,2025,"SELECTED_KNEE_E6_R8_N2", ...
    "MeanPHYGoodput_Mbps",988.059184,5e-6);
checkMetric(T,2025,"ORIGINAL_REFERENCE_E10_R12_N2", ...
    "MeanPacketOutageProbability",1.156342e-6,5e-12);

% Explicitly preserve the physical-usability versus packet-reliability split.
b0 = fsoPacketBLER(0,1e-3,12000);
assert(b0>0.99999 && b0<1,'Zero-margin FSO packet-BLER audit failed.');
assert(b0^4>0.9999,'Zero-margin four-attempt outage audit failed.');

outFile = fullfile(outDir,'Policy_Endpoint_Holdout_Comparison.csv');
writetable(T,outFile);

fprintf('\nPOLICY ENDPOINT AND RELIABILITY AUDIT: PASS\n');
fprintf('2024 rows: %d | 2025 rows: %d\n',height(Q24),height(Q25));
fprintf('Zero-margin FSO packet BLER: %.9f\n',b0);
fprintf('Output: %s\n\n',outFile);

R=struct('Table',T,'OutputFile',outFile,'ZeroMarginFSOPacketBLER',b0, ...
    'Status','PASS');
end

% =========================================================================
function Q = loadHoldout(file,yy)
opts=detectImportOptions(file,'VariableNamingRule','preserve');
required=["Nominal_Hour_UTC","Site","SourceRow","Distance_km", ...
    "FSO_LinkMargin_dB","RF_SNR_dB","RF_MCS_Index", ...
    "RF_MCSRequiredSNR_dB","RF_NominalRate_Mbps"];
assert(all(ismember(required,string(opts.VariableNames))), ...
    'State file is missing required variables.');
opts.SelectedVariableNames=cellstr(required);
Q=readtable(file,opts);
Q.Site=string(Q.Site);
Q.Nominal_Hour_UTC=normalizeTime(Q.Nominal_Hour_UTC);
keep=ismember(Q.Site,["Baghdad";"Basrah"]) & Q.Distance_km==5 & ...
    year(Q.Nominal_Hour_UTC)==yy;
Q=sortrows(Q(keep,:),{'Site','Nominal_Hour_UTC','SourceRow'});
assert(~isempty(Q),'No holdout rows found for %d.',yy);
end

% =========================================================================
function p = makePolicy(name,exitMargin,reentryMargin,confirmation)
p=struct;
p.name=string(name);
p.fsoUsableMargin_dB=0;
p.fsoExitMargin_dB=exitMargin;
p.fsoReentryMargin_dB=reentryMargin;
p.rfServiceFloorSNR_dB=10;
p.reentryConsecutiveHours=confirmation;
p.contiguousStep_hours=1;
p.packetPayload_bytes=1500;
p.maxTransmissionAttempts=4;
p.retransmissionFeedback_ms=4;
p.fsoReferenceBER=1e-3;
p.primaryBLERSlope_per_dB=1.2;
end

% =========================================================================
function S = evaluatePolicy(Q,yy,p)
[action,reset,switchEvent]=controllerVectors(Q,p);
Perf=linkPerformance(action,Q,p);
n=height(Q);
fso=action==1;
packetOut=Perf.PacketOutageProbability;

S=table;
S.Year=yy;
S.Policy=p.name;
S.Exit_dB=p.fsoExitMargin_dB;
S.Reentry_dB=p.fsoReentryMargin_dB;
S.Confirmation_h=p.reentryConsecutiveHours;
S.ObservedRows=n;
S.OutageHours=nnz(action==3);
S.RFResidence_pct=100*nnz(action==2)/n;
S.SwitchesPer1000=1000*nnz(switchEvent)/max(nnz(~reset),1);
S.MeanPHYGoodput_Mbps=mean(Perf.PHYGoodput_Mbps);
S.EffectivePacketAvailability_pct=100*(1-mean(packetOut));
S.MeanPacketOutageProbability=mean(packetOut);
S.MeanConditionalDelayProxy_ms=mean(Perf.ConditionalDelayProxy_ms,'omitnan');
S.ReliabilityQualified_1e3_pct=100*mean(packetOut<=1e-3);
S.ReliabilityQualified_1e5_pct=100*mean(packetOut<=1e-5);
S.ReliabilityQualified_1e6_pct=100*mean(packetOut<=1e-6);
S.MinimumSelectedFSOMargin_dB=min(Q.FSO_LinkMargin_dB(fso));
end

% =========================================================================
function [action,reset,switchEvent] = controllerVectors(Q,p)
n=height(Q);
reset=segmentResetVector(Q,p.contiguousStep_hours);
action=zeros(n,1);
switchEvent=false(n,1);
counter=0;
previous=0;

for i=1:n
    margin=Q.FSO_LinkMargin_dB(i);
    fsoUsable=margin>=p.fsoUsableMargin_dB;
    fsoRobust=margin>=p.fsoExitMargin_dB;
    fsoReentry=margin>=p.fsoReentryMargin_dB;
    rfUsable=Q.RF_SNR_dB(i)>=p.rfServiceFloorSNR_dB && Q.RF_MCS_Index(i)>=0;

    if reset(i)
        counter=0;
        current=initialActionCode(fsoRobust,fsoUsable,rfUsable);
    else
        switch previous
            case 1
                counter=0;
                if ~fsoRobust && rfUsable
                    current=2;
                elseif fsoUsable
                    current=1;
                elseif rfUsable
                    current=2;
                else
                    current=3;
                end
            case 2
                if ~rfUsable
                    counter=0;
                    if fsoUsable, current=1; else, current=3; end
                elseif fsoReentry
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
                if fsoRobust
                    current=1;
                elseif rfUsable
                    current=2;
                elseif fsoUsable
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
sameYear=year(Q.Nominal_Hour_UTC(2:end))==year(Q.Nominal_Hour_UTC(1:end-1));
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
function Perf = linkPerformance(action,Q,p)
n=numel(action);
packetBits=8*p.packetPayload_bytes;
fsoBLER=fsoPacketBLER(Q.FSO_LinkMargin_dB,p.fsoReferenceBER,packetBits);
rfCurve=rfBLER(Q.RF_SNR_dB,Q.RF_MCSRequiredSNR_dB,p.primaryBLERSlope_per_dB);
rfCurve(~isfinite(Q.RF_MCSRequiredSNR_dB))=1;

bler=ones(n,1);
nominal=zeros(n,1);
fso=action==1;
rf=action==2;
service=fso|rf;
bler(fso)=fsoBLER(fso);
nominal(fso)=1000;
bler(rf)=rfCurve(rf);
nominal(rf)=Q.RF_NominalRate_Mbps(rf);
bler=min(max(bler,0),1);

[delivery,conditionalAttempts]=deliveryModel(bler,p.maxTransmissionAttempts);
packetOutage=1-delivery;
goodput=nominal.*(1-bler);
serialization=packetBits./max(nominal*1e6,realmin)*1e3;
delay=conditionalAttempts.*serialization + ...
    (conditionalAttempts-1)*p.retransmissionFeedback_ms;
delay(~service)=NaN;

Perf=struct('SelectedBLER',bler,'PHYGoodput_Mbps',goodput, ...
    'PacketOutageProbability',packetOutage, ...
    'ConditionalDelayProxy_ms',delay);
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
function checkMetric(T,yy,policy,field,target,tol)
row=T.Year==yy & T.Policy==policy;
assert(nnz(row)==1,'Regression row not unique.');
value=T.(char(field))(row);
assert(abs(value-target)<=tol, ...
    '%d %s %s regression failed: %.12g versus %.12g.', ...
    yy,policy,field,value,target);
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
        dt(mask)=datetime(s(mask),'InputFormat',formats{k},'TimeZone','UTC');
    catch
    end
end
assert(~any(isnat(dt)),'Could not parse one or more timestamps.');
end
