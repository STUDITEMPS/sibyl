import 'package:analysis_server_plugin/plugin.dart';
import 'package:analysis_server_plugin/registry.dart';

import 'package:sibyl_lints/src/pure_model.dart';

final plugin = SibylPlugin();

class SibylPlugin() extends Plugin {
  @override
  String get name => 'sibyl_lints';

  @override
  void register(PluginRegistry registry) {
    registry.registerLintRule(PureModel());
  }
}
