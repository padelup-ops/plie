import 'l10n.dart';
import 'model.dart';

/// Les rangements des abonnements, et les services qui vont dans chacun.
enum Category {
  streaming(
    'netflix disneyplus primevideo appletv max hbo hulu paramountplus peacock crunchyroll canalplus mubi plex '
    'dazn viaplay molotov espnplus youtube twitch',
  ),
  music('spotify applemusic youtubemusic deezer tidal soundcloud qobuz amazonmusic pandora audible'),
  ai('chatgpt claude perplexity midjourney cursor'),
  storage('icloud googleone dropbox googledrive onedrive box mega pcloud backblaze'),
  work(
    'notion microsoft365 slack zoom github evernote todoist trello linear obsidian grammarly setapp raycast '
    'jetbrains replit airtable asana clickup miro loom calendly typeform mailchimp hubspot zapier things hey '
    'protonmail tuta fastmail superhuman',
  ),
  design('figma adobe canva framer sketch'),
  games('playstation xbox nintendo steam ea ubisoft applearcade geforcenow roblox epicgames riotgames'),
  security('1password dashlane bitwarden lastpass nordvpn expressvpn proton mullvad surfshark'),
  health('strava peloton fitbit headspace calm myfitnesspal'),
  learning('duolingo babbel coursera udemy skillshare masterclass'),
  reading('nytimes medium substack patreon kindle scribd feedly instapaper lemonde'),
  social('discord x telegram linkedin tinder bumble'),
  home('amazonprime uber revolut n26 orange free sfr bouygues'),
  web('shopify squarespace wix webflow vercel netlify digitalocean cloudflare heroku'),
  other('');

  const Category(this._services);

  final String _services;

  static final _byService = {
    for (final c in Category.values)
      for (final id in c._services.split(' ')) id: c,
  };

  static Category ofService(String? id) => _byService[id] ?? Category.other;

  static Category of(Subscription sub) =>
      Category.values.where((c) => c.name == sub.category).firstOrNull ?? ofService(sub.serviceId);

  String get label => switch (this) {
    streaming => 'Streaming',
    music => tr('Music', 'Musique'),
    ai => tr('AI', 'IA'),
    storage => tr('Storage', 'Stockage'),
    work => tr('Work', 'Travail'),
    design => 'Design',
    games => tr('Games', 'Jeux'),
    security => tr('Security', 'Sécurité'),
    health => tr('Health', 'Santé'),
    learning => tr('Learning', 'Apprendre'),
    reading => tr('Reading', 'Lecture'),
    social => tr('Social', 'Réseaux'),
    home => tr('Everyday', 'Quotidien'),
    web => 'Web',
    other => tr('Other', 'Autre'),
  };
}
