function noisyVernier_calib_run

% ------------------ housekeeping ------------------
clear all

% ------------------ launch the code with GUI ------------------
[subjectID, selectedFlankerNumber, selectedEccentricity] = getRunSettings();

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



% Use a stable data location beside this launcher.
experimentFolder = fileparts(mfilename('fullpath'));
subjectFolder = fullfile( ...
    experimentFolder, 'Data', p.subjnr, 'Calibration');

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

    pattern = sprintf('^session_(\\d+)_flankers_%d$', ...
    selectedFlankerNumber);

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

% Record the session immediately, including if the experiment is interrupted.
sessionInfo = struct( ...
    'SubjectID', p.subjnr, ...
    'SessionNumber', sessionNumber, ...
    'StartTime', datetime('now'), ...
    'RunType', 'Calibration', ...
    'FlankerNumber', selectedFlankerNumber, ...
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
p.VernierLength_arcsec = 2346.4;
p.VernierGap_arcsec = 640;

% Square.
p.SquareFlankerWidth_arcsec = 4692.8;

p.FlankerInterspacing_arcsec = 3527;
p.FlankerRowSpacing_arcsec = 3527;

p.CueDiameter_arcsec = 500; %640

% ------------------ task/sequence -------------------
p.PracticeTrials = 10;
p.Trials         = 100;
%p.FrameRate = 120;
p.VernierDuration=250;

p.UseQuest = true;
p.QuestGuessSD = 0.5;
p.QuestBeta = 3.5;
p.QuestDelta = 0.01;
p.QuestStrengthRange = [1 255];

%% ------------------ set the conditions --------

% Editable calibration settings.
nBlocks = 1;
signalStrength = 127;  % Initial threshold guess, not a fixed intensity.

% Map the dialog selection to the intended square arrangement.
if selectedFlankerNumber == 0
    selectedFlankerType = 'none';
    selectedFlankerRows = 1;
elseif selectedFlankerNumber == 1
    selectedFlankerType = 'surround';
    selectedFlankerRows = 1;
else
    selectedFlankerType = 'surround';
    selectedFlankerRows = 9;
end

conditions = {{ ...
    'FlankerNumber', selectedFlankerNumber, ...
    'FlankerType', selectedFlankerType, ...
    'FlankerRows', selectedFlankerRows, ...
    'StimEcc_deg', selectedEccentricity,...
    'SignalStrength255', signalStrength}};

conditions = repmat(conditions, 1, nBlocks);


%% ------------------ run the shuffled blocks --------
randOrder             = randperm(length(conditions));
shuffledConditions    = conditions(randOrder);


try
    for cc = 1:length(shuffledConditions)
        chosenCond = shuffledConditions{cc};
       ResultsFilename = fullfile(sessionFolder, ...
    sprintf('%s_session_%03d_block_%02d.mat', ...
        p.subjnr, sessionNumber, cc));

       parameterNames = fieldnames(p);
parameterValues = struct2cell(p);

p_pvcell = reshape( ...
    [parameterNames, parameterValues].', 1, []);

               noisyVernier(p_pvcell{:}, chosenCond{:}, ...
    'ResultsFilename', ResultsFilename, ...
    'SessionNumber', sessionNumber, ...
    'BlockNumber', cc);
    end
catch e
    rethrow(e);
end

end

function [subjectID, flankerNumber, eccentricity] = getRunSettings()
% Select participant, flanker condition, and eccentricity.
% Eccentricity is specified in degrees.

    subjectID = '';
    flankerNumber = [];
    eccentricity = [];
    flankerOptions = [0, 1, 11];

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

    % Flanker selection
    uicontrol('Parent', d, ...
        'Style', 'text', ...
        'Position', [25 195 145 25], ...
        'HorizontalAlignment', 'left', ...
        'String', 'Flanker condition:');

    conditionField = uicontrol('Parent', d, ...
        'Style', 'popupmenu', ...
        'Position', [185 195 215 28], ...
        'String', {'No squares', 'One square', '9x11 squares'}, ...
        'Value', 2);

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
        flankerNumber = flankerOptions(get(conditionField, 'Value'));
        eccentricity = enteredEccentricity;

        delete(d);
    end
end