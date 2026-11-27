import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../network/api_exception.dart';

/// Localised, user-friendly message for any error thrown by a repository.
String errorMessage(BuildContext context, Object error) {
  if (error is ApiException) {
    String serverOr(String key) =>
        error.message.isNotEmpty ? error.message : context.tr(key);
    return switch (error.kind) {
      ApiErrorKind.offline => context.tr('error_offline'),
      ApiErrorKind.timeout => context.tr('error_timeout'),
      ApiErrorKind.unauthorized => context.tr('error_session_expired'),
      ApiErrorKind.forbidden => context.tr('error_forbidden'),
      ApiErrorKind.notFound => serverOr('error_not_found'),
      ApiErrorKind.server => context.tr('error_server'),
      ApiErrorKind.validation ||
      ApiErrorKind.conflict ||
      ApiErrorKind.businessRule ||
      ApiErrorKind.unknown =>
        serverOr('error_unknown'),
    };
  }
  return context.tr('error_unknown');
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) =>
      const Center(child: Padding(
        padding: EdgeInsets.all(24),
        child: CircularProgressIndicator(),
      ));
}

/// Makes a centered child scrollable so it works inside [RefreshIndicator].
class ScrollableFill extends StatelessWidget {
  const ScrollableFill({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: child),
          ),
        ),
      );
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, this.message, this.icon = Icons.inbox_outlined});
  final String? message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.outline;
    return ScrollableFill(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 48, color: color),
          const SizedBox(height: 12),
          Text(message ?? context.tr('empty_default'),
              textAlign: TextAlign.center,
              style: TextStyle(color: color)),
        ]),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final offline = error is ApiException && (error as ApiException).isNetwork;
    final scheme = Theme.of(context).colorScheme;
    return ScrollableFill(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(offline ? Icons.cloud_off : Icons.error_outline,
              size: 48, color: scheme.error),
          const SizedBox(height: 12),
          Text(errorMessage(context, error), textAlign: TextAlign.center),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(context.tr('retry')),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Loading / error / data switch for Riverpod [AsyncValue]s.
class AsyncValueView<T> extends StatelessWidget {
  const AsyncValueView({
    super.key,
    required this.value,
    required this.data,
    this.onRetry,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => value.when(
        data: data,
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e, onRetry: onRetry),
      );
}
