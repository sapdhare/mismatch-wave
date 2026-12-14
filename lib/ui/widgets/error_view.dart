import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models.dart';

String friendlyError(Object e) => switch (e) {
  TrackUnavailableException() => "This song can't be played right now.",
  SourceException(kind: SourceErrorKind.network) =>
    "Couldn't connect. Check your connection.",
  SourceException(kind: SourceErrorKind.unavailable) =>
    'This song is no longer available.',
  _ => 'Something went wrong.',
};

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            friendlyError(error),
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.onSurface),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              if (onRetry != null)
                FilledButton(
                  onPressed: onRetry,
                  child: const Text('Try again'),
                ),
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: error.toString()),
                  );
                  if (context.mounted)
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      const SnackBar(content: Text('Details copied')),
                    );
                },
                child: const Text('Copy details'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
