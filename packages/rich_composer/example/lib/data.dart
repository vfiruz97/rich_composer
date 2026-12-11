/// Sample data for the demos. A real app would query its own backend.
library;

class User {
  const User(this.id, this.name, this.role);
  final String id;
  final String name;
  final String role;
}

const users = [
  User('u1', 'Ann Lee', 'Design'),
  User('u2', 'Andrew Kim', 'Engineering'),
  User('u3', 'Bob Stone', 'Support'),
  User('u4', 'Natalya Orlova', 'Engineering'),
  User('u5', 'Omar Haddad', 'Product'),
];

List<User> searchUsers(String query) {
  final q = query.toLowerCase();
  return users.where((u) => u.name.toLowerCase().contains(q)).toList();
}

const commands = {
  'help': 'Show what you can do here',
  'remind': 'Set a reminder',
  'status': 'Change your status',
};

const topics = ['flutter', 'dart', 'design', 'release'];

class Emoji {
  const Emoji(this.text, {this.tones = const []});
  final String text;

  /// Skin tone variants, offered as a second strip when the emoji is picked.
  final List<String> tones;
}

const emoji = {
  'smile': Emoji('😄'),
  'smirk': Emoji('😏'),
  'heart': Emoji('❤️'),
  'thumbsup': Emoji('👍', tones: ['👍🏻', '👍🏼', '👍🏽', '👍🏾', '👍🏿']),
  'tada': Emoji('🎉'),
  'rocket': Emoji('🚀'),
  'fire': Emoji('🔥'),
  'wave': Emoji('👋', tones: ['👋🏻', '👋🏼', '👋🏽', '👋🏾', '👋🏿']),
};

class Ticker {
  const Ticker(this.symbol, this.company, this.price);
  final String symbol;
  final String company;
  final double price;
}

const tickers = [
  Ticker('ACME', 'Acme Corporation', 124.50),
  Ticker('ACRO', 'Acrobat Systems', 18.20),
  Ticker('GLOB', 'Globex', 310.05),
  Ticker('INIT', 'Initech', 42.00),
  Ticker('UMBR', 'Umbrella Foods', 77.31),
];
