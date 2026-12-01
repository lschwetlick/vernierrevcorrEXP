function noisyVernier_matrix_run
% Run ten blocks of the selected condition.
% Read subject-specific eccentricity and condition-specific signal strength
% from subject_calib_parameters.xlsx beside this launcher.

% ------------------ housekeeping ------------------
clear all

%% ------------------ Run settings dialog ------------------
[subjectID, selectedFlankerNumber] = getRunSettings();

if isempty(subjectID)
    return; % Cancelled.
end

p.subjnr = subjectID;

experimentFolder = fileparts(mfilename('fullpath'));

%% ------------------ CSV settings ------------------

defaultEccentricity = 7;   % Degrees.
defaultSignalStrength = 255;

settingsFile = fullfile( ...
    experimentFolder, 'subject_calib_parameters.csv');

switch selectedFlankerNumber
    case 0
        signalColumn = 'SS_Baseline';
        selectedFlankerType = 'none';
        selectedFlankerRows = 1;

    case 1
        signalColumn = 'SS_1F';
        selectedFlankerType = 'surround';
        selectedFlankerRows = 1;

    case 11
        signalColumn = 'SS_manyF';
        selectedFlankerType = 'surround';
        selectedFlankerRows = 9;
end

[selectedEccentricity, selectedSignalStrength, ...
    eccentricitySource, signalStrengthSource] = ...
    getSubjectSettings(settingsFile, subjectID, ...
        defaultEccentricity, defaultSignalStrength, signalColumn);

fprintf('Subject %s: eccentricity = %g degrees (%s).\n', ...
    subjectID, selectedEccentricity, eccentricitySource);

fprintf('%s: signal strength = %g (%s).\n', ...
    signalColumn, selectedSignalStrength, signalStrengthSource);
%% ------------------ Experiment parameters ------------------

p.TestMode = 0;                  % 0: participant; 1: simulated; 9: fast simulated.

% Selected condition.
p.FlankerNumber = selectedFlankerNumber;
p.FlankerType = selectedFlankerType;
p.FlankerRows = selectedFlankerRows;
p.StimEcc_deg = selectedEccentricity;
p.SignalStrength255 = selectedSignalStrength;

% Angular size of one noise cell.
p.CellSize_arcsec = 345;

% Positions.
p.StimEcc_deg = 7;  % Equivalent to 81 cells on this setup.
p.FixEcc_deg = 0;

% Trial settings.
p.PracticeTrials = 10;           % Per block.
p.Trials = 100;                  % Valid regular trials per block.
p.VernierDuration =250;         % Milliseconds.

numberOfBlocks = 10;

%% ------------------ Create session folder ------------------
subjectFolder = fullfile(experimentFolder, 'Data', subjectID);

if ~exist(subjectFolder, 'dir')
    mkdir(subjectFolder);
end

% Session numbers are counted separately for each flanker condition.
entries = dir(subjectFolder);
sessionNumbers = [];

pattern = sprintf('^session_(\\d+)_flankers_%d$', ...
    selectedFlankerNumber);

for k = 1:numel(entries)
    if ~entries(k).isdir
        continue;
    end

    token = regexp(entries(k).name, pattern, 'tokens', 'once');

    if ~isempty(token)
        sessionNumbers(end + 1) = str2double(token{1});
    end
end

sessionNumber = max([0, sessionNumbers]) + 1;

sessionFolder = fullfile(subjectFolder, ...
    sprintf('session_%03d_flankers_%d', ...
        sessionNumber, selectedFlankerNumber));

[created, message] = mkdir(sessionFolder);

if ~created
    error('Could not create session folder: %s', message);
end

%% ------------------ Save session settings ------------------
sessionInfo = struct( ...
    'SubjectID', subjectID, ...
    'SessionNumber', sessionNumber, ...
    'StartTime', datetime('now'), ...
    'FlankerNumber', selectedFlankerNumber, ...
    'FlankerRows', selectedFlankerRows, ...
    'StimEcc_deg', selectedEccentricity, ...
    'EccentricitySource', eccentricitySource, ...
    'EccentricityFile', settingsFile, ...
    'SignalStrength255', selectedSignalStrength, ...
    'SignalStrengthSource', signalStrengthSource, ...
    'SignalStrengthColumn', signalColumn, ...
    'NumberOfBlocks', numberOfBlocks);

sessionInfo.Parameters = p;

save(fullfile(sessionFolder, 'session_info.mat'), 'sessionInfo');

%% ------------------ Run blocks ------------------
% All blocks use the same selected condition and signal strength.
parameterNames = fieldnames(p);
parameterValues = struct2cell(p);

