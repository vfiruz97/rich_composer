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

const emoji = {
  'smile': '😄',
  'smirk': '😏',
  'heart': '❤️',
  'thumbsup': '👍',
  'tada': '🎉',
  'rocket': '🚀',
  'fire': '🔥',
  'wave': '👋',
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
