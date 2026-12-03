function [summary, blockSummary, strengthMap] = checkConditions(sessionFolder)
% Four plots for a noisyVernier fixed-strength check session.
%
% checkConditions                  Choose the folder containing the blocks.
% checkConditions(sessionFolder)   Read the .mat files in that folder only.
% [summary, blockSummary] = checkConditions(sessionFolder)
% [summary, blockSummary, strengthMap] = checkConditions(sessionFolder)
%
% Uses valid, non-practice, Vernier-present trials. Timing errors are not
% excluded. Strengths come from data.SignalStrength255, not the current CSV.
% Equal strengths within a condition are pooled by summing hits and trials.
% Blocks remain separate in the block-order plot and blockSummary.
% StrengthSource identifies which calibration supplied the strength, using
% the block filename or saved check_plan.mat (never the tested condition).
% Axes show sources only. A table in the figure maps sources to numeric SS.
% Requires MATLAB only; no Psychtoolbox or psignifit calls.

if nargin < 1 || isempty(sessionFolder)
    sessionFolder = uigetdir(pwd, 'Select one CalibrationChecks session folder');
    if isequal(sessionFolder, 0)
        summary = table();
        blockSummary = table();
        strengthMap = table();
        return
    end
end

conditionNames = {'Baseline', 'Crowding', 'Uncrowding'};
colors = [0.15 0.40 0.75; 0.80 0.25 0.20; 0.15 0.60 0.35];
files = dir(fullfile(sessionFolder, '*.mat'));
blockSummary = table();
subjects = strings(0, 1);
plan = struct();
planFile = fullfile(sessionFolder, 'check_plan.mat');
if isfile(planFile)
    plan = load(planFile);
end

for k = 1:numel(files)
    filename = fullfile(sessionFolder, files(k).name);
    variables = whos('-file', filename);
    if ~all(ismember({'data', 'p'}, {variables.name}))
        continue  % Skip session_info.mat, check_plan.mat, etc.
    end

    loaded = load(filename, 'data', 'p');
    data = loaded.data;
    p = loaded.p;

    if isfield(p, 'UseQuest') && p.UseQuest
        warning('checkConditions:QuestFile', 'Skipping QUEST file: %s', files(k).name);
        continue
    end

    required = {'VALID', 'HITS', 'isPractice', ...
                'isVernierAbsent', 'SignalStrength255'};
    if ~all(isfield(data, required)) || isempty(data.VALID)
        warning('checkConditions:EmptyFile', ...
            'Skipping file without logged trial data: %s', files(k).name);
        continue
    end

    if p.FlankerNumber == 0 || strcmpi(p.FlankerType, 'none')
        c = 1;
    elseif p.FlankerNumber == 1 && p.FlankerRows == 1
        c = 2;
    elseif p.FlankerNumber == 11 && p.FlankerRows == 9
        c = 3;
    else
        error('Unexpected flanker configuration in %s.', files(k).name);
    end

    assert(isscalar(p.BlockNumber) && isfinite(p.BlockNumber), ...
        'Each check file needs a saved BlockNumber: %s', files(k).name);
    assert(all(cellfun(@(f) numel(data.(f)) == numel(data.VALID), required)), ...
        'Trial fields have different lengths in %s.', files(k).name);

    regular = data.isPractice(:) == 0 & data.isVernierAbsent(:) == 0;
    used = regular & data.VALID(:) == 1;
    correct = data.HITS(:);
    strength = data.SignalStrength255(:);

    assert(all(isfinite(strength(regular))) && ...
           all(correct(used) == 0 | correct(used) == 1), ...
        'Nonfinite strengths or nonbinary outcomes in %s.', files(k).name);

    levels = unique(strength(regular));
    if isempty(levels)
        warning('checkConditions:NoRegularTrials', ...
            'Skipping file with no regular present trials: %s', files(k).name);
        continue
    end
    assert(numel(levels) == 1, ...
        'Expected one fixed signal strength per block: %s', files(k).name);

    n = sum(used);
    hits = sum(correct(used));
    [pc, low, high] = percentCorrect(hits, n);
    source = calibrationSource(files(k).name, p.BlockNumber, levels, plan);
    row = table(p.BlockNumber, c, string(conditionNames{c}), levels, ...
        source, hits, n, sum(regular & data.VALID(:) ~= 1), pc, low, high, ...
        string(files(k).name), 'VariableNames', ...
        {'Block', 'ConditionIndex', 'Condition', 'SignalStrength255', ...
         'StrengthSource', 'Correct', 'ValidTrials', 'InvalidTrials', 'PercentCorrect', ...
         'CI95Low', 'CI95High', 'File'});
    if isempty(blockSummary)
        blockSummary = row;
    else
        blockSummary = [blockSummary; row]; %#ok<AGROW>
    end
    subjects(end + 1, 1) = string(p.subjnr); %#ok<AGROW>
end

assert(~isempty(blockSummary), 'No fixed-strength check blocks found in this folder.');
assert(numel(unique(subjects)) == 1, 'Select files for one subject only.');
assert(numel(unique(blockSummary.Block)) == height(blockSummary), ...
    'Duplicate block numbers: select one session and one results file per block.');
