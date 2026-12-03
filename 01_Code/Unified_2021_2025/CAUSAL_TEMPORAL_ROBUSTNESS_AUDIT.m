function R = CAUSAL_TEMPORAL_ROBUSTNESS_AUDIT(state2024File,state2025File,outDir)
% CAUSAL_TEMPORAL_ROBUSTNESS_AUDIT
% Three holdout-only robustness checks that do not retune the controller:
%   1) causal delayed-input replay at 0--3 h;
%   2) one-factor severe-channel ablation on the 2024 holdout;
%   3) paired 168-h block-bootstrap intervals for holdout metrics.
%
% Delayed-input replay makes the control decision from the lagged FSO/RF
% state but evaluates delivery on the contemporaneous physical state. The
% first lag hours of every contiguous segment are excluded as warm-up.
%
% The stochastic audit uses a counter-based uint32 hash generator so that
% the supplied CSVs do not depend on MATLAB's platform RNG stream. These
% analyses remain conditional simulations, not field validation.

arguments
    state2024File (1,1) string
    state2025File (1,1) string
    outDir (1,1) string
end

assert(isfile(state2024File),'Missing 2021--2024 state file: %s',state2024File);
assert(isfile(state2025File),'Missing 2025 state file: %s',state2025File);
if ~isfolder(outDir), mkdir(outDir); end

Q24=loadHoldout(state2024File,2024);
Q25=loadHoldout(state2025File,2025);

Delay=[delayedTable(Q24,2024); delayedTable(Q25,2025)];
Ablation=channelAblation(Q24,500);
Bootstrap=[blockBootstrap(Q24,2024,2000); blockBootstrap(Q25,2025,2000)];

% Regression and directional checks.
checkNear(Delay,2024,0,'RFResidence_pct',0.701347807526,5e-9);
checkNear(Delay,2025,0,'SwitchesPer1000',7.76141294384,5e-9);
assert(Delay.PhysicalAvailability_pct(Delay.Year==2024 & Delay.InputDelay_hours==1)<100, ...
    'The 2024 one-hour delayed replay did not expose the expected causal stress.');
assert(Delay.PhysicalAvailability_pct(Delay.Year==2025 & Delay.InputDelay_hours==1)<100, ...
    'The 2025 one-hour delayed replay did not expose the expected causal stress.');
joint=Ablation.Case=="JOINT_SEVERE";
nominal=Ablation.Case=="NOMINAL";
assert(Ablation.Mean_PhysicalAvailability_pct(joint)< ...
    Ablation.Mean_PhysicalAvailability_pct(nominal), ...
    'Joint severe channel stress must degrade physical availability.');
for yy=[2024 2025]
    b=Bootstrap.Year==yy & Bootstrap.Metric=="SwitchReduction_pct";
    assert(nnz(b)==1 && Bootstrap.CI025(b)>0 && ...
        Bootstrap.CI025(b)<=Bootstrap.Estimate(b) && ...
        Bootstrap.CI975(b)>=Bootstrap.Estimate(b), ...
        'Block-bootstrap switch-reduction audit failed for %d.',yy);
end

delayFile=fullfile(outDir,'Delayed_Input_Holdout_Replay.csv');
ablationFile=fullfile(outDir,'Severe_Channel_OneFactor_Ablation.csv');
bootstrapFile=fullfile(outDir,'Holdout_WeeklyBlock_Bootstrap.csv');
writetable(Delay,delayFile);
writetable(Ablation,ablationFile);
writetable(Bootstrap,bootstrapFile);

fprintf('\nCAUSAL AND TEMPORAL ROBUSTNESS AUDIT: PASS\n');
fprintf('Delayed-input rows             : %d\n',height(Delay));
fprintf('One-factor ablation cases      : %d\n',height(Ablation));
fprintf('Weekly-block interval rows     : %d\n',height(Bootstrap));
fprintf('Outputs                        : %s\n\n',outDir);

R=struct('DelayedInput',Delay,'OneFactorAblation',Ablation, ...
    'WeeklyBlockBootstrap',Bootstrap,'Status','PASS', ...
    'OutputFiles',string({delayFile;ablationFile;bootstrapFile}));
end

