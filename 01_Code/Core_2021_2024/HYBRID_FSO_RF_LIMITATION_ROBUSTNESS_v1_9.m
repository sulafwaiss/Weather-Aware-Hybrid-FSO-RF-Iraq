function R = HYBRID_FSO_RF_LIMITATION_ROBUSTNESS_v1_9(mode,state1kmFile,era5DailyFile,gaugeDir,outDir)
% HYBRID_FSO_RF_LIMITATION_ROBUSTNESS_v1_9
% Limitation-focused validation and stress tests for the Iraqi Hybrid FSO/RF study.
% MATLAB R2024a, base MATLAB.
%
% MODES
%   R = HYBRID_FSO_RF_LIMITATION_ROBUSTNESS_v1_9('selftest');
%   R = HYBRID_FSO_RF_LIMITATION_ROBUSTNESS_v1_9('run', ...
%       'Hybrid_v1_4_CommonHourly_State_1km.csv', ...
%       'Iraqi_ERA5_Daily_Rain_Summary_2021_2024.csv', ...
%       'E:\Paper_20', ...
%       'limitation_robustness_v1_9_results');
%
% REQUIRED GAUGE FILES IN gaugeDir
%   Baghdad.xlsx, Basra.xlsx, Mosul.xlsx, Anbar.xlsx, Al-Muthanna.xlsx
%
% OUTPUTS
%   Hybrid_v1_9_ERA5_Gauge_Validation.csv
%   Hybrid_v1_9_Visibility_UpperLimit_Sensitivity.csv
%   Hybrid_v1_9_RF_AddedLoss_Sensitivity.csv
%
% SCIENTIFIC BOUNDARIES
% - Gauge comparison is a DAILY-SCALE cross-check. It does not validate sub-hour
%   convective peaks or the final NOAA-site ERA5 interpolation point.
% - Visibility upper-limit values are counterfactually assigned 10, 15, 20, or
%   30 km only on rows already flagged as Potential_UpperLimit_Cluster.
% - RF added-loss values 0, 3, and 6 dB are deterministic link-margin stress
%   tests; they are not a stochastic fading, blockage, or interference model.

if nargin<1 || isempty(mode), mode='selftest'; end
if nargin<2, state1kmFile=''; end
if nargin<3, era5DailyFile=''; end
if nargin<4, gaugeDir=''; end
if nargin<5 || isempty(outDir), outDir='limitation_robustness_v1_9_results'; end
mode=lower(string(mode));

cfg=config();
switch mode
    case "selftest"
        R=selftest(cfg);
    case "run"
        if strlength(string(state1kmFile))==0 || strlength(string(era5DailyFile))==0 || strlength(string(gaugeDir))==0
            error('run requires state1kmFile, era5DailyFile, and gaugeDir.');
        end
        if ~isfolder(outDir), mkdir(outDir); end
        R=runAll(cfg,state1kmFile,era5DailyFile,gaugeDir,outDir);
    otherwise
        error('Use selftest or run.');
end
end

% -------------------------------------------------------------------------
function cfg=config()
cfg.version='v1.9';
cfg.expectedRows=78838;
cfg.distances=[0.5 1 2 3 5];
cfg.dynamicSites=["Baghdad";"Basrah"];
cfg.clusterVisibility_km=[10 15 20 30];
cfg.rfAddedLoss_dB=[0 3 6];

cfg.fso.lambda_um=1.55;
cfg.fso.Pt_dBm=15;
cfg.fso.divergence_rad=2.5e-3;
cfg.fso.rxApertureDiameter_m=0.20;
cfg.fso.sensitivity_dBm=-51.25;
cfg.fso.visibility5to2=1.31;

cfg.rf.fc_GHz=28;
cfg.rf.Pt_dBm=30;
cfg.rf.Gt_dBi=20;
cfg.rf.Gr_dBi=16.5;
cfg.rf.frontEndLoss_dB=2;
cfg.rf.gasGamma_dB_km=0.10541224944920777;
cfg.rf.noise_dBm=-86;
cfg.rf.serviceFloor_dB=10;
cfg.rf.mcsGap_dB=3;
cfg.rf.bandwidth_MHz=100;

