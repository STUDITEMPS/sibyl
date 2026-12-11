# Problems you may hit

Open this file when one of these happens. Each entry says what to do, and what to tell the developer.

## Installs

**pub refuses `--dev` with a descriptor.** `dart pub add --dev 'sibyl:{...}'` fails with "--dev, --path, --sdk, --git-url, --git-path and --git-ref cannot be combined with a descriptor". Put `dev:` before each package instead: `dart pub add 'dev:sibyl:{...}'`.

**Version solving fails on `hegeltest`.** sibyl pins hegeltest exactly, because hegel's failure replay is bound to the version, and brings it as its own dependency. This only fails when the repository already depends on a different hegeltest. That is the developer's decision: tell them which version sibyl pins (its `pubspec.yaml`), and do not change their version until they agree.

**Version solving fails on `test`, `analyzer` or `meta`.** Show the conflict in a line or two, say which package holds the other constraint, and ask before you change anything but the dev dependencies the oracle needs. `sibyl_gaps` brings `analyzer`; if only it conflicts, run the gap check from a checkout of the sibyl repository instead (`cd <sibyl>/packages/sibyl_gaps && dart run sibyl_gaps --package <abs path of the package>`), and leave it out of the package's dev dependencies.

**The SDK is too old.** sibyl needs Dart 3.13 or later (Flutter 3.47 or later) installed. If the installed SDK is older, tell the developer; upgrading is their decision. If the repository pins its SDK with fvm (a `.fvmrc`), run every command through `fvm`.

**Records or patterns do not parse in an oracle file.** The package's `environment: sdk:` lower bound is below 3.0, so its files use that old language version. Start each oracle file with `// @dart=3.10`; leave the package's constraint alone.

**An install fails for another reason.** Show the error in a line or two, say what you think caused it, and ask before you try anything that changes more than the packages the oracle needs. Once the install works, go on from where you were: the findings and the approved laws still stand, so do not probe or propose again.

**Lint.** The `sibyl_lints` plugin comes when the repository's setup is finished. Until then, run the repository's own `dart analyze` (or `flutter analyze`) on the oracle file, and fix what it reports there.

**The repository's lints flag the oracle file** (for example `avoid_print`, or a rule against long lines). Fix what you can. Do not add an `// ignore:` comment or change their `analysis_options.yaml` in a first session: tell the developer in one line, and leave it to the setup.

## Runs

**The generated test is skipped: `hegel has no native library for <abi>`.** hegel ships its native library only for macOS arm64, Linux x64 and arm64, and Windows x64 and arm64. On macOS Intel, iOS, Android and the web, generated campaigns are skipped with that reason, and examples, determinism and calibrations still run. Tell the developer: the oracle runs as examples only on this machine, and the generated campaign needs one of those hosts. Do not count a skipped campaign as a pass.

**The oracle file does not compile or throws before any test runs** (a type error, a failed import, a generator that throws while it is built). `dart test` prints the error and no law. Fix the oracle file and run again. This is the oracle's own setup, not a finding: say so in a line.

**An `OracleError`** ("the model of law '<id>' threw" or "the check ... threw") is a bug in the oracle, never a finding. The most common cause is a model that does not accept a truncated trace: when the driver throws, sibyl records a final `throws` observation and still runs the check, so the model and the check must handle a history that stops early.

**The `determinism` test fails.** The driver observed different values for the same example on two runs: it reads the clock, a random number, a hash order, a global, or state left over from an earlier run. Make the driver deterministic (fresh objects per run, a fake clock); do not drop the example. If production itself is nondeterministic for that history, that is a finding or a design question.

**The replay line does not reproduce.** Run it from the package root (the suite path is relative to it), and with `HEGEL_DATABASE=0`, so hegel's failure database under `.hegel/` does not replay an older failure first. A failure that does not reproduce 3 of 3 times is not through the triage gate.

**hegel prints "To reproduce, add to your hegelTest() call: reproduce: '...'".** That hint is hegel's own, for direct hegel users. It does not apply to sibyl: there is no `hegelTest()` call to add it to. Use the sibyl replay line.

**A widget oracle fails with only "Test failed. See exception logs above."** The `OracleViolation` is in the printed output above that line, and flutter_test wraps it at 100 columns, which can break the replay line in two. Copy the replay line from the one-line `sibyl: law '<id>' generated campaign, seed <n>; replay: ...` print instead.

**A widget campaign misses a boundary bug, or finds it only on some seeds.** Unbiased taps rarely climb to a boundary (in sibyl's own stepper test, an even mix of + and - found a clamp bug in about 1 of 5 seeds). Weight the generator toward the boundary (`oneOfWeighted`, `sampledWeighted`, or a mapped `integers` range), and add an example that reaches it every run.

**The gap check refuses with exit 2.** It prints `sibyl_gaps: refused: <cause>` and one `fix:` line. Do what the `fix:` line says, then run again. The most common causes: an `owns:` that is not a list of string literals written at that call (a shared `const` list passed by name is refused too), or names a missing file or declaration; an owner test file that fails, or passes only sometimes, on the unchanged code; a Flutter SDK that cannot be found or started.

**The gap check reports many `indeterminate` mutants.** Each mutant gets 5 seconds plus 20 times the owner laws' time on unchanged code. A mutant that makes a campaign loop or crawl, above all a widget campaign, runs out of it. Make the driver faster first (no real delays, fewer pumps, smaller widget trees). Lowering `runs` is a weakening: do it only with its reason stated in the change, and only when examples still reach every boundary the law needs.

## Probes

**A probe cannot import the package.** A script outside the package cannot import it by name. Make a scratch package in the probe directory: a `pubspec.yaml` with `dependencies: <name>: {path: /abs/path/to/the/package}`, `dart pub get`, then `dart run probe.dart`. Import public libraries the way the repository's own tests do.

**A probe imports a library that needs Flutter** (`dart:ui`, `package:flutter/...`). `dart run` cannot load it. Write the probe as a `test()` in a scratch `flutter test` file instead (a scratch Flutter package with the same path dependency), and `print` what it observes. For a widget, pump it with `testWidgets` and read values through finders.

**The code uses code generation** (`*.g.dart`, `*.freezed.dart`). If the generated files are not checked in, run the repository's own build step (`dart run build_runner build`) before you probe, and tell the developer that you did.

**A probe prints `Instance of '...'`.** Print the fields the contract talks about, or the `toJson()`, not the object.

**The behavior differs between the VM and the web** (`int` overflow, `double` formatting, `identical` on numbers). Probe on the platform the developer cares about, and say which one you used.