% =========================================================================
function Q=loadHoldout(file,yy)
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
function T=delayedTable(Q,yy)
rows=cell(4,1);
for lag=0:3
    [S,warmup]=delayedReplay(Q,lag);
    rows{lag+1}=struct2table(S);
    rows{lag+1}.Year=yy;
    rows{lag+1}.InputDelay_hours=lag;
    rows{lag+1}.WarmupRowsExcluded=warmup;
    rows{lag+1}.Interpretation= ...
        "decision uses lagged FSO/RF state; service is evaluated on the contemporaneous state";
end
T=vertcat(rows{:});
T=movevars(T,{'Year','InputDelay_hours','WarmupRowsExcluded'},'Before',1);
end

% =========================================================================
function [S,warmup]=delayedReplay(Q,lag)
reset=segmentResetVector(Q);
segment=cumsum(reset);
currentRows=[]; sourceRows=[];
for s=unique(segment)'
    r=find(segment==s);
    if numel(r)<=lag, continue; end
    if lag==0
        currentRows=[currentRows;r]; %#ok<AGROW>
        sourceRows=[sourceRows;r]; %#ok<AGROW>
    else
        currentRows=[currentRows;r(lag+1:end)]; %#ok<AGROW>
        sourceRows=[sourceRows;r(1:end-lag)]; %#ok<AGROW>
    end
end
Current=Q(currentRows,:); Delayed=Q(sourceRows,:);
evalReset=segmentResetVector(Current);
[action,switchEvent]=controllerVectors(Delayed.FSO_LinkMargin_dB, ...
    Delayed.RF_SNR_dB,Delayed.RF_MCS_Index,evalReset,6,8,2);
P=rowPerformance(action,Current.FSO_LinkMargin_dB,Current.RF_SNR_dB, ...
    Delayed.RF_MCSRequiredSNR_dB,Delayed.RF_NominalRate_Mbps);
S=summarize(action,evalReset,switchEvent,P);
warmup=height(Q)-height(Current);
end

% =========================================================================
function A=channelAblation(Q,nMC)
n=height(Q); reset=segmentResetVector(Q);
baseMargin=Q.FSO_LinkMargin_dB; baseSNR=Q.RF_SNR_dB;
[alpha,beta,sigmaR2]=gammaGammaParameters(5e-15,1.55e-6,5000);
beamRadius=0.0025*5000/2; sigmaTheta=250e-6; K=1;
cases=["NOMINAL";"TURBULENCE_ONLY";"POINTING_ONLY"; ...
    "RF_RICIAN_ONLY";"JOINT_SEVERE"];
metricNames=["PhysicalAvailability_pct","EffectivePacketAvailability_pct", ...
    "RFResidence_pct","SwitchesPer1000","MeanPHYGoodput_Mbps", ...
    "MeanPacketOutageProbability"];
values=cell(numel(cases),1);
values{1}=zeros(1,numel(metricNames));

[mcs0,req0,rate0]=mapMCS(baseSNR);
[a0,sw0]=controllerVectors(baseMargin,baseSNR,mcs0,reset,6,8,2);
p0=rowPerformance(a0,baseMargin,baseSNR,req0,rate0);
s0=summarize(a0,reset,sw0,p0);
values{1}(1,:)=metricsVector(s0,metricNames);
for c=2:numel(cases), values{c}=zeros(nMC,numel(metricNames)); end

for j=1:nMC
    offset=uint64(20260926)+uint64(j-1)*uint64(6*n);
    u1=counterUniform(n,offset);
    u2=counterUniform(n,offset+uint64(n));
    z1=sqrt(2)*erfinv(2*counterUniform(n,offset+uint64(2*n))-1);
    z2=sqrt(2)*erfinv(2*counterUniform(n,offset+uint64(3*n))-1);
    z3=sqrt(2)*erfinv(2*counterUniform(n,offset+uint64(4*n))-1);
    z4=sqrt(2)*erfinv(2*counterUniform(n,offset+uint64(5*n))-1);
    turbulence=max(gammaincinv(u1,alpha)/alpha .* ...
        gammaincinv(u2,beta)/beta,realmin);
    radial=5000*sigmaTheta*sqrt(z1.^2+z2.^2);
    pointing=max(exp(-2*radial.^2/beamRadius^2),realmin);
    h=sqrt(K/(K+1))+sqrt(1/(2*(K+1)))*(z3+1i*z4);
    rfGain=max(abs(h).^2,realmin);
    fsoDelta={10*log10(turbulence),10*log10(pointing),zeros(n,1), ...
        10*log10(turbulence)+10*log10(pointing)};
    rfDelta={zeros(n,1),zeros(n,1),10*log10(rfGain),10*log10(rfGain)};
    for c=2:numel(cases)
        margin=baseMargin+fsoDelta{c-1}; snr=baseSNR+rfDelta{c-1};
        [mcs,req,rate]=mapMCS(snr);
        [action,sw]=controllerVectors(margin,snr,mcs,reset,6,8,2);
        P=rowPerformance(action,margin,snr,req,rate);
        S=summarize(action,reset,sw,P);
        values{c}(j,:)=metricsVector(S,metricNames);
    end
