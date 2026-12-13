#!/usr/bin/env python3
"""Check selected simulator results against the tests in this exact source copy."""
import json
import re
import sys
from pathlib import Path
from urllib.parse import unquote

UNIT = 'GymMaxxTests'
UI = 'GymMaxxUITests'
MANUAL_SUITES = ('ManualTrainingTests', 'ReleaseEvidenceTests', 'AccessPrivacyV8Tests')
ACCESS = 'TrainingAccessTests'
ROOT = Path(__file__).resolve().parents[1]
# Parameter labels and raw scalar values in the table-driven Swift tests.
TABLES = {
    'fullEraseRemovesAllRecoveryCopies': ('withActiveWorkout:', {'true', 'false'}),
    'cachedScoresNeverGiveTrainingAdvice': ('_:', {'94', '86', '31', '84', '96'}),
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def required_names(variant):
    # Retain the explicit V7 regression floor even if a file is removed.
    needed = ['compiledVariantMatchesApp', 'independentOpenersCannotResurrectAnErasedLog',
              'corruptRevisionDoesNotReplaceData', 'preserveBothArchiveLocationsWithoutInterpretingThem',
              'validDecimalKeepsItsOriginalUnit', 'staleEditsAndDuplicateRowsCannotReplaceTheJournal',
              'failedReadPreservesOriginalData', 'testManualEntrySurvivesRelaunchWithoutCoaching']
    if variant == 'standard':
        needed += ['testFinishingAWorkoutShowsDone', 'matchesEachAdultEquation', 'selectionsStayLocalToTheProfileScope', 'neverReplaceMalformedOrFutureStationData', 'actualLoadingMarksDetermineTheLimit', 'onlyAnAssignedStationOwnsItsHistory', 'testMachineSelectionCanBeCleared', 'useTheMarkForLoadChecks', 'useTheMarkOnThePair', 'reportTheOriginalPositionAndSide', 'repeatedShortfallCanOfferPracticeWithoutReplacingTheTarget', 'twoDaysKeepTheRotationAndCountRowsOnce', 'noMatchKeepsAnEditableStarter', 'aGapHoldsUndatedAndFutureScoresButAllowsRequalification', 'trialWeightsAndTopSetsNeedSeparateEvidence', 'exactProjectionOverTheCalculatorRange', 'halfKilosAndGoalRounding', 'setIdentityBeatsOrder', 'exactValuesAndSides', 'unknownOrBrokenLinksAreWithheld', 'copiedReceiptsAndConflictingUnits', 'skippedOccurrenceNeedsOtherWork', 'onlyLastVerifiedOrdinaryEvidenceCanSeedReturn', 'stableOrderAndNoFutureLeak', 'volumeOpensItsOwnHistory', 'loggedWithoutAMaxStillOpens', 'previewMatchesWhatCanBeApplied',
              'ordinaryAdultRangeUsesEnteredWeight', 'highWeightsPlateauWithoutACliff', 'roundOnlyTheDisplayAndRejectUnsupportedInput', 'testProteinReferenceIsTransient', 'onlyOneOccurrenceMayClaimAWorkingSet', 'foundationsRedistributesEveryLiftAcrossTwoOrThreeDays', 'foundationsDoesNotReshapeSavedTwoSetPlans', 'foundationsSetChangesNeedNewWorkAndNeverStackLoad', 'foundationsShortWorkoutsDoNotScoreAndEditsStayInCharge',
              'futureOrContradictoryMarkersCannotHideAReturnGap', 'attendanceAndRecapCountOnlyCompletedDaysByEvaluation', 'programUnreadableStorageAndCounterBoundaries', 'programStartRechecksTargetsAndAges', 'doneRequiresTheSameSavedEvidenceAsTheNextVisit', 'routineBandsNeverChangeDecisions', 'deliberateRepeatStillWorks', 'manualLighterChoiceWorksForEachKit', 'rollbackNeverBorrowsTheOtherWritersRowsOrReceipt', 'aRecordedFinishMustBeInsideTheEvidenceWindow', 'programSelectionAndRestartInvalidatePendingChanges', 'programRestoredSlotCannotCreditTwoLifts', 'programHighRepHistoryCanLimitAStarterWithoutSupplyingAMax', 'testProteinPreservesEnteredPrecision']
    return set(needed)


def declarations(root):
    """Recognize this project's Swift Testing and XCTest conventions. Fail on drift."""
    suites = re.compile(r'^(?:final )?(?:struct|class) (\w+Tests)\b', re.M)
    units = re.compile(r'^ +(?:@MainActor )?@Test(?:\(arguments: \[([^\]]+)\]\))?\s+'
                       r'(?:@MainActor )?func +(\w+)\(', re.M)
    ui = re.compile(r'^ +(?:@MainActor )?func +(test\w+)\(', re.M)
    methods = {}
    for bundle in (UNIT, UI):
        for path in sorted((root / bundle).rglob('*.swift')):
            text = path.read_text(encoding='utf-8')
            containers = list(suites.finditer(text))
            matches = list((units if bundle == UNIT else ui).finditer(text))
            markers = re.findall(r'@Test\b' if bundle == UNIT else r'\bfunc test', text)
            require(len(matches) == len(markers), 'review declaration syntax in ' + path.name)
            require(not re.search(r'@(?:Test|Suite).*\.(?:disabled|enabled)\b|\bwithKnownIssue\b', text),
                    'review conditional test in ' + path.name)
            for match in matches:
                owner = next((x[1] for x in reversed(containers) if x.start() < match.start()), None)
                key = (bundle, owner, match.groups()[-1])
                require(owner and key not in methods, 'unknown suite or duplicate method in ' + path.name)
                args = match[1] if bundle == UNIT else None
                methods[key] = len(args.split(',')) if args else 1
                values = {re.sub(r'\.0$', '', arg.strip()) for arg in args.split(',')} if args else set()
                require(values == TABLES.get(key[2], ('', set()))[1], 'review test arguments for ' + key[2])
    return methods


def selected(variant, config='Debug', root=ROOT):
    require(variant in ('standard', 'manual') and config in ('Debug', 'Release'), 'unknown configuration')
    selected = {}
    for key, count in declarations(root).items():
        bundle, suite, method = key
        if bundle == UNIT:
            if config == 'Release':
                include = suite == 'DesignLintTests'
            else:
                include = variant == 'standard' or suite in MANUAL_SUITES
        else:
            include = suite == ACCESS or (variant == 'standard' and config == 'Debug'
                      and suite != 'PerformanceTests' and method != 'testCaptureScreens')
        if include:
            selected[key] = count
    require({key[0] for key in selected} == {UNIT, UI}, 'both bundles required')
    names = {key[2] for key in selected}
    if config == 'Debug':
        required = required_names(variant) | {
            'busyJournalRefusesWriteAndRetriesWithoutLosingDecimal', 'disabledSyncProtectsBothLinkedSamples',
            'eraseInvalidatesPendingWaterAuthorization',
            'failedRefreshMarksOldReadingsAndForegroundClearsOnlyHealth', 'requestingStepsDoesNotEnableBodyOrWorkoutSync',
            'previewAndLegacyPurchaseDoNotCompleteSetup', 'queuedWaterSaveCannotStartAfterDisabling',
            'restoredTrainingRemainsBehindModeAndBuildChecks', 'setupNeverDecodesReplacesOrRemovesDraft',
            'widgetReadsOnlyTheMirroredWeightUnit',
        }
        if variant == 'standard':
            required.update({
                'newerRoutineInsideOldEnvelopeStaysUntouched', 'immediateStopSurvivesCoding', 'everyPlannedRowEarnsTheNextRung', 'liveProgramsIgnoreRetiredInputs',
                'testStopDuringRestAndSaveOnce', 'testProfileGoalAndOptionalAdjustment',
                'aChangedWorkingListInvalidatesFinishAndRetry', 'aNoteCannotReplaceTheOtherWritersVisit',
                'aRestoredLabelCannotClaimAnotherLiftsBest', 'activityUnitAndPlateCount',
                'bodybuildingExampleDoesNotChangeTheDailyRange',
                'changedPreviewRetriesOnceAndDeletionStaysDeleted', 'consecutiveReturns',
                'duplicatedSessionCannotEarnAttendance', 'earnedProgramScore',
                'energyExampleFlagsPublishedBounds', 'equalRepsWithBackOffsDescribeOneTopSet',
                'expiredSessionsDoNotBecomeTomorrowsPlan', 'extrapolationLeavesEnergyAndAgeRulesIntact',
                'finishMigratesLegacyRowsAndRetriesAfterCacheReset',
                'legacyMigrationCannotResurrectADeletedRoutine', 'liveActionRefersToTheExactDisplayedSet',
                'proteinAndEnergyRemainIndependent',
                'testEnergyExtrapolationIsTransient', 'unsupportedStoresAreNeverReplaced',
                'workingAndDropIdentityMustBeDistinctAndReadable',
            })
        require(required <= names, 'missing declarations: ' + ', '.join(sorted(required - names)))
        require(len(selected) >= (1153 if variant == 'standard' else 18), 'review missing Debug tests')
    else:
        require(len(selected) == 10 and 'testManualEntrySurvivesRelaunchWithoutCoaching' in names,
                'review Release declaration count')
    return selected


def test_cases(nodes, bundles, bundle=None):
    require(isinstance(nodes, list), 'missing test nodes')
    for node in nodes:
        require(node.get('result', 'Passed') == 'Passed', 'failed or skipped node')
        kind = node.get('nodeType', '')
        if kind.lower().endswith('test bundle'):
            name = re.sub(r'\.xctest$', '', node.get('name', ''))
            expected = {UNIT: 'unit test bundle', UI: 'ui test bundle'}
            require(bundle is None and name not in bundles and expected.get(name) == kind.lower(),
                    'unexpected or repeated bundle: ' + name)
            bundles.add(name)
            yield from test_cases(node.get('children'), bundles, name)
        elif kind == 'Test Case':
            require(bundle, 'case outside a test bundle')
            yield bundle, node
        else:
            yield from test_cases(node.get('children', []), bundles, bundle)


def identity(bundle, node):
    # Swift Testing display names can differ from suite identifiers.
    # Never accept a name-only hit or let a prefixed method stand in for another.
    raw = node.get('nodeIdentifier', '')
    url = unquote(node.get('nodeIdentifierURL', ''))
    pattern = r'([A-Za-z_]\w*)[./]([A-Za-z_]\w*)(?:\(([\w:]*)\))?'
    match = re.fullmatch(r'(?:' + bundle + r'[./])?' + pattern, raw)
    if url:
        other = re.search(r'/' + bundle + '/' + pattern + r'$', url)
        require(other and (not raw or (match and match.groups() == other.groups())),
                'inconsistent or unsupported identifier URL: ' + raw)
        match = other
    require(match, 'missing or unsupported test identifier: ' + raw)
    require((match[3] or '') == TABLES.get(match[2], ('', set()))[0], 'unexpected parameters: ' + raw)
    return (bundle, match[1], match[2])


def check_children(node, arguments):
    children = node.get('children', [])
    require(isinstance(children, list), 'invalid test children')
    observed = set()
    runs = 0
    for child in children:
        kind = child.get('nodeType', '')
        require(child.get('result', 'Passed') == 'Passed' and kind not in ('Failure Message', 'Test Case')
                and not kind.lower().endswith('test bundle'), 'failed, skipped or nested test')
        if kind == 'Arguments':
            require(arguments and child.get('result') == 'Passed', 'unexpected or incomplete parameter')
            # Accept raw values and Xcode labels such as "sleep → 2.0".
            match = re.fullmatch(r'(?:(?:sleep|score|withActiveWorkout)\s*[:→]\s*)?(true|false|\d+)(?:\.0)?',
                                 child.get('name', '').strip(' ()'))
            require(match and match[1] not in observed, 'unknown or repeated parameter')
            observed.add(match[1])
        elif kind == 'Test Case Run':
            require(not arguments and node.get('nodeType') in ('Test Case', 'Arguments') and
                    child.get('result') == 'Passed', 'invalid case run')
            runs += 1
        check_children(child, set())
    require(observed == arguments and runs <= 1, 'missing or repeated arguments or runs')


def check(variant, summary, tree, config='Debug'):
    expected = selected(variant, config)
    total = summary.get('totalTestCount')
    require(type(total) is int and total in (len(expected), sum(expected.values())),
            'unexpected test count: ' + str(total))
    require(summary.get('result') == 'Passed' and type(summary.get('passedTests')) is int
            and summary.get('passedTests') == total,
            'all selected tests must pass')
    for key in ('failedTests', 'skippedTests', 'expectedFailures'):
        count = summary.get(key, 0 if key == 'expectedFailures' else None)
        require(type(count) is int and count == 0, 'incomplete or nonzero ' + key)
    seen = set()
    bundles = set()
    for bundle, node in test_cases(tree.get('testNodes'), bundles):
        key = identity(bundle, node)
        check_children(node, TABLES.get(key[2], ('', set()))[1])
        label = '/'.join(key)
        require(key in expected, 'unexpected test: ' + label)
        require(key not in seen, 'duplicate test: ' + label)
        require(node.get('result') == 'Passed', 'unsuccessful test: ' + label)
        seen.add(key)
    missing = expected.keys() - seen
    require(not missing, 'missing selected methods: ' + ', '.join('/'.join(k) for k in sorted(missing)[:10]))
    return total


if __name__ == '__main__':
    try:
        variant, summary, tree, *extra = sys.argv[1:]
        config, = extra or ['Debug']
        n = check(variant, json.loads(Path(summary).read_text()), json.loads(Path(tree).read_text()), config)
        print(variant, config, n, 'passed. Selected identifiers verified. Signed-device testing pending.')
    except (ValueError, OSError, AttributeError, TypeError) as error:
        raise SystemExit('STOP: ' + str(error))
