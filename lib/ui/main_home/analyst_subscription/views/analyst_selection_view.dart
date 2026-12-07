import 'package:flutter/material.dart';

import '../../../../model/analyst_models.dart';
import '../../widgets/setup_step_header.dart';
import '../analyst_step_scaffold.dart';
import '../widgets/analyst_action_buttons.dart';
import '../widgets/analyst_card.dart';
import '../widgets/analyst_state_views.dart';

/// Step 4 — the analyst directory the user picks from.
class AnalystSelectionView extends StatelessWidget {
  const AnalystSelectionView({
    super.key,
    required this.step,
    required this.analysts,
    required this.selectedAnalyst,
    required this.subscribedAnalystIds,
    required this.isLoading,
    required this.errorMessage,
    required this.onRetry,
    required this.onSelect,
    required this.onViewProfile,
    required this.onNext,
    required this.onBack,
  });

  final SetupFlowStep? step;
  final List<Analyst> analysts;
  final Analyst? selectedAnalyst;
  final Set<int> subscribedAnalystIds;
  final bool isLoading;
  final String errorMessage;
  final VoidCallback onRetry;
  final ValueChanged<Analyst> onSelect;
  final VoidCallback onViewProfile;
  final VoidCallback onNext;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final hasAnalysts = analysts.isNotEmpty;
    final hasSelection = selectedAnalyst != null;
    // The selected analyst is already paid for, so the next tap moves on.
    final selectionIsSubscribed =
        hasSelection && subscribedAnalystIds.contains(selectedAnalyst!.id);

    return AnalystStepScaffold(
      step: step,
      onBack: onBack,
      title: 'Choose Your Analyst',
      subtitle:
          'Explore SEBI-registered analysts and find the one that '
          'matches your style.',
      footer: Column(
        children: [
          AnalystSecondaryButton(
            label: 'View Analyst Profile',
            trailingIcon: Icons.arrow_forward_rounded,
            onTap: hasSelection ? onViewProfile : null,
          ),
          const SizedBox(height: 10),
          AnalystPrimaryButton(
            label: selectionIsSubscribed ? 'Next' : 'Subscribe & Continue',
            onTap: hasAnalysts ? onNext : null,
          ),
        ],
      ),
      children: [
        if (isLoading && !hasAnalysts)
          const AnalystLoadingView(message: 'Loading analysts…')
        else if (!hasAnalysts)
          AnalystErrorView(
            message: errorMessage.isEmpty
                ? 'No analysts are available right now.'
                : errorMessage,
            onRetry: onRetry,
          )
        else
          for (final analyst in analysts)
            AnalystCard(
              analyst: analyst,
              selected: selectedAnalyst?.id == analyst.id,
              subscribed: subscribedAnalystIds.contains(analyst.id),
              onTap: () => onSelect(analyst),
            ),
      ],
    );
  }
}
