import 'package:flutter/material.dart';

import '../../../widgets/app_motion.dart';
import '../../widgets/setup_step_header.dart';
import '../analyst_step_scaffold.dart';
import '../analyst_theme.dart';
import '../widgets/analyst_action_buttons.dart';
import '../widgets/setup_choice_card.dart';
import '../widgets/analyst_illustration.dart';

class AnalystDiscoveryView extends StatelessWidget {
  const AnalystDiscoveryView({
    super.key,
    required this.step,
    required this.onBack,
    required this.searchSelected,
    required this.onSelect,
    required this.onNext,
  });
  final SetupFlowStep? step;
  final VoidCallback onBack, onNext;
  final bool searchSelected;
  final ValueChanged<bool> onSelect;

  @override
  Widget build(BuildContext context) => AnalystStepScaffold(
    step: step,
    onBack: onBack,
    title: 'Choose Your Analyst',
    subtitle: 'Follow trade ideas from a SEBI-registered Research Analyst.',
    footer: AnalystPrimaryButton(label: 'Next', onTap: onNext),
    children: [
      SetupChoiceCard(
        selected: !searchSelected,
        onTap: () => onSelect(false),
        icon: Icons.workspace_premium_outlined,
        title: 'Featured Research Analysts',
        subtitle: 'Curated SEBI-registered analysts on Zeno AI',
      ),
      SetupChoiceCard(
        selected: searchSelected,
        onTap: () => onSelect(true),
        icon: Icons.person_search_outlined,
        title: 'Search & Follow RA Signals',
        subtitle:
            'Find and follow a SEBI-registered analyst by name or registration number',
      ),
    ],
  );
}

class AnalystSearchView extends StatefulWidget {
  const AnalystSearchView({
    super.key,
    required this.step,
    required this.onBack,
    required this.initialQuery,
    required this.onSearch,
    required this.results,
  });
  final SetupFlowStep? step;
  final VoidCallback onBack;
  final String initialQuery;
  final Widget results;
  final ValueChanged<String> onSearch;

  @override
  State<AnalystSearchView> createState() => _AnalystSearchViewState();
}

class _AnalystSearchViewState extends State<AnalystSearchView> {
  late final query = TextEditingController(text: widget.initialQuery);

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final searching = query.text.trim().isNotEmpty;
    // Base artwork on the full screen so it stays stable as the keyboard slides in.
    final artworkHeight = (MediaQuery.sizeOf(context).height * .43 - 170).clamp(
      0.0,
      132.0,
    );
    final duration = AppMotion.duration(
      context,
      const Duration(milliseconds: 280),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnalystStepHeader(step: widget.step, onBack: widget.onBack),
          const SizedBox(height: 16),
          Expanded(
            child: LayoutBuilder(
              builder: (context, bounds) {
                // Scaffold consumes the keyboard inset when resizing its body.
                final keyboardOpen = View.of(context).viewInsets.bottom > 0;
                final compact = searching || keyboardOpen;
                final introHeight = (bounds.maxHeight * .43).clamp(0.0, 340.0);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: compact ? 0 : introHeight),
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      builder: (context, height, child) {
                        // Leaves room for the field, and for the hint that
                        // stands in for the results until a query is typed.
                        final available =
                            (bounds.maxHeight - (searching ? 84 : 128)).clamp(
                              0.0,
                              height,
                            );
                        return SizedBox(
                          height: available,
                          child: ClipRect(
                            child: OverflowBox(
                              minHeight: 0,
                              maxHeight: double.infinity,
                              alignment: Alignment.bottomCenter,
                              child: Opacity(
                                opacity: (available / 180).clamp(0.0, 1.0),
                                child: child,
                              ),
                            ),
                          ),
                        );
                      },
                      child: _SearchIntro(artworkHeight: artworkHeight),
                    ),
                    _searchField(),
                    Expanded(
                      child: searching
                          ? KeyedSubtree(
                              key: const ValueKey('results'),
                              child: widget.results,
                            )
                          : const _SearchPrompt(),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchField() => TextField(
    style: AnalystTheme.label.copyWith(fontSize: 15),
    autocorrect: false,
    controller: query,
    cursorColor: AnalystTheme.purple,
    textInputAction: TextInputAction.search,
    onChanged: widget.onSearch,
    onSubmitted: (_) => FocusScope.of(context).unfocus(),
    decoration: InputDecoration(
      hintText: 'Name or SEBI number',
      hintStyle: AnalystTheme.label.copyWith(
        color: AnalystTheme.muted,
        fontSize: 14,
      ),
      filled: true,
      fillColor: AnalystTheme.surfaceStat,
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AnalystTheme.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AnalystTheme.purple, width: 1.5),
      ),
      prefixIcon: const Icon(Icons.search_rounded, color: AnalystTheme.purple),
      suffixIcon: query.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Clear',
              onPressed: () {
                FocusScope.of(context).unfocus();
                query.clear();
                widget.onSearch('');
              },
              icon: const Icon(
                Icons.cancel_rounded,
                size: 19,
                color: AnalystTheme.muted,
              ),
            ),
    ),
  );
}

/// Sits where the results go while the field is empty, so the space under
/// it reads as waiting for a query rather than as a list that failed.
class _SearchPrompt extends StatelessWidget {
  const _SearchPrompt();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 14,
            color: AnalystTheme.muted,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              'Matching analysts appear as you type.',
              style: AnalystTheme.caption.copyWith(height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchIntro extends StatelessWidget {
  const _SearchIntro({required this.artworkHeight});
  final double artworkHeight;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (artworkHeight >= 48) ...[
          SizedBox(
            height: artworkHeight,
            child: const FittedBox(child: AnalystIllustration.search()),
          ),
          const SizedBox(height: 14),
        ],
        Text(
          'Find your analyst',
          textAlign: TextAlign.center,
          style: AnalystTheme.screenTitle.copyWith(
            fontSize: 25,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Look up a SEBI-registered research analyst\nby name or registration number.',
          textAlign: TextAlign.center,
          style: AnalystTheme.screenSubtitle,
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}
