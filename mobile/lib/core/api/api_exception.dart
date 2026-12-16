class ApiException implements Exception {
  const ApiException(this.code, {this.message});

  /// Used when the server could not be reached or answered with a non-GraphQL
  /// payload.
  static const network = 'NETWORK';

  final String code;

  /// The server's own text, for the few errors it writes for users.
  final String? message;

  @override
  String toString() => 'ApiException($code)';
}
