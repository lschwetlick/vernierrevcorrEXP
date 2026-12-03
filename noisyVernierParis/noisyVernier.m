function noisyVernier(varargin)
% Present a peripheral vernier, either alone, inside one square, or inside
% the central square of an array of squares.
%
% The vernier and squares form the signal, which is added to the noise.
% Noise is generated on a grid of square cells, each measuring
% Grid.elemPx × Grid.elemPx screen pixels and containing one noise value.
%
% Spatial parameters ending in _e are expressed in grid cells and converted
% to pixels before drawing. Smaller cells produce finer noise; larger cells
% produce coarser noise. Changing Grid.elemPx also scales stimulus dimensions
% when their values in grid cells remain unchanged.
% In a fraction of trials VernierAbsentFraction, the vernier is absent.
% Text is available both in English and French.
%
%################# History ##############################
% 07.09.2025 (MA = Melissa Allouche, LPSY @ EPFL)
%   * First version, code adapted from maskedVernier.m
% 13.10.2025:
%   * implemented gaussian noise, noise cell elements can be chosen to be
%   a specific number of pixels
%   * implemented flanker type: surround target with square(s) 
%   * flankers and vernier align with cell elements in noise
% 28.10.2025:
%   * implementing saving trial-by-trial randomized noise patch
% 27.7.2026:
%   * implementing version that runs in Paris (lpsy-free)
% 21.10.2026:
%   * added noise clipping to randomized patch
%   * replaced RectFlankerLength + RectFlankerWidth with
%   SquareFlankerWidth, since we always use squares
%   * SD clipping of resampled internal noise patch was added; not present in pilots
% 13.11.2026:
%   * added Grid2Arc function, changed saving section, 
%   * added Uniform and Binary noise types, removed p.BackgroundType and
%   added "None" to p.NoiseDistribution
%   * added option to have the flanker borders included in randomization
%   * consolidated displayInfo and sci into just sci
%   * added MATLAB/OS/GStreamer version reporting
%   * prints window dimensions and measured refresh rate
%   * increased Wait times
%   * XY pairs into vectors for simplification 
%   * NoiseClip [] disables clipping
%   * removed heldatcapture and initialpress
%   * used nominal refresh rate
%   * simulated responses based on a Quadrant-template, looking at mean
%   intensitities within a quadrant
% 03.12.2026:
%   * removed audio feedback and replaced with visual feedback
%   * added EyeTracking capabilities
%   * modified sizes and instructions
%   * 
%#########################################################

global sci p pp et

%% --- Parse function parameters
p = inputParser;

%% General
p.addParameter('TestMode', 0, @isscalar);                           % 0: Production.
                                                                    % 1: Generate responses automatically w/o speeding up trial timing.
                                                                    % 9: Run the experiment with the fewest shortcuts possible, while rushing through fast and quietly.

p.addParameter('Screen',  [],  @isscalar);                          % Psychtoolbox screen ID;
p.addParameter('ResultsFilename', [], @(x) isempty(x) || ischar(x));% [] = automatic filename; character path = specified file; '' = no saving
p.addParameter('ScreenDist', 56, @(x) isscalar(x) && x>0);          % [cm] Distance eye-to-monitor.
                               
p.addParameter('InfoScreenFct', ...                                 % Handle of a info screen presentation function,
    @(wnd, txt, isTest, language, varargin) ...                     % pointing to: [isEsc] = ShowInfo(wnd, txt, isTest,language,showExamples);
    showInfoScreenPTB(wnd, txt, isTest, language, varargin{:}));    % See showInfoScreenPTB for  more info.                                                                              

p.addParameter('subjnr', 'dummy', @ischar);                         % Subjnr

%% Trials
p.addParameter('PracticeTrials', 10, @isscalar);                    % Number of practice trials
                                                                   

p.addParameter('StartTrialReps', [3,6], @isvector);                 % Start-of-block confirmation: require 3 consecutive correct responses
                                                                    % or stop after 6 valid attempts.
                                                                    % Each attempt generates new noise and selects the offset direction again.
                                                                    % These attempts are vernier-present.
                                                                    % Earlier attempts are labelled practice; the final attempt counts as
                                                                    % the first regular trial.
                                                                    % Disable with [0,0], [0,1], or [1,1].

p.addParameter('Trials', 80, @isscalar);                            % Number of regular trials (excluding practice trials)
p.addParameter('ResponseTimeout', 3, @isscalar);                    % [s] Starting to count from stimulus offset (0:infinite). 0 means wait indefinitely.


p.addParameter('ITI', 0.6, @isvector);                              % [s] Minimum interval from the end of response handling
                                                                    % (including feedback and key release) to preparation of the next trial.
                                                                    % A two-element vector [min max] selects a random interval each trial.
                                                                    % Texture preparation and FixDur occur afterward, before vernier onset.
p.addParameter( 'FrameRate', [], ...                                % [Hz] Frame rate, either empty [] which keeps the frame rate as previously set 
    @(x) isempty(x) || ...                                          % by other programs or in the monitor or must be one single finite value > 0                
         (isscalar(x) && ... 
          x > 0));


%% Display 
                                                                
p.addParameter('BgLum', 50, @isscalar);                             % [%] Background Luminance
                      
p.addParameter('FixLineColor', [0, 0, 255], @isvector);               % [rgb] fixation cross line color
p.addParameter('FixDur', 0.7, @isscalar);                           % [s] fixation cross presentation duration at the start of each trial
p.addParameter('VernierDuration', 250, @isscalar);                  % [ms] vernier/target presentation duration

p.addParameter('FlankerType', 'surround', @ischar);                 % Flanker type: 'surround', 'none'. 'Surround' means the vernier target is embedded inside a central flanker 