cfg.policy.fsoUsable=0;
cfg.policy.fsoExit=10;
cfg.policy.fsoReentry=12;
cfg.policy.reentryHours=2;

% TS 38.214 Table 5.1.3.1-2 non-reserved MCS 0--27 spectral efficiencies.
cfg.mcsEta=[0.2344 0.3770 0.6016 0.8770 1.1758 1.4766 1.6953 1.9141 ...
    2.1602 2.4063 2.5703 2.7305 3.0293 3.3223 3.6094 3.9023 ...
    4.2129 4.5234 4.8164 5.1152 5.3320 5.5547 5.8906 6.2266 ...
    6.5703 6.9141 7.1602 7.4063]';
end

% -------------------------------------------------------------------------
function R=selftest(cfg)
eta=cfg.mcsEta;
req=10*log10(2.^eta-1)+cfg.rf.mcsGap_dB;
assert(numel(eta)==28 && abs(eta(end)-7.4063)<1e-12);
assert(req(end)<29.1 && req(end)>29.0,'MCS threshold regression failed.');

v=[10;15;20;30]; g=fsoGamma(v,cfg);
assert(all(isfinite(g)) && all(diff(g)<0),'Visibility sensitivity regression failed.');

fprintf('\nHYBRID FSO/RF LIMITATION ROBUSTNESS %s SELFTEST\n',cfg.version);
fprintf('Visibility cluster assignments : %s km\n',strjoin(string(cfg.clusterVisibility_km),', '));
fprintf('RF added-loss stress values    : %s dB\n',strjoin(string(cfg.rfAddedLoss_dB),', '));
fprintf('PASS: MCS table, FSO visibility transform, and configuration checks.\n\n');
R=struct('Config',cfg,'Status','PASS');
end

% -------------------------------------------------------------------------
function R=runAll(cfg,state1kmFile,era5DailyFile,gaugeDir,outDir)
T=readtable(state1kmFile,'VariableNamingRule','preserve');
if height(T)~=cfg.expectedRows
    error('Expected %d synchronized rows, found %d.',cfg.expectedRows,height(T));
end
T.Nominal_Hour_UTC=parseUTC(T.Nominal_Hour_UTC);
T.Site=string(T.Site);
T.Potential_UpperLimit_Cluster=toLogical(T.Potential_UpperLimit_Cluster);

V=visibilitySensitivity(T,cfg);
RF=rfLossSensitivity(T,cfg);
G=rainGaugeValidation(era5DailyFile,gaugeDir,cfg);

vFile=fullfile(outDir,'Hybrid_v1_9_Visibility_UpperLimit_Sensitivity.csv');
rFile=fullfile(outDir,'Hybrid_v1_9_RF_AddedLoss_Sensitivity.csv');
gFile=fullfile(outDir,'Hybrid_v1_9_ERA5_Gauge_Validation.csv');
writetable(V,vFile); writetable(RF,rFile); writetable(G,gFile);

% Baseline controller regression against v1.8 dynamic-eligible 5-km result.
b=RF(RF.AddedRFSystemLoss_dB==0 & RF.Distance_km==5,:);
assert(height(b)==1);
assert(abs(b.RF_Backup_pct-1.833888)<1e-5);
assert(b.Hybrid_Outage_Hours==0 && b.SwitchEvents==385);

fprintf('\nHYBRID FSO/RF LIMITATION ROBUSTNESS %s COMPLETE\n',cfg.version);
fprintf('Rows audited                    : %d\n',height(T));
fprintf('Baseline 5-km dynamic RF share : %.6f %%\n',b.RF_Backup_pct);
fprintf('Visibility censoring scenarios : %d\n',numel(cfg.clusterVisibility_km));
fprintf('RF loss scenarios              : %d\n',numel(cfg.rfAddedLoss_dB));
fprintf('Gauge stations cross-checked   : %d\n',height(G));
fprintf('PASS: v1.8 baseline reproduced before limitation-focused stress tests.\n\n');

