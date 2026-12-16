class ApiException implements Exception {
  const ApiException(this.code);

  /// Used when the server could not be reached or answered with a non-GraphQL
  /// payload.
  static const network = 'NETWORK';

  final String code;

  @override
  String toString() => 'ApiException($code)';
}
