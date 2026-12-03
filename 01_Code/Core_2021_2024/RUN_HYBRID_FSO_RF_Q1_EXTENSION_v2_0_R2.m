% RUN_HYBRID_FSO_RF_Q1_EXTENSION_v2_0_R2
% Portable runner for the corrected Q1 extension. It resolves package inputs
% relative to this script and does not require machine-specific paths.

dataDir=fileparts(mfilename('fullpath'));
codeDir=fileparts(dataDir);
packageRoot=fileparts(codeDir);
addpath(dataDir,'-begin');
clear HYBRID_FSO_RF_Q1_EXTENSION_v2_0_R2
rehash path

analysisFile=which('HYBRID_FSO_RF_Q1_EXTENSION_v2_0_R2');
expectedFile=fullfile(dataDir,'HYBRID_FSO_RF_Q1_EXTENSION_v2_0_R2.m');
assert(~isempty(analysisFile),'The R2 analysis file is not visible to MATLAB.');
assert(strcmpi(strrep(analysisFile,'/','\'),strrep(expectedFile,'/','\')), ...
    'MATLAB resolved another R2 copy: %s',analysisFile);
analysisText=fileread(analysisFile);
assert(contains(analysisText,'v2.0-r2') && ...
    contains(analysisText,'CandidateRowIndex'), ...
    'The selected analysis file is not the corrected v2.0-r2 source.');
fprintf('Verified analysis file: %s\n',analysisFile);
fprintf('Verified code revision: v2.0-r2\n');

stateFile=fullfile(packageRoot,'02_Inputs','Hybrid_2021_2024_MultiDistance_State.csv');
configFile=fullfile(packageRoot,'02_Inputs','Hybrid_Controller_Config.mat');
outDir=fullfile(packageRoot,'05_Reproduced_Results','Core_2021_2024_Q1_Extension');

HYBRID_FSO_RF_Q1_EXTENSION_v2_0_R2('selftest');
HYBRID_FSO_RF_Q1_EXTENSION_v2_0_R2('audit',stateFile,configFile);
R=HYBRID_FSO_RF_Q1_EXTENSION_v2_0_R2( ...
    'run',stateFile,configFile,outDir); %#ok<NASGU>

fprintf('Results folder: %s\n',outDir);
