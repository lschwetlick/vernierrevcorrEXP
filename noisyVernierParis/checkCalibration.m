function checkCalibration(matFile)
    % checkCalibration(matFile)   Report card for one QUEST calibration block of noisyVernier: four plots,
    % saved as a PDF next to the block's results file, with the same name.
    % matFile: the block's results file. Needs psignifit 4 on the MATLAB path, nothing else.
    
    loaded        = load(matFile, 'data', 'p', 'pmtr');
    data          = loaded.data;                 % one value per trial
    quest         = loaded.pmtr.QUEST;           % QUEST's state at the end of the block
    strengthRange = loaded.p.QuestStrengthRange; % the signal strengths QUEST was allowed to test
    binWidth      = 10;                          % bins of the two bottom plots, in signal strength
    
    figure('Name', matFile, 'Color', 'w', 'Position', [100 100 1100 800]);
    layout = tiledlayout(2, 2, 'TileSpacing', 'compact', 'Padding', 'loose'); % loose: a margin around the plots
    nexttile; plotQuestTrials(data, quest);
    nexttile; plotThresholds(data, quest, strengthRange);
    nexttile; plotProportionCorrect(data, quest, strengthRange, binWidth);
    nexttile; plotTrialCounts(data, binWidth);
    
    % title: subject, condition and QUEST's threshold
    [questThreshold, questInterval] = questEstimate(quest);
    title(layout, sprintf('%s   |   flankers: %d   |   threshold (QUEST) %.0f, 95 %% interval %.0f to %.0f', ...
        loaded.p.subjnr, loaded.p.FlankerNumber, questThreshold, questInterval), ...
        'Interpreter', 'none', 'FontSize', 14, 'FontWeight', 'bold');
    
    % save, with the margin and without the zoom and pan buttons MATLAB shows over each plot
    annotation('rectangle', [0 0 1 1], 'Color', 'w'); % invisible frame around the whole figure: exportgraphics would otherwise crop the margin away
    for ax = findall(gcf, 'Type', 'axes')'
        ax.Toolbar.Visible = 'off';
    end
    [folder, name] = fileparts(matFile);
    exportgraphics(gcf, fullfile(folder, [name '.pdf']), 'ContentType', 'vector');
end


%% Plot 1: what QUEST did
function plotQuestTrials(data, quest)
    % data: the trials QUEST used (valid, not practice)
    used     = logical(data.questUpdated);
    strength = data.SignalStrength255(used);
    correct  = data.HITS(used) == 1;
    trial    = 1:numel(strength);
    
    % calculations
    questThreshold = questEstimate(quest);
    
    % plot
    colors = methodColors();
    hold on
    plot(trial, strength, '-', 'Color', [0.7 0.7 0.7]);
    hThreshold = plot(trial([1 end]), questThreshold * [1 1], '-', 'Color', colors(1, :), 'LineWidth', 1.5);
    hCorrect = plot(trial(correct), strength(correct), 'o', 'Color', [0 0.6 0], 'MarkerFaceColor', [0 0.6 0]);
    hWrong   = plot(trial(~correct), strength(~correct), 'o', 'Color', [0.8 0 0]);
    xlabel('trial');
    ylabel('signal strength');
    legend([hCorrect hWrong hThreshold], {'correct', 'wrong', 'QUEST''s threshold'}, 'Box', 'off');
    title('QUEST: tested signal strength');
end


%% Plot 2: the threshold and its 95 % interval, three ways
function plotThresholds(data, quest, strengthRange)
    % data
    used     = logical(data.questUpdated);
    strength = data.SignalStrength255(used);
    correct  = data.HITS(used) == 1;
    
    % calculations
    [questThreshold, questInterval]     = questEstimate(quest);
    [assumedThreshold, assumedInterval] = psignifitEstimate(fitPsignifit(strength, correct, quest, strengthRange, true));
    [fittedThreshold, fittedInterval]   = psignifitEstimate(fitPsignifit(strength, correct, quest, strengthRange, false));
    thresholds = [questThreshold assumedThreshold fittedThreshold];
    intervals  = [questInterval; assumedInterval; fittedInterval];
    
    % plot
    colors = methodColors();
    hold on
    for k = 1:3
        errorbar(k, thresholds(k), thresholds(k) - intervals(k, 1), intervals(k, 2) - thresholds(k), ...
            'o', 'Color', colors(k, :), 'MarkerFaceColor', colors(k, :), 'LineWidth', 1.5);
        text(k + 0.1, thresholds(k), sprintf('%.0f\n%.0f to %.0f', thresholds(k), intervals(k, :)));
    end
    set(gca, 'XTick', 1:3, 'XTickLabel', {'QUEST', 'psignifit, assumed', 'psignifit, fitted'});
    xlim([0.5 3.9]);
    ylim([0 strengthRange(2)]);
    ylabel('signal strength');
    title('threshold and 95 % interval');
end


