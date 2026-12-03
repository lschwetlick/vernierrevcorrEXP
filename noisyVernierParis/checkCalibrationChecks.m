function checkCalibrationChecks(sessionFolder)
% checkCalibrationChecks(sessionFolder)   Report card for one calibration-check session of noisyVernier:
% percent correct of each block, saved as a PDF in the session folder.
% sessionFolder: e.g. Data/<subject>/CalibrationChecks/session_001

conditions  = {'Baseline', 'Crowding', 'Uncrowding'}; % the condition tested, as in the file names
sources     = {'baseline', '1F', 'manyF'};            % the calibration the signal strength came from, as in the file names (SSfrom_SS_<source>)
sourceNames = {'baseline', '1 flanker', 'many flankers'};

% data: hits and trials per condition (rows) and calibration (columns), from each block's file
files = dir(fullfile(sessionFolder, '*_check_block_*.mat'));
assert(~isempty(files), 'No check blocks in %s', sessionFolder);
hits      = zeros(3, 3);
trials    = zeros(3, 3);
strengths = NaN(1, 3);
for k = 1:numel(files)
    loaded  = load(fullfile(files(k).folder, files(k).name), 'data', 'p');
    names   = regexp(files(k).name, '_check_block_\d+_([A-Za-z]+)_SSfrom_SS_([A-Za-z0-9]+)_', 'tokens', 'once');
    c       = find(strcmpi(conditions, names{1}));
    s       = find(strcmpi(sources, names{2}));
    regular = loaded.data.VALID == 1 & loaded.data.isPractice == 0;
    hits(c, s)   = hits(c, s) + sum(loaded.data.HITS(regular) == 1);
    trials(c, s) = trials(c, s) + sum(regular);
    strengths(s) = loaded.p.SignalStrength255;
end
subject = loaded.p.subjnr;
[~, session] = fileparts(files(1).folder);

% calculations
percentCorrect = 100 * hits ./ trials; % NaN where a block is missing

% plot: one group per condition, one bar per calibration
figure('Name', sessionFolder, 'Color', 'w', 'Position', [100 100 900 600]);
layout = tiledlayout(1, 1, 'Padding', 'loose'); % loose: a margin around the plot
nexttile; hold on
colors = [0.6 0.6 0.6; 0 0.45 0.74; 0.85 0.33 0.10];
bars = bar(percentCorrect, 'EdgeColor', 'none');
for s = 1:3
    bars(s).FaceColor = colors(s, :);
    text(bars(s).XEndPoints, bars(s).YEndPoints, compose('%.0f', percentCorrect(:, s)), ...
        'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom');
end
yline(75, '--', 'calibration target');
yline(50, ':', 'chance');
set(gca, 'XTick', 1:3, 'XTickLabel', {'Baseline (no flankers)', 'Crowding (1 flanker)', 'Uncrowding (many flankers)'});
ylim([0 110]);
ylabel('percent correct');
legend(bars, compose('strength from %s calibration: %.0f', string(sourceNames(:)), strengths(:)), ...
    'Location', 'northoutside', 'Box', 'off');

% title: subject and session
title(layout, sprintf('%s   |   calibration check, %s', subject, strrep(session, '_', ' ')), ...
    'Interpreter', 'none', 'FontSize', 14, 'FontWeight', 'bold');

% save, with the margin and without the zoom and pan buttons MATLAB shows over the plot
annotation('rectangle', [0 0 1 1], 'Color', 'w'); % invisible frame around the whole figure: exportgraphics would otherwise crop the margin away
for ax = findall(gcf, 'Type', 'axes')'
    ax.Toolbar.Visible = 'off';
end
exportgraphics(gcf, fullfile(files(1).folder, sprintf('%s_check_%s.pdf', subject, session)), 'ContentType', 'vector');
end
