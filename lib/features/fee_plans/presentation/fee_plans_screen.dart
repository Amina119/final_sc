import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_scaffold.dart';
import '../../../app/routes.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/state_views.dart';
import '../data/fee_plan_models.dart';
import 'fee_plans_providers.dart';

class FeePlansScreen extends ConsumerStatefulWidget {
  const FeePlansScreen({super.key});

  @override
  ConsumerState<FeePlansScreen> createState() => _FeePlansScreenState();
}

class _FeePlansScreenState extends ConsumerState<FeePlansScreen> {
  String _year = currentAcademicYear();

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(feePlansProvider(_year));
    return AppScaffold(
      title: context.tr('nav_fee_plans'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push(Routes.newFeePlan);
          ref.invalidate(feePlansProvider);
        },
        icon: const Icon(Icons.add),
        label: Text(context.tr('fee_plan_new')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(children: [
            Text('${context.tr('academic_year')}: '),
            DropdownButton<String>(
              value: _year,
              items: [
                for (final y in academicYearOptions())
                  DropdownMenuItem(value: y, child: Text(y)),
              ],
              onChanged: (v) => setState(() => _year = v ?? _year),
            ),
          ]),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => ref.refresh(feePlansProvider(_year).future),
            child: AsyncValueView(
              value: value,
              onRetry: () => ref.invalidate(feePlansProvider(_year)),
              data: (plans) => plans.isEmpty
                  ? EmptyView(message: context.tr('no_fee_plans'))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                      itemCount: plans.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) => _PlanCard(plan: plans[i]),
                    ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan});
  final FeePlan plan;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          title: Text(plan.title),
          subtitle: Text([
            formatMoney(plan.totalAmount),
            context.tr('installments_count', {'count': plan.installments.length}),
            context.tr('grace_days_count', {'count': plan.graceDays}),
          ].join(' · ')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.feePlan(plan.id), extra: plan),
        ),
      );
}

class FeePlanDetailScreen extends ConsumerWidget {
  const FeePlanDetailScreen({super.key, required this.planId, this.plan});
  final int planId;
  final FeePlan? plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (plan != null) return _detail(context, plan!);
    final value = ref.watch(feePlansProvider(null));
    return AsyncValueView(
      value: value,
      onRetry: () => ref.invalidate(feePlansProvider(null)),
      data: (plans) {
        final found = plans.where((p) => p.id == planId).firstOrNull;
        if (found == null) {
          return AppScaffold(
            title: context.tr('fee_plan'),
            showDrawer: false,
            body: EmptyView(message: context.tr('error_not_found')),
          );
        }
        return _detail(context, found);
      },
    );
  }

  Widget _detail(BuildContext context, FeePlan plan) => AppScaffold(
        title: plan.title,
        showDrawer: false,
        actions: [
          IconButton(
            tooltip: context.tr('edit'),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () async {
              final saved = await context.push<bool>(Routes.editFeePlan(plan.id), extra: plan);
              if (saved == true && context.mounted) context.pop();
            },
          ),
        ],
        body: ListView(padding: const EdgeInsets.all(16), children: [
          SectionCard(
            title: context.tr('fee_plan'),
            child: Column(children: [
              InfoRow(context.tr('academic_year'), plan.academicYear),
              InfoRow(context.tr('level'), plan.level?.name ?? '-'),
              InfoRow(context.tr('speciality'), plan.speciality?.label ?? '-'),
              InfoRow(context.tr('total_amount'), formatMoney(plan.totalAmount)),
              InfoRow(context.tr('grace_period'),
                  context.tr('grace_days_count', {'count': plan.graceDays})),
            ]),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: context.tr('installments'),
            child: Column(children: [
              for (final i in plan.installments)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(radius: 14, child: Text('${i.number}')),
                  title: Text(formatMoney(i.amount)),
                  trailing: Text(formatDate(i.dueDate)),
                ),
            ]),
          ),
        ]),
      );
}
