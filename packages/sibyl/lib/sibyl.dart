/// Oracle-based property testing for Dart.
library;

export 'src/calibration.dart' show Calibration;
export 'src/errors.dart' show OracleError, OracleViolation;
export 'src/history_source.dart' show HistorySource;
export 'src/law.dart' show Law, Observation, Observe;
export 'src/oracle_property.dart' show oracleProperty;
export 'src/verdict.dart' show Pass, Verdict, Violation, differs, pass;
