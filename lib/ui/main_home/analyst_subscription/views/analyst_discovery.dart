import 'package:flutter/material.dart';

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
  });
  final SetupFlowStep? step;
  final VoidCallback onBack;
  final String initialQuery;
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

  void submit() {
    FocusScope.of(context).unfocus();
    widget.onSearch(query.text);
  }

  @override
  Widget build(BuildContext context) => AnalystStepScaffold(
    step: widget.step,
    onBack: widget.onBack,
    footer: AnalystPrimaryButton(
      label: 'Search',
      onTap: query.text.trim().isEmpty ? null : submit,
    ),
    children: [
      const AnalystIllustration.search(),
      const SizedBox(height: 14),
      const Center(
        child: Text(
          'Let\u2019s search RA by\nname or number',
          textAlign: TextAlign.center,
          style: AnalystTheme.screenTitle,
        ),
      ),
      const SizedBox(height: 12),
      const Center(
        child: Text(
          'Enter the Research Analyst (RA) name\nor SEBI registration number.',
          textAlign: TextAlign.center,
          style: AnalystTheme.screenSubtitle,
        ),
      ),
      const SizedBox(height: 26),
      TextField(
        style: AnalystTheme.label,
        controller: query,
        cursorColor: AnalystTheme.purple,
        textInputAction: TextInputAction.search,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => submit(),
        decoration: InputDecoration(
          hintText: 'Name or SEBI registration number',
          hintStyle: AnalystTheme.label.copyWith(color: AnalystTheme.muted),
          filled: true,
          fillColor: AnalystTheme.surface,

          contentPadding: const EdgeInsets.symmetric(
            vertical: 18,
            horizontal: 14,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AnalystTheme.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: AnalystTheme.purple,
              width: 1.5,
            ),
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: AnalystTheme.purple,
          ),
          suffixIcon: query.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear',
                  onPressed: () => setState(query.clear),
                  icon: const Icon(
                    Icons.cancel_rounded,
                    size: 19,
                    color: AnalystTheme.muted,
                  ),
                ),
        ),
      ),
    ],
  );
}