%% Plot 3: proportion correct per signal strength, with the two psignifit fits
function plotProportionCorrect(data, quest, strengthRange, binWidth)
    % data                  
    used     = logical(data.questUpdated);
    strength = data.SignalStrength255(used);
    correct  = data.HITS(used) == 1;
    
    % calculations
    [binStrength, ~, binIndex] = unique(round(strength(:) / binWidth) * binWidth);
    binCorrect    = accumarray(binIndex, double(correct(:)), [], @mean);
    binTrials     = accumarray(binIndex, 1);
    assumed       = fitPsignifit(strength, correct, quest, strengthRange, true);
    fitted        = fitPsignifit(strength, correct, quest, strengthRange, false);
    curveStrength = linspace(min(strength), max(strength), 200);
    questThreshold   = questEstimate(quest);
    assumedThreshold = psignifitEstimate(assumed);
    fittedThreshold  = psignifitEstimate(fitted);
    
    % plot
    colors = methodColors();
    hold on
    hAssumed = plot(curveStrength, assumed.psiHandle(curveStrength), '-', 'Color', colors(2, :), 'LineWidth', 1.5);
    hFitted  = plot(curveStrength, fitted.psiHandle(curveStrength), '-', 'Color', colors(3, :), 'LineWidth', 1.5);
    hQuest   = plot(questThreshold * [1 1], [0.4 1], '--', 'Color', colors(1, :));   % the three thresholds
    plot(assumedThreshold * [1 1], [0.4 1], '--', 'Color', colors(2, :));
    plot(fittedThreshold * [1 1], [0.4 1], '--', 'Color', colors(3, :));
    scatter(binStrength, binCorrect, 20 + 300 * binTrials / max(binTrials), [0.3 0.3 0.3], 'filled', 'MarkerFaceAlpha', 0.7); % dot area: number of trials
    ylim([0.4 1]);
    xlabel('signal strength');
    ylabel('proportion correct');
    legend([hQuest hAssumed hFitted], {'QUEST', 'psignifit, assumed', 'psignifit, fitted'}, 'Location', 'southeast', 'Box', 'off');
    title(sprintf('proportion correct (bins of %g); dashed: thresholds', binWidth));
end


%% Plot 4: number of trials per signal strength
function plotTrialCounts(data, binWidth)
    % data
    used     = logical(data.questUpdated);
    strength = data.SignalStrength255(used);
    
    % calculations
    [binStrength, ~, binIndex] = unique(round(strength(:) / binWidth) * binWidth);
    binTrials = accumarray(binIndex, 1);
    
    % plot
    bar(binStrength, binTrials, 'FaceColor', [0.6 0.6 0.6], 'EdgeColor', 'none');
    xlabel('signal strength');
    ylabel('number of trials');
    title(sprintf('number of trials (bins of %g)', binWidth));
end


%% QUEST's threshold (75 % correct) and 95 % interval, from its posterior
function [threshold, interval] = questEstimate(quest)
    logStrength = quest.q.tGuess + quest.q.x;      % QUEST works in log10 of the signal strength
    posterior   = quest.q.pdf / sum(quest.q.pdf);
    threshold   = 10 ^ sum(posterior .* logStrength); % the posterior's mean, as QuestMean
    [cumulative, firstIndex] = unique(cumsum(posterior));
    interval    = 10 .^ interp1(cumulative, logStrength(firstIndex), [0.025 0.975]); % as QuestQuantile
end


%% psignifit fit of the same trials. assumeQuest true: slope and lapse rate as QUEST assumes them; false: fitted too
function result = fitPsignifit(strength, correct, quest, strengthRange, assumeQuest)
    [level, ~, levelIndex] = unique(round(strength(:), 2));
    blocks = [level, accumarray(levelIndex, double(correct(:))), accumarray(levelIndex, 1)]; % strength, number correct, number of trials
    
    guessRate = quest.q.gamma;                 % 0.5: left / right
    lapseRate = quest.q.delta * (1 - guessRate);
    
    options.expType       = '2AFC';
    options.sigmoidName   = 'weibull';     % as QUEST
    options.stimulusRange = strengthRange; % prior: the threshold can be anywhere in the allowed range
    options.threshPC      = (quest.Target - guessRate) / (1 - guessRate - lapseRate); % the threshold is at QUEST's target, 75 % correct
    if assumeQuest
        width = (log(-log(0.05)) - log(-log(0.95))) / quest.q.beta; % QUEST's slope as psignifit's width
        options.fixedPars = [NaN; width; lapseRate; guessRate; NaN]; % threshold, width, lapse rate, guess rate, overdispersion; NaN: fitted
    end
    result = psignifit(blocks, options);
end


%% A psignifit fit's threshold and 95 % credible interval, in signal strength
function [threshold, interval] = psignifitEstimate(result)
    threshold = exp(result.Fit(1));                  % psignifit keeps the Weibull's threshold as ln(strength)
    interval  = exp(result.conf_Intervals(1, :, 1)); % row 1: threshold; third index 1: 95 %
end


%% Colours of QUEST, psignifit assumed and psignifit fitted, the same in every plot
function colors = methodColors()
    colors = [0.85 0.33 0.10; 0 0.45 0.74; 0.47 0.67 0.19];
end