end

A=table; A.Case=cases; A.Year=repmat(2024,numel(cases),1);
A.ObservedRowsPerRealization=repmat(n,numel(cases),1);
A.Realizations=[1;repmat(nMC,numel(cases)-1,1)];
A.Cn2_m_neg2over3=[0;5e-15;0;0;5e-15];
A.PointingJitter_urad=[0;0;250;0;250];
A.RicianK_dB=[Inf;Inf;Inf;0;0];
A.RytovVariance=[0;sigmaR2;0;0;sigmaR2];
for k=1:numel(metricNames)
    meanValue=zeros(numel(cases),1); low=zeros(numel(cases),1); high=zeros(numel(cases),1);
    for c=1:numel(cases)
        x=values{c}(:,k); meanValue(c)=mean(x);
        low(c)=pctl(x,2.5); high(c)=pctl(x,97.5);
    end
    A.(char("Mean_"+metricNames(k)))=meanValue;
    A.(char("CI025_"+metricNames(k)))=low;
    A.(char("CI975_"+metricNames(k)))=high;
end
end

% =========================================================================
function B=blockBootstrap(Q,yy,nBoot)
[selAction,reset,selSwitch,selPerf]=baseReplay(Q,6,8,2);
[~,~,refSwitch,refPerf]=baseReplay(Q,10,12,2);
week=floor((day(Q.Nominal_Hour_UTC,'dayofyear')-1)/7);
[G,siteGroup,weekGroup]=findgroups(Q.Site,week);
sumBy=@(x) splitapply(@sum,x,G);
Blocks=table(siteGroup,weekGroup,sumBy(ones(height(Q),1)), ...
    sumBy(~reset),sumBy(selAction==2),sumBy(selSwitch),sumBy(refSwitch), ...
    sumBy(selPerf.PHYGoodput_Mbps),sumBy(refPerf.PHYGoodput_Mbps), ...
    sumBy(selPerf.PacketOutageProbability), ...
    'VariableNames',{'Site','Block','Rows','Contig','SelRF','SelSwitch', ...
    'RefSwitch','SelGoodput','RefGoodput','SelPout'});
metricNames=["Selected_RFResidence_pct","Selected_SwitchesPer1000", ...
    "Reference_SwitchesPer1000","SwitchReduction_pct", ...
    "Selected_PHYGoodput_Mbps","GoodputGain_pct", ...
    "Selected_MeanPacketOutageProbability"];
point=bootstrapMetrics(Blocks);
rep=zeros(nBoot,numel(metricNames)); sites=["Baghdad";"Basrah"];
for b=1:nBoot
    sampled=Blocks([],:);
    for s=1:numel(sites)
        rows=find(Blocks.Site==sites(s));
        u=counterUniform(numel(rows),uint64(917531+(b-1)*4096+(s-1)*1024));
        pick=floor(u*numel(rows))+1;
        sampled=[sampled;Blocks(rows(pick),:)]; %#ok<AGROW>
    end
    rep(b,:)=bootstrapMetrics(sampled);
end
B=table; B.Year=repmat(yy,numel(metricNames),1);
B.BlockLength_hours=repmat(168,numel(metricNames),1);
B.BootstrapReplicates=repmat(nBoot,numel(metricNames),1);
B.Metric=metricNames'; B.Estimate=point';
B.CI025=zeros(numel(metricNames),1); B.CI975=zeros(numel(metricNames),1);
for k=1:numel(metricNames)
    B.CI025(k)=pctl(rep(:,k),2.5); B.CI975(k)=pctl(rep(:,k),97.5);
end
B.Scope=repmat("calendar-week cluster bootstrap of observed holdout contributions", ...
    numel(metricNames),1);
