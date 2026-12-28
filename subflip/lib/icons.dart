import 'package:material_ui/material_ui.dart';

import 'categories.dart';
import 'l10n.dart';

/// Les icônes qu'on peut poser sur la pièce d'un abonnement à la place de son logo.
const subIcons = <String, IconData>{
  'tv': Icons.live_tv_rounded,
  'play': Icons.smart_display_rounded,
  'movie': Icons.movie_rounded,
  'theater': Icons.theaters_rounded,
  'music': Icons.music_note_rounded,
  'headphones': Icons.headphones_rounded,
  'album': Icons.album_rounded,
  'mic': Icons.mic_rounded,
  'radio': Icons.radio_rounded,
  'game': Icons.sports_esports_rounded,
  'dice': Icons.casino_rounded,
  'puzzle': Icons.extension_rounded,
  'ball': Icons.sports_soccer_rounded,
  'tennis': Icons.sports_tennis_rounded,
  'gym': Icons.fitness_center_rounded,
  'run': Icons.directions_run_rounded,
  'bike': Icons.directions_bike_rounded,
  'heart': Icons.favorite_rounded,
  'calm': Icons.self_improvement_rounded,
  'cloud': Icons.cloud_rounded,
  'work': Icons.work_rounded,
  'mail': Icons.mail_rounded,
  'code': Icons.code_rounded,
  'brush': Icons.brush_rounded,
  'camera': Icons.photo_camera_rounded,
  'spark': Icons.auto_awesome_rounded,
  'robot': Icons.smart_toy_rounded,
  'book': Icons.menu_book_rounded,
  'news': Icons.newspaper_rounded,
  'school': Icons.school_rounded,
  'language': Icons.translate_rounded,
  'home': Icons.home_rounded,
  'wifi': Icons.wifi_rounded,
  'phone': Icons.phone_iphone_rounded,
  'bolt': Icons.bolt_rounded,
  'water': Icons.water_drop_rounded,
  'car': Icons.directions_car_rounded,
  'bus': Icons.directions_bus_rounded,
  'plane': Icons.flight_rounded,
  'food': Icons.restaurant_rounded,
  'coffee': Icons.local_cafe_rounded,
  'cart': Icons.shopping_cart_rounded,
  'gift': Icons.card_giftcard_rounded,
  'pet': Icons.pets_rounded,
  'baby': Icons.child_friendly_rounded,
  'lock': Icons.lock_rounded,
  'shield': Icons.shield_rounded,
  'globe': Icons.language_rounded,
  'chat': Icons.chat_bubble_rounded,
  'bank': Icons.account_balance_rounded,
};

/// Les icônes par thème, comme elles sont proposées.
List<(String, List<String>)> get iconGroups => [
  (
    tr('Watch and listen', 'Regarder et écouter'),
    ['tv', 'play', 'movie', 'theater', 'music', 'headphones', 'album', 'mic', 'radio'],
  ),
  (
    tr('Play and move', 'Jouer et bouger'),
    ['game', 'dice', 'puzzle', 'ball', 'tennis', 'gym', 'run', 'bike', 'heart', 'calm'],
  ),
  (
    tr('Work and learn', 'Travailler et apprendre'),
    ['cloud', 'work', 'mail', 'code', 'brush', 'camera', 'spark', 'robot', 'book', 'news', 'school', 'language'],
  ),
  (
    tr('Everyday', 'Quotidien'),
    [
      'home', 'wifi', 'phone', 'bolt', 'water', 'car', 'bus', 'plane', 'food', 'coffee', 'cart', 'gift', 'pet', //
      'baby', 'lock', 'shield', 'globe', 'chat', 'bank',
    ],
  ),
];

/// Quatre icônes qui vont bien à un rangement.
List<String> suggestedIcons(Category category) => switch (category) {
  Category.streaming => ['tv', 'theater', 'movie', 'play'],
  Category.music => ['music', 'headphones', 'album', 'mic'],
  Category.ai => ['spark', 'robot', 'chat', 'bolt'],
  Category.storage => ['cloud', 'lock', 'camera', 'phone'],
  Category.work => ['work', 'mail', 'code', 'chat'],
  Category.design => ['brush', 'camera', 'spark', 'movie'],
  Category.games => ['game', 'dice', 'puzzle', 'ball'],
  Category.security => ['shield', 'lock', 'globe', 'wifi'],
  Category.health => ['gym', 'run', 'heart', 'calm'],
  Category.learning => ['school', 'language', 'book', 'puzzle'],
  Category.reading => ['book', 'news', 'coffee', 'headphones'],
  Category.social => ['chat', 'heart', 'globe', 'camera'],
  Category.home => ['home', 'wifi', 'phone', 'cart'],
  Category.web => ['globe', 'code', 'cloud', 'bolt'],
  Category.other => ['home', 'gift', 'heart', 'bolt'],
};
