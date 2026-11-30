import 'package:flutter/material.dart' show Color, IconData, Icons;

// Static placeholder content for the mock UI. Nothing here is real data.

/// Placeholder wallet balances (not tied to any account).
const int kMockCoins = 12580;
const int kMockDiamonds = 860;

String formatNum(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

class MockUser {
  const MockUser(
    this.name,
    this.id,
    this.level, {
    this.vip = 0,
    this.status = '',
    this.online = false,
  });

  final String name;
  final String id;
  final int level;
  final int vip;
  final String status;
  final bool online;
}

const mockHosts = <MockUser>[
  MockUser('Angel Queen', '102925', 78, vip: 5, online: true),
  MockUser('Dream Girl', '103486', 72, vip: 4, online: true),
  MockUser('Star Boy', '104211', 60, vip: 3, online: true),
  MockUser('Cute Rose', '105873', 58, vip: 2, online: false),
  MockUser('Zara Khan', '106340', 56, vip: 2, online: true),
  MockUser('Ali Khan', '107118', 52, vip: 1, online: false),
  MockUser('Sara Queen', '108552', 49, vip: 1, online: true),
];

enum RoomKind { live, audio, pk, game }

class MockRoom {
  const MockRoom({
    required this.host,
    required this.kind,
    required this.viewers,
    this.level = 60,
    this.subtitle = '',
  });

  final String host;
  final RoomKind kind;
  final String viewers;
  final int level;
  final String subtitle;
}

const mockRooms = <MockRoom>[
  MockRoom(
    host: 'Angel Queen',
    kind: RoomKind.live,
    viewers: '12.8K',
    level: 78,
  ),
  MockRoom(host: 'Dream Girl', kind: RoomKind.live, viewers: '8.6K', level: 65),
  MockRoom(
    host: 'Angel vs Dream',
    kind: RoomKind.pk,
    viewers: '24.5K',
    subtitle: '45000 : 39200',
  ),
  MockRoom(host: 'Star Boy', kind: RoomKind.live, viewers: '5.2K', level: 60),
  MockRoom(
    host: 'Music Room',
    kind: RoomKind.audio,
    viewers: '3.8K',
    subtitle: '256 Listeners',
  ),
  MockRoom(
    host: 'Ludo Tournament',
    kind: RoomKind.game,
    viewers: '18.6K',
    subtitle: 'Join Now',
  ),
];

class MockChatLine {
  const MockChatLine(
    this.user,
    this.text, {
    this.level = 40,
    this.system = false,
  });

  final String user;
  final String text;
  final int level;
  final bool system;
}

const mockLiveChat = <MockChatLine>[
  MockChatLine('Angel Queen', 'joined the room', level: 78, system: true),
  MockChatLine('Star Boy', 'Hello everyone!', level: 60),
  MockChatLine('Dream Girl', 'Sent a Rose  x1', level: 65),
  MockChatLine('Cute Rose', 'So beautiful', level: 72),
  MockChatLine('Ali Khan', 'Amazing live', level: 56),
  MockChatLine('Zara Malik', 'Sent a Crown  x1', level: 68),
  MockChatLine('Sara Queen', 'Love this song', level: 49),
];

class MockConversation {
  const MockConversation(
    this.name,
    this.message,
    this.time, {
    this.unread = 0,
    this.level,
    this.vip = false,
    this.online = false,
    this.group = false,
  });

  final String name;
  final String message;
  final String time;
  final int unread;
  final int? level;
  final bool vip;
  final bool online;
  final bool group;
}

const mockConversations = <MockConversation>[
  MockConversation(
    'Saba Queen',
    'Hi! How are you?',
    '09:40 PM',
    unread: 3,
    vip: true,
    online: true,
  ),
  MockConversation(
    'Raza King',
    "Let's go live together ",
    '09:38 PM',
    unread: 5,
    level: 15,
  ),
  MockConversation(
    'Clefgolive Group',
    'Welcome to Clefgolive Family',
    '09:35 PM',
    unread: 12,
    group: true,
  ),
  MockConversation(
    'Zoya Khan',
    'Nice app',
    '09:32 PM',
    unread: 1,
    level: 12,
    online: true,
  ),
  MockConversation('Ali Khan', 'Good Morning', '09:30 PM', level: 18),
  MockConversation('Sara Queen', 'Thank you', '09:28 PM', unread: 7, vip: true),
  MockConversation(
    'System Notification',
    'You received 500 coins',
    '09:25 PM',
    online: true,
  ),
  MockConversation('Hamza Larik', 'Super!', '09:20 PM', level: 9),
];

class MockGift {
  const MockGift(
    this.icon,
    this.name,
    this.price, {
    this.category = 'Popular',
    this.color = const Color(0xFFF8D818),
  });

  final IconData icon;
  final String name;
  final int price;
  final String category;
  final Color color;
}

const mockGifts = <MockGift>[
  MockGift(Icons.local_florist, 'Rose', 1, color: Color(0xFFFF3D6B)),
  MockGift(
    Icons.toys,
    'Teddy Bear',
    5000,
    category: 'Luxury',
    color: Color(0xFFFF9A3C),
  ),
  MockGift(
    Icons.diamond,
    'Diamond',
    10000,
    category: 'Luxury',
    color: Color(0xFF29D3FF),
  ),
  MockGift(Icons.favorite, 'Heart', 5, color: Color(0xFFFF3D8B)),
  MockGift(
    Icons.radio_button_unchecked,
    'Ring',
    100000,
    category: 'Luxury',
    color: Color(0xFFE8E8FF),
  ),
  MockGift(Icons.workspace_premium, 'Crown', 50000, category: 'Luxury'),
  MockGift(
    Icons.celebration,
    'Fireworks',
    60000,
    category: 'Effects',
    color: Color(0xFFB06BFF),
  ),
  MockGift(
    Icons.rocket_launch,
    'Rocket',
    70000,
    category: 'Vehicles',
    color: Color(0xFFFF6B3C),
  ),
  MockGift(
    Icons.directions_car,
    'Super Car',
    300000,
    category: 'Vehicles',
    color: Color(0xFF2BE02B),
  ),
  MockGift(
    Icons.directions_boat,
    'Yacht',
    200000,
    category: 'Vehicles',
    color: Color(0xFF3C9BFF),
  ),
  MockGift(
    Icons.castle,
    'Castle',
    500000,
    category: 'Luxury',
    color: Color(0xFFD9A8FF),
  ),
  MockGift(Icons.pets, 'Golden Lion', 100000, category: 'Effects'),
  MockGift(
    Icons.auto_fix_high,
    'Magic Wand',
    90000,
    category: 'Effects',
    color: Color(0xFF9B6BFF),
  ),
  MockGift(
    Icons.flight,
    'Angel Wings',
    120000,
    category: 'Effects',
    color: Color(0xFFBFE9FF),
  ),
  MockGift(
    Icons.spa,
    'Lucky Clover',
    20,
    category: 'Lucky',
    color: Color(0xFF2BE02B),
  ),
  MockGift(
    Icons.inventory_2,
    'Lucky Box',
    100,
    category: 'Lucky',
    color: Color(0xFFFF9A3C),
  ),
];

class MockCoinPack {
  const MockCoinPack(this.price, this.coins, {this.best = false});

  final String price;
  final String coins;
  final bool best;
}

const mockCoinPacks = <MockCoinPack>[
  MockCoinPack('₹100', '9,000'),
  MockCoinPack('₹200', '18,000'),
  MockCoinPack('₹300', '30,000'),
  MockCoinPack('₹400', '40,000'),
  MockCoinPack('₹500', '50,000'),
  MockCoinPack('₹1,000', '100,000'),
  MockCoinPack('₹2,000', '200,000'),
  MockCoinPack('₹3,000', '300,000'),
  MockCoinPack('₹4,000', '400,000'),
  MockCoinPack('₹5,000', '510,000', best: true),
];

class MockTransaction {
  const MockTransaction(
    this.title,
    this.date,
    this.amount,
    this.status,
    this.kind, {
    this.ref = '',
  });

  final String title;
  final String date;
  final String amount;
  final String status;

  /// 'Gifts' | 'Recharge' | 'Withdrawals' | 'Rewards'
  final String kind;
  final String ref;
}

const mockTransactions = <MockTransaction>[
  MockTransaction(
    'Received Gift — Rose',
    '20 Nov 2026, 17:20',
    '+50,000',
    'Success',
    'Gifts',
    ref: 'TX-90211',
  ),
  MockTransaction(
    'Withdrawal Request',
    '19 Nov 2026, 17:20',
    '-\$100.00',
    'Pending',
    'Withdrawals',
    ref: 'TX-90198',
  ),
  MockTransaction(
    'Live Room Reward',
    '19 Nov 2026, 19:15',
    '+12,000',
    'Success',
    'Rewards',
    ref: 'TX-90170',
  ),
  MockTransaction(
    'Recharge Coins',
    '18 Nov 2026, 21:05',
    '+200,000',
    'Success',
    'Recharge',
    ref: 'TX-90144',
  ),
  MockTransaction(
    'Recharge Coins',
    '18 Nov 2026, 20:58',
    '+100,000',
    'Failed',
    'Recharge',
    ref: 'TX-90139',
  ),
  MockTransaction(
    'Gift Sent — Crown',
    '17 Nov 2026, 22:10',
    '-50,000',
    'Success',
    'Gifts',
    ref: 'TX-90102',
  ),
  MockTransaction(
    'Withdrawal Request',
    '16 Nov 2026, 11:30',
    '-\$50.00',
    'Refunded',
    'Withdrawals',
    ref: 'TX-90077',
  ),
  MockTransaction(
    'Achievement Reward',
    '15 Nov 2026, 21:10',
    '+25,000',
    'Success',
    'Rewards',
    ref: 'TX-90031',
  ),
];

class MockNotification {
  const MockNotification(
    this.type,
    this.title,
    this.body,
    this.time, {
    this.unread = true,
  });

  final String type; // Likes | Gifts | Follows | System
  final String title;
  final String body;
  final String time;
  final bool unread;
}

const mockNotifications = <MockNotification>[
  MockNotification(
    'Likes',
    'New Like',
    'Sara Khan liked your live stream',
    'Just now',
  ),
  MockNotification(
    'Gifts',
    'New Gift',
    'Ali Raza sent a Dream Castle',
    '1 min ago',
  ),
  MockNotification(
    'Follows',
    'New Follower',
    'Faisal Ahmed started following you',
    '2 min ago',
  ),
  MockNotification(
    'System',
    'Host Achievement',
    'You completed 7 days live streak!',
    '5 min ago',
  ),
  MockNotification(
    'System',
    'System Notice',
    'New update is available. Enjoy new features!',
    '10 min ago',
    unread: false,
  ),
  MockNotification(
    'Gifts',
    'Agency Update',
    'Agency granted 10,000 coins reward!',
    '15 min ago',
    unread: false,
  ),
];
