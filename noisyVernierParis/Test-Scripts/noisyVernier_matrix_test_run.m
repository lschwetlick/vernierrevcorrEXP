function noisyVernier_matrix_test_run
% Test-only launcher: no participant sessions or result files are created.
% Requires your current noisyVernier.m and Psychtoolbox on the MATLAB path.

% Columns: width, offset, total segment length, gap, square side.
testSets = [
    3 5 18 2 28;   % 1: defaults
    2 4 16 2 24;   % 2: thinner lines
    4 6 20 2 32;   % 3: thicker lines
    3 4 18 3 29;   % 4: odd square
    3 5 24 2 34;   % 5: longer Vernier
    3 0 18 3 29;   % 6: zero horizontal offset
    3 5 18 0 28    % 7: zero vertical gap
];
% All combinations of these cell sizes, geometry sets and conditions.
testCellSizes = [1 2 3];      % 63 combinations across three cell sizes.
pauseBetweenTests = true;     % Enter starts next test; q stops the loop.
testConditions = {
    'Baseline',    0, 1;
    'Crowding',    1, 1;
    'Uncrowding', 11, 9
};
totalTests = numel(testCellSizes) * size(testSets,1) * size(testConditions,1);
testIndex = 0;
failures = {};

for testElemPx = testCellSizes
    for testNumber = 1:size(testSets,1)
        g = testSets(testNumber,:);
        for conditionIndex = 1:size(testConditions,1)
            testIndex = testIndex + 1;
            testColumns = testConditions{conditionIndex,2};
            testRows = testConditions{conditionIndex,3};
            testFlankerType = 'surround';
            if testColumns == 0
                testFlankerType = 'none';
            end
            label = sprintf('%02d_of_%02d_set%d_%s_cell%d', ...
                testIndex, totalTests, testNumber, ...
                testConditions{conditionIndex,1}, testElemPx);
            fprintf('\n%s\n', label);
            fprintf('Width=%d offset=%d length=%d gap=%d square=%d; array=%dx%d\n', ...
                g(1),g(2),g(3),g(4),g(5),testColumns,testRows);
            if pauseBetweenTests
                answer = input('Enter to start; q to stop: ', 's');
                if strcmpi(strtrim(answer), 'q')
                    fprintf('Stopped before %s.\n', label);
                    return;
                end
            end
            try
            noisyVernier( ...
                'subjnr', 'geometry_test', ...
                'TestMode', 1, ...              % Auto responses; retain duration.
                'Language', 'French', ...
                'Grid', struct('elemPx', testElemPx), ...
                'StimEcc_e', 35, ...
                'PracticeTrials', 0, ...
                'StartTrialReps', [0 0], ...
                'Trials', 2, ...
                'VernierDuration', 5000, ...
                'VernierAbsentFraction', 0, ...
                'NoiseSD255', 32, ...           % Noise enabled for screenshot testing.
                'SignalStrength255', 80, ...
                'LineWidth_e', g(1), ...
                'VernierOffset_e', g(2), ...
                'VernierLength_e', g(3), ...
                'VernierGap_e', g(4), ...
                'SquareFlankerWidth_e', g(5), ...
                'FlankerInterspacing_e', 8, ...
                'FlankerRowSpacing_e', 8, ...
                'FlankerType', testFlankerType, ...
                'FlankerNumber', testColumns, ...
                'FlankerRows', testRows, ...
                'ResultsFilename', '');
                fprintf('Returned from %s (not an automated visual pass).\n', label);
            catch testError
                failures(end+1,:) = {label, testError.message};
                fprintf(2, 'FAILED %s: %s\n', label, testError.message);
                % Let the user read the error before moving on.
                answer = input('Enter to continue; q to stop: ', 's');
                if strcmpi(strtrim(answer), 'q')
                    return;
                end
            end
        end
    end
end
fprintf('\nFinished %d combinations; %d reported errors.\n', ...
    testIndex, size(failures,1));
for failureIndex = 1:size(failures,1)
    fprintf(2, '%s: %s\n', failures{failureIndex,1}, failures{failureIndex,2});
end
end
