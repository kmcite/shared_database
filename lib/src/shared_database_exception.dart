/// A [SharedDatabase] operation failed (permissions, native plugin, or store error).
class SharedDatabaseException implements Exception {
  SharedDatabaseException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() {
    final extra = cause != null ? ' ($cause)' : '';
    return 'SharedDatabaseException: $message$extra';
  }
}
