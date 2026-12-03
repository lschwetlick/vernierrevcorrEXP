function noisyVernier_check_run

% ------------------ housekeeping ------------------
clear all

% ------------------ launch the code with GUI ------------------
subjectID = getRunSettings();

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

selectedEccentricity = settings.StimEcc_deg(row);

assert(isnumeric(selectedEccentricity) && ...
       isscalar(selectedEccentricity) && ...
       isfinite(selectedEccentricity) && selectedEccentricity >= 0, ...
       'CSV eccentricity must be a nonnegative number in degrees.');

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
p.TestMode   = 0;          % 0 normal, 1 auto-response, 9 fast+auto


% ------------------ task/sequence -------------------
p.PracticeTrials = 10;
p.Trials         = 100;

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

waitForClosingWord( ...
    {'La session est terminée. Veuillez appeler l''expérimentateur pour fermer la fenêtre.', ...
     '', ...
     'Session finished. Please call the experimenter to close the window.'}, ...
    'done');

% report card (PDF) of this session, in its folder
checkCalibrationChecks(sessionFolder);

end
function subjectID = getRunSettings()
% Ask for participant ID. Eccentricity is read from CSV.

    subjectID = '';

    d = dialog( ...
        'Name', 'Start Vernier condition check', ...
        'Position', [300 300 430 200], ...
        'CloseRequestFcn', @(src,~) delete(src));

    movegui(d, 'center');

    uicontrol('Parent', d, ...
        'Style', 'text', ...
        'Position', [25 140 145 25], ...
        'HorizontalAlignment', 'left', ...
        'String', 'Subject ID:');

    idField = uicontrol('Parent', d, ...
        'Style', 'edit', ...
        'Position', [185 140 215 28], ...
        'HorizontalAlignment', 'left', ...
        'BackgroundColor', 'white');

    errorLabel = uicontrol('Parent', d, ...
        'Style', 'text', ...
        'Position', [25 65 375 55], ...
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

        if isempty(regexp(enteredID, ...
                '^[A-Za-z0-9][A-Za-z0-9_-]*$', 'once'))
            set(errorLabel, 'String', ...
                ['Use letters, numbers, hyphens or underscores. ' ...
                 'Start with a letter or number.']);
            return;
        end

        subjectID = enteredID;
        delete(d);
    end
end

function waitForClosingWord(message, requiredWord)
% Block execution until the exact required word is entered.

    dlg = dialog( ...
        'Name', 'Session complete', ...
        'Position', [500 400 500 250], ...
        'WindowStyle', 'modal', ...
        'CloseRequestFcn', @(~,~) []); % Disable the X button.

    movegui(dlg, 'center');

    uicontrol(dlg, ...
        'Style', 'text', ...
        'Position', [20 110 460 120], ...
        'String', message, ...
        'FontSize', 12);

    entry = uicontrol(dlg, ...
        'Style', 'edit', ...
        'Position', [80 75 260 30], ...
        'BackgroundColor', 'white', ...
        'FontSize', 12);

    status = uicontrol(dlg, ...
        'Style', 'text', ...
        'Position', [20 45 380 25], ...
        'ForegroundColor', [0.8 0 0], ...
        'String', '');

    uicontrol(dlg, ...
        'Style', 'pushbutton', ...
        'Position', [160 10 100 30], ...
        'String', 'Confirm', ...
        'Callback', @checkWord);

    uicontrol(entry);
    uiwait(dlg);

    function checkWord(~, ~)
        if strcmp(get(entry, 'String'), requiredWord)
            delete(dlg);
        else
            set(status, 'String', 'Incorrect word. Please try again.');
        end
    end
end