p.addParameter('FlankerNumber', 11, @isscalar);                     % [#] Squares per row, including the central surround.
                                                                    % Use an odd positive number for a symmetric surround arrangement.
                                                                    % 0 or FlankerType = 'none' disables all flankers.
p.addParameter('FlankerRows',  9,...                                % [#] number of rows of flankers, including the central row; 
    @(x) isscalar(x) &&  x > 0 && mod(x, 2) == 1);                  % must be an odd positive integer.
             

p.addParameter('StimSide', 1, @isscalar);                           % [0, -1, 1] side of screen the stimulus is presented on, alternating randomly (0), left (-1) or right (+1)


%% Grid & Noise
p.addParameter('Grid', struct(), @isstruct);                        % Grid definition: Grid.elemPx specifies the cell size in pixels.



p.addParameter('NoiseMean255', 127.5, @isscalar);                   % [0-255] Noise mean background intensity.                
p.addParameter('NoiseSD255', 32, @isscalar);                        % Noise standard deviation 
p.addParameter('NoiseClipSD', 3, @(x) isempty(x) || (isscalar(x)))  % noise clipping limit [SDs], [] disables clipping
p.addParameter('SignalStrength255', 30, @isscalar);                 % [0-255] additive intensity/signal strength 
p.addParameter('RandomFlanker', 0, @isscalar);                      % [0, 1] Randomize the noise cells within the flanker border (or not)

p.addParameter('NoiseDistribution', 'Gaussian', ...                 % Binary Noise generated deviations of −NoiseSD255 or +NoiseSD255
    @(x) any(strcmpi(x, {'Gaussian', 'Uniform', 'Binary','None'})));

p.addParameter('VernierAbsentFraction',0, ...                    % [0-1]Requested fraction of regular trials without a vernier.
    @(x) isscalar(x) && x >= 0 && x <= 1);                          % Rounded to a whole trial count; the first regular trial is always present.
                                                                    % Practice trials are always vernier-present.

%% Optional QUEST calibration
p.addParameter('UseQuest', false, @isscalar);

p.addParameter('QuestGuessSD', 0.5, ...
    @(x) isscalar(x) && x > 0);  % Prior SD in log10 strength.

p.addParameter('QuestBeta', 3.5, ...
    @(x) isscalar(x) && x > 0);  % Assumed psychometric slope.

p.addParameter('QuestDelta', 0.01, ...
    @(x) isscalar(x) && x >= 0 && x < 1); % Blind-response fraction.

p.addParameter('QuestStrengthRange', [1 255], ...
    @(x) isnumeric(x) && numel(x) == 2 && ...
         all(isfinite(x)) && x(1) > 0 && x(2) > x(1));

%% Session information

p.addParameter('SessionNumber', [], ...                             % Session number assigned by the run script for this subject/flanker condition.
    @(x) isempty(x) || ...
    (isscalar(x) && x >= 1 && x == fix(x)));

p.addParameter('BlockNumber', [], ...                               % Block number within the session, supplied by the run script.
    @(x) isempty(x) || ...
    (isscalar(x) && x >= 1 && x == fix(x)));

p.addParameter('Language', 'French', ...                           % English/French as the chosen language for instructions and text
    @(x) any(strcmpi(x, {'English', 'French'})));


%% Spatial geometry in visual-angle units
% Supply these values from the launcher.
p.addParameter('CellSize_arcsec', 345, @isscalar);                   % [arcsecs] Cell size of the units in the grid

p.addParameter('LineWidth_arcsec', 640, @isscalar);                  % [arcsecs] Nominal vernier/flanker line width (other geo: 3)
p.addParameter('FixLineWidth_arcsec', 320, @isscalar);               % [arcsecs] Fixation-cross line width
p.addParameter('FixLen_arcsec', 1924, @isscalar);                     % [arcsecs] Full length of each fixation-cross arm
p.addParameter('CueDiameter_arcsec', 500, @isscalar);                % [arcsecs] Cue diameter size

p.addParameter('VernierOffset_arcsec', 1282, @isscalar);              % [arcsecs] Vernier offset size in terms of elements (other geo: 3)
p.addParameter('VernierLength_arcsec', 2765, @isscalar);              % [arcsecs] Total length in terms of grid elements, must be even for equal segments
p.addParameter('VernierGap_arcsec', 640, @isscalar);                 % [arcsecs] Vernier gap size in terms of grid elements (other geo: 2)

p.addParameter('FlankerInterspacing_arcsec', 2762.4752, @isscalar);        % [arcsecs] Spacing between flankers including central one (other geo: 8)
p.addParameter('FlankerRowSpacing_arcsec', 2762.4752, @isscalar);          % [arcsecs] Vertical edge-to-edge gap between rows (other geo: 8)
p.addParameter('SquareFlankerWidth_arcsec', 5520, @isscalar);         % [arcsecs] Width of square (and also height, since it is a square, even) (other geo: 28)
                                                                    % Square outer width and height 
                                                                    % Also defines the randomized-noise region, even when flankers are absent:
                                                                    % RandomFlanker = 0: patch side = SquareFlankerWidth_e - 2*LineWidth_e.
                                                                    % RandomFlanker = 1: patch side = SquareFlankerWidth_e, including the border.


p.addParameter('StimEcc_deg', 6.9, @isscalar);                       % [deg] Target distance from fixation; Must be supplied.
p.addParameter('FixEcc_deg', 0, @isscalar);                         % [deg] Fixation displacement from screen center; positive values shift it left.


%% Eyetracker
p.addParameter('EyeTrack',1,@isscalar);                             % Eyetracker used or not used, used by default
p.addParameter('FixCheckTimeoutMs', 1000, @isscalar);               % [ms] time after which fixation check fails if no fixation has occured 
p.addParameter('FixCheckMs', 100, @isscalar);                       % [ms] how long fixation must be maintained for
p.addParameter('FixCheckRadius', 1.5, @isscalar);                   % [deg] fixation area around the marker: 1.5 deg








%% --- Parse
p.parse(varargin{:});
p = p.Results;

if p.UseQuest
    p.VernierAbsentFraction = 0;
    p.StartTrialReps = [0 0];
end

% Require a grid with a positive integer cell size in pixels.
% assert(isstruct(p.Grid) && isscalar(p.Grid) && ...
%        isfield(p.Grid, 'elemPx'), ...
%        'Supply Grid.elemPx: the noise-cell size in pixels.');


%% --- Validate geometry parameters

% Positive integer dimensions, expressed in grid cells.
% validateattributes(p.LineWidth_e, {'numeric'}, ...
%     {'scalar', 'real', 'finite', 'integer', 'positive'});


% Zero columns disables flankers; otherwise require an odd column count.
assert(p.FlankerNumber >= 0 && (p.FlankerNumber == 0 || mod(p.FlankerNumber, 2) == 1), ...
    'FlankerNumber must be zero or a positive odd integer.');


% Fast automated test mode
if p.TestMode==9
    p.ITI = 0.05;
    p.VernierDuration = 10; 
    p.FixDur=0.05;
end

if p.TestMode~=0
    p.EyeTrack = 0;
end

% Validate text options and standardize their spelling/capitalization.
p.FlankerType = validatestring( ...
    p.FlankerType, ...
    {'none', 'surround'});



% --- relevant structs etc.
sci         = struct(); % Window information and display timing.
pp          = struct(); % Derived parameters after conversion of p to pp
data        = struct(); % Trial-by-trial results.
trialNoise  = struct('patch', {}, 'meta', {}); % Empty array of noise records.
pmtr        = struct(); % Run metadata and result summaries.
experimentError = [];
et = [];                % eyetracker info

timestamp = char(datetime('now', 'Format', 'yyyyMMdd_HHmmss'));
try
    %% Basic PTB initialization
    PsychDefaultSetup(1);
    KbName('UnifyKeyNames');

    % Randomization
    rng('shuffle');

    % Timing checks
    Screen('Preference', 'SkipSyncTests', double(p.TestMode ~= 0));
    
    % Ensure no old PTB windows remain
    Screen('CloseAll');
    Priority(0);
    ShowCursor;
    ListenChar(0);
    
    % Warm up commonly used modules
    PsychHID('NumDevices');
    KbCheck;
    GetSecs;
    WaitSecs(0.1);
    

    %% --- Open the screen.    
   
    if isempty(p.Screen)
        p.Screen = max(Screen('Screens'));
    end

    sci = Screen('Resolution', p.Screen);
    if ~isempty(p.FrameRate)
        Screen( 'Resolution',p.Screen,[], [], p.FrameRate);
         WaitSecs(1);
        sci = Screen('Resolution', p.Screen);
    end

    pp.BgLum = min(255, round(p.BgLum/100*255));
    [wnd, wndRect] = Screen('OpenWindow',p.Screen, luminanceCorrection(pp.BgLum), []);

    sci.wnd = wnd;
    sci.rect = wndRect;
    [sci.width, sci.height] = Screen('WindowSize', wnd);
    sci.hz = Screen('NominalFrameRate', sci.wnd);
    sci.ifi = 1 / sci.hz;
    sci.slack = sci.ifi / 2;

    fprintf('\nWindow size: %d x %d pixels\n', sci.width, sci.height);
    fprintf('Nominal refresh rate: %.3f Hz\n\n', sci.hz);
    
    HideCursor;
    
    % Load an identity color lookup table
    % LoadIdentityClut(wnd); % REMOTE
    Screen('BlendFunction', wnd, GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);   

    prepDrawPrettyText(wnd);
    InitializePsychSound(1);

    [screenWidthMm, ~] = ...
    Screen('DisplaySize', p.Screen);
    if screenWidthMm <= 0
        error('Psychtoolbox could not determine the physical screen size.');
    end


    % Physical display geometry and angular conversion factors.
    sci.Width_cm = screenWidthMm / 10;
    sci.ScreenDistance_cm = p.ScreenDist;
    
    sci.PixelSize_cm = sci.Width_cm / sci.width;
    sci.PixelToArcdeg = (sci.PixelSize_cm / sci.ScreenDistance_cm) * (180 / pi);
    
    sci.PixelToArcmin = 60 * sci.PixelToArcdeg;
    sci.PixelToArcsec = 3600 * sci.PixelToArcdeg;

    %% Eyetracker
    % to-do: 6 character hash and some signifier that it is our experiment 
    % no special characters


    pmtr.EyeTracking = struct();
    pmtr.EyeTracking.Enabled = logical(p.EyeTrack);
    if p.EyeTrack

    pmtr.EyeTracking.HostFilename = '';
    pmtr.EyeTracking.LocalFilename = '';

        if p.FlankerNumber == 1
            letter = 'c';
        elseif p.FlankerNumber == 11
            letter = 'u';
        else
            letter = 'n';
        end

        eyeFilename = sprintf('%s%s_%s.edf',p.ResultsFilename(1:end-4), letter, timestamp);
        resultsFilename = sprintf('s%02d%sb%02d.edf',p.SessionNumber,letter,p.BlockNumber);
        et = EyeTracker(wnd, resultsFilename, eyeFilename);
        et.showFixArea = false; % settings go here, before setup: true draws the fixation areas as circles; false (the default) hides them
        et.bgCol = luminanceCorrection(pp.BgLum); % calibration and validation background = the window's
        et.setup();
        et.fixRadiusPx = p.FixCheckRadius / sci.PixelToArcdeg;
        et.fixCheckMs = p.FixCheckMs;
        et.fixCheckTimeoutMs= p.FixCheckTimeoutMs;
        et.illumination = 3;    
        et.sendSettings;
        % Save eye-tracking metadata
        pmtr.EyeTracking.HostFilename = resultsFilename;
        pmtr.EyeTracking.LocalFilename = eyeFilename;
        pmtr.EyeTracking.FixRadiusPx = et.fixRadiusPx;
        pmtr.EyeTracking.Illumination = et.illumination;
        pmtr.EyeTracking.FixCheckTimeoutMs = et.fixCheckTimeoutMs;
        pmtr.EyeTracking.FixCheckMs = et.fixCheckMs;
    end
        
    
%% Convert requested angular geometry to the drawing grid

    % A noise cell must contain a whole number of screen pixels.
    validateattributes(p.CellSize_arcsec, {'numeric'}, ...
        {'scalar', 'real', 'finite', 'positive'});
    
    p.Grid.elemPx = round(p.CellSize_arcsec / sci.PixelToArcsec);
    
    assert(p.Grid.elemPx >= 1, ...
        'Requested cell size rounds to less than one screen pixel.');

    % Actual angular size of a cell after pixel rounding.
    cellArcsec = p.Grid.elemPx * sci.PixelToArcsec;

    % Convert geometry to whole grid cells.
    geometryNames = { ...
        'LineWidth', ...
        'FixLineWidth', ...
        'FixLen', ...
        'VernierOffset', ...
        'VernierLength', ...
        'VernierGap', ...
        'FlankerInterspacing', ...
        'FlankerRowSpacing', ...
        'SquareFlankerWidth'};

    pmtr.Geometry.Requested.CellSize_arcsec = p.CellSize_arcsec;
    pmtr.Geometry.Realized.CellSize_arcsec = cellArcsec;
    
    for k = 1:numel(geometryNames)
        name = geometryNames{k};
    
        requested = p.([name '_arcsec']);
        validateattributes(requested, {'numeric'}, ...
            {'scalar', 'real', 'finite', 'nonnegative'});
    
        cells = round(requested / cellArcsec);
        p.([name '_e']) = cells;
    
        pmtr.Geometry.Requested.([name '_arcsec']) = requested;
        pmtr.Geometry.Realized.([name '_arcsec']) = cells * cellArcsec;
    end

    % Eccentricities: degrees -> whole grid cells.
    p.StimEcc_e = round(p.StimEcc_deg * 3600 / cellArcsec);
    p.FixEcc_e = round(p.FixEcc_deg * 3600 / cellArcsec);
    
    pmtr.Geometry.Requested.StimEcc_deg = p.StimEcc_deg;
    pmtr.Geometry.Requested.FixEcc_deg = p.FixEcc_deg;
    
    pmtr.Geometry.Realized.StimEcc_deg = ...
        p.StimEcc_e * cellArcsec / 3600;
    pmtr.Geometry.Realized.FixEcc_deg = ...
        p.FixEcc_e * cellArcsec / 3600;
    
    % Cue dots are drawn directly in pixels.
    validateattributes(p.CueDiameter_arcsec, {'numeric'}, ...
        {'scalar', 'real', 'finite', 'positive'});
    
    pp.CueDiameter = round(p.CueDiameter_arcsec / sci.PixelToArcsec);
    
    assert(pp.CueDiameter >= 1, ...
        'Requested cue diameter rounds to less than one screen pixel.');

    pmtr.Geometry.Requested.CueDiameter_arcsec = p.CueDiameter_arcsec;
    pmtr.Geometry.Realized.CueDiameter_arcsec = ...
        pp.CueDiameter * sci.PixelToArcsec;
      
    assert(p.VernierLength_e >= 2 && ...
           mod(p.VernierLength_e, 2) == 0, ...
        'Converted Vernier length must contain an even number of cells.');
    
    assert(p.SquareFlankerWidth_e > 0 && ...
           mod(p.SquareFlankerWidth_e, 2) == 0, ...
        'Converted square width must contain an even number of cells.');
    
    assert(p.FixLineWidth_e >= 1 && p.FixLen_e >= 1, ...
        'Converted fixation dimensions must be at least one cell.');

    % Line thickness must occupy at least one cell.
    assert(p.LineWidth_e >= 1, ...
        'Converted line width must be at least one cell.');

    % Full Vernier bounding box, including offset and gap.
    vWidth_e  = p.LineWidth_e + p.VernierOffset_e;
    vHeight_e = p.VernierLength_e + p.VernierGap_e;

    % Square interior, excluding its borders.
    innerSide_e = p.SquareFlankerWidth_e - 2*p.LineWidth_e;

    assert(innerSide_e > 0, ...
        'Square width must exceed twice the line width.');

    % Matching parity allows exact centring using whole-cell indices.
    assert( ...
        mod(vWidth_e, 2) == mod(p.SquareFlankerWidth_e, 2) && ...
        mod(vHeight_e, 2) == mod(p.SquareFlankerWidth_e, 2), ...
        'Vernier bounding-box dimensions and square width must have matching parity.');

    % Preserve your requirement of one empty cell on every side.
    assert( ...
        vWidth_e <= innerSide_e - 2 && ...
        vHeight_e <= innerSide_e - 2, ...
        'Vernier must leave at least one empty cell on every side inside the square.');

    % system info
    [~,sci.OSVersion] = dos('ver');
    sci.OSVersion = strtrim(sci.OSVersion);
    sci.MATLAB = version(); 
    [status, gstInfo] = system('gst-inspect-1.0 --version');
    if status == 0
        sci.GStreamer = strtrim(gstInfo);
    else
        sci.GStreamer = 'Version unavailable';
    end


    %% --- Conversion from GRID to ARCSEC for reporting and metadata
  
    convert_params = {  'LineWidth_e', 'FixLineWidth_e', ...
                        'VernierOffset_e', 'VernierLength_e',...
                        'VernierGap_e','FlankerInterspacing_e',...
                        'FlankerRowSpacing_e', 'SquareFlankerWidth_e',...
                        'StimEcc_e', 'FixLen_e'};

    % Configured geometry: StimEcc in degrees; all other fields in arcseconds.
    grid2arc = Grid2arc(convert_params);
    pmtr.Geometry.Angular = grid2arc;
    
    %% --- Unit conversion and rounding of parameter values 
    % --- (from grid/arcsec to pixel) or (from ms to frames) to use for rendering
    
    pp.NoiseDistribution = p.NoiseDistribution;
    pp.RandomFlanker = p.RandomFlanker;

    % Colors / luminance
    pp.FixLineColor     = p.FixLineColor;

    % Grid dimensions from the validated cell size.
    pp.elemPx = p.Grid.elemPx;
    pp.nCols = floor(sci.width / pp.elemPx);
    pp.nRows = floor(sci.height / pp.elemPx);
    pp.cellW = pp.elemPx;
    pp.cellH = pp.elemPx;

    % Line thicknesses
    pp.LineWidth    = pp.elemPx * p.LineWidth_e;
    pp.FixLineWidth = pp.elemPx * p.FixLineWidth_e;

    % Fixation cross half-length from total length (cells)
    pp.FixSize  = pp.elemPx * p.FixLen_e * 0.5;

    % Vernier geometry (in pixels)
    pp.VernierGap = pp.elemPx * p.VernierGap_e;
    pp.VernierLength = pp.elemPx * p.VernierLength_e;
    pp.VernierOffset = pp.elemPx * p.VernierOffset_e;
   
    % Eccentricities
    pp.StimEcc = pp.elemPx * p.StimEcc_e;
    pp.FixEcc = pp.elemPx * p.FixEcc_e;
    % Actual fixation position in pixels.
    pp.posFix = [sci.width, sci.height]/2 - [pp.FixEcc, 0];

    if p.EyeTrack
        et.fixPosition = pp.posFix;
        et.sendSettings();
    end

    % Orientation & timing
    pp.VernierDuration = max(1, round(msec2frame(p.VernierDuration)));

    % Flankers
    pp.FlankerNumber = p.FlankerNumber;
    pp.FlankerType   = p.FlankerType;
    pp.FlankerRows  = p.FlankerRows;
    pp.FlankerInterspacing  = pp.elemPx * p.FlankerInterspacing_e;
    pp.FlankerRowSpacing  = pp.elemPx * p.FlankerRowSpacing_e;
    pp.SquareFlankerWidth     = pp.elemPx * p.SquareFlankerWidth_e;

    % Noise Parameters
    pp.NoiseMean255      = p.NoiseMean255;
    pp.NoiseSD255        = p.NoiseSD255;        
    pp.NoiseClipSD       = p.NoiseClipSD;
    pp.SignalStrength    = p.SignalStrength255;  

    if p.UseQuest
        pmtr.QUEST.Target = 0.75;
        pmtr.QUEST.NumberOfUpdates = 0;
    
        pmtr.QUEST.q = QuestCreate( ...
            log10(p.SignalStrength255), ... % Prior threshold guess.
            p.QuestGuessSD, ...             % Prior uncertainty.
            pmtr.QUEST.Target, ...          % Target accuracy.
            p.QuestBeta, ...                % Psychometric slope.
            p.QuestDelta, ...               % Blind-response fraction.
            0.5, ...                       % Chance accuracy: left/right.
            0.01, ...                      % Internal log10 grid spacing.
            5);                            % Internal threshold range.
    
        pmtr.QUEST.Estimate255 = NaN;
        pmtr.QUEST.Interval95_255 = [NaN NaN];
    end

    
    %% Background Noise Generator
    bgCenter = [sci.width, sci.height] / 2;

    % Record the state used to generate the frozen background.
    rng(1236);
    pmtr.Randomization.BackgroundState = rng;
    SetNoise(bgCenter);

    % Record the starting state for trial randomization.
    rng('shuffle');
    pmtr.Randomization.TrialStartState = rng;

    %% --- Keys & instructions

    leftKey  = KbName('LeftArrow');
    rightKey = KbName('RightArrow');
    escKey   = KbName('ESCAPE');

    keyList = [leftKey, rightKey];

    if strcmpi(p.Language, 'French')
        Instructions = [ ...
            'Dans cette partie de l''expérience, un vernier vous sera présenté.\n' ...
            'Indiquez la direction du décalage du segment inférieur du vernier\n' ...
            'à l''aide des touches fléchées gauche et droite.\n\n' ...
            'Attendez que le vernier disparaisse avant de répondre.\n\n' ...
            'Gardez votre regard fixé sur la croix de fixation.\n' ...
            'Ne déplacez pas vos yeux vers les stimuli.\n\n' ...
            'Appuyez sur n''importe quelle touche pour commencer la calibration oculaire'];
    else
        Instructions = [ ...
            'In this part of the experiment, you will be presented\n' ...
            'with a vernier. Report the direction of bottom segment of the vernier using\n' ...
            'the left and right arrow keys.\n\n' ...
            'Wait until the vernier disappears before responding.\n\n' ...
            'Keep looking at the fixation cross.\n' ...
            'Do not move your eyes towards the stimuli.\n\n' ...
            'Press any key to continue to eye calibration.'];
    end
    Screen('Flip', wnd);

    % Show instructions; nonzero test modes skip waiting for a keypress.
    isEsc = p.InfoScreenFct(wnd, Instructions, p.TestMode ~= 0, p.Language, true);

    if isEsc 
        error('Aborted with ESC...'); 
    end

    % Record arrow and Escape presses throughout each attempt.
    queueKeys = zeros(1,256);
    queueKeys([keyList escKey]) = 1;
    KbQueueCreate([], queueKeys);
    sci.responseQueueCreated = true;
    KbQueueStart;
    
    % Calibration Starts here
     if p.EyeTrack
        et.calibrate();
        et.validate();
        
        % Recording Starts here
        if ~et.startRecording()
                error('The tracker could not start recording.');
        end
    end

    %% --- Practice/regular loop.
    dataCnt = 0;
    minusPlusOne = [-1,1];
    vOffsetDir = minusPlusOne(randi(2));
    sameDirCnt = 0;
    phaseName = {'regular','practice'};
    maxTrialCnt = [p.Trials, p.PracticeTrials];    
    startTrialCnt = [0,0];

    % --- Define vernier-absent catch trials and set which trials they are   
    nVernierAbsent = min(p.Trials - 1, round(p.VernierAbsentFraction*p.Trials));
    vernierAbsentSchedule = false(1, p.Trials); % true = vernier absent
    vernierAbsentSchedule(1 + randperm(p.Trials - 1, nVernierAbsent)) = true;

    % Save the planned catch-trials schedule for this block.
    pmtr.Randomization.VernierAbsentSchedule = vernierAbsentSchedule;

    for isPracticePhase=[1,0]
        if maxTrialCnt(isPracticePhase+1)==0
            continue; 
        end

        isEsc = p.InfoScreenFct(wnd, phaseName{isPracticePhase+1}, any(p.TestMode==[1,9]),p.Language);
        if isEsc
            error('Aborted with ESC...'); 
        end

        endOfTrialSecs = GetSecs();
        trialCntValid  = 0;

        while trialCntValid < maxTrialCnt(isPracticePhase+1)
            
            dataPoolBase = 0;
            reportLevel = pix2arcsec(pp.VernierOffset);

            if isPracticePhase
                dataPoolBase = dataPoolBase+4; 
            end

            % only vernier present trials in the practice phase
            if isPracticePhase
                isVernierAbsent = false;
            else
                % trialCntValid does not increase following an invalid trial (no response),
                % so an invalid catch trial will be repeated as a catch trial.
                % If an attempt is invalid, the next attempt uses that same schedule position
                nextValidTrial = trialCntValid + 1;
                isVernierAbsent = vernierAbsentSchedule(nextValidTrial);
            end

            % Randomize offset direction, allowing at most 4 consecutive presentations in the same direction (2 during practice).
            if minusPlusOne(randi(2))~=vOffsetDir || sameDirCnt==4 || (isPracticePhase && sameDirCnt==2)
                vOffsetDir = -vOffsetDir; sameDirCnt = 1;
            else
                sameDirCnt =  sameDirCnt + 1;
            end

            %% Positions (snap to grid cell centers)
            %center = [sci.width, sci.height]/2;

            %desiredFix = center - [pp.FixEcc, 0];    % Position fixation: positive FixEcc shifts it left of center.
            %pp.posFix=desiredFix;

            if p.StimSide == 0
                side = minusPlusOne(randi(2)); 
            else
                side=p.StimSide; 
            end

            % Position the stimulus relative to fixation and snap to the noise grid.
            pp.posStim = SnapToGrid(pp.posFix + [side*pp.StimEcc, 0]);
            pp.posStim = [pp.posStim(1), pp.posFix(2)];

            % Draw fixation and two location cues 
            DrawFixationCross(1,pp.FixLineColor);
            DrawCue(pp.FixLineColor, pp.CueDiameter);           
            Screen('Flip', sci.wnd);

            %% --- Stimulus presentation
            checkCounter = 0;

            while true
                iti = p.ITI(:)'.*[1,1]; 
                thisITI = iti(1) + diff(iti)*rand();
                waitDuration = max(0, endOfTrialSecs + thisITI - GetSecs());
                isEsc = waitForEscape(waitDuration); % wait for ITI while checking for escape

                if isEsc
                    break; 
                end

                % Fixed strength for practice and ordinary experimental runs.
                questBounded = false;
                
                if p.UseQuest && ~isPracticePhase
                    % QUEST returns log10 strength.
                    suggestedLogStrength = QuestQuantile(pmtr.QUEST.q);
                
                    % Restrict the recommendation to the permitted testing range.
                    logLimits = log10(p.QuestStrengthRange);
                
                    testedLogStrength = max(logLimits(1), ...
                        min(logLimits(2), suggestedLogStrength));
                
                    questBounded = testedLogStrength ~= suggestedLogStrength;
                
                    % Convert back to additive image-intensity units.
                    pp.SignalStrength = 10^testedLogStrength;
                end

                
                % Make Vernier and Flanker Signal Textures
                [sigTex,patch,meta,baseTex,displayedPatch] = MakeVernierSignalTextureAt(pp.posStim, vOffsetDir, ~isVernierAbsent);

                % Draw Fixation Cross + Noise (baseTex) 
                Screen('DrawTexture', sci.wnd, baseTex, [], pp.baseRect, 0, 0);
                DrawFixationCross(1,pp.FixLineColor);
                DrawCue(pp.FixLineColor, pp.CueDiameter);

                % Require all keys to be released before starting the attempt.
                while true
                    [keysDown, ~, keyCode] = KbCheck;
                
                    if keyCode(escKey)
                        error('Aborted with Escape.');
                    end
                
                    if ~keysDown
                        break;
                    end
                
                    WaitSecs('YieldSecs', 0.01);
                end
                
                % Discard earlier events immediately before presenting fixation.
                KbQueueFlush([], 3);

                % Present Fixation Cross + Noise (baseTex)
                flipLastSecs=Screen('Flip', sci.wnd);
                trialStartSecs=flipLastSecs;

                
                % send noise presentation time-stamp trialStartSecs
                if p.EyeTrack
                    % Draw Fixation Cross + Noise (baseTex) 
                    Screen('DrawTexture', sci.wnd, baseTex, [], pp.baseRect, 0, 0);
                    DrawFixationCross(1,pp.FixLineColor);
                    DrawCue(pp.FixLineColor, pp.CueDiameter);

                    et.sendEvent('habituationStart',dataCnt+1,trialStartSecs);
                    WaitSecs(p.FixDur);

                    if ~et.fixationCheck(pp.posFix, dataCnt+1)
                        checkCounter = checkCounter + 1;

                        % Discard this attempt's textures before retrying.
                        Screen('Close', sigTex);
                        Screen('Close', baseTex);

                        if checkCounter == 3
                            et.stopRecording();
                            et.validate(); % gaze never settled on the dot: check the calibration
                            % we assume that everything is fine after validation,
                            % so we start recording again 

                            if ~et.startRecording()
                                error('The tracker could not start recording.');
                            end

                        elseif checkCounter >= 4
                            p.InfoScreenFct(wnd, 'call', p.TestMode ~= 0, p.Language);
                            et.calibrate();
                            et.validate();

                            if ~et.startRecording()
                                error('The tracker could not start recording.');
                            end

                            checkCounter = 0 ;
                        else
                            p.InfoScreenFct(wnd, 'fixate', p.TestMode ~= 0, p.Language);
                            continue
                        end
                        % continue should send us to the beginnng of a new
                        % trial where the trial counter is not updated
                        % (preceeding trial doesn't count due to the fixation
                        % check failing
                        continue
                    end
                    checkCounter = 0;
                else
                    WaitSecs(p.FixDur);
                end


                % Draw & Present Vernier + Random Noise Patch (sigTex)
                Screen('DrawTexture', sci.wnd, sigTex, [], pp.baseRect, 0, 0);
                DrawCue(pp.FixLineColor, pp.CueDiameter);
                DrawFixationCross(p.StimEcc_e ~= 0,pp.FixLineColor);  
               
                [flipLastSecs, ~, ~, ~] = Screen('Flip', wnd);
                vernierOnsetSecs= flipLastSecs;
                if p.EyeTrack
                    et.sendEvent('vernierOnsetSecs',dataCnt+1,vernierOnsetSecs); % send timestamp to eyetracker
                end
                flipDelay   = frame2sec(pp.VernierDuration);
 
                % Present Fixation Cross + Noise (baseTex) & Wait for Response
                Screen('DrawTexture', sci.wnd, baseTex, [], pp.baseRect, 0, 0);
                DrawFixationCross(1,pp.FixLineColor)
                DrawCue(pp.FixLineColor, pp.CueDiameter);
                
                [lastStimOffset, ~, ~, missedLast] = Screen('Flip', wnd,  flipLastSecs + flipDelay - sci.slack);
                if p.EyeTrack
                    et.sendEvent('lastStimOffset',dataCnt+1,lastStimOffset); % send timestamp to eyetracker
                end
                isTimingErrLast = missedLast > 0;

               
                
                %% --- Check whether fixation was maintained 
                % TO-DO: fixated should be true if fixation was within the window and
                % complete will give false if traces are missing
                %[fixated, complete] = et.trialFixation(pp.posFix); % afterwards: was it on the dot in every sample?
                fixated = true;
                complete = true;

                % Clean up: discard open textures
                Screen('Close', sigTex);

                %--- First check for response.
                if isEsc
                    break
                end
                %--- Await response.
                if any(p.TestMode==[1,9])
                    %--- Fake response.
                    if any(dataCnt==[3,20])
                        %--- No response
                        keyIdx = 0;
                        responseSecs = GetSecs()+20;
                    elseif any(dataCnt==[5,22])
                        %--- Early response 100 ms before stimulus offset
                        keyIdx = 1;
                        responseSecs = lastStimOffset - 100e-3;
                    else
                        keyIdx = simulateVernierResponse(displayedPatch);
                        % Simulated response 100–250 ms after stimulus disappearance.
                        responseSecs = lastStimOffset + 0.1 + 0.15*rand();

                    end
                    if p.TestMode~=9
                        pause(0.1);
                    end
                    %--- Immediate Escape check.
                    [keyIsDown, ~, keyCode] = KbCheck;
                    isEsc = keyIsDown && keyCode(escKey);

                else
                     %--- Wait for left arrow, right arrow, Escape, or timeout.
               [isEsc, keyIdx, responseSecs] = getKeyPTB( ...
                    keyList, escKey, p.ResponseTimeout, lastStimOffset);
                end

                break
            end

            %% --- Handle response
            

            if isEsc
                error('Aborted with Escape.');
            end

            endOfTrialSecs = GetSecs();

            if p.EyeTrack
                et.sendEvent('TrialEnd', dataCnt+1, endOfTrialSecs, sprintf('fixated: %d complete: %d recording: %d', ...
                    fixated, complete, et.isRecording()));
            end

            
            %---
            if keyIdx
                answerTi = 1000*(responseSecs-lastStimOffset);    % Reaction time in milliseconds relative to stimulus offset. 
                %--- Check for early response.
                isValid = answerTi > 0;                           
                isEarly = ~isValid;
                isValid = isValid && fixated && complete;
                answerDir = minusPlusOne(keyIdx);

                if ~isVernierAbsent
                    isHit = answerDir == vOffsetDir;
                else
                    % Predict the response from the displayed noise. 
                    % Base feedback on predicted response
                    expectedKey = simulateVernierResponse(displayedPatch);
                    expectedDir = minusPlusOne(expectedKey);
                    isHit = answerDir == expectedDir;
                end

            else
                %--- We have no response
                isValid = 0;
                isHit = 0;
                answerTi = -1;
                isEarly = 0;
                answerDir = -1;
                
            end

            
            if isEarly || ~isValid || ~fixated || ~complete
                % Early response or timeout or not fixated 
                % or incomplete tracking samples gives yellow feedback
                feedbackColor = [255 255 0];  
            elseif isHit
                feedbackColor = pp.FixLineColor;    % Correct.
            else
                feedbackColor = [255 0 0];    % Incorrect.
            end

            % Show feedback on the same background, without the signal.
            Screen('DrawTexture', sci.wnd, baseTex, [], pp.baseRect, 0, 0);
            DrawCue(pp.FixLineColor, pp.CueDiameter);
            DrawFixationCross(true, feedbackColor);
            Screen('Flip', sci.wnd);

            % Show feedback for 300 ms; fast simulation skips the delay.
            if p.TestMode ~= 9
                if waitForEscape(0.3)
                    error('Aborted with Escape.');
                end
            end

            % Restore the fixation dot.
            Screen('DrawTexture', sci.wnd, baseTex, [], pp.baseRect, 0, 0);
            DrawCue(pp.FixLineColor, pp.CueDiameter);
            DrawFixationCross();
            Screen('Flip', sci.wnd);

            % The background texture is no longer needed.
            Screen('Close', baseTex);

            % kbreleasewait replacement: 
            % Wait until all keys are released; allow Escape to abort.
            while true
                [keysDown, ~, keyCode] = KbCheck;
            
                if keyCode(escKey)
                    error('Aborted with Escape.');
                end
            
                if ~keysDown
                    break;
                end
            
                WaitSecs('YieldSecs', 0.01);
            end

            endOfTrialSecs = GetSecs();

            %--- Proceed within the trial sequence.
            trialCntValid = trialCntValid + double(isValid);

            if ~isPracticePhase
                %--- If we are past the start trial confirmation phase, the
                %    following changes to 'startTrialCnt' will not change that
                %    and will be undone.
                startTrialCnt(2) = startTrialCnt(2) + double(isValid);
                if isHit && isValid 
                    startTrialCnt(1) = startTrialCnt(1) + 1;
                else
                    startTrialCnt(1) = 0;
                end
                if any(startTrialCnt >= p.StartTrialReps)
                    %--- Start trial confirmation phase was or is over - keep it that way
                    %    by setting startTrialCnt(2) to the maximum. This mechanism works
                    %    even when p.StartTrialReps(2)==0.
                    startTrialCnt(2) = p.StartTrialReps(2);
                else
                    %--- Start trial not confirmed: undo the 'trialCntValid' counting from above
                    %    and put the trial into the practice trial pool.
                    trialCntValid = trialCntValid - double(isValid);
                    dataPoolBase = dataPoolBase+4;
                end
            end
            
            %% --- Log
            dataCnt                     = dataCnt + 1; 
            dataPoolBase                = dataPoolBase + 100;
            data.POOL(dataCnt)          = dataPoolBase + 1 + (vOffsetDir+1)/2;
            data.LEVEL(dataCnt)         = round(reportLevel);
            data.VALID(dataCnt)         = double(isValid);
            data.HITS(dataCnt)          = double(isHit);
            data.REACT_TI(dataCnt)      = round(answerTi);
            data.isEarly(dataCnt)       = double(isEarly);
            data.isPractice(dataCnt)    = double(isPracticePhase | startTrialCnt(2)<p.StartTrialReps(2));
            data.vOfsDir(dataCnt)       = vOffsetDir;
            data.answerDir(dataCnt)     = answerDir;
            data.iti(dataCnt)           = round(1000*thisITI);
            data.vOnsetTi(dataCnt)      = vernierOnsetSecs;
            data.vOffsetTi(dataCnt)     = lastStimOffset;
            data.fixationX(dataCnt)     = pp.posFix(1);
            data.fixationY(dataCnt)     = pp.posFix(2);
            data.trialStartSecs(dataCnt) = trialStartSecs;
            data.timingError(dataCnt)   = double(isTimingErrLast);
            data.missedLast_ms(dataCnt) = 1000 * missedLast;
            data.stimSide(dataCnt)      = side;
            data.isVernierAbsent(dataCnt) = double(isVernierAbsent);
            data.SignalStrength255(dataCnt) = pp.SignalStrength;
            data.questUpdated(dataCnt) = false;
            data.questBounded(dataCnt) = questBounded;
            data.fixated(dataCnt) = fixated;
            data.fixationComplete(dataCnt) = complete;

            trialNoise(dataCnt).patch = patch;    % Hc x Wc (double), may be []
            trialNoise(dataCnt).meta  = meta;     % RNG states, noise mean, cell dimensions, and texture origin.
            
            if p.UseQuest && isValid && ~data.isPractice(dataCnt) && ~isVernierAbsent 
            
                pmtr.QUEST.q = QuestUpdate( ...
                    pmtr.QUEST.q, ...
                    log10(data.SignalStrength255(dataCnt)), ...
                    double(isHit));
            
                pmtr.QUEST.NumberOfUpdates = ...
                    pmtr.QUEST.NumberOfUpdates + 1;
            
                data.questUpdated(dataCnt) = true;
            end


        end
    end

    %% Quest 
   
    if p.UseQuest && pmtr.QUEST.NumberOfUpdates > 0
        q = pmtr.QUEST.q;
    
        pmtr.QUEST.Estimate255 = 10^QuestMean(q);
    
        pmtr.QUEST.Interval95_255 = 10.^[ ...
            QuestQuantile(q, 0.025), ...
            QuestQuantile(q, 0.975)];
    
        estimate = pmtr.QUEST.Estimate255;
        interval = pmtr.QUEST.Interval95_255;
    
        pmtr.QUEST.EstimateWithinRange = ...
            estimate >= p.QuestStrengthRange(1) && ...
            estimate <= p.QuestStrengthRange(2);
    
        fprintf('\nQUEST calibration: %d responses\n', ...
            pmtr.QUEST.NumberOfUpdates);
    
        fprintf('Estimated signal strength at 75%%: %.2f\n', estimate);
    
        fprintf('95%% posterior interval: %.2f to %.2f\n', ...
            interval(1), interval(2));
    
        if ~pmtr.QUEST.EstimateWithinRange
            fprintf('Estimate is outside the tested strength range.\n');
        end
    end
    
    
    
    
    %% Percent correct for non-practice, vernier-present, valid attempts
    pc = NaN;
    if isfield(data, 'isPractice') && isfield(data, 'HITS') && ~isempty(data.HITS) 
        analysisTrials = (data.isPractice == 0) & (data.isVernierAbsent == 0) & (data.VALID == 1);
        if any(analysisTrials)
            pc = 100 * mean(data.HITS(analysisTrials));
        end
    end
    
    p.pc = pc;
    if ~p.UseQuest
        isEsc = p.InfoScreenFct( ...
            wnd, sprintf('PC = %.1f %%', pc), p.TestMode ~= 0, p.Language);
    end
    
    if isEsc
        error('Aborted with ESC...');
    end

    p.InfoScreenFct(wnd, 'done', p.TestMode ~= 0, p.Language);

    if isfield(data, 'vOnsetTi') &&  ~isempty(data.vOnsetTi)
        data.vOnsetTiAbsolute = data.vOnsetTi;
        data.vOnsetTiRelative = data.vOnsetTi - data.vOnsetTi(1);
    end

    % Record completion time and block summaries.
    pmtr.Metadata.EndTime = datetime('now');
    pmtr.Results.PercentCorrect = pc;
    pmtr.Results.NumberOfTrials = dataCnt;
    pmtr.Results.NumberOfValidTrials = sum(data.VALID == 1);
    pmtr.Results.NumberOfTimingErrors = sum(data.timingError == 1);
    pmtr.Results.NumberOfExperimentalTrials = sum(data.isPractice == 0);


    
%% --- Save
  
catch err
    experimentError = err;
end

% Clean up after either normal completion or an error.
cleanupPTB();

%% Save once
if ~(ischar(p.ResultsFilename) && isempty(p.ResultsFilename))
    
        if ~isempty(experimentError)
            % Interrupted run: save partial results.
            folder = pwd;
            name = 'results_crash';

        elseif ~isempty(p.ResultsFilename)
            % Filename supplied by the launcher.
            [folder, name, ~] = fileparts(p.ResultsFilename);

        else
            % Automatic filename.
            folder = fullfile('Data', p.subjnr);
            name = sprintf('%s_%d_ecc_%g_SS_%g', ...
                p.FlankerType, p.FlankerNumber, ...
                p.StimEcc_e, p.SignalStrength255);
        end

        if ~isempty(folder) && ~exist(folder, 'dir')
            mkdir(folder);
        end

        outFile = fullfile(folder, [name '_' timestamp '.mat']);

        save(outFile, ...
            'data', 'trialNoise', 'p', 'pp', 'pmtr', 'sci', ...
            '-v7.3');

        fprintf('Results saved to:\n%s\n', outFile);
end

% Report the experiment error after attempting to preserve the data.
if ~isempty(experimentError)
    rethrow(experimentError);
end


end


%% Drawing Functions ---------------------------------------------------------------------------

function DrawFixationCross(doDraw, color)
% Draw a fixation dot centred at pp.posFix.
%
% INPUT
% doDraw: Whether to draw the dot. Defaults to true.
%
% Uses pp.FixLineWidth as the dot diameter in pixels.

    global sci pp

    if nargin < 2
        color = pp.FixLineColor;  
    end

    if nargin < 1 || doDraw
        diam = pp.FixLineWidth*2;

        rect = [pp.posFix(1) - diam/2, ...
                pp.posFix(2) - diam/2, ...
                pp.posFix(1) + diam/2, ...
                pp.posFix(2) + diam/2];

        lumcolor = luminanceCorrection(color);
        Screen('FillOval', sci.wnd, lumcolor, rect);
    end
end


%% ---------------------------------------------------------------------------
function DrawCue(color,diam)
% Draw two circular location cues above and below the stimulus.
%
% INPUTS
% color: Cue color.
% diam: Cue diameter [pixels].

    global sci pp

    % Align cues horizontally with the square's centre.
    sideC = round(pp.SquareFlankerWidth / pp.cellW);
    cueX = pp.posStim(1) - (mod(sideC, 2) == 0) * pp.cellW / 2;

    % Additional outward displacement from the existing cue positions.
    cueGap = 3 * pp.cellH;  % Three grid cells.


    rect1 = [cueX - diam/2, ...
             pp.posStim(2) - pp.VernierLength -  cueGap - diam/2, ...
             cueX + diam/2, ...
             pp.posStim(2) - pp.VernierLength - cueGap + diam/2];

    rect2 = [cueX - diam/2, ...
             pp.posStim(2) + pp.VernierLength + cueGap - diam/2, ...
             cueX + diam/2, ...
             pp.posStim(2) + pp.VernierLength + cueGap + diam/2];

    lumcolor = luminanceCorrection(color);

    Screen('FillOval',sci.wnd,lumcolor,rect1);
    Screen('FillOval',sci.wnd,lumcolor,rect2);

     
end


%% ---------------------------------------------------------------------------
function SetNoise(center)
% Positon and generate noise background grid
% INPUT PARAMETERS
% center: [pix] the desired center of the noise
%
% OUTPUT 
% Sets pp.baseRect (noise texture position) and pp.Ncells
% (the frozen noise values on the cell grid).
% Pixel expansion and texture creation happen in MakeVernierSignalTextureAt.
%
   
    global pp

    cellSize = [pp.cellW, pp.cellH];  % [width, height] in pixels
    
    gridCells = [pp.nCols, pp.nRows]; % [columns, rows]

    gridSize = round(gridCells .* cellSize);

    % Center the whole texture using integer pixel coordinates
    % top-left coords
    topLeft = floor(center(:).' - gridSize/2);
    
    % Store the texture destination rectangle [left, top, right, bottom].
    pp.baseRect = [topLeft, topLeft + gridSize].';

    % noise statistics
    % Noise standard deviation; None produces background of mean-intensity
    
    sigma = double(pp.NoiseSD255); 
    k     = pp.NoiseClipSD;

    % generate gaussian/uniform/binary noise
    
    switch lower(pp.NoiseDistribution)
        case 'gaussian'
            Ncells = sigma * randn(gridCells(2), gridCells(1), 'double');
        case 'uniform'
            Ncells = sqrt(3) * sigma * ...
                (2 * rand(gridCells(2), gridCells(1)) - 1);
        case 'binary'
            Ncells = sigma * ...
                (2 * (rand(gridCells(2), gridCells(1)) >= 0.5) - 1);
        case 'none'
            Ncells = zeros(gridCells(2), gridCells(1));
    end

    % clip if needed
    if ~isempty(k)
        Ncells = max(-k*sigma, min(k*sigma, Ncells));
    end

    % Store frozen noise deviations; the mean is added during image creation.
    pp.Ncells = Ncells;

end

%% ---------------------------------------------------------------------------
function pSnap = SnapToGrid(pDesired)
% Snap a position to the nearest cell center on the noise grid.
%
% INPUT PARAMETERS
% pDesired: [pix pix] xy coordinated of point we want to snap
% OUTPUT PARAMETERS
% pSnap: [pix pix] xy coordinates of snapped point
% 

    global pp

    % Noise-grid dimensions [pixels].
    topLeft = [pp.baseRect(1),pp.baseRect(2)];
    
    % Cell width and height [pixels].
    cellSize = [pp.cellW,pp.cellH];

    % Find the nearest cell using zero-based column and row indices.
    cellIndex = round((pDesired(:).' - topLeft) ./ cellSize - 0.5);

    % Convert the cell indices back to pixel coordinates at cell centers.
    pSnap = topLeft + (cellIndex + 0.5) .* cellSize;
end

%% ---------------------------------------------------------------------------
function params = Grid2arc (convert_params)
% Converted selected geometry specified in convert_params from grid cells to visual angle.
% StimEcc is returned in degrees; all other fields are in arcseconds.
% INPUT
% convert_params: list of parameters that need to be converted
% OUTPUT
% params : struct containing all converted geometry in visual angles

   global p
   params = struct();

    for i = 1:numel(convert_params)
        inputName = convert_params{i};
        outputName = inputName(1:end-2);  % Remove "_e".

        pixels = p.(inputName) * p.Grid.elemPx;

        if strcmp(inputName, 'StimEcc_e')
            params.(outputName) = pix2arcdeg(pixels);
        else
            params.(outputName) = pix2arcsec(pixels);
        end
    end
end

%% ---------------------------------------------------------------------------
function [tex,patch,meta,baseTex,displayedPatch] = MakeVernierSignalTextureAt(posPix,vernierOffsetDir,drawVernier)
%
% Create trial-specific noise and stimulus textures.
%
% INPUTS
% posPix: Requested stimulus center [x, y] in pixels. 
% vernierOffsetDir: -1 = lower segment shifted left; +1 = shifted right.
% drawVernier: Whether to include the vernier; flankers are controlled separately.
%
% OUTPUTS
% tex: PTB texture handle for noise plus the target vernier & flankers.
% patch: Randomized cell-level noise deviations, before mean/signal addition
%        and image clipping; [] if the interior region is empty.
% meta: RNG states, noise mean, cell dimensions, and texture origin.
% baseTex: PTB texture handle for the same trial noise without vernier/flankers.
%

    global sci pp

    patch = [];
    meta = struct();

    % top-left coordinates of noise texture, L is pp.baseRect(1) and T is pp.baseRect(2)
    topLeft = [pp.baseRect(1),pp.baseRect(2)];

    % cell-element width and height
    cellSize = [pp.cellW, pp.cellH]; 

    % grid rows and columns as divided by cells
    gridCells = [pp.nCols, pp.nRows]; % [columns, rows]

    % noise statistics 
    mu    = double(pp.NoiseMean255);        % noise mean
    sigma = double(pp.NoiseSD255);    % standard deviation in grey levels

    % --------- Here, we will build the target: the vernier and flankers if set. 

    % --------- Step 1: Set the target (vernier) center coords

    posPix = [posPix(1), pp.posFix(2)];     % lock Y to fixation's horizontal bar

    kc0 = round((posPix(1) - topLeft(1))/cellSize(1) - 0.5);  % center column (cell index)
    jc0 = round((posPix(2) - topLeft(2))/cellSize(2) - 0.5);  % center row    (cell index)

    % --------- Step 2: Build the Vernier (in cells)

    % Convert to  grid-cell units. Integer geometry was validated after parsing.
    % Could have used the p.Parameter_e values e.g. p.LineWidth_e instead
    % of re-converting 
    wC    = round(pp.LineWidth / cellSize(1));
    lenC  = round(pp.VernierLength / cellSize(2));
    gapC  = round(pp.VernierGap / cellSize(2));
    offC  = round(pp.VernierOffset / cellSize(1));

    sideC = round(pp.SquareFlankerWidth / cellSize(1));
    bwC   = wC;

    segH    = lenC / 2;
    vWidth  = wC + offC;
    vHeight = lenC + gapC;

    drawFlankers = strcmp(pp.FlankerType, 'surround') && pp.FlankerNumber > 0;

    % Central-square outer bounds: zero-based, inclusive.
    % Check even without flankers: this square defines the noise patch.
    kcL = kc0 - floor(sideC/2);
    jcT = jc0 - floor(sideC/2);

    assert(kcL >= 0 && jcT >= 0 && ...
           kcL + sideC <= gridCells(1) && jcT + sideC <= gridCells(2), ...
        'Central square extends outside the stimulus grid.');

    M = false(gridCells(2), gridCells(1));

    if drawVernier
        assert(isscalar(vernierOffsetDir) && ...
               ismember(vernierOffsetDir, [-1, 1]), ...
            'Vernier direction must be -1 or +1.');

        % Center the Vernier bounding box inside the central square.
        % Matching parity was validated after parsing.
        kLeft = kcL + (sideC - vWidth)/2;
        jTop  = jcT + (sideC - vHeight)/2;

        % Positive direction: lower segment shifted right.
        if vernierOffsetDir == 1
            kTop = kLeft;
            kBot = kLeft + offC;
        else
            kTop = kLeft + offC;
            kBot = kLeft;
        end

        jBot = jTop + segH + gapC;

        xTop = kTop + (0:wC-1);
        xBot = kBot + (0:wC-1);
        yTop = jTop + (0:segH-1);
        yBot = jBot + (0:segH-1);

        % Defensive check before indexing.
        assert( ...
            all(xTop >= 0 & xTop < gridCells(1)) && ...
            all(xBot >= 0 & xBot < gridCells(1)) && ...
            all(yTop >= 0 & yTop < gridCells(2)) && ...
            all(yBot >= 0 & yBot < gridCells(2)), ...
            'Vernier extends outside the stimulus grid.');

        % Convert zero-based cell coordinates to MATLAB indices.
        M(yTop+1, xTop+1) = true;
        M(yBot+1, xBot+1) = true;
    end

    % --------- Step 3: Build the flankers (in cells)

    gapFC    = round(pp.FlankerInterspacing / cellSize(1));
    rowgapFC = round(pp.FlankerRowSpacing / cellSize(2));

    % Center-to-center spacing.
    dxC = sideC + gapFC;
    dyC = sideC + rowgapFC;

    if drawFlankers
        % Every column in every row, including the one-column case.
        [columnOffsets, rowOffsets] = meshgrid( ...
            -(pp.FlankerNumber-1)/2:(pp.FlankerNumber-1)/2, ...
            -(pp.FlankerRows-1)/2:(pp.FlankerRows-1)/2);

        centers = [kc0 + columnOffsets(:)*dxC, ...
                   jc0 + rowOffsets(:)*dyC];

        leftEdges = centers(:,1) - floor(sideC/2);
        topEdges  = centers(:,2) - floor(sideC/2);

        % Reject incomplete squares instead of clipping their borders.
        assert(all( ...
            leftEdges >= 0 & topEdges >= 0 & ...
            leftEdges + sideC <= gridCells(1) & ...
            topEdges + sideC <= gridCells(2)), ...
            'Flanker array extends outside the stimulus grid.');

        for ii = 1:size(centers,1)
            % Outer bounds: zero-based, inclusive.
            x1 = leftEdges(ii);
            y1 = topEdges(ii);
            x2 = x1 + sideC - 1;
            y2 = y1 + sideC - 1;

            % Top and bottom borders.
            M((y1:y1+bwC-1)+1, (x1:x2)+1) = true;
            M((y2-bwC+1:y2)+1, (x1:x2)+1) = true;

            % Left and right borders.
            M((y1:y2)+1, (x1:x1+bwC-1)+1) = true;
            M((y1:y2)+1, (x2-bwC+1:x2)+1) = true;
        end
    end


    % --------- Step 4: Randomize center-square (interior) noise
    % Always performed, including when FlankerType = 'none'.

    % Central square, already checked against the grid in Step 2.
    kcL = kc0 - floor(sideC/2);
    jcT = jc0 - floor(sideC/2);

    if pp.RandomFlanker == 1
        % Entire central square, including its border.
        xi1 = kcL;
        xi2 = kcL + sideC - 1;
        
        yi1 = jcT;
        yi2 = jcT + sideC - 1;
    else
        % Interior bounds: exclude the border; do not clip.
        xi1 = kcL + bwC;
        xi2 = kcL + sideC - 1 - bwC;
        yi1 = jcT + bwC;
        yi2 = jcT + sideC - 1 - bwC;
    end

    meta.rng_before = rng;

    % Start from the frozen original background and overwrite selected region only
    NcellsLocal = pp.Ncells;       % Frozen background initialized by SetNoise.
    if xi1 <= xi2 && yi1 <= yi2
        Hc = yi2 - yi1 + 1;  
        Wc = xi2 - xi1 + 1;

       
        switch lower(pp.NoiseDistribution)
            case 'gaussian'
               patch = sigma * randn(Hc, Wc, 'double');
            case 'uniform'
                patch = sqrt(3) * sigma * (2 * rand(Hc, Wc) - 1);
            case 'binary'
                patch = sigma * (2 * (rand(Hc, Wc) >= 0.5) - 1);
            case 'none'
                patch = zeros(Hc, Wc);
        end


        % Clip to ±NoiseClipSD standard deviations, matching the frozen background.
        k = pp.NoiseClipSD;
        if ~isempty(k)
            patch = max(-k * sigma, min(k * sigma, patch));
        end

        NcellsLocal((yi1:yi2)+1, (xi1:xi2)+1) = patch;
    end

    meta.rng_after = rng;
    meta.mu    = pp.NoiseMean255;
    meta.cellW = pp.cellW;  
    meta.cellH = pp.cellH;
    meta.topLeft = [pp.baseRect(1),pp.baseRect(2)];  
   

    % --------- Step 5: Expand to pixels (exact, via replication) 

    % Expand cell noise & mask to pixels using kron with ones(ch,cw)
    % Base image = mu + expanded noise
    NpxLocal = kron(NcellsLocal, ones(cellSize(2), cellSize(1)));      % size: (nRows*ch) × (nCols*cw)
    baseNoise = mu + NpxLocal;                       % mask with patch randomized

    signalMask = kron(double(M), ones(cellSize(2), cellSize(1)));      % vernier + borders in pixels

    % --------- Step 6: Add signal to noise

    % visibility multiplier: deltaL = pp.SignalStrength;
    sigImg = baseNoise + pp.SignalStrength * signalMask;
    
    baseImage = uint8(round(luminanceCorrection(baseNoise)));
    sigImg = uint8(round(luminanceCorrection(sigImg)));

    % Extract the displayed central region, taking one pixel per grid cell.
    % All pixels within a cell have identical intensities.
    rows = (yi1:yi2) * cellSize(2) + 1;
    cols = (xi1:xi2) * cellSize(1) + 1;
    
    displayedPatch = sigImg(rows, cols);

    % --------- Step 7: Make Textures
    baseTex = Screen('MakeTexture', sci.wnd, baseImage);
    tex = Screen('MakeTexture', sci.wnd, sigImg);

end

%% Helper Functions ---------------------------------------------------------------------------
function isEsc = showInfoScreenPTB(wnd, txt, isTest, language, showExamples)
% Display custom text or a 'practice', 'regular', or 'done' message.
% INPUTS
% wnd:    Psychtoolbox onscreen-window pointer.
% txt:     Text to display, or one of:'practice','regular','done'
% isTest:  If true, display the text and return immediately.
% language: english or french 
%
% OUTPUTS
% isEsc: true if Escape is detected.


    if nargin < 5
        showExamples = false;
    end

    if nargin < 3 || isempty(isTest)
        isTest = false;
    end
    if nargin < 4 || isempty(language)
        language = 'English';
    end

    language = validatestring(language, {'English', 'French'});
    validateattributes(wnd, {'numeric'}, {'scalar'});
    validateattributes(isTest, {'logical', 'numeric'}, {'scalar'});
    isTest = logical(isTest);

    if isstring(txt)
        txt = char(join(txt, newline));
    elseif ~ischar(txt)
        error('txt must be a character vector or string.');
    end

    KbName('UnifyKeyNames');
    escapeKey = KbName('ESCAPE');

    % Rows: practice, regular, done, fixate,call. Columns: English, French.
    messages = {
        'Practice trials\n\nPress any key to begin.', 'Essais d''entraînement\n\nAppuyez sur n''importe quelle touche pour commencer.';
        'The main block will now begin.\n\nPress any key to continue.', 'Le bloc principal va commencer.\n\nAppuyez sur n''importe quelle touche pour continuer.';
        'This block is complete.\n\nThank you for participating.','Ce bloc est terminé.\n\nMerci pour votre participation.';
        'Please fixate. Press space to continue.', 'Veuillez fixer le point de fixation. Appuyez sur la barre d''espace pour continuer.';
        'Call the experimenter.', 'Appelez l''expérimentateur.'
    };

    specialValue = lower(strtrim(txt));
    % Find the message row: practice = 1, regular = 2, done = 3.
    messageIndex = find(strcmp(specialValue, ...
        {'practice', 'regular', 'done','fixate','call'}), 1);

    % Select the predefined message in English (column 1) or French (column 2).
    % If txt is custom text, leave it unchanged.
    if ~isempty(messageIndex)
        languageIndex = 1 + strcmp(language, 'French');
        txt = messages{messageIndex, languageIndex};
    end

    txt = strrep(txt, '\n', newline);
    white = WhiteIndex(wnd);

    if showExamples
        [screenW, screenH] = Screen('WindowSize', wnd);

        oldTextSize = Screen('TextSize', wnd);
        Screen('TextSize', wnd, min(oldTextSize, round(screenH / 28)));

        % Reserve space above the text for the drawings and key labels.
        exampleSpace = 240;
        textArea = [0, exampleSpace, screenW, screenH];

        % Center all instructions within the remaining area.
        [~, ~, textBounds] = DrawFormattedText( ...
            wnd, txt, 'center', 'center', white, 70, ...
            [], [], [], [], textArea);

        % Position the drawings above the text.
        y = textBounds(2) - exampleSpace + 56;

        for direction = [-1 1]
            x = screenW * (0.5 + direction * 0.12);

            % Top segment.
            Screen('FillRect', wnd, white, ...
                [x-4, y-56, x+4, y-6]);

            % Bottom segment.
            bottomX = x + direction * 20;
            Screen('FillRect', wnd, white, ...
                [bottomX-4, y+6, bottomX+4, y+56]);

            if direction == -1
                keyLabel = '[ <- ]';
            else
                keyLabel = '[ -> ]';
            end

            labelArea = [x-120, 0, x+120, screenH];
            DrawFormattedText(wnd, keyLabel, 'center', y+110, white, ...
                [], [], [], [], [], labelArea);
        end

        Screen('TextSize', wnd, oldTextSize);
    else
        DrawFormattedText(wnd, txt, 'center', 'center', white, 70);
    end

    Screen('Flip', wnd);
    
    isDone = strcmp(specialValue, 'done');
    if isTest || isDone
        % Test mode skips the final-message pause too.
        if ~isTest
            WaitSecs(0.75);
        end
        [keyIsDown, ~, keyCode] = KbCheck;
        isEsc = keyIsDown && keyCode(escapeKey);
    else
        % Wait for a complete keystroke, then clear the message.
        [~, keyCode] = KbStrokeWait;
        isEsc = keyCode(escapeKey);
        Screen('Flip', wnd);
        WaitSecs(0.15);
    end
end

%% ---------------------------------------------------------------------------
function arcdeg = pix2arcdeg(pix)
%PIX2ARCDEG Convert pixels to degrees of visual angle.
% Uses the same small-angle approximation 
    global sci
    arcdeg = sci.PixelToArcdeg .* pix;
end

function arcsec = pix2arcsec(pix)
%PIX2ARCSEC Convert pixels to arcseconds of visual angle.
    global sci
    arcsec = 3600 .* pix2arcdeg(pix);
end

function seconds = frame2sec(frames)
%FRAME2SEC Convert monitor refresh cycles to seconds.
    global sci
    seconds = frames ./ sci.hz;
end

function frames = msec2frame(msec)
% Convert milliseconds to monitor refresh cycles.
% Returns an unrounded value.
    global sci
    frames = (msec .* 1e-3) .* sci.hz;
end

%% ---------------------------------------------------------------------------
function keyIdx = simulateVernierResponse(displayedPatch)
% Simulate a response from brightness in four quadrants.
%
% INPUT
% displayedPatch: Final displayed intensities, one value per grid cell.
%
% OUTPUTS
% keyIdx: 1 = left; 2 = right.
%
    img = double(displayedPatch);
    half = size(img, 1) / 2;

    firstHalf  = 1:half;
    secondHalf = half+1:size(img, 1);

    % Sum all intensity values in each quadrant:
    % the inner sum adds down each column; the outer sum adds the column totals
    % so we have the total brightness per quadrant
    % Top-left + bottom-right brightness supports a right response.
    rightScore = sum(sum(img(firstHalf, firstHalf))) + ...
                 sum(sum(img(secondHalf, secondHalf)));

    % Top-right + bottom-left brightness supports a left response.
    leftScore = sum(sum(img(firstHalf, secondHalf))) + ...
                sum(sum(img(secondHalf, firstHalf)));
   
    if rightScore > leftScore
        keyIdx = 2;
    elseif leftScore > rightScore
        keyIdx = 1;
    else
        keyIdx = randi(2);
    end
end



%% ---------------------------------------------------------------------------
function corrected = luminanceCorrection(values)
% Apply inverse-gamma correction to values on the 0–255 scale.
% Assumes display gamma = 2.2. Returns double values.

    values = max(0, min(255, double(values)));
    corrected = 255 * (values / 255).^(1/2.2);
end


%% ---------------------------------------------------------------------------
function prepDrawPrettyText(wnd)
% Configure text rendering, style, and size
%
% INPUT PARAMETERS
% wnd: window handle
%

    Screen('Preference', 'TextRenderer', 1);
    Screen('Preference', 'TextAntiAliasing', 1); % enable anti-aliasing
    Screen('TextStyle', wnd, 0); % Use normal text style.
    Screen('TextSize', wnd, 40); % set text-size
   
    if IsWin
        Screen('TextFont', wnd, 'Microsoft Sans Serif');
    else
        Screen('TextFont', wnd, 'DejaVu Sans');
    end

    Screen('Preference', 'TextAlphaBlending', 0);
    Screen('Preference', 'DefaultTextYPositionIsBaseline', 1); 
     
    Screen('BlendFunction', wnd, GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);      

end

%% ---------------------------------------------------------------------------
function isEsc = waitForEscape(timeoutSecs)
% Wait for the specified duration, allowing Escape to interrupt.
%
% INPUT
% timeoutSecs: Wait duration [s]; zero or negative values return immediately.
%
% OUTPUT
% isEsc: True if Escape was detected during the wait.

    escKey = KbName('ESCAPE');
    deadline = GetSecs + max(0, timeoutSecs);

    isEsc = false;

    while GetSecs < deadline
        [keyIsDown, ~, keyCode] = KbCheck;

        if keyIsDown && keyCode(escKey)
            isEsc = true;
            return;
        end

        % Briefly yield CPU time without materially reducing responsiveness.
        WaitSecs('YieldSecs', 0.01);
    end
end

%% ---------------------------------------------------------------------------
function [isEsc, keyIdx, responseSecs] = getKeyPTB( ...
        keyList, escKey, timeoutSecs, offsetSecs)
% Read the first recorded arrow press, allowing Escape to abort.
% Presses at or before stimulus offset are returned so the caller can
% mark the attempt as early and invalid.
%
% INPUTS
% keyList: Response-key codes ordered [left, right].
% escKey: Escape-key code.
% timeoutSecs: Response deadline relative to stimulus offset [s];
%              zero means unlimited waiting.
% offsetSecs: Stimulus-offset timestamp [s].
%
% OUTPUTS
% isEsc: True if Escape was detected.
% keyIdx: Index in keyList; zero for timeout or Escape.
% responseSecs: Recorded key-down timestamp [s], or NaN on timeout.
%               

%
% Requires a running keyboard queue started before presentation.
% The earliest arrow press determines the attempt; exact ties select
% the first key in keyList. Escape takes priority when detected.

    isEsc = false;
    keyIdx = 0;
    responseSecs = NaN;

    if timeoutSecs == 0
        deadline = Inf;
    else
        deadline = offsetSecs + timeoutSecs;
    end


    while true
        checkSecs = GetSecs;
        [~, firstPress] = KbQueueCheck;

        if firstPress(escKey) > 0
            isEsc = true;
            responseSecs = firstPress(escKey);
            return;
        end

        arrowTimes = firstPress(keyList);
        arrowTimes(arrowTimes == 0) = Inf;

        % Earliest arrow wins. Exact ties retain keyList order.
        [firstArrowSecs, firstArrowIdx] = min(arrowTimes);

        if isfinite(firstArrowSecs) && firstArrowSecs <= deadline
            keyIdx = firstArrowIdx;
            responseSecs = firstArrowSecs;

          
            return;
        end

        % Check queued events first: a timely press may be read late.
        if checkSecs >= deadline
            return;
        end

        WaitSecs('YieldSecs', 0.01);
    end
end

%% --------------------------------------------------------------------
function cleanupPTB()
% Restore MATLAB and close Psychtoolbox resources.

    global sci et p

    if isfield(sci, 'responseQueueCreated') && sci.responseQueueCreated
        try
            KbQueueRelease;
            sci.responseQueueCreated = false;
        catch
        end
    end

    % Return MATLAB process priority to normal.
    try
        Priority(0);
    catch
    end

    % Restore keyboard input to the MATLAB command window.
    try
        ListenChar(0);
    catch
    end


    % stop & close eyetracker
    try
        if p.EyeTrack
            try
                et.stopRecording();
            catch err
                warning('noisyVernier:EyeTrackerStop', ...
                    'Could not stop eye-tracker recording: %s', err.message);
            end

            try
                et.close();
            catch err
                warning('noisyVernier:EyeTrackerClose', ...
                    'Could not close the eye tracker or transfer the EDF: %s', ...
                    err.message);
            end
        end
    catch
    end

    % Close Psychtoolbox audio resources.
    try
        PsychPortAudio('Close');
    catch
    end

    try
        Snd('Close');
    catch
    end

    % Restore mouse cursor.
    try
        ShowCursor;
    catch
    end

    % Close all Psychtoolbox windows and textures.
    try
        Screen('CloseAll');
    catch
    end
end