function noisyVernier_calib_run
% Calibrate all three conditions, once each, in randomized order.
% Enter the subject ID and eccentricity once at the start.

[subjectID, selectedEccentricity] = getRunSettings();
if isempty(subjectID)
    return;
end

experimentFolder = fileparts(mfilename('fullpath'));
subjectFolder = fullfile(experimentFolder, 'Data', subjectID, 'Calibration');
if ~exist(subjectFolder, 'dir')
    mkdir(subjectFolder);
end

% Continue session numbering, including earlier single-condition sessions.
entries = dir(subjectFolder);
sessionNumbers = [];
for k = 1:numel(entries)
    if ~entries(k).isdir
        continue;
    end
    token = regexp(entries(k).name, ...
        '^session_(\d+)_(?:flankers_\d+|all_conditions)$', 'tokens', 'once');
    if ~isempty(token)
        sessionNumbers(end + 1) = str2double(token{1});
    end
end
sessionNumber = max([0, sessionNumbers]) + 1;
sessionFolder = fullfile(subjectFolder, ...
    sprintf('session_%03d_all_conditions', sessionNumber));
[created, message] = mkdir(sessionFolder);
if ~created
    error('Could not create session folder: %s', message);
end

%% Common calibration settings
p.subjnr = subjectID;
p.TestMode = 0;
p.PracticeTrials = 10;
p.Trials = 100;
p.StimEcc_deg = selectedEccentricity;
p.SignalStrength255 = 127; % Starting guess for each independent QUEST.
p.UseQuest = true;
p.QuestGuessSD = 0.5;
p.QuestBeta = 3.5;
p.QuestDelta = 0.01;
p.QuestStrengthRange = [1 255];
p.VernierAbsentFraction = 0;
p.SessionNumber = sessionNumber;

%% Randomize the three conditions once
flankerNumbers = [0 1 11];
flankerRows = [1 1 9];
flankerTypes = {'none', 'surround', 'surround'};
conditionNames = {'Baseline', 'Crowding', 'Uncrowding'};
runOrder = randperm(3);

sessionInfo = struct( ...
    'SubjectID', subjectID, ...
    'SessionNumber', sessionNumber, ...
    'StartTime', datetime('now'), ...
    'RunType', 'Calibration', ...
    'StimEcc_deg', selectedEccentricity, ...
    'FlankerNumbers', flankerNumbers(runOrder));
sessionInfo.ConditionNames = conditionNames(runOrder);
save(fullfile(sessionFolder, 'session_info.mat'), 'sessionInfo', 'p');

%% Run each condition without reopening the launcher dialog
for block = 1:3
    condition = runOrder(block);
    p.FlankerNumber = flankerNumbers(condition);
    p.FlankerRows = flankerRows(condition);
    p.FlankerType = flankerTypes{condition};
    p.BlockNumber = block;
    p.ResultsFilename = fullfile(sessionFolder, ...
        sprintf('%s_session_%03d_block_%02d_%s.mat', ...
        subjectID, sessionNumber, block, conditionNames{condition}));

    fprintf('Calibration %d/3: %s (%d flankers).\n', ...
        block, conditionNames{condition}, p.FlankerNumber);

    parameterNames = fieldnames(p);
    parameterValues = struct2cell(p);
    p_pvcell = reshape([parameterNames, parameterValues].', 1, []);
    noisyVernier(p_pvcell{:});
end

% Generate reports only after all three calibrations have finished.
files = dir(fullfile(sessionFolder, '*_block_*.mat'));
for k = 1:numel(files)
    checkCalibration(fullfile(files(k).folder, files(k).name));
end
end

function [subjectID, eccentricity] = getRunSettings()
% Select participant and eccentricity once for all three conditions.
% Eccentricity is specified in degrees.

    subjectID = '';
    eccentricity = [];

    d = dialog( ...
        'Name', 'Start Vernier calibration', ...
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