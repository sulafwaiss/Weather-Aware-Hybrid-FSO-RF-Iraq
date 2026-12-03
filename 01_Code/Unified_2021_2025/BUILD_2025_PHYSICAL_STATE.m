function R = BUILD_2025_PHYSICAL_STATE( ...
    mode, noaaZip, era5Zip, referenceConfigFile, referenceStateFile, outDir)
% BUILD_2025_PHYSICAL_STATE
% Builds the 2025 physical state for the second retrospective chronological
% holdout of the Iraqi Hybrid FSO/RF study.
% MATLAB R2024a; base MATLAB only.
% Maintenance fix: NOAA .psv files are explicitly imported as text files
% because MATLAB does not infer the PSV extension automatically.
%
% IMPORTANT DESIGN RULE
% ---------------------
% This function does not rerun the earlier analysis stages.
% It does NOT overwrite any 2021--2024 result.
% It reads the frozen configuration and the already-generated
% 2021--2024 reference state only for parameter inheritance and comparison.
%
% INPUTS
% ------
% noaaZip:
%   ZIP containing the four 2025 NOAA GHCNh PSV files:
%     GHCNh_IZI0000ORBI_2025.psv  (Baghdad)
%     GHCNh_IZI0000ORMM_2025.psv  (Basrah)
%     GHCNh_IZI0000ORBM_2025.psv  (Mosul)
%     GHCNh_IZM00040642_2025.psv  (Rutbah)
%
% era5Zip:
%   ZIP containing one 2025 ERA5 hourly single-level NetCDF file with:
%     variable = Total precipitation (tp)
%     8760 hourly fields
%     area = N37, W39.5, S29.5, E49
%
% referenceConfigFile:
%   Hybrid_v1_6_1_Controller_Config.mat
%
% referenceStateFile:
%   Hybrid_v1_6_1_MultiDistance_State.csv
%   This file is READ ONLY. It is summarized; it is not recomputed.
%
% MODES
% -----
%   selftest | audit | run
%
% EXAMPLE
% -------
% R = BUILD_2025_PHYSICAL_STATE('selftest');
%
% R = BUILD_2025_PHYSICAL_STATE( ...
%     'audit', ...
%     'noaa_2025.zip', ...
%     'ERA5_2025_TotalPrecipitation.zip', ...
%     'Hybrid_v1_6_1_Controller_Config.mat', ...
%     'Hybrid_v1_6_1_MultiDistance_State.csv');
%
% R = BUILD_2025_PHYSICAL_STATE( ...
%     'run', ...
%     'noaa_2025.zip', ...
%     'ERA5_2025_TotalPrecipitation.zip', ...
%     'Hybrid_v1_6_1_Controller_Config.mat', ...
%     'Hybrid_v1_6_1_MultiDistance_State.csv');
%
% PRIMARY SCIENTIFIC PRINCIPLE
% ----------------------------
% 2021--2023 = development and policy-selection period.
% 2024       = first retrospective chronological holdout.
% 2025       = second retrospective chronological holdout.
% No switching threshold, MCS implementation gap, physical parameter, or
% distance set is retuned using 2025.

if nargin < 1 || isempty(mode), mode = 'selftest'; end
if nargin < 2, noaaZip = ''; end
if nargin < 3, era5Zip = ''; end
if nargin < 4, referenceConfigFile = ''; end
if nargin < 5, referenceStateFile = ''; end
if nargin < 6 || isempty(outDir)
    outDir = 'holdout_2025_extension_results';
end

mode = lower(string(mode));

switch mode
    case "selftest"
        R = selftest();

    case "audit"
        requireInputs(noaaZip,era5Zip,referenceConfigFile,referenceStateFile,mode);
        [refCfg,sourceCfg] = loadReferenceConfiguration(referenceConfigFile);
        [H,A,sourceInfo] = build2025Common(noaaZip,era5Zip,sourceCfg);
        Ref = loadReferenceState(referenceStateFile,refCfg);
        audit2025(H,A,sourceInfo,Ref,refCfg,sourceCfg);
        R = struct('Config',refCfg,'SourceConfig',sourceCfg, ...
            'HoldoutCommon',H,'CoverageAudit',A,'SourceInfo',sourceInfo, ...
            'Status','PASS');

    case "run"
        requireInputs(noaaZip,era5Zip,referenceConfigFile,referenceStateFile,mode);
        [refCfg,sourceCfg] = loadReferenceConfiguration(referenceConfigFile);
        [H,A,sourceInfo] = build2025Common(noaaZip,era5Zip,sourceCfg);
        Ref = loadReferenceState(referenceStateFile,refCfg);
        audit2025(H,A,sourceInfo,Ref,refCfg,sourceCfg);
        R = runHoldout(H,A,sourceInfo,Ref,refCfg,sourceCfg, ...
            noaaZip,era5Zip,referenceConfigFile,referenceStateFile,outDir);

    otherwise
        error('Use selftest, audit, or run.');
end
end

% =========================================================================
function requireInputs(noaaZip,era5Zip,configFile,stateFile,mode)
if strlength(string(noaaZip))==0, error('%s requires noaaZip.',mode); end
if strlength(string(era5Zip))==0, error('%s requires era5Zip.',mode); end
if strlength(string(configFile))==0, error('%s requires referenceConfigFile.',mode); end
if strlength(string(stateFile))==0, error('%s requires referenceStateFile.',mode); end

assert(isfile(noaaZip),'NOAA ZIP not found: %s',noaaZip);
assert(isfile(era5Zip),'ERA5 ZIP not found: %s',era5Zip);
assert(isfile(configFile),'Reference config not found: %s',configFile);
assert(isfile(stateFile),'Reference state not found: %s',stateFile);
end

% =========================================================================
function [cfg,sourceCfg] = loadReferenceConfiguration(configFile)
L = load(configFile);

required = {'cfg','sourceCfg'};
for k=1:numel(required)
    if ~isfield(L,required{k})
        error('Reference MAT file does not contain %s.',required{k});
    end
end

cfg = L.cfg;
sourceCfg = L.sourceCfg;

if ~isfield(cfg,'version') || string(cfg.version)~="v1.6.1"
    error('Expected v1.6.1 reference configuration.');
end

% Prespecified controller values used in the reference analysis.
expected = [ ...
    cfg.policy.fsoUsableMargin_dB==0, ...
    cfg.policy.fsoExitMargin_dB==10, ...
    cfg.policy.fsoReentryMargin_dB==12, ...
    cfg.policy.rfServiceFloorSNR_dB==10, ...
    cfg.policy.reentryConsecutiveHours==2, ...
    cfg.policy.contiguousStep_hours==1, ...
    abs(cfg.mcs.primaryImplementationGap_dB-3)<1e-12];