blockSummary = sortrows(blockSummary, 'Block');
strengthMap = unique(blockSummary(:, {'StrengthSource', 'SignalStrength255'}), 'rows');
strengthMap = sortrows(strengthMap, {'SignalStrength255', 'StrengthSource'});

% Pool trials at each actual strength, keeping conditions separate.
strengths = unique(blockSummary.SignalStrength255);
nLevels = numel(strengths);
counts = zeros(3, nLevels);
hits = zeros(3, nLevels);
for b = 1:height(blockSummary)
    c = blockSummary.ConditionIndex(b);
    s = find(strengths == blockSummary.SignalStrength255(b), 1);
    counts(c, s) = counts(c, s) + blockSummary.ValidTrials(b);
    hits(c, s) = hits(c, s) + blockSummary.Correct(b);
end
[pc, low, high] = percentCorrect(hits, counts);

% Numeric strengths retain their actual order; their origins need not follow
% Baseline -> Crowding -> Uncrowding. Equal strengths can have several sources.
strengthLabels = strings(nLevels, 1);
pooledSources = strings(3, nLevels);
for s = 1:nLevels
    atStrength = blockSummary.SignalStrength255 == strengths(s);
    sources = unique(blockSummary.StrengthSource(atStrength), 'stable');
    strengthLabels(s) = join(sources, ' / ');
    for c = 1:3
        selected = atStrength & blockSummary.ConditionIndex == c;
        if any(selected)
            pooledSources(c, s) = join(unique( ...
                blockSummary.StrengthSource(selected), 'stable'), ' / ');
        else
            pooledSources(c, s) = "No block";
        end
    end
end

[conditionIndex, strengthIndex] = ndgrid(1:3, 1:nLevels);
names = string(conditionNames);
conditionColumn = reshape(names(conditionIndex(:)), [], 1);
summary = table(conditionColumn, strengths(strengthIndex(:)), ...
    pooledSources(:), hits(:), counts(:), pc(:), low(:), high(:), 'VariableNames', ...
    {'Condition', 'SignalStrength255', 'StrengthSource', 'Correct', 'ValidTrials', ...
     'PercentCorrect', 'CI95Low', 'CI95High'});

fprintf('\nSubject %s: %d blocks, %d valid regular present trials.\n', ...
    char(subjects(1)), height(blockSummary), sum(counts(:)));
disp(summary);
disp(strengthMap);
if any(counts(:) == 0)
    fprintf('Missing combinations have NaN accuracy and zero valid trials.\n');
end
if any(blockSummary.StrengthSource == "Unknown source")
    fprintf(['Some SS sources could not be identified. Keep check_plan.mat ' ...
        'in the session folder or retain the original SSfrom block filenames.\n']);
end

fig = figure('Name', sprintf('Condition check: %s', char(subjects(1))), ...
    'Color', 'w', 'Position', [100 50 1200 950]);

% Plot 1: compare conditions at the SAME signal strength.
% Leave a strip beneath the four plots for the source-to-strength table.
axes('Parent', fig, 'Position', [0.075 0.60 0.37 0.31]);
hold on
h = gobjects(3, 1);
for c = 1:3
    h(c) = errorbar(strengths, pc(c, :).', ...
        (pc(c, :) - low(c, :)).', (high(c, :) - pc(c, :)).', ...
        '-o', 'Color', colors(c, :), 'MarkerFaceColor', colors(c, :));
end
yline(50, ':', 'Chance', 'HandleVisibility', 'off');
yline(75, '--', '75%', 'HandleVisibility', 'off');
ylim([0 100]);
xticks(strengths);
xticklabels(strengthLabels);
xtickangle(0);
xlabel('Signal-strength source'); ylabel('Percent correct');
title('Condition comparison: 95% Wilson intervals');
legend(h, conditionNames, 'Location', 'best');
grid on

% Plot 2: the condition-by-strength matrix; missing cells are grey.
axes('Parent', fig, 'Position', [0.59 0.60 0.34 0.31]);
im = imagesc(1:nLevels, 1:3, pc);
set(im, 'AlphaData', isfinite(pc));
set(gca, 'Color', [0.9 0.9 0.9], 'XTick', 1:nLevels, ...
    'XTickLabel', strengthLabels, ...
    'YTick', 1:3, 'YTickLabel', conditionNames);
caxis([0 100]);
colormap(gca, parula);
cb = colorbar; cb.Label.String = 'Percent correct';
for c = 1:3
    for s = 1:nLevels
        if counts(c, s) == 0
            label = 'No valid trials';
            textColor = 'k';
        else
            label = sprintf('%.1f%%\nn = %d', pc(c, s), counts(c, s));
            if pc(c, s) < 50, textColor = 'w'; else, textColor = 'k'; end
        end
        text(s, c, label, 'HorizontalAlignment', 'center', 'Color', textColor);
    end
end
xtickangle(0);
xlabel('Signal-strength source'); title('Accuracy at each tested combination');

