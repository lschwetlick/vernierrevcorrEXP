function checkCalibration(matFile)
% checkCalibration(matFile)   Four plots to check one QUEST calibration block of noisyVernier.
% matFile: the block's results file. Needs psignifit 4 on the MATLAB path, nothing else.

loaded        = load(matFile, 'data', 'p', 'pmtr');
data          = loaded.data;                 % one value per trial
quest         = loaded.pmtr.QUEST;           % QUEST's state at the end of the block
strengthRange = loaded.p.QuestStrengthRange; % the signal strengths QUEST was allowed to test
binWidth      = 10;                          % bins of the two bottom plots, in signal strength

figure('Name', matFile, 'Color', 'w', 'Position', [100 100 1100 800]);
subplot(2, 2, 1); plotQuestTrials(data, quest);
subplot(2, 2, 2); plotThresholds(data, quest, strengthRange);
subplot(2, 2, 3); plotProportionCorrect(data, quest, strengthRange, binWidth);
subplot(2, 2, 4); plotTrialCounts(data, binWidth);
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
hold on
plot(trial, strength, '-', 'Color', [0.7 0.7 0.7]);
hThreshold = plot(trial([1 end]), questThreshold * [1 1], 'k-');
hCorrect = plot(trial(correct), strength(correct), 'o', 'Color', [0 0.6 0], 'MarkerFaceColor', [0 0.6 0]);
hWrong   = plot(trial(~correct), strength(~correct), 'o', 'Color', [0.8 0 0]);
xlabel('trial');
ylabel('signal strength');
legend([hCorrect hWrong hThreshold], {'correct', 'wrong', 'QUEST''s threshold'});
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
hold on
errorbar(1:3, thresholds, thresholds - intervals(:, 1)', intervals(:, 2)' - thresholds, 'ko', 'MarkerFaceColor', 'k');
for k = 1:3
    text(k + 0.1, mean(intervals(k, :)), sprintf('%.0f\n%.0f to %.0f', thresholds(k), intervals(k, :)));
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
hold on
hAssumed = plot(curveStrength, assumed.psiHandle(curveStrength), 'b-');
hFitted  = plot(curveStrength, fitted.psiHandle(curveStrength), 'g-');
hQuest   = plot(questThreshold * [1 1], [0.4 1], 'k--');   % the three thresholds
plot(assumedThreshold * [1 1], [0.4 1], 'b--');
plot(fittedThreshold * [1 1], [0.4 1], 'g--');
scatter(binStrength, binCorrect, 15 + 12 * binTrials, 'k', 'filled'); % dot area grows with the number of trials
ylim([0.4 1]);
xlabel('signal strength');
ylabel('proportion correct');
legend([hQuest hAssumed hFitted], {'QUEST', 'psignifit, assumed', 'psignifit, fitted'}, 'Location', 'southeast');
title(sprintf('proportion correct in bins of %g (dot size: trials); dashed: thresholds', binWidth));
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
bar(binStrength, binTrials);
xlabel('signal strength');
ylabel('number of trials');
title(sprintf('trials in bins of %g', binWidth));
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
