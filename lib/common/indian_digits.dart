/// Digit grouping used across Indian money and quantity labels
/// (1,050 · 24,000 · 1,25,000).
class IndianDigits {
  const IndianDigits._();

  static String of(int value) {
    final negative = value < 0;
    final digits = value.abs().toString();

    if (digits.length <= 3) {
      return negative ? '-$digits' : digits;
    }

    final lastThree = digits.substring(digits.length - 3);
    var remaining = digits.substring(0, digits.length - 3);
    final groups = <String>[];

    while (remaining.length > 2) {
      groups.insert(0, remaining.substring(remaining.length - 2));
      remaining = remaining.substring(0, remaining.length - 2);
    }
    if (remaining.isNotEmpty) {
      groups.insert(0, remaining);
    }
    groups.add(lastThree);

    final formatted = groups.join(',');
    return negative ? '-$formatted' : formatted;
  }
}
