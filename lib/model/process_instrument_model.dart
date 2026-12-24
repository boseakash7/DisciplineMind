import 'package:flutter/foundation.dart';

import 'trading_process_model.dart';

String _text(Object? value) => value?.toString().trim() ?? '';

/// An instrument offered for equity and futures, from `GET process/instruments`.
@immutable
class ProcessInstrument {
  const ProcessInstrument({required this.code, required this.name});

  factory ProcessInstrument.fromJson(Map<String, dynamic> json) =>
      ProcessInstrument(code: _text(json['code']), name: _text(json['name']));

  /// `NIFTY50`: [name] without spaces, in capitals.
  final String code;

  /// `Nifty 50`: shown to the user and saved on the process.
  final String name;

  static String codeOf(String instrument) =>
      instrument.replaceAll(RegExp(r'\s+'), '').toUpperCase();
}

/// Buying or selling, asked only in the options segment.
@immutable
class OptionTradeType {
  const OptionTradeType({
    required this.code,
    required this.name,
    this.description = '',
  });

  factory OptionTradeType.fromJson(Map<String, dynamic> json) =>
      OptionTradeType(
        code: _text(json['code']),
        name: _text(json['name']),
        description: _text(json['description']),
      );

  static const buying = 'option_buying';
  static const selling = 'option_selling';

  final String code, name, description;

  /// `option_buying` for "Option Buying" or "option_buying", else null.
  /// Options has no instrument, so a process holds the former in its place.
  static String? codeFrom(String? value) {
    final code = _text(value).toLowerCase().replaceAll(RegExp(r'\s+'), '_');
    return code == buying || code == selling ? code : null;
  }

  static String? labelOf(String? code) => switch (codeFrom(code)) {
    buying => 'Option Buying',
    selling => 'Option Selling',
    _ => null,
  };
}

/// Everything step 2 offers for one trading segment.
@immutable
class InstrumentChoices {
  const InstrumentChoices({
    required this.segment,
    required this.instruments,
    this.optionTradeTypes = const [],
  });

  factory InstrumentChoices.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> rows(String key) => [
      for (final row in json[key] is List ? json[key] as List : const [])
        if (row is Map) Map<String, dynamic>.from(row),
    ];
    return InstrumentChoices(
      segment: _text(json['segment']),
      instruments: rows('instruments').map(ProcessInstrument.fromJson).toList(),
      optionTradeTypes: rows(
        'option_trade_types',
      ).map(OptionTradeType.fromJson).toList(),
    );
  }

  final String segment;
  final List<ProcessInstrument> instruments;
  final List<OptionTradeType> optionTradeTypes;
}

/// What the user picked in steps 1 and 2. Only analysts available for it are
/// offered in the analyst step.
@immutable
class AnalystSelection {
  const AnalystSelection({
    required this.segment,
    this.instrument,
    this.optionTradeType,
  });

  /// Null when the process carries no segment to filter by.
  static AnalystSelection? fromProcess(TradingProcessData? process) {
    final segment = process?.tradingSegment.trim().toLowerCase() ?? '';
    if (process == null || segment.isEmpty) return null;

    final legacyType = OptionTradeType.codeFrom(process.instrument);
    return AnalystSelection(
      segment: segment,
      instrument: process.instrument,
      optionTradeType: segment == 'options'
          ? process.optionTradeType ?? legacyType
          : null,
    );
  }

  final String segment;

  /// Equity and futures only; analysts for options are matched by
  /// [optionTradeType] alone.
  final String? instrument;
  final String? optionTradeType;

  bool get _isOptions => segment.toLowerCase() == 'options';

  Map<String, String> toQuery() => {
    'segment': segment.toLowerCase(),
    if (!_isOptions && (instrument?.isNotEmpty ?? false))
      'instrument': instrument!,
    if (optionTradeType?.isNotEmpty ?? false)
      'option_trade_type': optionTradeType!,
  };

  @override
  bool operator ==(Object other) =>
      other is AnalystSelection && mapEquals(other.toQuery(), toQuery());

  @override
  int get hashCode => Object.hashAll(toQuery().values);
}