end

% =========================================================================
function [action,reset,switchEvent,P]=baseReplay(Q,exitMargin,reentryMargin,confirmation)
reset=segmentResetVector(Q);
[action,switchEvent]=controllerVectors(Q.FSO_LinkMargin_dB,Q.RF_SNR_dB, ...
    Q.RF_MCS_Index,reset,exitMargin,reentryMargin,confirmation);
P=rowPerformance(action,Q.FSO_LinkMargin_dB,Q.RF_SNR_dB, ...
    Q.RF_MCSRequiredSNR_dB,Q.RF_NominalRate_Mbps);
end

% =========================================================================
function v=bootstrapMetrics(B)
selSwitch=1000*sum(B.SelSwitch)/sum(B.Contig);
refSwitch=1000*sum(B.RefSwitch)/sum(B.Contig);
selGoodput=sum(B.SelGoodput)/sum(B.Rows);
refGoodput=sum(B.RefGoodput)/sum(B.Rows);
v=[100*sum(B.SelRF)/sum(B.Rows),selSwitch,refSwitch, ...
    100*(refSwitch-selSwitch)/refSwitch,selGoodput, ...
    100*(selGoodput-refGoodput)/refGoodput,sum(B.SelPout)/sum(B.Rows)];
end

% =========================================================================
function [action,switchEvent]=controllerVectors(margin,rfSNR,mcs,reset,exitMargin,reentryMargin,confirmation)
n=numel(margin); action=zeros(n,1); switchEvent=false(n,1);
previous=0; counter=0;
for i=1:n
    fu=margin(i)>=0; fr=margin(i)>=exitMargin; fe=margin(i)>=reentryMargin;
    ru=rfSNR(i)>=10 && mcs(i)>=0;
    if reset(i)
        counter=0; current=initialAction(fr,fu,ru);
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
                    counter=0; if fu, current=1; else, current=3; end
                elseif fe
                    counter=counter+1;
                    if counter>=confirmation
                        current=1; counter=0;
                    else, current=2;
                    end
                else
                    counter=0; current=2;
                end
            case 3
                counter=0; current=initialAction(fr,fu,ru);
            otherwise
                error('Unexpected controller state.');
        end
        switchEvent(i)=current~=previous;
    end
    action(i)=current; previous=current;
end
end

% =========================================================================
function a=initialAction(fsoRobust,fsoUsable,rfUsable)
if fsoRobust, a=1;
elseif rfUsable, a=2;
elseif fsoUsable, a=1;
else, a=3;
end
end

% =========================================================================
function reset=segmentResetVector(Q)
n=height(Q); reset=true(n,1);
if n<=1, return; end
sameSite=Q.Site(2:end)==Q.Site(1:end-1);
sameDistance=Q.Distance_km(2:end)==Q.Distance_km(1:end-1);
sameStep=hours(Q.Nominal_Hour_UTC(2:end)-Q.Nominal_Hour_UTC(1:end-1))==1;
sameYear=year(Q.Nominal_Hour_UTC(2:end))==year(Q.Nominal_Hour_UTC(1:end-1));
reset(2:end)=~(sameSite & sameDistance & sameStep & sameYear);
end

% =========================================================================
function P=rowPerformance(action,actualMargin,actualRFSNR,selectedRequired,selectedRate)
bits=12000; gammaRef=erfcinv(2e-3)^2;
ber=0.5*erfc(sqrt(gammaRef*10.^(actualMargin/10)));
ber=min(max(ber,0),0.5);
fsoBLER=-expm1(bits*log1p(-ber)); fsoBLER=min(max(fsoBLER,0),1);
rfBLER=1./(1+9*exp(1.2*(actualRFSNR-selectedRequired)));
rfBLER(~isfinite(selectedRequired))=1; rfBLER=min(max(rfBLER,0),1);
fso=action==1; rf=action==2;
fsoService=fso & actualMargin>=0;
rfService=rf & actualRFSNR>=10 & isfinite(selectedRequired) & ...
    actualRFSNR>=selectedRequired;
service=fsoService|rfService;
bler=ones(numel(action),1); rate=zeros(numel(action),1);
bler(fsoService)=fsoBLER(fsoService); rate(fsoService)=1000;
bler(rfService)=rfBLER(rfService); rate(rfService)=selectedRate(rfService);
P=struct('Service',service,'SelectedBLER',bler, ...
    'PacketOutageProbability',bler.^4,'PHYGoodput_Mbps',rate.*(1-bler));
