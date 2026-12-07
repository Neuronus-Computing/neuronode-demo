// Demo configuration for NeuroNode (public UI build).
// No .env file — values are fixed; ApiService always uses assets/mock/ fixtures.

/// Typed accessors for demo configuration values.
class Env {
  Env._();

  /// Informational marker only — never used for HTTP.
  static const String apiBaseUrl = 'demo://local-json';

  /// Version string reported by this node when registering (mock).
  static const String nodeVersion = '1.0.0';

  /// Always true in this public demo build.
  static const bool useMockApi = true;

  /// Always true in this public demo build.
  static const bool isDevelopment = true;
}
