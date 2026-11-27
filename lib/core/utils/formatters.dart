import 'package:intl/intl.dart';

/// Formats an FCFA amount with space thousands separators: `150 000 FCFA`.
String formatMoney(int amount) {
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(' ');
    buffer.write(digits[i]);
  }
  return '${amount < 0 ? '-' : ''}$buffer FCFA';
}

final _date = DateFormat('dd/MM/yyyy');
final _dateTime = DateFormat('dd/MM/yyyy HH:mm');
final _time = DateFormat('HH:mm');

/// `DD/MM/YYYY`, or `-` when null.
String formatDate(DateTime? date) => date == null ? '-' : _date.format(date);

String formatDateTime(DateTime? date) =>
    date == null ? '-' : _dateTime.format(date);

String formatTime(DateTime? date) => date == null ? '-' : _time.format(date);

String formatPercent(double value) {
  final text = value.roundToDouble() == value
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return '$text%';
}

/// Current academic year label, e.g. `2026-2027` (years start in September).
String currentAcademicYear([DateTime? now]) {
  final d = now ?? DateTime.now();
  final start = d.month >= 9 ? d.year : d.year - 1;
  return '$start-${start + 1}';
}

List<String> academicYearOptions([DateTime? now]) {
  final current = int.parse(currentAcademicYear(now).split('-').first);
  return [for (var y = current + 1; y >= current - 2; y--) '$y-${y + 1}'];
}
