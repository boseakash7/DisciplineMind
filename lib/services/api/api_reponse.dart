class ApiResponse<T> {
  final bool isSuccess;
  final T? data;
  final String? errorMessage;

  /// The decoded response body, kept even when the call failed.
  ///
  /// [errorMessage] flattens a failure to a single display string, which loses
  /// a structured payload such as `{"code": "SESSION_INVALID", ...}`. Callers
  /// that need to act on a specific backend code read it from here. Null when
  /// the body was not JSON (a transport failure, an HTML error page).
  final Map<String, dynamic>? raw;

  ApiResponse({
    required this.isSuccess,
    this.data,
    this.errorMessage,
    this.raw,
  });

  factory ApiResponse.success(T data, {Map<String, dynamic>? raw}) {
    return ApiResponse(isSuccess: true, data: data, raw: raw);
  }

  factory ApiResponse.error(String message, {Map<String, dynamic>? raw}) {
    return ApiResponse(isSuccess: false, errorMessage: message, raw: raw);
  }
}
