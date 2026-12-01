/// Which game card an offline card face shows — a stable identifier for the
/// corner "suit" glyph. The suit used to be derived from the card's
/// TRANSLATED badge text (searching for "TRUTH", "NEVER", …), so in Arabic
/// and French it fell back to 🎲. Callers now pass the suit explicitly.
enum OfflineCardSuit {
  truth,
  dare,
  neverHaveIEver,
  meme;

  String get glyph => switch (this) {
    OfflineCardSuit.truth => '🤔',
    OfflineCardSuit.dare => '🔥',
    OfflineCardSuit.neverHaveIEver => '🍹',
    OfflineCardSuit.meme => '😂',
  };
}
