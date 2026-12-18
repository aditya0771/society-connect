import 'package:supabase_flutter/supabase_flutter.dart';

class AppException implements Exception {
  AppException(this.message, {this.code, this.cause});

  final String message;
  final String? code;
  final Object? cause;

  @override
  String toString() => message;
}

class ErrorMapper {
  const ErrorMapper._();

  static AppException map(Object error) {
    if (error is AppException) return error;
    if (error is AuthException) {
      return AppException(error.message, code: error.statusCode, cause: error);
    }
    if (error is PostgrestException) {
      if (error.code == '42501') {
        return AppException(
          'Access denied: You do not have permission for this record.',
          code: error.code,
          cause: error,
        );
      }
      if (error.code == '23505') {
        return AppException(
          'A duplicate record already exists.',
          code: error.code,
          cause: error,
        );
      }
      return AppException(error.message, code: error.code, cause: error);
    }
    return AppException(error.toString(), cause: error);
  }
}