R=struct('Config',cfg,'GaugeValidation',G,'VisibilitySensitivity',V, ...
    'RFAddedLossSensitivity',RF,'Status','PASS');
end

% -------------------------------------------------------------------------
function S=visibilitySensitivity(T,cfg)
n=numel(cfg.clusterVisibility_km)*numel(cfg.distances);
S=table('Size',[n 8], ...
    'VariableTypes',{'double','double','double','double','double','double','double','double'}, ...
    'VariableNames',{'AssignedClusterVisibility_km','Distance_km','ObservedRows', ...
    'FSO_Only_ObservedAvailability_pct','RF_Backup_pct', ...
    'Hybrid_ObservedAvailability_pct','SwitchEvents','MeanSelectedNominalRate_Mbps'});
row=0;
for cv=cfg.clusterVisibility_km
    vis=double(T.Visibility_km);
    vis(T.Potential_UpperLimit_Cluster)=cv;
    gf=fsoGamma(vis,cfg);
    for d=cfg.distances
        row=row+1;
        Q=buildState(T,gf,d,cfg,0);
        O=controller(Q,cfg);
        idx=ismember(Q.Site,cfg.dynamicSites);
        S.AssignedClusterVisibility_km(row)=cv;
        S.Distance_km(row)=d;
        S.ObservedRows(row)=nnz(idx);
        S.FSO_Only_ObservedAvailability_pct(row)=pct(nnz(Q.FSO_LinkMargin_dB(idx)>=0),nnz(idx));
        S.RF_Backup_pct(row)=pct(nnz(O.Action(idx)=="RF_BACKUP"),nnz(idx));
        S.Hybrid_ObservedAvailability_pct(row)=pct(nnz(O.Action(idx)~="SERVICE_OUTAGE"),nnz(idx));
        S.SwitchEvents(row)=nnz(O.SwitchEvent(idx));
        S.MeanSelectedNominalRate_Mbps(row)=mean(O.SelectedRate_Mbps(idx));
    end
end
end

% -------------------------------------------------------------------------
function S=rfLossSensitivity(T,cfg)
n=numel(cfg.rfAddedLoss_dB)*numel(cfg.distances);
S=table('Size',[n 13], ...
    'VariableTypes',repmat({'double'},1,13), ...
    'VariableNames',{'AddedRFSystemLoss_dB','Distance_km','ObservedRows', ...
    'FSO_Only_ObservedAvailability_pct','RF_Only_ObservedAvailability_pct', ...
    'RF_Backup_Hours','RF_Backup_pct','Hybrid_ObservedAvailability_pct', ...
    'Hybrid_Outage_Hours','SwitchEvents','MeanSelectedNominalRate_Mbps', ...
    'MinSelectedNominalRate_Mbps','Dominant_RF_MCS'});
row=0;
gf=double(T.FSO_Gamma_dB_per_km);
for L=cfg.rfAddedLoss_dB
    for d=cfg.distances
        row=row+1;
        Q=buildState(T,gf,d,cfg,L);
        O=controller(Q,cfg);
        idx=ismember(Q.Site,cfg.dynamicSites);
        fsoOK=Q.FSO_LinkMargin_dB(idx)>=0;
        rfOK=Q.RF_SNR_dB(idx)>=cfg.rf.serviceFloor_dB & Q.RF_MCS_Index(idx)>=0;
        rfsel=idx & O.Action=="RF_BACKUP";
        S.AddedRFSystemLoss_dB(row)=L;
        S.Distance_km(row)=d;
        S.ObservedRows(row)=nnz(idx);
        S.FSO_Only_ObservedAvailability_pct(row)=pct(nnz(fsoOK),nnz(idx));
        S.RF_Only_ObservedAvailability_pct(row)=pct(nnz(rfOK),nnz(idx));
        S.RF_Backup_Hours(row)=nnz(rfsel);
        S.RF_Backup_pct(row)=pct(nnz(rfsel),nnz(idx));
        S.Hybrid_ObservedAvailability_pct(row)=pct(nnz(O.Action(idx)~="SERVICE_OUTAGE"),nnz(idx));
        S.Hybrid_Outage_Hours(row)=nnz(O.Action(idx)=="SERVICE_OUTAGE");
        S.SwitchEvents(row)=nnz(O.SwitchEvent(idx));
        S.MeanSelectedNominalRate_Mbps(row)=mean(O.SelectedRate_Mbps(idx));
        S.MinSelectedNominalRate_Mbps(row)=min(O.SelectedRate_Mbps(idx));
        m=Q.RF_MCS_Index(rfsel);
        if isempty(m), S.Dominant_RF_MCS(row)=-1; else, S.Dominant_RF_MCS(row)=mode(m); end
    end
