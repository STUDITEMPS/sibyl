/// Widget oracles for Flutter, built on sibyl.
///
/// Re-exports hegel's generators, including the Flutter ones, so an oracle
/// file needs no direct `hegeltest` or `hegeltest_flutter` dependency.
library;

export 'package:hegeltest_flutter/generators.dart';

export 'src/widget_property.dart' show oracleWidgetProperty;
