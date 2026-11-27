import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/state_views.dart';
import 'students_providers.dart';

/// Month calendar highlighting the days the student entered the campus.
class CampusCalendar extends ConsumerStatefulWidget {
  const CampusCalendar({super.key, required this.studentId});
  final int studentId;

  @override
  ConsumerState<CampusCalendar> createState() => _CampusCalendarState();
}

class _CampusCalendarState extends ConsumerState<CampusCalendar> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final key = (studentId: widget.studentId, month: _month);
    final value = ref.watch(campusDaysProvider(key));
    final present = {
      for (final d in value.valueOrNull?.days ?? const <DateTime>[])
        DateTime(d.year, d.month, d.day),
    };
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final languageCode = Localizations.localeOf(context).languageCode;
    return Column(children: [
      TableCalendar<void>(
        locale: languageCode == 'fr' ? 'fr_FR' : 'en_US',
        firstDay: DateTime(now.year - 2, 1, 1),
        lastDay: DateTime(now.year, now.month + 1, 0),
        focusedDay: _month.isAfter(now) ? now : _month,
        startingDayOfWeek: StartingDayOfWeek.monday,
        availableCalendarFormats: const {CalendarFormat.month: ''},
        headerStyle: const HeaderStyle(formatButtonVisible: false, titleCentered: true),
        rowHeight: 40,
        onPageChanged: (focused) =>
            setState(() => _month = DateTime(focused.year, focused.month)),
        calendarBuilders: CalendarBuilders(
          defaultBuilder: (context, day, _) => present
                  .contains(DateTime(day.year, day.month, day.day))
              ? _PresentDay(day: day, color: scheme.ok)
              : null,
          todayBuilder: (context, day, _) => Container(
            margin: const EdgeInsets.all(4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: present.contains(DateTime(day.year, day.month, day.day))
                  ? scheme.ok
                  : null,
              border: Border.all(color: scheme.primary, width: 2),
            ),
            child: Text('${day.day}',
                style: TextStyle(
                    color: present.contains(DateTime(day.year, day.month, day.day))
                        ? Colors.white
                        : null)),
          ),
        ),
      ),
      const SizedBox(height: 8),
      value.when(
        data: (d) => Text(context.tr('campus_days_count', {'count': d.count})),
        loading: () => const LinearProgressIndicator(),
        error: (e, _) => Text(errorMessage(context, e),
            style: TextStyle(color: scheme.error)),
      ),
    ]);
  }
}

class _PresentDay extends StatelessWidget {
  const _PresentDay({required this.day, required this.color});
  final DateTime day;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.all(4),
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        child: Text('${day.day}', style: const TextStyle(color: Colors.white)),
      );
}