% Plot 3: chronological blocks; strength labels make changes interpretable.
axes('Parent', fig, 'Position', [0.075 0.25 0.37 0.25]);
hold on
for b = 1:height(blockSummary)
    c = blockSummary.ConditionIndex(b);
    y = blockSummary.PercentCorrect(b);
    errorbar(blockSummary.Block(b), y, ...
        y - blockSummary.CI95Low(b), blockSummary.CI95High(b) - y, ...
        'o', 'Color', colors(c, :), 'MarkerFaceColor', colors(c, :));
    if isfinite(y)
        text(blockSummary.Block(b), min(105, blockSummary.CI95High(b) + 3), ...
            char(blockSummary.StrengthSource(b)), ...
            'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', ...
            'FontSize', 8);
    end
end
yline(50, ':', 'HandleVisibility', 'off');
yline(75, '--', 'HandleVisibility', 'off');
xticks(blockSummary.Block);
xlim([min(blockSummary.Block)-0.6, max(blockSummary.Block)+0.6]);
ylim([0 115]); yticks(0:25:100);
xlabel('Block number'); ylabel('Percent correct');
title('Block order (labels show SS source)');
grid on

% Plot 4: trial counts behind each estimate.
axes('Parent', fig, 'Position', [0.59 0.25 0.34 0.25]);
hold on
for c = 1:3
    bar((1:nLevels) + (c-2)*0.25, counts(c, :), 0.22, ...
        'FaceColor', colors(c, :));
end
set(gca, 'XTick', 1:nLevels, 'XTickLabel', strengthLabels);
xtickangle(0);
xlim([0.5 nLevels+0.5]);
xlabel('Signal-strength source'); ylabel('Valid trials');
title('Trials contributing to each estimate');
grid on
drawStrengthTable(fig, strengthMap);
sgtitle(sprintf('Subject %s: fixed-strength condition checks', char(subjects(1))));
end


function drawStrengthTable(fig, strengthMap)
% Draw the table with ordinary graphics, so it is included in figure exports.
n = height(strengthMap);
ax = axes('Parent', fig, 'Position', [0.31 0.025 0.40 0.135]);
hold(ax, 'on');
set(ax, 'XLim', [0 1], 'YLim', [0 n+1], 'YDir', 'reverse', 'Visible', 'off');
patch(ax, [0 1 1 0], [0 0 1 1], [0.92 0.94 0.96], 'EdgeColor', 'none');
for row = 0:n+1
    plot(ax, [0 1], [row row], '-', 'Color', [0.65 0.65 0.65]);
end
for x = [0 0.62 1]
    plot(ax, [x x], [0 n+1], '-', 'Color', [0.65 0.65 0.65]);
end
text(ax, 0.03, 0.5, 'Calibration source', 'FontWeight', 'bold', 'FontSize', 10);
text(ax, 0.81, 0.5, 'Signal strength', 'FontWeight', 'bold', ...
    'HorizontalAlignment', 'center', 'FontSize', 10);
for row = 1:n
    text(ax, 0.03, row+0.5, char(strengthMap.StrengthSource(row)), ...
        'FontSize', 10, 'Interpreter', 'none');
    text(ax, 0.81, row+0.5, sprintf('%.6g', strengthMap.SignalStrength255(row)), ...
        'HorizontalAlignment', 'center', 'FontSize', 10);
end
end


function source = calibrationSource(filename, block, strength, plan)
% The launcher writes the origin after SSfrom in each block's filename.
token = regexp(filename, ...
    'SSfrom_(SS_Baseline|SS_1F|SS_manyF)(?:_|\.|$)', 'tokens', 'once');
key = "";
if ~isempty(token)
    key = string(token{1});
elseif all(isfield(plan, {'runPlan', 'signalStrengths', 'strengthSources'}))
    % The launcher uses runPlan row number as p.BlockNumber.
    if block >= 1 && block == fix(block) && block <= height(plan.runPlan)
        s = plan.runPlan.StrengthIndex(block);
        if s >= 1 && s == fix(s) && s <= numel(plan.signalStrengths) && ...
                s <= numel(plan.strengthSources) && ...
                abs(plan.signalStrengths(s) - strength) <= 1e-8*max(1, abs(strength))
            keys = string(plan.strengthSources);
            key = keys(s);
        end
    end
end
switch key
    case "SS_Baseline"
        source = "Baseline";
    case "SS_1F"
        source = "Crowding";
    case "SS_manyF"
        source = "Uncrowding";
    otherwise
        source = "Unknown source";
end
end


function [pc, low, high] = percentCorrect(hits, n)
% Pointwise 95% Wilson binomial intervals, in percentage units.
% No observations means missing performance, not zero percent correct.
pc = NaN(size(n)); low = pc; high = pc;
used = n > 0;
z = 1.95996398454005;
proportion = hits(used) ./ n(used);
denominator = 1 + z^2 ./ n(used);
center = (proportion + z^2 ./ (2*n(used))) ./ denominator;
halfWidth = z .* sqrt(proportion .* (1-proportion) ./ n(used) + ...
    z^2 ./ (4*n(used).^2)) ./ denominator;
pc(used) = 100 * proportion;
low(used) = 100 * max(0, center-halfWidth);
high(used) = 100 * min(1, center+halfWidth);
end

