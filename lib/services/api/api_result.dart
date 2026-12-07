/// Typed result of one API call, so callers never unwrap `payload`
/// or juggle null error strings themselves.
class ApiResult<T> {
  const ApiResult._({required this.ok, this.data, this.error});

  factory ApiResult.success(T data) => ApiResult._(ok: true, data: data);

  factory ApiResult.failure(String error) =>
      ApiResult._(ok: false, error: error);

  final bool ok;
  final T? data;
  final String? error;

  /// Error text that is safe to show the user.
  String get message => error ?? 'Something went wrong. Please try again.';
}
