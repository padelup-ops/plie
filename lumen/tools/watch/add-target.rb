# Ajoute l'app Apple Watch au projet Xcode : la cible « LumenWatch » (watchOS, SwiftUI), embarquée dans l'app
# iPhone, et le module natif LumenWatchPlugin dans la cible App. Sans effet si c'est déjà fait.
#
#   gem install xcodeproj && ruby tools/watch/add-target.rb
#
# Le projet modifié est enregistré dans le dépôt : ce script sert à refaire l'opération, pas à compiler.
require 'xcodeproj'

ROOT = File.expand_path('../../ios/App', __dir__)
project = Xcodeproj::Project.open(File.join(ROOT, 'App.xcodeproj'))
app = project.targets.find { |t| t.name == 'App' } or abort 'cible App introuvable'

# 1. le module natif de l'iPhone
group = project.main_group.find_subpath('App', false) or abort 'groupe App introuvable'
unless group.files.any? { |f| f.path == 'LumenWatchPlugin.swift' }
  app.add_file_references([group.new_file('LumenWatchPlugin.swift')])
  puts 'LumenWatchPlugin.swift ajouté à la cible App'
end

# 2. l'app de la montre
if project.targets.any? { |t| t.name == 'LumenWatch' }
  puts 'cible LumenWatch déjà là'
else
  watch = project.new_target(:application, 'LumenWatch', :watchos, '10.0', nil, :swift)
  # new_target lie Foundation par un chemin de SDK daté : inutile en Swift, et faux avec un Xcode plus récent
  watch.frameworks_build_phase.files.to_a.each do |bf|
    ref = bf.file_ref
    bf.remove_from_project
    ref&.remove_from_project
  end
  wgroup = project.main_group.new_group('LumenWatch', 'LumenWatch')
  sources = %w[LumenWatchApp.swift RadarState.swift PhoneLink.swift RadarScreen.swift].map { |f| wgroup.new_file(f) }
  watch.add_file_references(sources)
  watch.add_resources([wgroup.new_file('Assets.xcassets')])
  watch.build_configurations.each do |config|
    s = config.build_settings
    s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.padelup.lumenclash.watchkitapp'
    s['PRODUCT_NAME'] = '$(TARGET_NAME)'
    s['SDKROOT'] = 'watchos'
    s['TARGETED_DEVICE_FAMILY'] = '4'
    s['WATCHOS_DEPLOYMENT_TARGET'] = '10.0'
    s['SWIFT_VERSION'] = '5.0'
    s['MARKETING_VERSION'] = '1.0.1'          # doit rester celle de l'app iPhone
    s['CURRENT_PROJECT_VERSION'] = '1'       # remplacé à la compilation, comme pour l'app iPhone
    s['GENERATE_INFOPLIST_FILE'] = 'YES'
    s['INFOPLIST_KEY_CFBundleDisplayName'] = 'Lumen Clash'
    s['INFOPLIST_KEY_WKApplication'] = 'YES'
    s['INFOPLIST_KEY_WKCompanionAppBundleIdentifier'] = 'com.padelup.lumenclash'
    s['ASSETCATALOG_COMPILER_APPICON_NAME'] = 'AppIcon'
    s['ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME'] = 'AccentColor'
    s['CODE_SIGN_STYLE'] = 'Automatic'
    s['SKIP_INSTALL'] = 'YES'
    s['ENABLE_PREVIEWS'] = 'NO'
    s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks']
    s.delete('INFOPLIST_FILE')
  end
  # 3. embarquée dans l'app iPhone : c'est ainsi qu'elle arrive sur la montre
  embed = app.new_copy_files_build_phase('Embed Watch Content')
  embed.dst_subfolder_spec = '16'
  embed.dst_path = '$(CONTENTS_FOLDER_PATH)/Watch'
  embed.add_file_reference(watch.product_reference).settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
  app.add_dependency(watch)
  puts 'cible LumenWatch créée et embarquée'
end

# new_target laisse un groupe Frameworks vide
fw = project.main_group.children.find { |c| c.display_name == 'Frameworks' && c.respond_to?(:recursive_children) }
fw.remove_from_project if fw && fw.recursive_children.none? { |c| c.isa == 'PBXFileReference' }

project.save
puts project.targets.map { |t| "#{t.name} (#{t.platform_name})" }.join(', ')
