import 'package:flutter/material.dart';

import 'color_game.dart';
import 'figure_view.dart';

/// Shows how a session of the color game went: how many rounds were right
/// and wrong, then the figure every round asked for. A wrong round also
/// shows the figure that was locked in.
class ColorResultBoard extends StatelessWidget {
  const ColorResultBoard({
    super.key,
    required this.rounds,
    required this.onDone,
  });

  final List<FigureRound> rounds;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final rightCount = rounds.where((round) => round.isRight).length;
    final counts = {'right': rightCount, 'wrong': rounds.length - rightCount};
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Session result: ${roundCountLabel(rounds.length)}',
              style: textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  for (final MapEntry(key: outcome, value: count)
                      in counts.entries)
                    ListTile(
                      dense: true,
                      title: Text(outcome),
                      trailing: Text(
                        '$count   ${_percent(count / rounds.length)}',
                        style: textTheme.titleMedium,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Card(
                child: ListView.builder(
                  itemCount: rounds.length,
                  itemBuilder: (context, index) =>
                      _RoundTile(number: index + 1, round: rounds[index]),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onDone,
              icon: const Icon(Icons.check),
              label: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundTile extends StatelessWidget {
  const _RoundTile({required this.number, required this.round});

  final int number;
  final FigureRound round;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 14,
            child: Text('$number', style: const TextStyle(fontSize: 12)),
          ),
          const SizedBox(width: 12),
          _FigureSwatch(figure: round.sought),
        ],
      ),
      title: Text(round.sought.name),
      subtitle: round.isRight ? null : Text('Locked in ${round.chosen.name}'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!round.isRight) ...[
            _FigureSwatch(figure: round.chosen),
            const SizedBox(width: 8),
          ],
          Text(round.isRight ? 'right' : 'wrong'),
        ],
      ),
    );
  }
}

/// A figure in a small box. The outline keeps a figure in the color of the
/// board apart from it.
class _FigureSwatch extends StatelessWidget {
  const _FigureSwatch({required this.figure});

  final Figure figure;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      child: FigureView(figure: figure),
    );
  }
}

String _percent(double fraction) => '${(fraction * 100).round()}%';
