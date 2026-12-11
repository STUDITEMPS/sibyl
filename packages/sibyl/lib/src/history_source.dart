import 'dart:async';
import 'dart:io';
import 'dart:math';

/// An engine that generates histories for an oracle's `generated` campaign.
///
/// `oracleProperty` calls [registerCampaign] once, inside the property's
/// group. The engine registers one test named [name] that draws up to [runs]
/// histories from [seed] and calls [body] on each; [body] throws when the law
/// is broken. Shrinking, if any, is the engine's job.
abstract interface class HistorySource<H>() {
  void registerCampaign({
    required String name,
    required int seed,
    required int runs,
    required FutureOr<void> Function(H history) body,
  });
}

/// The seed of a generated campaign: `SIBYL_SEED` from [environment]
/// (default: the process environment) when set, otherwise a random one.
int campaignSeed([Map<String, String>? environment]) {
  final raw = (environment ?? Platform.environment)['SIBYL_SEED'];
  if (raw == null || raw.isEmpty) return Random().nextInt(1 << 32);
  final seed = int.tryParse(raw);
  if (seed == null || seed < 0) {
    throw FormatException(
      'SIBYL_SEED must be a non-negative integer, got "$raw".',
    );
  }
  return seed;
}