if ~all(expected)
    error(['Reference configuration does not match the prespecified ' ...
        'E10/R12/N2, RF-floor 10 dB, 3-dB-gap analysis.']);
end

if ~isequal(double(cfg.distanceSweep_km(:))',[0.5 1 2 3 5])
    error('Reference distance set is not [0.5 1 2 3 5] km.');
end
end

% =========================================================================
function Ref = loadReferenceState(stateFile,cfg)
Ref = readtable(stateFile,'VariableNamingRule','preserve');

required = ["Nominal_Hour_UTC","Site","Distance_km","FSO_LinkMargin_dB", ...
    "RF_SNR_dB","RF_ServiceUsable","RF_MCS_Index","Controller_Action", ...
    "Controller_SwitchEvent","Controller_SelectedNominalRate_Mbps", ...
    "Potential_UpperLimit_Cluster"];

vars = string(Ref.Properties.VariableNames);
missing = required(~ismember(required,vars));
if ~isempty(missing)
    error('Reference state is missing: %s',strjoin(missing,', '));
end

if height(Ref)~=394190
    error('Expected 394190 reference distance-state rows; found %d.',height(Ref));
end

Ref = normalizeStateTime(Ref);

if ~isequal(sort(unique(Ref.Distance_km))',sort(cfg.distanceSweep_km))
    error('Reference state distance set does not match configuration.');
end
end

% =========================================================================
function R = selftest()
[cfg,sourceCfg] = syntheticConfig();

% Physical regression.
[kH,aH] = itu838Horizontal(sourceCfg.rf.fc_GHz);
gammaF = 17/13.1*(0.55/sourceCfg.fso.lambda_um)^1.3;
gammaR = kH*10^aH;

Q = table;
Q.Nominal_Hour_UTC = datetime(2025,1,1,0,0,0,'TimeZone','UTC');
Q.Site = "TEST";
Q.SourceRow = 1;
Q.Distance_km = 1;
Q.Visibility_km = 10;
Q.Potential_UpperLimit_Cluster = true;
Q.ERA5_RainRate_mm_h_1hMean = 10;
Q.FSO_Gamma_dB_per_km = gammaF;
Q.RF_GammaRain_dB_per_km = gammaR;
Q = deriveDistanceStateFromCommon(Q,sourceCfg,1);
Q = assignMCS(Q,cfg,sourceCfg,cfg.mcs.primaryImplementationGap_dB);

assert(abs(gammaF-0.3374569)<1e-6,'FSO gamma regression failed.');
assert(abs(Q.FSO_LinkMargin_dB-43.974343)<1e-5,'FSO margin regression failed.');
assert(abs(gammaR-1.904684)<1e-5,'RF rain gamma regression failed.');
assert(abs(Q.RF_SNR_dB-27.098959)<1e-5,'RF SNR regression failed.');

% Exact v1.6.1 controller regression.
n=13;
hourOffset=[(0:10)';12;13];
S=table;
S.Nominal_Hour_UTC=datetime(2025,1,1,0,0,0,'TimeZone','UTC')+hours(hourOffset);
S.Site=repmat("TEST",n,1);
S.SourceRow=(1:n)';
S.Distance_km=ones(n,1);
S.FSO_LinkMargin_dB=[20;9;8;13;13;20;-1;13;13;-1;5;9;5];
S.RF_SNR_dB=[20;20;20;20;20;20;20;20;20;5;5;20;5];
S=assignMCS(S,cfg,sourceCfg,cfg.mcs.primaryImplementationGap_dB);
O=controllerCore(S,cfg.policy,sourceCfg.fso.receiverRate_bps);

expected=["FSO_PRIMARY";"RF_BACKUP";"RF_BACKUP";"RF_BACKUP"; ...
    "FSO_PRIMARY";"FSO_PRIMARY";"RF_BACKUP";"RF_BACKUP"; ...
    "FSO_PRIMARY";"SERVICE_OUTAGE";"FSO_PRIMARY";"RF_BACKUP"; ...
    "FSO_PRIMARY"];

assert(isequal(O.Controller_Action,expected), ...
    'Controller sequence regression failed.');
assert(nnz(O.Controller_SwitchEvent)==7, ...
    'Controller switch-count regression failed.');
assert(nnz(O.Controller_SegmentReset)==2, ...
    'Controller time-gap reset regression failed.');

fprintf('\nHYBRID FSO/RF 2025 HOLDOUT EXTENSION SELFTEST\n');
fprintf('FSO gamma @1550 nm       : %.6f dB/km\n',gammaF);
fprintf('FSO margin @1 km         : %.6f dB\n',Q.FSO_LinkMargin_dB);
fprintf('RF rain gamma @28 GHz    : %.6f dB/km\n',gammaR);
fprintf('RF SNR @1 km             : %.6f dB\n',Q.RF_SNR_dB);
fprintf('Controller regression    : PASS\n');
fprintf('PASS: extension reproduces the prespecified v1.6.1 physics/MCS/controller logic.\n');
fprintf('NOTE: no 2021--2024 code is rerun by this extension.\n\n');

R=struct('Config',cfg,'SourceConfig',sourceCfg,'Status','PASS');
end

% =========================================================================
function [H,A,sourceInfo] = build2025Common(noaaZip,era5Zip,sourceCfg)
tempRoot = tempname;
mkdir(tempRoot);
cleaner = onCleanup(@()safeRmdir(tempRoot)); %#ok<NASGU>

noaaDir = fullfile(tempRoot,'noaa');
eraDir  = fullfile(tempRoot,'era5');
mkdir(noaaDir); mkdir(eraDir);

unzip(noaaZip,noaaDir);
unzip(era5Zip,eraDir);

files = dir(fullfile(noaaDir,'**','GHCNh_*_2025.psv'));
if numel(files)~=4
    error('Expected exactly four 2025 GHCNh PSV files; found %d.',numel(files));
end

expectedIDs = ["IZI0000ORBI","IZI0000ORMM","IZI0000ORBM","IZM00040642"];
parts = cell(4,1);
auditParts = cell(4,1);
metaParts = cell(4,1);

for k=1:4
    f = fullfile(files(k).folder,files(k).name);
    [parts{k},auditParts{k},metaParts{k}] = processNoaaStation(f);
end

N = vertcat(parts{:});
A = vertcat(auditParts{:});
Meta = vertcat(metaParts{:});

if ~isequal(sort(string(Meta.Station_ID)),sort(expectedIDs'))
    error('The 2025 NOAA ZIP does not contain the expected four GHCNh station IDs.');
end

% ERA5 hourly rain at the exact 2025 NOAA station coordinates.
ncFiles = dir(fullfile(eraDir,'**','*.nc'));
if numel(ncFiles)~=1
    error('Expected one ERA5 NetCDF file in the ZIP; found %d.',numel(ncFiles));
end
ncFile = fullfile(ncFiles(1).folder,ncFiles(1).name);
[R,eraInfo] = readEra5RainAtStations(ncFile,Meta);

% Retain only actual reported visibility observations. ERA5 is complete hourly.
Nvalid = N(N.Visibility_Valid,:);
H = innerjoin(Nvalid,R,'Keys',{'Nominal_Hour_UTC','Site'});
H = sortrows(H,{'Site','Nominal_Hour_UTC'});

if height(H)~=height(Nvalid)
    error('ERA5/NOAA join lost %d valid NOAA rows.',height(Nvalid)-height(H));
end

H.SourceRow = (1:height(H))';
H.Model_Input_Valid = true(height(H),1);

% Reproduce the same physical-input coefficients used by the reference model.
V = H.Visibility_km;
positive = V>0;
zeroVis = V==0;

V2 = nan(height(H),1);
q = nan(height(H),1);
gammaF = nan(height(H),1);

V2(positive) = sourceCfg.fso.visibilityFactor_5to2 .* V(positive);
q(positive) = visibilityQ(V2(positive));
gammaF(positive) = 17./V2(positive) .* ...
    (0.55/sourceCfg.fso.lambda_um).^q(positive);

% A reported zero visibility is a severe-obscuration state.
V2(zeroVis)=0;
q(zeroVis)=0;
gammaF(zeroVis)=Inf;

[kH,aH] = itu838Horizontal(sourceCfg.rf.fc_GHz);
gammaR = kH .* max(H.ERA5_RainRate_mm_h_1hMean,0).^aH;

H.Visibility_Model_2pct_km = V2;
H.FSO_q = q;
H.FSO_Gamma_dB_per_km = gammaF;
H.RF_GammaRain_dB_per_km = gammaR;

% 1-km compatibility fields.
Q1 = deriveDistanceStateFromCommon(H,sourceCfg,1);
H.FSO_LinkMargin_1km_dB = Q1.FSO_LinkMargin_dB;
H.RF_SNR_1km_dB = Q1.RF_SNR_dB;

% Common-row audit values.
for i=1:height(A)
    site = string(A.Site(i));
    idx = string(H.Site)==site;
    Ti = H(idx,:);
    A.Common_FSO_RF_Hours(i) = height(Ti);
    A.Common_Coverage_pct(i) = pct(height(Ti),8760);
    if height(Ti)>1
        dh = hours(diff(Ti.Nominal_Hour_UTC));
        A.Segments(i) = 1+nnz(dh~=1);
        A.ContiguousTransition_pct(i) = pct(nnz(dh==1),height(Ti)-1);
    else
        A.Segments(i) = height(Ti);
        A.ContiguousTransition_pct(i) = 0;
    end
    A.DynamicEligible(i) = A.Common_Coverage_pct(i)>=80 && ...
        A.ContiguousTransition_pct(i)>=80;
end

sourceInfo = struct;
sourceInfo.NOAA_ZIP = char(noaaZip);
sourceInfo.ERA5_ZIP = char(era5Zip);
sourceInfo.ERA5_NetCDF = ncFiles(1).name;
sourceInfo.ERA5 = eraInfo;
sourceInfo.Year = 2025;
sourceInfo.ExpectedHoursPerSite = 8760;
sourceInfo.ExpectedStations = expectedIDs;
end

% =========================================================================
function [C,A,M] = processNoaaStation(file)
opts = detectImportOptions(file,'FileType','text','Delimiter','|','VariableNamingRule','preserve');
opts = setvartype(opts,opts.VariableNames,'string');
T = readtable(file,opts);

req = ["STATION","Station_name","DATE","LATITUDE","LONGITUDE","ELEVATION", ...
    "visibility","visibility_Quality_Code","visibility_Report_Type"];
vars = string(T.Properties.VariableNames);
missing = req(~ismember(req,vars));
if ~isempty(missing)
    error('NOAA file %s is missing: %s',file,strjoin(missing,', '));
end

sid = unique(strtrim(string(T.STATION)));
sid = sid(strlength(sid)>0);
if numel(sid)~=1
    error('Expected one station ID in %s.',file);
end
sid = sid(1);
site = canonicalSite(sid);

dt = datetime(strtrim(string(T.DATE)), ...
    'InputFormat','yyyy-MM-dd''T''HH:mm:ss','TimeZone','UTC');

vis = str2double(string(T.visibility));
valid = isfinite(vis);

baseHour = dateshift(dt,'start','hour');
nominal = baseHour + hours(minute(dt)>=30);
offsetMin = minutes(dt-nominal);

lat = str2double(string(T.LATITUDE));
lon = str2double(string(T.LONGITUDE));
elev = str2double(string(T.ELEVATION));

Cand = table;
Cand.Nominal_Hour_UTC = nominal;
Cand.Observation_Time_UTC = dt;
Cand.Observation_Offset_min = offsetMin;
Cand.AbsOffset_min = abs(offsetMin);
Cand.STATION = repmat(sid,height(T),1);
Cand.Site = repmat(site,height(T),1);
Cand.Station_name = string(T.Station_name);
Cand.Latitude_N = lat;
Cand.Longitude_E = lon;
Cand.Elevation_m = elev;
Cand.Visibility_km = vis;
Cand.Visibility_Valid = valid;
Cand.Potential_UpperLimit_Cluster = valid & vis>=9.9;
Cand.Visibility_Quality_Code = string(T.visibility_Quality_Code);
Cand.Visibility_Report_Type = string(T.visibility_Report_Type);

Cand = Cand(Cand.Nominal_Hour_UTC>=datetime(2025,1,1,0,0,0,'TimeZone','UTC') & ...
            Cand.Nominal_Hour_UTC<=datetime(2025,12,31,23,0,0,'TimeZone','UTC'),:);

Cand = sortrows(Cand, ...
    {'Nominal_Hour_UTC','Visibility_Valid','AbsOffset_min','Observation_Time_UTC'}, ...
    {'ascend','descend','ascend','ascend'});

[~,ia] = unique(Cand.Nominal_Hour_UTC,'stable');
C = Cand(ia,:);
C.AbsOffset_min = [];

v = C.Visibility_Valid;

A = table;
A.Site = site;
A.Station_ID = sid;
A.Raw_Observations = height(T);
A.Matched_Nominal_Hours = height(C);
A.Valid_Visibility_Hours = nnz(v);
A.Visibility_Coverage_pct = pct(nnz(v),8760);
A.Zero_Visibility_Hours = nnz(v & C.Visibility_km==0);
A.UpperLimitCluster_pct_of_valid = ...
    pct(nnz(v & C.Potential_UpperLimit_Cluster),nnz(v));
A.Common_FSO_RF_Hours = NaN;
A.Common_Coverage_pct = NaN;
A.Segments = NaN;
A.ContiguousTransition_pct = NaN;
A.DynamicEligible = false;

goodLat = C.Latitude_N(isfinite(C.Latitude_N));
goodLon = C.Longitude_E(isfinite(C.Longitude_E));
goodElev = C.Elevation_m(isfinite(C.Elevation_m));

M = table;
M.Site = site;
M.Station_ID = sid;
M.Station_Name = string(C.Station_name(find(strlength(C.Station_name)>0,1,'first')));
M.Latitude_N = median(goodLat);
M.Longitude_E = median(goodLon);
if isempty(goodElev), M.Elevation_m=NaN; else, M.Elevation_m=median(goodElev); end
end

% =========================================================================
function site = canonicalSite(stationID)
switch string(stationID)
    case "IZI0000ORBI"
        site = "Baghdad";
    case "IZI0000ORMM"
        site = "Basrah";
    case "IZI0000ORBM"
        site = "Mosul";
    case "IZM00040642"
        site = "Rutbah";
    otherwise
        error('Unexpected NOAA station ID: %s',stationID);
end
end

% =========================================================================
function [R,info] = readEra5RainAtStations(ncFile,Meta)
validTime = double(ncread(ncFile,'valid_time'));
lat = double(ncread(ncFile,'latitude'));
lon = double(ncread(ncFile,'longitude'));
tpRaw = double(ncread(ncFile,'tp'));

t = datetime(validTime,'ConvertFrom','posixtime','TimeZone','UTC');

if numel(t)~=8760
    error('Expected 8760 ERA5 hourly fields for 2025; found %d.',numel(t));
end
if t(1)~=datetime(2025,1,1,0,0,0,'TimeZone','UTC') || ...
   t(end)~=datetime(2025,12,31,23,0,0,'TimeZone','UTC')
    error('ERA5 time range is not exactly 2025-01-01 00:00 to 2025-12-31 23:00 UTC.');
end

tp = reorderTp(tpRaw,numel(t),numel(lat),numel(lon));

parts = cell(height(Meta),1);
for i=1:height(Meta)
    rain_m = bilinearTimeSeries(tp,lat,lon,Meta.Latitude_N(i),Meta.Longitude_E(i));
    rain_mm = rain_m*1000;

    tinyNeg = rain_mm<0 & rain_mm>-1e-7;
    rain_mm(tinyNeg)=0;
    if any(rain_mm<0)
        error('ERA5 interpolation produced materially negative precipitation.');
    end
    if any(~isfinite(rain_mm))
        error('ERA5 interpolation produced missing precipitation values for %s.',Meta.Site(i));
    end

    P = table;
    P.Nominal_Hour_UTC = t(:);
    P.Site = repmat(string(Meta.Site(i)),numel(t),1);
    P.ERA5_RainRate_mm_h_1hMean = rain_mm(:);
    parts{i}=P;
end

R = vertcat(parts{:});

info = struct;
info.Hours = numel(t);
info.StartUTC = t(1);
info.EndUTC = t(end);
info.LatitudePoints = numel(lat);
info.LongitudePoints = numel(lon);
info.Variable = 'tp';
info.SourceUnit = 'm';
info.DerivedUnit = 'mm/h numerical one-hour mean';
end

% =========================================================================
function tp = reorderTp(raw,nt,nlat,nlon)
s = size(raw);
if numel(s)<3, s(end+1:3)=1; end

% Identify axes by their unique expected lengths.
it = find(s==nt,1);
ia = find(s==nlat,1);
io = find(s==nlon,1);

if isempty(it) || isempty(ia) || isempty(io) || numel(unique([it ia io]))~=3
    error('Cannot map ERA5 tp dimensions to time/latitude/longitude.');
end

tp = permute(raw,[it ia io]);
if ~isequal(size(tp),[nt nlat nlon])
    error('ERA5 tp dimension normalization failed.');
end
end

% =========================================================================
function y = bilinearTimeSeries(tp,lat,lon,siteLat,siteLon)
% tp is [time x latitude x longitude].

if siteLat>max(lat) || siteLat<min(lat) || siteLon<min(lon) || siteLon>max(lon)
    error('Station coordinate lies outside ERA5 extraction box.');
end

iN = find(lat>=siteLat,1,'last');
iS = find(lat<=siteLat,1,'first');
jW = find(lon<=siteLon,1,'last');
jE = find(lon>=siteLon,1,'first');

if isempty(iN) || isempty(iS) || isempty(jW) || isempty(jE)
    error('Could not bracket station coordinate on ERA5 grid.');
end

latN=lat(iN); latS=lat(iS);
lonW=lon(jW); lonE=lon(jE);

if iN==iS && jW==jE
    y = tp(:,iN,jW);
elseif iN==iS
    wx=(siteLon-lonW)/(lonE-lonW);
    y=(1-wx).*tp(:,iN,jW)+wx.*tp(:,iN,jE);
elseif jW==jE
    wy=(latN-siteLat)/(latN-latS);
    y=(1-wy).*tp(:,iN,jW)+wy.*tp(:,iS,jW);
else
    wx=(siteLon-lonW)/(lonE-lonW);
    wy=(latN-siteLat)/(latN-latS);
    y=(1-wx).*(1-wy).*tp(:,iN,jW) + ...
       wx.*(1-wy).*tp(:,iN,jE) + ...
       (1-wx).*wy.*tp(:,iS,jW) + ...
       wx.*wy.*tp(:,iS,jE);
end
y = y(:);
end

% =========================================================================
function audit2025(H,A,sourceInfo,Ref,cfg,sourceCfg)
assert(height(H)>0,'No 2025 common observed rows were produced.');
assert(all(year(H.Nominal_Hour_UTC)==2025),'Holdout contains non-2025 rows.');
assert(all(logical(H.Model_Input_Valid)),'Holdout contains invalid model rows.');

key = table(string(H.Site),H.Nominal_Hour_UTC, ...
    'VariableNames',{'Site','Nominal_Hour_UTC'});
assert(height(unique(key,'rows'))==height(key), ...
    'Holdout contains duplicate Site + hour rows.');

assert(sourceInfo.ERA5.Hours==8760,'ERA5 is not a complete 2025 hourly series.');
assert(height(Ref)==394190,'Reference state row count changed unexpectedly.');

fprintf('\nHYBRID FSO/RF 2025 RETROSPECTIVE HOLDOUT INPUT AUDIT\n');
fprintf('2025 common observed station-hours : %d\n',height(H));
fprintf('Expected ERA5 hours per site       : 8760\n');
fprintf('Reference 2021--2024 state rows    : %d\n',height(Ref));
fprintf('Frozen controller configuration    : loaded and validated\n');
fprintf('Distances (km)                     : %s\n', ...
    strjoin(string(cfg.distanceSweep_km),', '));
fprintf('FSO exit / re-entry margins        : %.1f / %.1f dB\n', ...
    cfg.policy.fsoExitMargin_dB,cfg.policy.fsoReentryMargin_dB);
fprintf('RF service floor                   : %.1f dB\n', ...
    cfg.policy.rfServiceFloorSNR_dB);
fprintf('MCS implementation gap             : %.1f dB\n\n', ...
    cfg.mcs.primaryImplementationGap_dB);

disp(A);

fprintf('PASS: 2025 sources, station identities, timing, ERA5 coverage, and reference inputs are valid.\n');
fprintf('LOCK: 2025 does not retune the prespecified controller or physical model.\n');
fprintf('NOTE: Baghdad/Basrah are expected to remain the primary dynamic sites; eligibility is data-driven.\n\n');

% Basic physical consistency at 1 km.
Q1=deriveDistanceStateFromCommon(H,sourceCfg,1);
assertNumericSame(Q1.FSO_LinkMargin_dB,H.FSO_LinkMargin_1km_dB,1e-9, ...
    '1-km FSO reconstruction');
assertNumericSame(Q1.RF_SNR_dB,H.RF_SNR_1km_dB,1e-9, ...
    '1-km RF reconstruction');
end

% =========================================================================
function R = runHoldout(H,A,sourceInfo,Ref,cfg,sourceCfg, ...
    noaaZip,era5Zip,referenceConfigFile,referenceStateFile,outDir)

if ~isfolder(outDir), mkdir(outDir); end

distances = double(cfg.distanceSweep_km(:))';
parts = cell(numel(distances),1);
eventParts = cell(numel(distances),1);

for j=1:numel(distances)
    d = distances(j);
    Q = deriveDistanceStateFromCommon(H,sourceCfg,d);
    Q = assignMCS(Q,cfg,sourceCfg,cfg.mcs.primaryImplementationGap_dB);
    O = controllerCore(Q,cfg.policy,sourceCfg.fso.receiverRate_bps);
    O.EvaluationPeriod = repmat("2025_HOLDOUT",height(O),1);
    parts{j}=O;

    eventMask = O.Controller_SwitchEvent | O.Controller_Action=="SERVICE_OUTAGE";
    E = O(eventMask,:);
    E.Controller_EventType = repmat("OUTAGE_STATE",height(E),1);
    E.Controller_EventType(E.Controller_SwitchEvent)="SWITCH";
    eventParts{j}=E;
end

O = vertcat(parts{:});
E = vertcat(eventParts{:});

S25 = summarizeState(O,A,8760,"2025_HOLDOUT");
Sref = summarizeReferenceState(Ref,35064,"2021_2024_REFERENCE");
C = comparePeriods(Sref,S25);

% Files.
commonOut = fullfile(outDir,'Hybrid_2025_Holdout_CommonHourly.csv');
auditOut  = fullfile(outDir,'Hybrid_2025_Holdout_Coverage_Audit.csv');
stateOut  = fullfile(outDir,'Hybrid_2025_Holdout_MultiDistance_State.csv');
summaryOut= fullfile(outDir,'Hybrid_2025_Holdout_Summary.csv');
eventsOut = fullfile(outDir,'Hybrid_2025_Holdout_Controller_Events.csv');
compareOut= fullfile(outDir,'Hybrid_2025_vs_2021_2024_Comparison.csv');
configOut = fullfile(outDir,'Hybrid_2025_Holdout_Run_Config.mat');

writetable(H,commonOut);
writetable(A,auditOut);
writetable(O,stateOut);
writetable(S25,summaryOut);
writetable(E,eventsOut);
writetable(C,compareOut);

runInfo = struct;
runInfo.workflow = 'build_2025_physical_state';
runInfo.generatedUTC = datetime('now','TimeZone','UTC');
runInfo.noaaZip = char(noaaZip);
runInfo.era5Zip = char(era5Zip);
runInfo.referenceConfigFile = char(referenceConfigFile);
runInfo.referenceStateFile = char(referenceStateFile);
runInfo.developmentPeriod = '2021-2023';
runInfo.firstRetrospectiveHoldout = '2024';
runInfo.secondRetrospectiveHoldout = '2025';
runInfo.retuningPerformed = false;
runInfo.commonHoldoutRows = height(H);
runInfo.expandedHoldoutRows = height(O);
runInfo.sourceInfo = sourceInfo;
save(configOut,'cfg','sourceCfg','runInfo');

fprintf('\nHYBRID FSO/RF 2025 RETROSPECTIVE HOLDOUT RUN COMPLETE\n');
fprintf('Development period             : 2021--2023\n');
fprintf('First retrospective holdout    : 2024 (read only)\n');
fprintf('Second retrospective holdout   : 2025\n');
fprintf('2025 common station-hours      : %d\n',height(H));
fprintf('2025 distance-state rows       : %d\n',height(O));
fprintf('Retuning performed             : NO\n');
fprintf('Output directory               : %s\n\n',outDir);

fprintf('2025 SUMMARY @ 5 km\n');
disp(S25(S25.Distance_km==5,:));

fprintf('2025 vs 2021--2024 @ 5 km\n');
disp(C(C.Distance_km==5,:));

fprintf('PASS: 2025 was replayed with the frozen pre-2025 configuration.\n');
fprintf('The original reference files were not modified or regenerated.\n\n');

files = struct('CommonHourly',commonOut,'CoverageAudit',auditOut, ...
    'MultiDistanceState',stateOut,'Summary',summaryOut, ...
    'Events',eventsOut,'Comparison',compareOut,'RunConfig',configOut);

R = struct('Config',cfg,'SourceConfig',sourceCfg,'CoverageAudit',A, ...
    'HoldoutCommon',H,'HoldoutState',O,'HoldoutSummary',S25, ...
    'ReferenceSummary',Sref,'Comparison',C,'Events',E, ...
    'OutputFiles',files,'Status','PASS');
end

% =========================================================================
function Q = deriveDistanceStateFromCommon(T,sourceCfg,d)
[geoLoss,prFgeo] = fsoGeometry(sourceCfg,d);

af = T.FSO_Gamma_dB_per_km*d;
prF = prFgeo-af-sourceCfg.fso.systemLoss_dB-sourceCfg.fso.scintillationLoss_dB;
mf = prF-sourceCfg.fso.receiverSensitivity_dBm;

rainLoss = T.RF_GammaRain_dB_per_km*d;
fspl = fsplDb(sourceCfg.rf.fc_GHz,d);
noise = sourceCfg.rf.thermalNoisePSD_dBm_Hz + ...
    10*log10(sourceCfg.rf.bandwidth_Hz) + sourceCfg.rf.noiseFigure_dB;

prR = sourceCfg.rf.Pt_dBm + sourceCfg.rf.Gt_dBi + sourceCfg.rf.Gr_dBi - ...
    fspl - sourceCfg.rf.frontEndLoss_dB - ...
    sourceCfg.rf.gasGamma_dB_per_km*d - rainLoss;
snr = prR-noise;

Q = table;
Q.Nominal_Hour_UTC = T.Nominal_Hour_UTC;
Q.Site = string(T.Site);
Q.SourceRow = T.SourceRow;
Q.Distance_km = repmat(d,height(T),1);
Q.Visibility_km = T.Visibility_km;
Q.Potential_UpperLimit_Cluster = logical(T.Potential_UpperLimit_Cluster);
Q.ERA5_RainRate_mm_h_1hMean = T.ERA5_RainRate_mm_h_1hMean;
Q.FSO_Gamma_dB_per_km = T.FSO_Gamma_dB_per_km;
Q.FSO_AtmosphericLoss_dB = af;
Q.FSO_GeometryLoss_dB = repmat(geoLoss,height(T),1);
Q.FSO_Pr_dBm = prF;
Q.FSO_LinkMargin_dB = mf;
Q.RF_GammaRain_dB_per_km = T.RF_GammaRain_dB_per_km;
Q.RF_RainLoss_dB = rainLoss;
Q.RF_Pr_dBm = prR;
Q.RF_Noise_dBm = repmat(noise,height(T),1);
Q.RF_SNR_dB = snr;

Q = sortrows(Q,{'Site','Nominal_Hour_UTC','SourceRow'});
end

% =========================================================================
function Q = assignMCS(Q,cfg,sourceCfg,gap)
M = mcsTable2QAM256();
threshold = 10*log10(2.^M.SpectralEfficiency_bit_s_Hz-1)+gap;

n=height(Q);
idx=-ones(n,1);
qm=zeros(n,1);
rate=zeros(n,1);
se=zeros(n,1);
label=repmat("UNSUPPORTED",n,1);
required=nan(n,1);
nominal=nan(n,1);
headroom=nan(n,1);

service=Q.RF_SNR_dB>=cfg.policy.rfServiceFloorSNR_dB;

for k=1:height(M)
    supported=service & Q.RF_SNR_dB>=threshold(k);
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
headroom(good)=Q.RF_SNR_dB(good)-required(good);

Q.RF_ServiceUsable=service;
Q.RF_MCS_ImplementationGap_dB=repmat(gap,n,1);
Q.RF_MCS_Index=idx;
Q.RF_MCS_Label=label;
Q.RF_ModulationOrder_Qm=qm;
Q.RF_TargetCodeRate_x1024=rate;
Q.RF_SpectralEfficiency_bit_s_Hz=se;
Q.RF_MCSRequiredSNR_dB=required;
Q.RF_MCSHeadroom_dB=headroom;
Q.RF_NominalRate_Mbps=nominal;
end

% =========================================================================
function O = controllerCore(Q,policy,fsoRate_bps)
n=height(Q);

action=strings(n,1);
selected=strings(n,1);
reason=strings(n,1);
switchEvent=false(n,1);
switchDirection=repmat("NONE",n,1);
segmentReset=false(n,1);
serviceAvailable=false(n,1);
fsoUsable=false(n,1);
fsoRobust=false(n,1);
reentryCounter=zeros(n,1);
selectedHeadroom=nan(n,1);
selectedRate=zeros(n,1);

previousAction="";
previousSite="";
previousDistance=NaN;
previousTime=NaT(1,1,'TimeZone','UTC');
counter=0;

for i=1:n
    site=string(Q.Site(i));
    d=Q.Distance_km(i);
    now=Q.Nominal_Hour_UTC(i);
    mf=Q.FSO_LinkMargin_dB(i);
    sr=Q.RF_SNR_dB(i);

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
        changed=false;
        direction="NONE";
    else
        old=previousAction;

        switch old
            case "FSO_PRIMARY"
                counter=0;
                if ~fr && ru
                    current="RF_BACKUP";
                    why="fso_below_exit_rf_usable";
                elseif fu
                    current="FSO_PRIMARY";
                    why="stay_fso";
                elseif ru
                    current="RF_BACKUP";
                    why="fso_unusable_rf_usable";
                else
                    current="SERVICE_OUTAGE";
                    why="both_unusable";
                end

            case "RF_BACKUP"
                if ~ru
                    counter=0;
                    if fu
                        current="FSO_PRIMARY";
                        why="rf_unusable_fso_usable";
                    else
                        current="SERVICE_OUTAGE";
                        why="both_unusable";
                    end
                elseif fe
                    counter=counter+1;
                    if counter>=policy.reentryConsecutiveHours
                        current="FSO_PRIMARY";
                        why="fso_reentry_confirmed";
                        counter=0;
                    else
                        current="RF_BACKUP";
                        why="fso_reentry_pending";
                    end
                else
                    counter=0;
                    current="RF_BACKUP";
                    why="stay_rf";
                end

            case "SERVICE_OUTAGE"
                counter=0;
                if fr
                    current="FSO_PRIMARY";
                    why="recover_fso_robust";
                elseif ru
                    current="RF_BACKUP";
                    why="recover_rf";
                elseif fu
                    current="FSO_PRIMARY";
                    why="recover_fso_only";
                else
                    current="SERVICE_OUTAGE";
                    why="stay_outage";
                end

            otherwise
                error('Unexpected previous controller action: %s',old);
        end

        changed=current~=old;
        if changed
            direction=old+"->"+current;
        else
            direction="NONE";
        end
    end

    if current=="FSO_PRIMARY"
        link="FSO";
        selectedMargin=mf;
        nominalRate=fsoRate_bps/1e6;
    elseif current=="RF_BACKUP"
        link="RF";
        selectedMargin=sr-policy.rfServiceFloorSNR_dB;
        nominalRate=Q.RF_NominalRate_Mbps(i);
    else
        link="NONE";
        selectedMargin=NaN;
        nominalRate=0;
    end

    action(i)=current;
    selected(i)=link;
    reason(i)=why;
    switchEvent(i)=changed;
    switchDirection(i)=direction;
    segmentReset(i)=reset;
    serviceAvailable(i)=current~="SERVICE_OUTAGE";
    fsoUsable(i)=fu;
    fsoRobust(i)=fr;
    reentryCounter(i)=counter;
    selectedHeadroom(i)=selectedMargin;
    selectedRate(i)=nominalRate;

    previousAction=current;
    previousSite=site;
    previousDistance=d;
    previousTime=now;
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

% =========================================================================
function [current,why] = initialAction(fsoRobust,fsoUsable,rfUsable)
if fsoRobust
    current="FSO_PRIMARY";
    why="segment_init_fso_robust";
elseif rfUsable
    current="RF_BACKUP";
    why="segment_init_rf";
elseif fsoUsable
    current="FSO_PRIMARY";
    why="segment_init_fso_only";
else
    current="SERVICE_OUTAGE";
    why="segment_init_outage";
end
end

% =========================================================================
function S = summarizeState(O,A,expectedHours,periodLabel)
sites=unique(string(O.Site),'stable');
distances=sort(unique(O.Distance_km))';

rows=cell(numel(sites)*numel(distances)+numel(distances),1);
r=0;

for j=1:numel(distances)
    d=distances(j);

    for i=1:numel(sites)
        idx=string(O.Site)==sites(i) & O.Distance_km==d;
        ai=find(string(A.Site)==sites(i),1);
        r=r+1;
        rows{r}=summaryRow(O(idx,:),periodLabel,sites(i),d, ...
            expectedHours,A.Common_Coverage_pct(ai), ...
            A.ContiguousTransition_pct(ai),A.DynamicEligible(ai));
    end

    idx=O.Distance_km==d;
    r=r+1;
    rows{r}=summaryRow(O(idx,:),periodLabel,"ALL",d, ...
        expectedHours*numel(sites),pct(height(O(idx,:)),expectedHours*numel(sites)), ...
        NaN,false);
end

S=vertcat(rows{1:r});
end

% =========================================================================
function S = summarizeReferenceState(Ref,expectedHours,periodLabel)
sites=unique(string(Ref.Site),'stable');
distances=sort(unique(Ref.Distance_km))';

rows=cell(numel(sites)*numel(distances)+numel(distances),1);
r=0;

for j=1:numel(distances)
    d=distances(j);

    for i=1:numel(sites)
        idx=string(Ref.Site)==sites(i) & Ref.Distance_km==d;
        T=Ref(idx,:);
        [coverage,contig,eligible]=referenceTemporalStats(T,expectedHours);

        r=r+1;
        rows{r}=summaryRow(T,periodLabel,sites(i),d, ...
            expectedHours,coverage,contig,eligible);
    end

    idx=Ref.Distance_km==d;
    r=r+1;
    rows{r}=summaryRow(Ref(idx,:),periodLabel,"ALL",d, ...
        expectedHours*numel(sites),pct(nnz(idx),expectedHours*numel(sites)), ...
        NaN,false);
end

S=vertcat(rows{1:r});
end

% =========================================================================
function S = summaryRow(T,periodLabel,site,d,expectedHours,coverage,contig,eligible)
n=height(T);

fsoOnly = T.FSO_LinkMargin_dB>=0;
rfOnly = logical(T.RF_ServiceUsable) & T.RF_MCS_Index>=0;
hybrid = string(T.Controller_Action)~="SERVICE_OUTAGE";
rfResidence = string(T.Controller_Action)=="RF_BACKUP";
switches = nnz(logical(T.Controller_SwitchEvent));
outages = nnz(~hybrid);

if ismember("Controller_SelectedNominalRate_Mbps",string(T.Properties.VariableNames))
    meanRate=mean(T.Controller_SelectedNominalRate_Mbps,'omitnan');
else
    meanRate=NaN;
end

S=table;
S.Period=string(periodLabel);
S.Site=string(site);
S.Distance_km=d;
S.ObservedRows=n;
S.ExpectedHours=expectedHours;
S.Coverage_pct=coverage;
S.ContiguousTransition_pct=contig;
S.DynamicEligible=logical(eligible);
S.FSOOnlyAvailability_pct=pct(nnz(fsoOnly),n);
S.RFOnlyAvailability_pct=pct(nnz(rfOnly),n);
S.HybridAvailability_pct=pct(nnz(hybrid),n);
S.RFResidence_pct=pct(nnz(rfResidence),n);
S.Switches=switches;
S.Switches_per_1000h=1000*switches/max(n,1);
S.ServiceOutageHours=outages;
S.MeanSelectedNominalRate_Mbps=meanRate;
S.UpperLimitCluster_pct=pct(nnz(logical(T.Potential_UpperLimit_Cluster)),n);
end

% =========================================================================
function [coverage,contig,eligible] = referenceTemporalStats(T,expectedHours)
coverage=pct(height(T),expectedHours);

T=sortrows(T,'Nominal_Hour_UTC');
if height(T)>1
    dh=hours(diff(T.Nominal_Hour_UTC));
    contig=pct(nnz(dh==1),height(T)-1);
else
    contig=0;
end

eligible=coverage>=80 && contig>=80;
end

% =========================================================================
function C = comparePeriods(Sref,S25)
sites=unique(string(S25.Site),'stable');
distances=sort(unique(S25.Distance_km))';

rows=cell(numel(sites)*numel(distances),1);
r=0;

for j=1:numel(distances)
    for i=1:numel(sites)
        site=sites(i);
        d=distances(j);

        a=find(string(Sref.Site)==site & Sref.Distance_km==d,1);
        b=find(string(S25.Site)==site & S25.Distance_km==d,1);

        if isempty(a) || isempty(b), continue; end

        r=r+1;
        T=table;
        T.Site=site;
        T.Distance_km=d;
        T.ReferenceRows=Sref.ObservedRows(a);
        T.Holdout2025Rows=S25.ObservedRows(b);

        T.Reference_FSOOnlyAvailability_pct=Sref.FSOOnlyAvailability_pct(a);
        T.Holdout2025_FSOOnlyAvailability_pct=S25.FSOOnlyAvailability_pct(b);
        T.Delta_FSOOnlyAvailability_pp= ...
            S25.FSOOnlyAvailability_pct(b)-Sref.FSOOnlyAvailability_pct(a);

        T.Reference_RFOnlyAvailability_pct=Sref.RFOnlyAvailability_pct(a);
        T.Holdout2025_RFOnlyAvailability_pct=S25.RFOnlyAvailability_pct(b);
        T.Delta_RFOnlyAvailability_pp= ...
            S25.RFOnlyAvailability_pct(b)-Sref.RFOnlyAvailability_pct(a);

        T.Reference_HybridAvailability_pct=Sref.HybridAvailability_pct(a);
        T.Holdout2025_HybridAvailability_pct=S25.HybridAvailability_pct(b);
        T.Delta_HybridAvailability_pp= ...
            S25.HybridAvailability_pct(b)-Sref.HybridAvailability_pct(a);

        T.Reference_RFResidence_pct=Sref.RFResidence_pct(a);
        T.Holdout2025_RFResidence_pct=S25.RFResidence_pct(b);
        T.Delta_RFResidence_pp=S25.RFResidence_pct(b)-Sref.RFResidence_pct(a);

        T.Reference_Switches_per_1000h=Sref.Switches_per_1000h(a);
        T.Holdout2025_Switches_per_1000h=S25.Switches_per_1000h(b);
        T.Delta_Switches_per_1000h= ...
            S25.Switches_per_1000h(b)-Sref.Switches_per_1000h(a);

        T.Reference_MeanRate_Mbps=Sref.MeanSelectedNominalRate_Mbps(a);
        T.Holdout2025_MeanRate_Mbps=S25.MeanSelectedNominalRate_Mbps(b);
        T.Delta_MeanRate_Mbps= ...
            S25.MeanSelectedNominalRate_Mbps(b)-Sref.MeanSelectedNominalRate_Mbps(a);

        T.Holdout2025_Coverage_pct=S25.Coverage_pct(b);
        T.Holdout2025_ContiguousTransition_pct=S25.ContiguousTransition_pct(b);
        T.Holdout2025_DynamicEligible=S25.DynamicEligible(b);

        rows{r}=T;
    end
end

C=vertcat(rows{1:r});
end

% =========================================================================
function T = normalizeStateTime(T)
if ~isdatetime(T.Nominal_Hour_UTC)
    s=strtrim(string(T.Nominal_Hour_UTC));
    s=regexprep(s,'\+00:00$','');
    s=regexprep(s,'Z$','');
    T.Nominal_Hour_UTC=datetime(s, ...
        'InputFormat','yyyy-MM-dd HH:mm:ss','TimeZone','UTC');
else
    T.Nominal_Hour_UTC.TimeZone='UTC';
end
end

% =========================================================================
function q = visibilityQ(V_km)
q=nan(size(V_km));
valid=isfinite(V_km) & V_km>0;

i=valid & V_km>50;
q(i)=1.6;

i=valid & V_km>6 & V_km<=50;
q(i)=1.3;

i=valid & V_km>=1 & V_km<=6;
q(i)=0.16.*V_km(i)+0.34;

i=valid & V_km>=0.5 & V_km<1;
q(i)=V_km(i)-0.5;

i=valid & V_km<0.5;
q(i)=0;
end

% =========================================================================
function [kH,aH] = itu838Horizontal(f_GHz)
x=log10(f_GHz);

a=[-5.33980 -0.35351 -0.23789 -0.94158];
b=[-0.10008 1.26970 0.86036 0.64552];
c=[1.13098 0.45400 0.15354 0.16817];
m=-0.18961; c0=0.71147;
logkH=sum(a.*exp(-((x-b)./c).^2))+m*x+c0;
kH=10.^logkH;

a=[-0.14318 0.29591 0.32177 -5.37610 16.1721];
b=[1.82442 0.77564 0.63773 -0.96230 -3.29980];
c=[-0.55187 0.19822 0.13164 1.47828 3.43990];
m=0.67849; c0=-1.95537;
aH=sum(a.*exp(-((x-b)./c).^2))+m*x+c0;
end

% =========================================================================
function [Lgeo_dB,PrGeo_dBm] = fsoGeometry(cfg,d_km)
d_m=d_km*1000;
beamDiameter_m=cfg.fso.divergence_rad*d_m;
hGeo=min(1,(cfg.fso.rxApertureDiameter_m/beamDiameter_m)^2);
Lgeo_dB=-10*log10(hGeo);
PrGeo_dBm=cfg.fso.Pt_dBm-Lgeo_dB;
end

% =========================================================================
function L = fsplDb(f_GHz,d_km)
c=299792458;
L=20*log10(4*pi*(d_km*1000)*(f_GHz*1e9)/c);
end

% =========================================================================
function T = mcsTable2QAM256()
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

% =========================================================================
function assertNumericSame(a,b,tol,label)
same = (isinf(a)&isinf(b)&sign(a)==sign(b)) | ...
       (isnan(a)&isnan(b)) | ...
       (isfinite(a)&isfinite(b)&abs(a-b)<=tol);
if ~all(same)
    error('%s failed; max finite error = %.3g.',label, ...
        max(abs(a(isfinite(a)&isfinite(b))-b(isfinite(a)&isfinite(b))),[],'omitnan'));
end
end

% =========================================================================
function y = pct(num,den)
if den<=0
    y=NaN;
else
    y=100*num/den;
end
end

% =========================================================================
function safeRmdir(folder)
if isfolder(folder)
    try
        rmdir(folder,'s');
    catch
    end
end
end

% =========================================================================
function [cfg,sourceCfg] = syntheticConfig()
cfg=struct;
cfg.version='v1.6.1';
cfg.distanceSweep_km=[0.5 1 2 3 5];

cfg.policy.fsoUsableMargin_dB=0;
cfg.policy.fsoExitMargin_dB=10;
cfg.policy.fsoReentryMargin_dB=12;
cfg.policy.rfServiceFloorSNR_dB=10;
cfg.policy.reentryConsecutiveHours=2;
cfg.policy.contiguousStep_hours=1;

cfg.mcs.primaryImplementationGap_dB=3;

sourceCfg=struct;
sourceCfg.fso.lambda_um=1.55;
sourceCfg.fso.Pt_dBm=15;
sourceCfg.fso.divergence_rad=2.5e-3;
sourceCfg.fso.rxApertureDiameter_m=0.20;
sourceCfg.fso.receiverSensitivity_dBm=-51.25;
sourceCfg.fso.receiverBERtarget=1e-3;
sourceCfg.fso.receiverRate_bps=1e9;
sourceCfg.fso.visibilityFactor_5to2=1.31;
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
