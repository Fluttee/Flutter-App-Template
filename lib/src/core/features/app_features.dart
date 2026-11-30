import 'feature.dart';

/// The features this app uses. A feature left out stays off whatever `.env`
/// and Remote Config say.
///
/// Remove what the app does not use, then remove its packages and native
/// parts before the first release (FEATURES.md).
const appFeatures = <Feature>{Feature.feedback};
