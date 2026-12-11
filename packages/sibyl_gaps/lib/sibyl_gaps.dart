/// The gap finder: which code that oracles own no law catches.
library;

export 'src/errors.dart' show InternalError, Refusal;
export 'src/owns.dart'
    show
        LineRange,
        OracleOwns,
        OwnedRange,
        declarationLines,
        ownedRanges,
        ownsWarnings,
        scanOwns;
export 'src/plan.dart' show MutantPlan, PlanTarget, buildPlan;
export 'src/report.dart'
    show
        Gap,
        GapReport,
        Mutant,
        classify,
        parseReport,
        renderGapsJson,
        renderLines,
        renderSummary;
export 'src/run.dart'
    show
        GapsOptions,
        findGaps,
        gapsArgParser,
        gapsMain,
        testCommandFor,
        usesFlutter;
