classdef EyeTracker < handle
    % EyeLink for any Psychtoolbox experiment: setup, calibration with the camera image, recording,
    % messages, online gaze, a fixation check before the trial, a check of fixation over the trial
    % afterwards, a quick validation, closing. The Psychtoolbox window must already be open.
    % See README.md for the order of the calls, and example_eyetracker.m for a running example.
    %
    % Without a tracker it runs in dummy mode: commands do nothing and the mouse stands in for the gaze.
    %
    % Messages come in two kinds, so they are easy to find and parse:
    %   info:   'info: Name values'               e.g.  MSG 1203311 info: ScreenCoords 0 0 1920 1080
    %   events: 'event: Name trial: n delay: ms'  e.g.  MSG 1208530 event: StimOn trial: 12 delay: 0
    %   delay = ms between the event (flip or key press) and the message,
    %   so the event time is MSG time - delay.
    % Names and values are single words (no spaces), so every line splits the same way.

    properties
        %% Settings: change them after creating the object, before setup
        bgCol           = 128;          % calibration background, in the window's colour range (0-255, or 0-1 after PsychDefaultSetup(2))
        fgCol           = 0;            % calibration targets, in the same range
        eye             = 'RIGHT';      % RIGHT or LEFT
        calType         = 'HV9';
        sampleRate      = 1000;
        illumination    = 2;            % 1 = 100%, 2 = 75%, 3 = 50%
        heuristicFilter = '1 1';
        binocular       = 'NO';         % NO: only the eye in eye is recorded
        calibrationArea = [0.60 0.65];  % calibration and validation targets span this proportion of the screen width
                                        % and height, away from the corners
        autoCalibration = 'YES';        % NO: each target is accepted with Enter or the space bar; YES: once gaze is stable
        ellipseFitter   = 'NO';         % NO: pupil centre from its centroid; YES: from an ellipse fit
        pupilDiameter   = 'NO';         % NO: pupil size saved as area; YES: as diameter
        fileEvents      = 'LEFT,RIGHT,MESSAGE';
        fileSamples     = 'LEFT,RIGHT,GAZE,AREA';
        linkEvents      = 'LEFT,RIGHT,BUTTON';
        linkSamples     = 'LEFT,RIGHT,GAZE,AREA';

        %% Fixation checks and validation (px; the degrees hold for the lab's OLED at 56 cm, 42.5 px/deg)
        fixRadiusPx        = 64;        % fixation area around the marker: 1.5 deg
        fixCheckMs         = 100;       % gaze must stay in the area this long for the fixation check to pass
        fixCheckTimeoutMs  = 1000;      % the fixation check fails if that hasn't happened by then
        showFixArea        = false;     % true: fixationCheck draws the area as a circle (fgCol), to see what it checks
        validationOffsetPx = 85;        % the 4 validation dots: this far left, right, above and below the centre (2 deg)
        validationRadiusPx = 43;        % fixation area around each validation dot: 1 deg, so the 4 areas don't overlap
        validationDotPx    = 10;
        validationFixMs    = 300;       % gaze must stay on each validation dot this long (longer than fixCheckMs)
        validationDotMinMs = 800;       % each validation dot stays on at least this long, so they don't jump too fast
        validationText     = 'Eye tracker check: look at each dot.\n\n Press any key to start.'; % shown before the validation dots, until a key is pressed
        firstDotTimeoutMs  = 5000;      % the first validation dot (always the centre) waits this long, not fixCheckTimeoutMs
        recalibrationText  = 'The eye tracker needs a new calibration.\n\n Call the experimenter.';
        printRoutines      = false;     % true: each routine prints its name (and result) in the Command Window

        %% Set by the constructor and setup
        window  = [];
        rect    = [];   % the window's rect, px
        edfFile = [];   % name on the tracker: at most 8 characters before .edf
        edfCopy = [];   % full path close copies the EDF to
        el      = [];   % setup: Psychtoolbox's EyeLink defaults
        dummy   = [];   % setup: true without a tracker: gaze comes from the mouse
        samples = [];   % this trial's samples, for trialFixation: one column per sample, rows as in Eyelink('GetQueuedData')
        trialStartTime = []; % tracker time (ms) this trial's samples start from
        fixPosition = []     % position of fixation point in stimulus generator
    end

    methods
        function obj = EyeTracker(window, edfFile, edfCopy)
            % window: the open Psychtoolbox window. edfFile: name on the tracker, at most 8 characters
            % before .edf (letters, digits, _). edfCopy: full path close copies the EDF to, any name;
            % it must not exist yet.
            [~, name, ext] = fileparts(edfFile);
            assert(numel(name) <= 8 && strcmp(ext, '.edf'), 'edfFile: at most 8 characters, then .edf (e.g. s01b02.edf)');
            assert(exist(edfCopy, 'file') == 0, 'The EDF copy %s exists already: this session and block was recorded before.', edfCopy);
            obj.window  = window;
            obj.rect    = Screen('Rect', window);
            obj.edfFile = edfFile;
            obj.edfCopy = edfCopy;
        end

        %% Setup

        function setup(obj)
            % Connects, opens the EDF and sends the settings, in the order of run_memory7.m: the EyeLink is
            % sensitive to it. Leaves the tracker idle; calibrate comes next.
            obj.report('');
            if Eyelink('Initialize') ~= 0
                Eyelink('InitializeDummy'); % no tracker: commands do nothing, gaze comes from the mouse
            else
                EyelinkInit(0, 1); % initialises a second time, with PTB's display callback (camera image), as the old initEyelink did
            end

            if Eyelink('OpenFile', obj.edfFile) ~= 0
                Eyelink('Shutdown');
                error('Could not open %s on the tracker.', obj.edfFile);
            end
            [~, copyName] = fileparts(obj.edfCopy);
            Eyelink('Command', 'add_file_preamble_text ''Recorded as %s''', copyName);
            Eyelink('Command', 'calibration_type = %s', obj.calType);
            Eyelink('Command', 'file_event_filter = %s', obj.fileEvents);
            Eyelink('Command', 'link_event_filter = %s', obj.linkEvents);
            Eyelink('Command', 'link_sample_data = %s', obj.linkSamples);

            Eyelink('Message', sprintf('info: ScreenCoords %d %d %d %d', obj.rect));
            Eyelink('Message', sprintf('info: RefreshHz %.3f', 1 / Screen('GetFlipInterval', obj.window)));
            Eyelink('Message', ['info: BgCol ' strtrim(sprintf('%g ', obj.bgCol))]); % one value, or three for RGB
            Eyelink('Message', sprintf('info: Time %s', char(datetime('now', 'Format', 'yyyy-MM-dd_HH:mm:ss'))));

            obj.el = EyelinkInitDefaults(obj.window);
            obj.dummy = Eyelink('IsConnected') == obj.el.dummyconnected;
            obj.el.backgroundcolour = obj.bgCol;
            obj.el.foregroundcolour = obj.fgCol;
            obj.el.calibrationfailedsound = 0;
            obj.el.calibrationsuccesssound = 0;

            % a short recording before the settings, as in the old finalPrepare
            obj.el.eyetracked = obj.el.([obj.eye '_EYE']); % el.RIGHT_EYE or el.LEFT_EYE
            Eyelink('StartRecording');
            WaitSecs(0.4);
            Eyelink('SetOfflineMode');
            WaitSecs(0.2);

            obj.sendSettings();
            if obj.dummy
                obj.report('no tracker: dummy mode, the mouse is the gaze');
                ShowCursor(); % the mouse is the gaze, so it has to be visible
            end
        end

        function sendSettings(obj)
            % Tracker settings; sent by setup and again after every calibration. The tracker keeps settings
            % from its last user, so every one that matters is sent here.
            obj.report('');
            Eyelink('Command', 'file_event_filter = %s', obj.fileEvents);
            Eyelink('Command', 'file_sample_data = %s', obj.fileSamples);
            Eyelink('Command', 'link_event_filter = %s', obj.linkEvents);
            Eyelink('Command', 'link_sample_data = %s', obj.linkSamples);
            Eyelink('Command', 'screen_pixel_coords = %d %d %d %d', obj.rect(1), obj.rect(2), obj.rect(3) - 1, obj.rect(4) - 1);
            Eyelink('Command', 'generate_default_targets = YES'); % the tracker places the targets, within calibrationArea
            Eyelink('Command', sprintf('calibration_area_proportion = %.2f %.2f', obj.calibrationArea));
            Eyelink('Command', sprintf('validation_area_proportion = %.2f %.2f', obj.calibrationArea));
            Eyelink('Command', 'enable_automatic_calibration = %s', obj.autoCalibration);
            Eyelink('Command', 'calibration_type = %s', obj.calType); % after the four above: places the targets with them
            Eyelink('Command', 'sample_rate = %d', obj.sampleRate);
            Eyelink('Command', 'elcl_tt_power = %d', obj.illumination);
            Eyelink('Command', 'heuristic_filter = %s', obj.heuristicFilter);
            Eyelink('Command', 'use_ellipse_fitter = %s', obj.ellipseFitter);
            Eyelink('Command', 'pupil_size_diameter = %s', obj.pupilDiameter);
            Eyelink('Command', 'binocular_enabled = %s', obj.binocular);
            Eyelink('Command', 'active_eye = %s', obj.eye);
            WaitSecs(0.2);
        end

        function calibrate(obj)
            % The calibration screen, as Hans's calibration.m. Keys go on to the tracker: Enter shows the
            % camera image, C calibrates, V validates, Esc goes back to the experiment.
            if obj.dummy
                obj.report('skipped: no tracker');
                return
            end
            obj.report('');
            el = obj.el;
            WaitSecs(0.2);
            Eyelink('Command', 'heuristic_filter = ON'); % as in Hans's version; sendSettings below sets it back
            Eyelink('StartSetup');
            Eyelink('WaitForModeReady', el.waitformodereadytime);
            EyelinkClearCalDisplay(el);
            while EyelinkGetKey(el) ~= 0 % empty the key buffer
            end

            while bitand(Eyelink('CurrentMode'), el.IN_SETUP_MODE) && Eyelink('IsConnected')
                mode = Eyelink('CurrentMode');
                if bitand(mode, el.IN_TARGET_MODE)
                    EyelinkTargetModeDisplay(el); % calibration and validation targets
                elseif bitand(mode, el.IN_IMAGE_MODE)
                    if Eyelink('ImageModeDisplay') == el.TERMINATE_KEY
                        break
                    end
                    EyelinkClearCalDisplay(el);
                end

                [key, el] = EyelinkGetKey(el);
                if key == el.TERMINATE_KEY
                    break
                elseif key ~= 0 && key ~= el.JUNK_KEY
                    Eyelink('SendKeyButton', key, 0, el.KB_PRESS); % pass the key on to the tracker
                end
            end

            EyelinkClearCalDisplay(el);
            KbReleaseWait(-1); % the Esc that closes this screen must be up again, or the next screen would take it as "quit"
            obj.sendSettings();
        end

        %% Recording

        function ok = startRecording(obj)
            % Starts recording and waits 0.2 s, so samples are coming in before the first stimulus.
            % ok is false if the tracker could not start (always true without a tracker).
            ok = obj.dummy || Eyelink('StartRecording') == 0;
            WaitSecs(0.2);
            obj.startTrialSamples();
            obj.report(sprintf('ok: %d', ok));
        end

        function ok = isRecording(obj)
            % true while the tracker is recording (always true without a tracker); check it at the end of a
            % trial: if it is false, the EDF has a gap and gaze checks may have used old samples
            ok = obj.dummy || Eyelink('CheckRecording') == 0;
        end

        function stopRecording(obj)
            obj.report('');
            Eyelink('SetOfflineMode'); % stops recording; the tracker waits, idle
        end

        %% Messages

        function sendMessage(obj, text)
            % any text, as it is; for settings use 'info: Name values'
            Eyelink('Message', '%s', text);
        end

        function sendEvent(obj, name, trial, eventTime, extra)
            % eventTime: PTB time of the event (a flip or key press); extra: further 'key: value' fields, optional.
            % An eventTime that is not a time (NaN: no key was pressed) gives delay: 0.
            if ~isfinite(eventTime)
                eventTime = GetSecs;
            end
            msg = sprintf('event: %s trial: %d delay: %d', name, trial, round((GetSecs - eventTime) * 1000));
            if nargin == 5
                msg = [msg ' ' extra];
            end
            Eyelink('Message', '%s', msg);
        end

        %% Online gaze
        function [gazeX, gazeY] = gaze(obj)
            % newest gaze position in px; NaN while the eye is lost (a blink)
            if obj.dummy
                [gazeX, gazeY] = GetMouse(obj.window);
            else
                sample = Eyelink('NewestFloatSample');
                iEye = obj.el.eyetracked + 1; % +1 as we're accessing a MATLAB array
                gazeX = sample.gx(iEye);
                gazeY = sample.gy(iEye);
                if gazeX == obj.el.MISSING_DATA || gazeY == obj.el.MISSING_DATA || sample.pa(iEye) <= 0
                    gazeX = NaN;
                    gazeY = NaN;
                end
            end
        end

        function in = gazeIn(obj, centre, radius)
            % true if gaze is within radius (px) of centre ([x y], px); false while the eye is lost
            [gazeX, gazeY] = obj.gaze();
            in = hypot(gazeX - centre(1), gazeY - centre(2)) <= radius;
        end

        function [ok, tOn] = fixationCheck(obj, centre, trial, radius, timeoutMs, fixMs)
            % Draw your fixation display but don't flip it: this flips it (tOn: the flip time), then waits
            % until gaze has stayed within radius px (default fixRadiusPx) of centre for fixMs (default
            % fixCheckMs). The area is a circle. ok is false if that hasn't happened within timeoutMs
            % (default fixCheckTimeoutMs). Recording must be on. When the check passes, the trial's samples
            % for trialFixation start again from there.
            % Events: FixCheckOn (the flip, with the area), then FixCheckOk or FixCheckFail.
            if nargin < 4
                radius = obj.fixRadiusPx;
            end
            if nargin < 5
                timeoutMs = obj.fixCheckTimeoutMs;
            end
            if nargin < 6
                fixMs = obj.fixCheckMs;
            end
            obj.report(sprintf('trial %d: waiting for gaze within %d px of %d %d', trial, round(radius), round(centre)));
            if obj.showFixArea
                % a circle: an oval framed in a square of 2 * radius
                Screen('FrameOval', obj.window, obj.fgCol, CenterRectOnPoint([0 0 2 2] * radius, centre(1), centre(2)), 2);
            end
            tOn = Screen('Flip', obj.window);
            obj.sendEvent('FixCheckOn', trial, tOn, sprintf('x: %d y: %d radius: %d', round(centre(1)), round(centre(2)), round(radius)));
            ok = false;
            tIn = NaN; % since when gaze is in the area
            while GetSecs - tOn < timeoutMs / 1000
                if ~obj.gazeIn(centre, radius)
                    tIn = NaN;
                elseif isnan(tIn)
                    tIn = GetSecs;
                elseif GetSecs - tIn >= fixMs / 1000
                    ok = true;
                    break
                end
                WaitSecs(0.001); % checks at about 1 kHz, the tracker's sample rate
            end
            if ok
                obj.sendEvent('FixCheckOk', trial, GetSecs);
                obj.startTrialSamples();
            else
                obj.sendEvent('FixCheckFail', trial, GetSecs);
            end
            obj.report(sprintf('trial %d: ok: %d', trial, ok));
        end

        function ok = validate(obj)
            % A quick check of the calibration. validationText until a key is pressed, then 5 dots one after
            % the other: first the centre (which waits up to firstDotTimeoutMs), then 4 dots close around
            % it, in random order. Each dot has the fixation check (validationRadiusPx, validationFixMs)
            % and stays on for at least validationDotMinMs. If one fails: recalibrationText, then a full
            % calibration, and ok is false. Records on its own.
            % Events, all with trial 0: ValidationStart, per dot FixCheckOn, FixCheckOk or FixCheckFail and
            % ValidationDot (which dot, where, passed or not), then Validation with the overall result.
            obj.report('the centre, then 4 dots around it, one after the other');
            
            %centre = [mean(obj.rect([1 3])), mean(obj.rect([2 4]))];
            
            centre = obj.fixPosition(:).'; % [x y] in screen pixels.
            offsets = obj.validationOffsetPx * [-1 0; 1 0; 0 -1; 0 1]; % left, right, above, below
            offsets = [0 0; offsets(randperm(4), :)]; % the centre first, then the 4 in random order
            timeouts = [obj.firstDotTimeoutMs, repmat(obj.fixCheckTimeoutMs, 1, 4)];

            obj.startRecording();
            Screen('FillRect', obj.window, obj.bgCol);
            DrawFormattedText(obj.window, obj.validationText, 'center', 'center', obj.fgCol);
            tText = Screen('Flip', obj.window);
            obj.sendEvent('ValidationStart', 0, tText);
            obj.waitForKey();

            ok = true;
            for k = 1:5
                dot = centre + offsets(k, :);
                Screen('FillRect', obj.window, obj.bgCol);
                Screen('FillOval', obj.window, obj.fgCol, CenterRectOnPoint([0 0 1 1] * obj.validationDotPx, dot(1), dot(2)));
                [dotOk, tDotOn] = obj.fixationCheck(dot, 0, obj.validationRadiusPx, timeouts(k), obj.validationFixMs);
                obj.sendEvent('ValidationDot', 0, GetSecs, sprintf('dot: %d x: %d y: %d ok: %d', k, round(dot(1)), round(dot(2)), dotOk));
                if ~dotOk
                    ok = false;
                    break
                end
                WaitSecs('UntilTime', tDotOn + obj.validationDotMinMs / 1000); % the dot stays on at least this long
            end
            obj.sendEvent('Validation', 0, GetSecs, sprintf('ok: %d', ok));
            obj.report(sprintf('ok: %d', ok));
            obj.stopRecording();
            if ~ok
                Screen('FillRect', obj.window, obj.bgCol);
                DrawFormattedText(obj.window, obj.recalibrationText, 'center', 'center', obj.fgCol);
                Screen('Flip', obj.window);
                obj.waitForKey();
                obj.calibrate();
            end
        end

        %% The trial's samples

        function startTrialSamples(obj)
            % the trial's samples for trialFixation start now: empties the tracker's queue
            if obj.dummy
                return
            end
            obj.collectSamples();
            obj.samples = [];
            newest = Eyelink('NewestFloatSample');
            obj.trialStartTime = newest.time;
        end

        function collectSamples(obj)
            % Moves the samples the tracker has queued since the last call into samples. trialFixation calls
            % it; call it yourself during trials longer than about a second, so the queue can't overflow.
            if obj.dummy
                return
            end
            drained = false;
            while ~drained % emptying the queue can take more than one call
                [newSamples, ~, drained] = Eyelink('GetQueuedData');
                obj.samples = [obj.samples, newSamples];
            end
        end

        function [ok, complete] = trialFixation(obj, centre)
            % After the part of the trial that needs fixation: did gaze stay within fixRadiusPx of centre
            % in every sample since the fixation check passed (or recording started)? ok is false if a sample
            % was outside the area or had no gaze (a blink), or if samples are missing. complete is false if
            % samples are missing: the queue overflowed (call collectSamples during the trial) or no samples
            % came. Without a tracker both are true.
            if obj.dummy
                ok = true;
                complete = true;
                obj.report('no tracker: always ok');
                return
            end
            obj.collectSamples();
            if isempty(obj.samples)
                ok = false;
                complete = false;
                obj.report('no samples came');
                return
            end
            iEye = obj.el.eyetracked; % 0 = left, 1 = right
            times = obj.samples(1, :); % ms, tracker clock
            gaze = obj.samples([14 16] + iEye, :); % gaze x and y in px: rows 14 and 16 left eye, 15 and 17 right eye
            seen = all(gaze ~= obj.el.MISSING_DATA, 1) & obj.samples(12 + iEye, :) > 0; % rows 12, 13: pupil size, 0 while the eye is lost
            inside = seen & hypot(gaze(1, :) - centre(1), gaze(2, :) - centre(2)) <= obj.fixRadiusPx;
            maxGap = 2 * 1000 / obj.sampleRate; % ms: two sample intervals
            complete = ~isempty(times) && times(1) - obj.trialStartTime <= maxGap && all(diff(times) <= maxGap);
            ok = complete && all(inside);
            obj.report(sprintf('ok: %d, complete: %d, %d samples, %d outside or lost', ok, complete, numel(times), sum(~inside)));
        end

        %% Closing

        function close(obj)
            % Stops recording, closes the EDF, copies it to edfCopy (the tracker keeps its copy) and
            % disconnects. The window stays open: close it yourself, with sca.
            obj.report('');
            Eyelink('SetOfflineMode');
            WaitSecs(0.5);
            Eyelink('CloseFile');
            WaitSecs(0.5);
            if ~obj.dummy
                Eyelink('ReceiveFile', obj.edfFile, obj.edfCopy);
            end
            Eyelink('Shutdown');
        end

        %% Escape

        function waitForKey(obj) %#ok<MANU>
            % waits until all keys are up, then for a key press, then until all keys are up again.
            % Escape stops the experiment, with the error noisyVernier uses.
            [~, keyCode] = KbWait(-1, 3);
            if keyCode(KbName('ESCAPE'))
                error('Aborted with Escape.');
            end
        end

        %% Printing

        function report(obj, text)
            % prints the name of the routine that calls it, then text, in the Command Window (if printRoutines)
            if obj.printRoutines
                caller = dbstack(1); % the call stack without report itself: caller(1) is the routine that called it
                fprintf('%s %s\n', caller(1).name, text);
            end
        end
    end
end