p_pvcell = reshape( ...
    [parameterNames, parameterValues].', 1, []);

for blockNumber = 1:numberOfBlocks

    resultsFilename = fullfile(sessionFolder, ...
        sprintf('%s_session_%03d_block_%02d.mat', ...
            subjectID, sessionNumber, blockNumber));

    fprintf('\nBlock %d of %d: %s, signal strength %g.\n', ...
        blockNumber, numberOfBlocks, signalColumn, selectedSignalStrength);

    noisyVernier(p_pvcell{:}, ...
        'ResultsFilename', resultsFilename, ...
        'SessionNumber', sessionNumber, ...
        'BlockNumber', blockNumber);
end

waitForClosingWord( ...
    {'La session est terminée. Veuillez appeler l''expérimentateur pour fermer la fenêtre.', ...
     '', ...
     'Session finished. Please call the experimenter to close the window.'}, ...
    'done');


%% ------------------------------------------------------------------------
function [subjectID, flankerNumber] = getRunSettings()
% Ask for subject ID and flanker condition.

    subjectID = '';
    flankerNumber = [];
    flankerOptions = [0, 1, 11];

    d = dialog( ...
        'Name', 'Start Vernier experiment', ...
        'Position', [300 300 380 230], ...
        'CloseRequestFcn', @(src, ~) delete(src));

    movegui(d, 'center');

    uicontrol('Parent', d, ...
        'Style', 'text', ...
        'Position', [25 175 100 25], ...
        'HorizontalAlignment', 'left', ...
        'String', 'Subject ID:');

    idField = uicontrol('Parent', d, ...
        'Style', 'edit', ...
        'Position', [140 175 210 28], ...
        'HorizontalAlignment', 'left', ...
        'BackgroundColor', 'white');

    uicontrol('Parent', d, ...
        'Style', 'text', ...
        'Position', [25 125 110 25], ...
        'HorizontalAlignment', 'left', ...
        'String', 'Flanker number:');

    conditionField = uicontrol('Parent', d, ...
        'Style', 'popupmenu', ...
        'Position', [140 125 210 28], ...
        'String', {'No squares', 'One square', '9 rows x 11 columns'}, ...
        'Value', 2);

    errorLabel = uicontrol('Parent', d, ...
        'Style', 'text', ...
        'Position', [25 65 330 45], ...
        'ForegroundColor', [0.8 0 0], ...
        'HorizontalAlignment', 'left', ...
        'String', '');

    uicontrol('Parent', d, ...
        'Style', 'pushbutton', ...
        'Position', [140 20 100 32], ...
        'String', 'Start', ...
        'Callback', @startRun);

    uicontrol('Parent', d, ...
        'Style', 'pushbutton', ...
        'Position', [250 20 100 32], ...
        'String', 'Cancel', ...
        'Callback', @(~, ~) delete(d));

    uiwait(d);

    function startRun(~, ~)
        enteredID = strtrim(get(idField, 'String'));

        if isempty(regexp(enteredID, ...
                '^[A-Za-z0-9][A-Za-z0-9_-]*$', 'once'))

            set(errorLabel, 'String', ...
                ['Enter an ID using letters, numbers, hyphens or ' ...
                 'underscores; start with a letter or number.']);
            return;
        end

        subjectID = enteredID;
        flankerNumber = flankerOptions(get(conditionField, 'Value'));

        delete(d);
    end
end


%% ------------------------------------------------------------------------
function [eccentricity, signalStrength, eccSource, signalSource] = ...
    getSubjectSettings(filename, subjectID, defaultEcc, ...
        defaultSignal, signalColumn)
% Read eccentricity and the selected condition's signal strength.
% Missing files, subjects, columns, or blank values use defaults.
% Invalid nonblank values produce an error.

    values = [defaultEcc, defaultSignal];
    sources = {'default: file not found', 'default: file not found'};
    columns = {'StimEcc_deg', signalColumn};

    if isfile(filename)
        opts = detectImportOptions(filename, 'Sheet', 1);

        if ~ismember('SubjectID', opts.VariableNames)
            error('Excel file must contain a SubjectID column.');
        end

        available = columns(ismember(columns, opts.VariableNames));

        opts = setvartype(opts, [{'SubjectID'}, available], 'string');
        settings = readtable(filename, opts);

        ids = strtrim(settings.SubjectID);
        matches = find(~ismissing(ids) & ...
            ids == string(strtrim(subjectID)));

        if numel(matches) > 1
            error('Subject "%s" appears more than once.', subjectID);
        end

        sources(:) = {'default: subject not listed'};

        if ~isempty(matches)
            for k = 1:numel(columns)
                column = columns{k};

                if ~ismember(column, settings.Properties.VariableNames)
                    sources{k} = 'default: column missing';
                    continue;
                end

                entries = settings.(column);
                valueText = strtrim(entries(matches));

                if ismissing(valueText) || strlength(valueText) == 0
                    sources{k} = 'default: value blank';
                    continue;
                end

                value = str2double(valueText);

                if ~isreal(value) || ~isfinite(value) || value < 0
                    error('Invalid %s for subject "%s".', ...
                        column, subjectID);
                end

                if k == 1 && value ~= round(value)
                    error('StimEcc_deg must be a whole number of cells.');
                end

                values(k) = value;
                sources{k} = 'Excel lookup';
            end
        end
    end

    eccentricity = values(1);
    signalStrength = values(2);
    eccSource = sources{1};
    signalSource = sources{2};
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