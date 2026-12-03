%% RUN_ALL_HYBRID_FSO_RF_2021_2025
% Reproduces the final 2021--2025 analysis with one command.
%
% Scientific chronology:
%   2021--2023 : development and policy selection
%   2024       : retrospective chronological holdout 1
%   2025       : retrospective chronological holdout 2
%   2021--2025 : descriptive aggregate only
%
% Set rebuild2025FromRaw=false to use the included audited 2025 physical
% state instead of rebuilding it from the NOAA and ERA5 ZIP archives.

clear; clc; close all;
rebuild2025FromRaw = true;
runCoreReproduction = true;

packageRoot = fileparts(mfilename('fullpath'));
codeDir = fullfile(packageRoot,'01_Code','Unified_2021_2025');
coreCodeDir = fullfile(packageRoot,'01_Code','Core_2021_2024');
inputDir = fullfile(packageRoot,'02_Inputs');
includedResultsDir = fullfile(packageRoot,'03_Results');
outputRoot = fullfile(packageRoot,'05_Reproduced_Results');

addpath(codeDir);
addpath(coreCodeDir);
if ~isfolder(outputRoot), mkdir(outputRoot); end

referenceState = fullfile(inputDir,'Hybrid_2021_2024_MultiDistance_State.csv');
controllerConfig = fullfile(inputDir,'Hybrid_Controller_Config.mat');

if rebuild2025FromRaw
    noaaZip = fullfile(inputDir,'NOAA_GHCNh_2025.zip');
    era5Zip = fullfile(inputDir,'ERA5_Rainfall_2025.zip');
    physical2025Dir = fullfile(outputRoot,'Holdout_2025_Physical_State');

    BUILD_2025_PHYSICAL_STATE('selftest');
    BUILD_2025_PHYSICAL_STATE('run',noaaZip,era5Zip, ...
        controllerConfig,referenceState,physical2025Dir);
    state2025 = fullfile(physical2025Dir, ...
        'Hybrid_2025_Holdout_MultiDistance_State.csv');
else
    state2025 = fullfile(includedResultsDir, ...
        'Holdout_2025_Physical_State', ...
        'Hybrid_2025_Holdout_MultiDistance_State.csv');
end

assert(isfile(referenceState),'Missing 2021--2024 physical state.');
assert(isfile(controllerConfig),'Missing frozen controller configuration.');
assert(isfile(state2025),'Missing 2025 physical state.');

if runCoreReproduction
    common2021_2024 = fullfile(includedResultsDir,'Core_2021_2024', ...
        'Iraqi_Hourly_FSO_RF_CommonObserved_2021_2024.csv');
    assert(isfile(common2021_2024),'Missing 2021--2024 common-hour input.');

    benchmarkDir = fullfile(outputRoot,'Core_2021_2024_Benchmark');
    robustnessDir = fullfile(outputRoot,'Core_2021_2024_Robustness');
    q1Dir = fullfile(outputRoot,'Core_2021_2024_Q1_Extension');

    HYBRID_FSO_RF_POLICY_BENCHMARK_v1_7('selftest');
    HYBRID_FSO_RF_POLICY_BENCHMARK_v1_7('audit', ...
        referenceState,controllerConfig);
    HYBRID_FSO_RF_POLICY_BENCHMARK_v1_7('run', ...
        referenceState,controllerConfig,benchmarkDir);

    HYBRID_FSO_RF_ROBUSTNESS_ANALYSIS_v1_8('selftest');
    HYBRID_FSO_RF_ROBUSTNESS_ANALYSIS_v1_8('audit', ...
        referenceState,controllerConfig,common2021_2024);
    HYBRID_FSO_RF_ROBUSTNESS_ANALYSIS_v1_8('run', ...
        referenceState,controllerConfig,common2021_2024,robustnessDir);

    HYBRID_FSO_RF_Q1_EXTENSION_v2_0_R2('selftest');
    HYBRID_FSO_RF_Q1_EXTENSION_v2_0_R2('audit', ...
        referenceState,controllerConfig);
    HYBRID_FSO_RF_Q1_EXTENSION_v2_0_R2('run', ...
        referenceState,controllerConfig,q1Dir);
end

verify2024Dir = fullfile(outputRoot,'Holdout_2024_Reproduction');
policy2025Dir = fullfile(outputRoot,'Holdout_2025_Policy');
unifiedDir = fullfile(outputRoot,'Unified_2021_2025');

VERIFY_2024_FIXED_POLICY(referenceState,controllerConfig,verify2024Dir);
EVALUATE_2025_FIXED_POLICY('selftest');
EVALUATE_2025_FIXED_POLICY('run',state2025,policy2025Dir);
UNIFIED_2021_2025_ANALYSIS(referenceState,state2025, ...
    controllerConfig,unifiedDir);
POLICY_ENDPOINT_RELIABILITY_AUDIT(referenceState,state2025,unifiedDir);
CAUSAL_TEMPORAL_ROBUSTNESS_AUDIT(referenceState,state2025,unifiedDir);

fprintf('\nALL REQUESTED ANALYSES COMPLETED\n');
fprintf('Development period             : 2021--2023\n');
fprintf('Retrospective holdout 1        : 2024\n');
fprintf('Retrospective holdout 2        : 2025\n');
fprintf('Retuning in either holdout     : NO\n');
fprintf('Pareto-endpoint audit          : COMPLETED\n');
fprintf('Causal/temporal robustness     : COMPLETED\n');
fprintf('Core reproducibility analyses  : %s\n', ...
    string(runCoreReproduction));
fprintf('Reproduced results folder      : %s\n\n',outputRoot);