end
end

% -------------------------------------------------------------------------
function Q=buildState(T,gammaFSO,d,cfg,rfAddedLoss)
Q=table;
Q.Nominal_Hour_UTC=T.Nominal_Hour_UTC;
Q.Site=T.Site;
Q.Distance_km=repmat(d,height(T),1);

% FSO
D=cfg.fso.rxApertureDiameter_m; theta=cfg.fso.divergence_rad; dm=d*1000;
etaGeo=min(1,(D/(theta*dm))^2);
Lgeo=-10*log10(etaGeo);
Q.FSO_LinkMargin_dB=cfg.fso.Pt_dBm-Lgeo-gammaFSO*d-cfg.fso.sensitivity_dBm;

% RF: use prespecified rain-specific attenuation from v1.4 and reconstruct distance.
fc=cfg.rf.fc_GHz*1e9; c=299792458;
fspl=20*log10(4*pi*(d*1000)*fc/c);
gammaR=double(T.RF_GammaRain_dB_per_km);
pr=cfg.rf.Pt_dBm+cfg.rf.Gt_dBi+cfg.rf.Gr_dBi-fspl- ...
    cfg.rf.frontEndLoss_dB-cfg.rf.gasGamma_dB_km*d-gammaR*d;
Q.RF_SNR_dB=pr-cfg.rf.noise_dBm-rfAddedLoss;
[Q.RF_MCS_Index,Q.RF_NominalRate_Mbps]=mcsMap(Q.RF_SNR_dB,cfg);
end

% -------------------------------------------------------------------------
function O=controller(Q,cfg)
n=height(Q);
action=strings(n,1); sw=false(n,1); rate=zeros(n,1);
prev=""; prevSite=""; prevD=NaN; prevTime=NaT(1,1,'TimeZone','UTC'); counter=0;
for i=1:n
    site=Q.Site(i); d=Q.Distance_km(i); now=Q.Nominal_Hour_UTC(i);
    mf=Q.FSO_LinkMargin_dB(i); sr=Q.RF_SNR_dB(i);
    fu=mf>=cfg.policy.fsoUsable;
    fr=mf>=cfg.policy.fsoExit;
    fe=mf>=cfg.policy.fsoReentry;
    ru=sr>=cfg.rf.serviceFloor_dB && Q.RF_MCS_Index(i)>=0;
    reset=i==1 || site~=prevSite || d~=prevD;
    if ~reset, reset=hours(now-prevTime)~=1; end
    if reset
        counter=0;
        if fr, cur="FSO_PRIMARY";
        elseif ru, cur="RF_BACKUP";
        elseif fu, cur="FSO_PRIMARY";
        else, cur="SERVICE_OUTAGE";
        end
        changed=false;
    else
        old=prev;
        switch old
            case "FSO_PRIMARY"
                counter=0;
                if ~fr && ru, cur="RF_BACKUP";
                elseif fu, cur="FSO_PRIMARY";
                elseif ru, cur="RF_BACKUP";
                else, cur="SERVICE_OUTAGE";
                end
            case "RF_BACKUP"
                if ~ru
                    counter=0;
                    if fu, cur="FSO_PRIMARY"; else, cur="SERVICE_OUTAGE"; end
                elseif fe
                    counter=counter+1;
                    if counter>=cfg.policy.reentryHours
                        cur="FSO_PRIMARY"; counter=0;
                    else
                        cur="RF_BACKUP";
                    end
                else
                    counter=0; cur="RF_BACKUP";
                end
            otherwise % SERVICE_OUTAGE
                counter=0;
                if fr, cur="FSO_PRIMARY";
                elseif ru, cur="RF_BACKUP";
                elseif fu, cur="FSO_PRIMARY";
                else, cur="SERVICE_OUTAGE";
                end
        end
        changed=cur~=old;
    end
    action(i)=cur; sw(i)=changed;
    if cur=="FSO_PRIMARY", rate(i)=1000;
    elseif cur=="RF_BACKUP", rate(i)=Q.RF_NominalRate_Mbps(i);
    else, rate(i)=0;
    end
    prev=cur; prevSite=site; prevD=d; prevTime=now;
