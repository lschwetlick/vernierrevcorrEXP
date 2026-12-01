function noisyVernier_check_run

% ------------------ housekeeping ------------------
clear all

% ------------------ launch the code with GUI ------------------
[subjectID, selectedEccentricity] = getRunSettings();

if isempty(subjectID)  
    return; % Cancelled.
end

p.subjnr = subjectID;


% Keep the ID safe for use in folder and file names.
if isempty(regexp(subjectID, '^[A-Za-z0-9][A-Za-z0-9_-]*$', 'once'))
    errordlg( ...
        'Use letters, numbers, hyphens, or underscores. Start with a letter or number.', ...
        'Invalid subject ID', ...
        'modal');
    return;
end

% Read calibrated strengths from Excel.
% Read calibrated strengths from CSV.
experimentFolder = fileparts(mfilename('fullpath'));
settingsFile = fullfile( ...
    experimentFolder, 'subject_calib_parameters.csv');

opts = detectImportOptions(settingsFile);
opts = setvartype(opts, 'SubjectID', 'string');
settings = readtable(settingsFile, opts);

row = find(strcmpi(strtrim(string(settings.SubjectID)), subjectID));

assert(numel(row) == 1, ...
    'CSV must contain exactly one row for this subject.');

strengthSources = {'SS_Baseline', 'SS_1F', 'SS_manyF'};

signalStrengths = [ ...
    settings.SS_Baseline(row), ...
    settings.SS_1F(row), ...
    settings.SS_manyF(row)];

assert(isnumeric(signalStrengths) && ...
       all(isfinite(signalStrengths)) && all(signalStrengths > 0), ...
    'All three calibrated signal strengths must be positive numbers.');


% Use a stable data location beside this launcher.
experimentFolder = fileparts(mfilename('fullpath'));
subjectFolder = fullfile( ...
    experimentFolder, 'Data', p.subjnr, 'CalibrationChecks');

if ~exist(subjectFolder, 'dir')
    mkdir(subjectFolder);
end

% Find the highest existing session number.
entries = dir(subjectFolder);
sessionNumbers = [];

for k = 1:numel(entries)
    if ~entries(k).isdir
        continue;
    end

    pattern = '^session_(\d+)$';

    token = regexp(entries(k).name, pattern, 'tokens', 'once');

    if ~isempty(token)
        sessionNumbers(end + 1) = str2double(token{1});
    end
end

sessionNumber = max([0, sessionNumbers]) + 1;

sessionFolder = fullfile(subjectFolder, ...
    sprintf('session_%03d', sessionNumber));

[created, message] = mkdir(sessionFolder);
if ~created
    error('Could not create session folder: %s', message);
end

% Record the session immediately, including if the experiment is interrupted.
sessionInfo = struct( ...
    'SubjectID', p.subjnr, ...
    'SessionNumber', sessionNumber, ...
    'StartTime', datetime('now'), ...
    'RunType', 'CalibrationCheck', ...
    'StimEcc_deg', selectedEccentricity);

save(fullfile(sessionFolder, 'session_info.mat'), 'sessionInfo');


%% ------------------ set parameters ----------------------
p.TestMode   = 9;          % 0 normal, 1 auto-response, 9 fast+auto
p.Language = 'French';
% ------------------ grid definition ----------------
% p.Grid.elemPx = 3;          
% Angular size of one noise cell.
p.CellSize_arcsec = 320.6773;

% Vernier and fixation.
p.LineWidth_arcsec = 640;
p.FixLineWidth_arcsec = 320;
p.FixLen_arcsec = 1924;

p.VernierOffset_arcsec = 1282;
p.VernierLength_arcsec = 2565;
p.VernierGap_arcsec = 640;

% Square.
p.SquareFlankerWidth_arcsec = 5130;

p.FlankerInterspacing_arcsec = 3527;
p.FlankerRowSpacing_arcsec = 3527;

p.CueDiameter_arcsec = 500; %640

% ------------------ task/sequence -------------------
p.PracticeTrials = 10;
p.Trials         = 100;
%p.FrameRate = 120;
p.VernierDuration=250;

p.UseQuest = false;
p.VernierAbsentFraction = 0;
p.StartTrialReps = [0 0];


%% ------------------ prepare all nine combinations ------------------

conditionNames = {'Baseline', 'Crowding', 'Uncrowding'};
flankerNumbers = [0, 1, 11];
flankerRows = [1, 1, 9];
flankerTypes = {'none', 'surround', 'surround'};