end

% =========================================================================
function S=summarize(action,reset,switchEvent,P)
n=numel(action); S=struct;
S.ObservedRows=n;
S.PhysicalOutageHours=nnz(~P.Service);
S.PhysicalAvailability_pct=100*mean(P.Service);
S.RFResidence_pct=100*mean(action==2);
S.SwitchesPer1000=1000*nnz(switchEvent)/max(nnz(~reset),1);
S.MeanPHYGoodput_Mbps=mean(P.PHYGoodput_Mbps);
S.MeanPacketOutageProbability=mean(P.PacketOutageProbability);
S.EffectivePacketAvailability_pct=100*(1-S.MeanPacketOutageProbability);
end

% =========================================================================
function v=metricsVector(S,names)
v=zeros(1,numel(names));
for k=1:numel(names), v(k)=S.(char(names(k))); end
end

% =========================================================================
function [idx,required,rate]=mapMCS(snr)
se=[0.2344;0.3770;0.6016;0.8770;1.1758;1.4766;1.6953;1.9141; ...
    2.1602;2.4063;2.5703;2.7305;3.0293;3.3223;3.6094;3.9023; ...
    4.2129;4.5234;4.8164;5.1152;5.3320;5.5547;5.8906;6.2266; ...
    6.5703;6.9141;7.1602;7.4063];
threshold=10*log10(2.^se-1)+3;
idx=-ones(numel(snr),1); required=nan(numel(snr),1); rate=zeros(numel(snr),1);
service=snr>=10;
for k=1:numel(se)
    use=service & snr>=threshold(k);
    idx(use)=k-1; required(use)=threshold(k); rate(use)=100*se(k);
end
end

% =========================================================================
function [alpha,beta,sigmaR2]=gammaGammaParameters(Cn2,lambda,L)
k=2*pi/lambda;
sigmaR2=1.23*Cn2*k^(7/6)*L^(11/6);
alpha=(exp(0.49*sigmaR2/(1+1.11*sigmaR2^(6/5))^(7/6))-1)^-1;
beta=(exp(0.51*sigmaR2/(1+0.69*sigmaR2^(6/5))^(5/6))-1)^-1;
end

% =========================================================================
function u=counterUniform(n,base)
modulus=uint64(4294967296);
x=uint32(mod(uint64((1:n)')+uint64(base),modulus));
x=bitxor(x,bitshift(x,-16));
x=uint32(mod(uint64(x).*uint64(2246822519),modulus));
x=bitxor(x,bitshift(x,-13));
x=uint32(mod(uint64(x).*uint64(3266489917),modulus));
x=bitxor(x,bitshift(x,-16));
u=(double(x)+0.5)/4294967296;
end

% =========================================================================
function q=pctl(x,p)
x=sort(x(isfinite(x))); n=numel(x);
if n==0, q=NaN; return; end
if n==1, q=x; return; end
r=1+(n-1)*p/100; lo=floor(r); hi=ceil(r);
if lo==hi, q=x(lo); else, q=x(lo)+(r-lo)*(x(hi)-x(lo)); end
end

% =========================================================================
function checkNear(T,yy,lag,name,expected,tol)
row=T.Year==yy & T.InputDelay_hours==lag;
x=T.(char(name));
assert(nnz(row)==1 && abs(x(row)-expected)<=tol, ...
    'Regression mismatch for %d lag %d %s.',yy,lag,name);
end

% =========================================================================
function t=normalizeTime(x)
if isdatetime(x), t=x;
elseif isnumeric(x), t=datetime(x,'ConvertFrom','datenum');
else
    s=string(x); formats=["yyyy-MM-dd HH:mm:ss","dd-MMM-yyyy HH:mm:ss", ...
        "yyyy-MM-dd'T'HH:mm:ss","MM/dd/yyyy HH:mm:ss"];
    t=NaT(size(s));
    for f=formats
        missing=isnat(t);
        if ~any(missing), break; end
        try, t(missing)=datetime(s(missing),'InputFormat',f); catch, end
    end
    if any(isnat(t)), t(isnat(t))=datetime(s(isnat(t))); end
end
if isempty(t.TimeZone), t.TimeZone='UTC'; else, t.TimeZone='UTC'; end
end