end
O=struct('Action',action,'SwitchEvent',sw,'SelectedRate_Mbps',rate);
end

% -------------------------------------------------------------------------
function [idx,rate]=mcsMap(snr,cfg)
req=10*log10(2.^cfg.mcsEta-1)+cfg.rf.mcsGap_dB;
idx=-ones(size(snr));
for m=1:numel(req)
    ok=snr>=cfg.rf.serviceFloor_dB & snr>=req(m);
    idx(ok)=m-1;
end
rate=zeros(size(snr));
ok=idx>=0;
rate(ok)=cfg.mcsEta(idx(ok)+1)*cfg.rf.bandwidth_MHz;
end

% -------------------------------------------------------------------------
function g=fsoGamma(V5,cfg)
V5=double(V5); V2=cfg.fso.visibility5to2*V5;
q=nan(size(V2)); pos=V5>0;
q(pos & V2>50)=1.6;
q(pos & V2>6 & V2<=50)=1.3;
i=pos & V2>=1 & V2<=6; q(i)=0.16*V2(i)+0.34;
i=pos & V2>=0.5 & V2<1; q(i)=V2(i)-0.5;
q(pos & V2<0.5)=0;
g=inf(size(V2));
g(pos)=17./V2(pos).*(0.55/cfg.fso.lambda_um).^q(pos);
end

% -------------------------------------------------------------------------
function G=rainGaugeValidation(era5DailyFile,gaugeDir,cfg) %#ok<INUSD>
E=readtable(era5DailyFile,'VariableNamingRule','preserve');
E.Date=datetime(string(E.Accumulation_Day_UTC),'InputFormat','yyyy-MM-dd');
E.Station=string(E.Station);
files=["Basra.xlsx";"Baghdad.xlsx";"Mosul.xlsx";"Anbar.xlsx";"Al-Muthanna.xlsx"];
stations=["Abu Al-Khaseeb";"Abu Ghraib";"Mosul";"Rutba";"Salman"];

G=table('Size',[numel(files) 18], ...
    'VariableTypes',[{'string'},repmat({'double'},1,17)], ...
    'VariableNames',{'Station','Paired_days','Gauge_total_mm','ERA5_total_mm', ...
    'Bias_mm_day','MAE_mm_day','RMSE_mm_day','Daily_Pearson_r', ...
    'Months_GE80pct_GaugeCoverage','Monthly_Pearson_r','Monthly_Bias_mm', ...
    'Monthly_MAE_mm','Monthly_RMSE_mm','Total_ratio_ERA5_to_Gauge', ...
    'Monthly_Total_Ratio_ERA5_to_Gauge','POD_pct_GE0p1mm', ...
    'FAR_pct_GE0p1mm','CSI_pct_GE0p1mm'});

