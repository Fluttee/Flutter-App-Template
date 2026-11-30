/// Built with `--dart-define=SAMPLE_DATA=true`: the app ignores `.env` and
/// keeps everything in memory, for store screenshots and demos.
// Read at compile time on purpose: the flag picks the build.
// ignore: do_not_use_environment
const sampleDataBuild = bool.fromEnvironment('SAMPLE_DATA');
