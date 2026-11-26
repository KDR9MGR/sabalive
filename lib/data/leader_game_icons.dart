/// The pictures of the Leader games (owner, 2026-11-18: "icons for games"). The company's list gives no pictures, so the 9 icons the owner sent (and the 10th, Deep sea fishing, 2026-11-25) are part of the app, found by the
/// game's NAME (the test list numbers its games 1 to 9 and the production list 101 to 109, the names are the same in both). A game whose row has an `image_url` (a picture set
/// by hand) uses that instead; a game this table does not know keeps the plain tile.
const Map<String, String> kLeaderGameIcons = {
  'fruit 77 fiesta': 'assets/games/leader/fruit_77_fiesta.webp',
  'arab nations cup': 'assets/games/leader/arab_nations_cup.webp',
  'royal battle': 'assets/games/leader/royal_battle.webp',
  'fish vi': 'assets/games/leader/fish_vi.webp',
  'teen patti': 'assets/games/leader/teen_patti.webp',
  'yammy slots': 'assets/games/leader/yammy_slots.webp',
  'yummy slots': 'assets/games/leader/yammy_slots.webp',
  'fruit party': 'assets/games/leader/fruit_party.webp',
  'greedy lion': 'assets/games/leader/greedy_lion.webp',
  'dragon tiger ii': 'assets/games/leader/dragon_tiger_ii.webp',
  'dragon tiger 2': 'assets/games/leader/dragon_tiger_ii.webp',
  'deep sea fishing': 'assets/games/leader/deep_sea_fishing.webp',   // game 110, added 2026-11-25
};

/// The bundled picture for a Leader game called [name] (case, spaces and punctuation do not matter), or null.
String? leaderIconAsset(String name) {
  final key = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  return kLeaderGameIcons[key];
}