for s=1:numel(files)
    [D,R]=readGaugeDaily(fullfile(gaugeDir,files(s)));
    use=D>=datetime(2021,1,1) & D<=datetime(2024,12,31) & isfinite(R);
    D=D(use); R=R(use);
    eidx=E.Station==stations(s);
    Et=E(eidx,{'Date','ERA5_DailyTotal_mm'});
    [common,ia,ib]=intersect(D,Et.Date);
    obs=R(ia); pred=double(Et.ERA5_DailyTotal_mm(ib));
    good=isfinite(obs) & isfinite(pred); common=common(good); obs=obs(good); pred=pred(good);
    err=pred-obs;
    C=corrcoef(obs,pred); if numel(C)>=4, rd=C(1,2); else, rd=NaN; end
    wetO=obs>=0.1; wetP=pred>=0.1;
    hit=nnz(wetO & wetP); miss=nnz(wetO & ~wetP); fa=nnz(~wetO & wetP);

    month=dateshift(common,'start','month');
    [ug,~,gi]=unique(month);
    nMonth=numel(ug); mg=zeros(nMonth,1); me=zeros(nMonth,1); np=zeros(nMonth,1);
    for k=1:nMonth
        ii=gi==k; mg(k)=sum(obs(ii)); me(k)=sum(pred(ii)); np(k)=nnz(ii);
    end
    dim=day(dateshift(ug,'end','month'),'dayofmonth');
    keep=100*np./dim>=80;
    mg=mg(keep); me=me(keep);
    Cm=corrcoef(mg,me); if numel(Cm)>=4, rm=Cm(1,2); else, rm=NaN; end

    G.Station(s)=stations(s);
    G.Paired_days(s)=numel(obs);
    G.Gauge_total_mm(s)=sum(obs);
    G.ERA5_total_mm(s)=sum(pred);
    G.Bias_mm_day(s)=mean(err);
    G.MAE_mm_day(s)=mean(abs(err));
    G.RMSE_mm_day(s)=sqrt(mean(err.^2));
    G.Daily_Pearson_r(s)=rd;
    G.Months_GE80pct_GaugeCoverage(s)=numel(mg);
    G.Monthly_Pearson_r(s)=rm;
    G.Monthly_Bias_mm(s)=mean(me-mg);
    G.Monthly_MAE_mm(s)=mean(abs(me-mg));
    G.Monthly_RMSE_mm(s)=sqrt(mean((me-mg).^2));
    G.Total_ratio_ERA5_to_Gauge(s)=sum(pred)/sum(obs);
    G.Monthly_Total_Ratio_ERA5_to_Gauge(s)=sum(me)/sum(mg);
    G.POD_pct_GE0p1mm(s)=pct(hit,hit+miss);
    G.FAR_pct_GE0p1mm(s)=pct(fa,hit+fa);
    G.CSI_pct_GE0p1mm(s)=pct(hit,hit+miss+fa);
end
end

% -------------------------------------------------------------------------
function [D,R]=readGaugeDaily(file)
C=readcell(file);
% Source workbook row 8 onward, column B = Date, column C = daily rain (mm).
C=C(8:end,2:3);
n=size(C,1); D=NaT(n,1); R=nan(n,1);
for i=1:n
    x=C{i,1}; y=C{i,2};
    if isdatetime(x)
        D(i)=x;
    elseif isnumeric(x) && isfinite(x)
        try, D(i)=datetime(x,'ConvertFrom','excel'); catch, end
    elseif ischar(x) || isstring(x)
        try, D(i)=datetime(string(x)); catch, end
    end
    if isnumeric(y) && isscalar(y), R(i)=double(y);
    elseif ischar(y) || isstring(y), R(i)=str2double(string(y));
    end
end
ok=~isnat(D); D=D(ok); R=R(ok);
D=dateshift(D,'start','day');
end

% -------------------------------------------------------------------------
function t=parseUTC(x)
if isdatetime(x), t=x; if isempty(t.TimeZone), t.TimeZone='UTC'; end; return; end
s=string(x); s=regexprep(s,'(Z|\+00:00)$','');
t=datetime(s,'InputFormat','yyyy-MM-dd HH:mm:ss','TimeZone','UTC');
end

function y=toLogical(x)
if islogical(x), y=x; return; end
if isnumeric(x), y=logical(x); return; end
s=lower(strtrim(string(x))); y=s=="true" | s=="1" | s=="yes";
end

function p=pct(a,b)
if b==0, p=NaN; else, p=100*a/b; end
end
