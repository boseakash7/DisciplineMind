import '../model/analyst_models.dart';

/// AI Token price list.
///
/// The token wallet has no endpoints in this phase, so packs are priced
/// locally; swapping this for an API call only changes [packs].
class AiTokenCatalog {
  const AiTokenCatalog._();

  static const List<AiTokenPack> packs = <AiTokenPack>[
    AiTokenPack(id: 'tokens_500', tokens: 500, priceRupees: 499),
    AiTokenPack(
      id: 'tokens_1000',
      tokens: 1000,
      priceRupees: 949,
      bonusPercent: 5,
    ),
    AiTokenPack(
      id: 'tokens_2500',
      tokens: 2500,
      priceRupees: 2199,
      bonusPercent: 10,
    ),
  ];
}
