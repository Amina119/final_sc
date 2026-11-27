import 'package:flutter/material.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/widgets/common.dart';
import '../data/student_models.dart';

class StudentAvatar extends StatelessWidget {
  const StudentAvatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.radius = 22,
  });

  final String name;
  final String? photoUrl;
  final double radius;

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Text(_initials, style: TextStyle(fontSize: radius * 0.7));
    if (photoUrl == null || photoUrl!.isEmpty) {
      return CircleAvatar(radius: radius, child: fallback);
    }
    return CircleAvatar(
      radius: radius,
      child: ClipOval(
        child: Image.network(
          photoUrl!,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Center(child: fallback),
        ),
      ),
    );
  }
}

class FeeStatusChip extends StatelessWidget {
  const FeeStatusChip(this.status, {super.key});
  final FeeStatus status;

  @override
  Widget build(BuildContext context) => OkChip(
        ok: status.isOk,
        okLabel: context.tr('fee_ok'),
        notOkLabel: context.tr('fee_not_ok'),
      );
}

class StudentTile extends StatelessWidget {
  const StudentTile({super.key, required this.student, this.onTap});
  final StudentSummary student;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      student.matricule,
      ?student.group?.name,
    ].join(' · ');
    return ListTile(
      leading: StudentAvatar(name: student.fullName, photoUrl: student.photoUrl),
      title: Text(student.fullName),
      subtitle: Text(subtitle),
      trailing: FeeStatusChip(student.feeStatus),
      onTap: onTap,
    );
  }
}
