# Ajoute l'Apple Watch au projet Xcode : l'app de la montre (SubflipWatch), ses complications (SubflipWatchWidget),
# et ce qui leur envoie la fiche depuis l'iPhone (Runner/WatchLink.swift). Sans effet si c'est déjà fait.
#
#   gem install xcodeproj && ruby tools/watch_target.rb
#
# Le projet modifié est enregistré dans le dépôt : ce script sert à refaire l'opération, pas à compiler.
require 'xcodeproj'

ROOT = File.expand_path('../ios', __dir__)
project = Xcodeproj::Project.open(File.join(ROOT, 'Runner.xcodeproj'))
runner = project.targets.find { |t| t.name == 'Runner' } or abort 'cible Runner introuvable'
widget_group = project.main_group.find_subpath('SubflipWidget', false) or abort 'groupe SubflipWidget introuvable'
shared = widget_group.files.find { |f| f.path == 'WidgetData.swift' } or abort 'WidgetData.swift introuvable'

group = project.main_group.find_subpath('Runner', false)
unless group.files.any? { |f| f.path == 'WatchLink.swift' }
  runner.add_file_references([group.new_file('WatchLink.swift')])
end

abort 'cibles de la montre déjà là' if project.targets.any? { |t| t.name == 'SubflipWatch' }

# Les versions viennent de Flutter, comme pour l'app et son widget : elles doivent être les mêmes partout.
base = runner.build_configurations.to_h { |c| [c.name, project.files.find { |f| f.path == (c.name == 'Debug' ? 'Flutter/Debug.xcconfig' : 'Flutter/Release.xcconfig') }] }

make = lambda do |type, name, id, entitlements, extra|
  target = project.new_target(type, name, :watchos, '10.0', nil, :swift)
  # new_target lie Foundation par un chemin de SDK daté : inutile en Swift, et faux avec un Xcode plus récent.
  target.frameworks_build_phase.files.to_a.each do |file|
    ref = file.file_ref
    file.remove_from_project
    ref&.remove_from_project
  end
  # La configuration Profile de Flutter.
  runner.build_configurations.each do |c|
    target.add_build_configuration(c.name, :release) unless target.build_configurations.any? { |t| t.name == c.name }
  end
  target.build_configurations.each do |config|
    config.base_configuration_reference = base.fetch(config.name)
    config.build_settings.merge!(
      'PRODUCT_BUNDLE_IDENTIFIER' => id,
      'PRODUCT_NAME' => '$(TARGET_NAME)',
      'SDKROOT' => 'watchos',
      'SUPPORTED_PLATFORMS' => 'watchos watchsimulator',
      'TARGETED_DEVICE_FAMILY' => '4',
      'WATCHOS_DEPLOYMENT_TARGET' => '10.0',
      'SWIFT_VERSION' => '5.0',
      'MARKETING_VERSION' => '$(FLUTTER_BUILD_NAME)',
      'CURRENT_PROJECT_VERSION' => '$(FLUTTER_BUILD_NUMBER)',
      'GENERATE_INFOPLIST_FILE' => 'NO',
      'INFOPLIST_FILE' => "#{name}/Info.plist",
      'CODE_SIGN_ENTITLEMENTS' => entitlements,
      'CODE_SIGN_STYLE' => 'Automatic',
      'SKIP_INSTALL' => 'YES',
      'ENABLE_PREVIEWS' => 'NO'
    )
    config.build_settings.merge!(extra)
  end
  target
end

watch = make.call(:application, 'SubflipWatch', 'com.padelup.subflip.watchkitapp', 'SubflipWatch/SubflipWatch.entitlements',
                  'ASSETCATALOG_COMPILER_APPICON_NAME' => 'AppIcon',
                  'LD_RUNPATH_SEARCH_PATHS' => ['$(inherited)', '@executable_path/Frameworks'])
face = make.call(:app_extension, 'SubflipWatchWidget', 'com.padelup.subflip.watchkitapp.widget',
                 'SubflipWatchWidget/SubflipWatchWidget.entitlements',
                 'LD_RUNPATH_SEARCH_PATHS' => ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks'])

app_files = project.main_group.new_group('SubflipWatch', 'SubflipWatch')
face_files = project.main_group.new_group('SubflipWatchWidget', 'SubflipWatchWidget')
data = app_files.new_file('WatchData.swift')
views = face_files.new_file('ComplicationViews.swift')
own = %w[SubflipWatchApp.swift WatchViews.swift PhoneLink.swift].map { |f| app_files.new_file(f) }
watch.add_file_references([*own, data, views, shared])
face.add_file_references([face_files.new_file('SubflipComplication.swift'), views, data, shared])

# Les pièces des services : un dossier bleu, copié tel quel.
coins = app_files.new_reference('../../watch_assets/coins')
coins.name = 'coins'
coins.last_known_file_type = 'folder'
watch.add_resources([app_files.new_file('Assets.xcassets'), coins])
face.add_resources([coins])
app_files.new_file('Info.plist')
app_files.new_file('SubflipWatch.entitlements')
face_files.new_file('Info.plist')
face_files.new_file('SubflipWatchWidget.entitlements')

# Les complications voyagent dans l'app de la montre, qui voyage dans celle de l'iPhone.
plugins = watch.new_copy_files_build_phase('Embed Foundation Extensions')
plugins.symbol_dst_subfolder_spec = :plug_ins
plugins.add_file_reference(face.product_reference).settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
watch.add_dependency(face)

embed = runner.new_copy_files_build_phase('Embed Watch Content')
embed.dst_subfolder_spec = '16'
embed.dst_path = '$(CONTENTS_FOLDER_PATH)/Watch'
embed.add_file_reference(watch.product_reference).settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
runner.add_dependency(watch)
# Avant les scripts de Flutter qui terminent l'app, sinon Xcode voit une boucle.
others = runner.build_phases
at = others.index { |p| p.respond_to?(:name) && p.name == 'Embed Foundation Extensions' }
others.move(embed, at) if at

fw = project.main_group.children.find { |c| c.display_name == 'Frameworks' && c.respond_to?(:recursive_children) }
fw.remove_from_project if fw && fw.recursive_children.none? { |c| c.isa == 'PBXFileReference' }

project.save
puts project.targets.map { |t| "#{t.name} (#{t.platform_name})" }.join(', ')
puts runner.build_phases.map(&:display_name).join(' > ')
