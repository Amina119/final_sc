import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_scaffold.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/form_fields.dart';
import '../../../core/widgets/state_views.dart';
import '../../reference/presentation/reference_providers.dart';
import '../data/fee_plan_models.dart';
import 'fee_plans_providers.dart';

class _InstallmentDraft {
  _InstallmentDraft({String amount = '', this.dueDate})
      : amount = TextEditingController(text: amount);
  final TextEditingController amount;
  DateTime? dueDate;
}

/// Create (plan == null) or edit a fee plan and its installments.
class FeePlanFormScreen extends ConsumerStatefulWidget {
  const FeePlanFormScreen({super.key, this.plan});
  final FeePlan? plan;

  @override
  ConsumerState<FeePlanFormScreen> createState() => _FeePlanFormScreenState();
}

class _FeePlanFormScreenState extends ConsumerState<FeePlanFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late String _year = widget.plan?.academicYear ?? currentAcademicYear();
  late int? _levelId = widget.plan?.level?.id;
  late int? _specialityId = widget.plan?.speciality?.id;
  late final _total = TextEditingController(
      text: widget.plan == null ? '' : '${widget.plan!.totalAmount}');
  late final _grace =
      TextEditingController(text: '${widget.plan?.graceDays ?? 7}');
  late final List<_InstallmentDraft> _installments = widget.plan == null
      ? [_InstallmentDraft()]
      : [
          for (final i in widget.plan!.installments)
            _InstallmentDraft(amount: '${i.amount}', dueDate: i.dueDate),
        ];
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _total.dispose();
    _grace.dispose();
    for (final i in _installments) {
      i.amount.dispose();
    }
    super.dispose();
  }

  int get _installmentSum =>
      _installments.fold(0, (s, i) => s + (int.tryParse(i.amount.text) ?? 0));

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final input = FeePlanInput(
      academicYear: _year,
      levelId: _levelId!,
      specialityId: _specialityId!,
      totalAmount: int.parse(_total.text),
      graceDays: int.tryParse(_grace.text) ?? 0,
      installments: [
        for (var i = 0; i < _installments.length; i++)
          FeeInstallment(
            number: i + 1,
            amount: int.parse(_installments[i].amount.text),
            dueDate: _installments[i].dueDate!,
          ),
      ],
    );
    try {
      final repo = ref.read(feePlansRepositoryProvider);
      if (widget.plan == null) {
        await repo.create(input);
      } else {
        await repo.update(widget.plan!.id, input);
      }
      ref.invalidate(feePlansProvider);
      if (!mounted) return;
      showSnack(context, context.tr('saved'));
      context.pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = errorMessage(context, e));
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(context, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _amountValidator(String? v) {
    final n = int.tryParse(v ?? '');
    if (n == null || n <= 0) return context.tr('amount_invalid');
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final levels = ref.watch(levelsProvider).valueOrNull ?? const [];
    final specialities = ref.watch(specialitiesProvider).valueOrNull ?? const [];
    final total = int.tryParse(_total.text) ?? 0;
    final sum = _installmentSum;
    final scheme = Theme.of(context).colorScheme;
    final digits = [FilteringTextInputFormatter.digitsOnly];

    return AppScaffold(
      title: widget.plan == null ? context.tr('fee_plan_new') : context.tr('fee_plan_edit'),
      showDrawer: false,
      body: Form(
        key: _formKey,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          SelectField<String>(
            label: context.tr('academic_year'),
            items: {...academicYearOptions(), _year}.toList(),
            value: _year,
            itemLabel: (y) => y,
            required: true,
            onChanged: (y) => setState(() => _year = y ?? _year),
          ),
          const SizedBox(height: 16),
          SelectField(
            label: context.tr('level'),
            items: levels,
            value: _levelId,
            itemValue: (l) => l.id,
            itemLabel: (l) => l.name,
            required: true,
            onChanged: (l) => setState(() => _levelId = l?.id),
          ),
          const SizedBox(height: 16),
          SelectField(
            label: context.tr('speciality'),
            items: specialities,
            value: _specialityId,
            itemValue: (s) => s.id,
            itemLabel: (s) => s.label,
            required: true,
            onChanged: (s) => setState(() => _specialityId = s?.id),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _total,
            keyboardType: TextInputType.number,
            inputFormatters: digits,
            decoration: InputDecoration(
              labelText: context.tr('total_amount'),
              suffixText: 'FCFA',
              helperText: total > 0 ? formatMoney(total) : null,
            ),
            validator: _amountValidator,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _grace,
            keyboardType: TextInputType.number,
            inputFormatters: digits,
            decoration: InputDecoration(
              labelText: context.tr('grace_period'),
              suffixText: context.tr('days'),
              helperText: context.tr('grace_period_help'),
            ),
          ),
          const SizedBox(height: 24),
          Row(children: [
            Expanded(
              child: Text(context.tr('installments'),
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            TextButton.icon(
              onPressed: () => setState(() => _installments.add(_InstallmentDraft())),
              icon: const Icon(Icons.add),
              label: Text(context.tr('add')),
            ),
          ]),
          for (var i = 0; i < _installments.length; i++)
            Padding(
              key: ObjectKey(_installments[i]),
              padding: const EdgeInsets.only(top: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.only(top: 14, right: 8),
                  child: CircleAvatar(radius: 12, child: Text('${i + 1}')),
                ),
                Expanded(
                  child: TextFormField(
                    controller: _installments[i].amount,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration: InputDecoration(
                        labelText: context.tr('amount'), suffixText: 'FCFA'),
                    validator: _amountValidator,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DateField(
                    label: context.tr('due_date'),
                    value: _installments[i].dueDate,
                    required: true,
                    onChanged: (d) => setState(() => _installments[i].dueDate = d),
                  ),
                ),
                IconButton(
                  tooltip: context.tr('remove'),
                  onPressed: _installments.length == 1
                      ? null
                      : () => setState(() => _installments.removeAt(i).amount.dispose()),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ]),
            ),
          const SizedBox(height: 12),
          Text(
            context.tr('installments_sum', {
              'sum': formatMoney(sum),
              'total': formatMoney(total),
            }),
            style: TextStyle(color: sum == total ? null : scheme.error),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: TextStyle(color: scheme.error)),
            ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            label: Text(context.tr('save')),
          ),
        ]),
      ),
    );
  }
}