[conditionIndex, strengthIndex] = ndgrid(1:3, 1:3);

runPlan = table( ...
    conditionIndex(:), strengthIndex(:), ...
    'VariableNames', {'ConditionIndex', 'StrengthIndex'});

% Randomize the nine combinations.
runPlan = runPlan(randperm(height(runPlan)), :);

save(fullfile(sessionFolder, 'check_plan.mat'), ...
    'runPlan', 'signalStrengths', 'settingsFile', ...
    'conditionNames', 'strengthSources');

%% ------------------ run the nine blocks ------------------

for block = 1:height(runPlan)
    c = runPlan.ConditionIndex(block);
    s = runPlan.StrengthIndex(block);

    p.FlankerNumber = flankerNumbers(c);
    p.FlankerRows = flankerRows(c);
    p.FlankerType = flankerTypes{c};

    p.StimEcc_deg = selectedEccentricity;
    p.SignalStrength255 = signalStrengths(s);

    p.SessionNumber = sessionNumber;
    p.BlockNumber = block;

    p.ResultsFilename = fullfile(sessionFolder, sprintf( ...
        '%s_check_block_%02d_%s_SSfrom_%s.mat', ...
        p.subjnr, block, conditionNames{c}, strengthSources{s}));

    fprintf('\nBlock %d/9: %s, strength %.2f from %s calibration\n', ...
        block, conditionNames{c}, signalStrengths(s), ...
        strengthSources{s});

    parameterNames = fieldnames(p);
    parameterValues = struct2cell(p);

    p_pvcell = reshape( ...
        [parameterNames, parameterValues].', 1, []);

    noisyVernier(p_pvcell{:});
end

end

function [subjectID, eccentricity] = getRunSettings()
% Select participant and eccentricity.
% Eccentricity is specified in degrees.

    subjectID = '';
    eccentricity = [];

    d = dialog( ...
        'Name', 'Start Vernier condition check',...
        'Position', [300 300 430 300], ...
        'CloseRequestFcn', @(src,~) delete(src));

    movegui(d, 'center');

    % Participant ID
    uicontrol('Parent', d, ...
        'Style', 'text', ...
        'Position', [25 245 145 25], ...
        'HorizontalAlignment', 'left', ...
        'String', 'Subject ID:');

    idField = uicontrol('Parent', d, ...
        'Style', 'edit', ...
        'Position', [185 245 215 28], ...
        'HorizontalAlignment', 'left', ...
        'BackgroundColor', 'white');
    

    % Eccentricity
    uicontrol('Parent', d, ...
        'Style', 'text', ...
        'Position', [25 145 155 25], ...
        'HorizontalAlignment', 'left', ...
        'String', 'Eccentricity (degrees):');

    eccentricityField = uicontrol('Parent', d, ...
        'Style', 'edit', ...
        'Position', [185 145 215 28], ...
        'HorizontalAlignment', 'left', ...
        'BackgroundColor', 'white', ...
        'String', '7');

    % Validation messages
    errorLabel = uicontrol('Parent', d, ...
        'Style', 'text', ...
        'Position', [25 65 375 60], ...
        'ForegroundColor', [0.8 0 0], ...
        'HorizontalAlignment', 'left', ...
        'String', '');

    uicontrol('Parent', d, ...
        'Style', 'pushbutton', ...
        'Position', [185 20 100 32], ...
        'String', 'Start', ...
        'Callback', @startRun);

    uicontrol('Parent', d, ...
        'Style', 'pushbutton', ...
        'Position', [300 20 100 32], ...
        'String', 'Cancel', ...
        'Callback', @(~,~) delete(d));

    uiwait(d);

    function startRun(~, ~)
        enteredID = strtrim(get(idField, 'String'));
        enteredEccentricity = str2double( ...
            get(eccentricityField, 'String'));

        if isempty(regexp(enteredID, ...
                '^[A-Za-z0-9][A-Za-z0-9_-]*$', 'once'))
            set(errorLabel, 'String', ...
                ['Enter an ID using letters, numbers, hyphens or ' ...
                 'underscores; start with a letter or number.']);
            return;
        end

        if ~isfinite(enteredEccentricity) || ...
                ~isreal(enteredEccentricity) || ...
                enteredEccentricity < 0
        
            set(errorLabel, 'String', ...
                'Eccentricity must be a nonnegative number in degrees.');
            return;
        end

        subjectID = enteredID;
        eccentricity = enteredEccentricity;

        delete(d);
    end
end