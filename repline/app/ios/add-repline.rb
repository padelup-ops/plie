# Adds Repline's own native files to the App target of App.xcodeproj, in the style of openGym's
# own ios/ci scripts, and switches on the iPhone Duo APIs. Running it twice changes nothing.
#
#   PassPlugin.swift    the one-time purchase (StoreKit 2)
#   HingePlugin.swift   the iPhone Duo's hinge, handed to the web layer (lib/display.js)
#
# DUO_SDK is the compilation condition the hinge code sits behind, as in the other apps of this
# repository: it needs Xcode 27.1 or later. Build with an older Xcode by passing NO_DUO=1, and the
# app is the same minus the tabletop mode.
#
#   ruby frontend/ios/ci/add-repline.rb
require 'xcodeproj'

FILES = %w[PassPlugin.swift HingePlugin.swift].freeze

dir = File.expand_path('../App', __dir__)
proj = Xcodeproj::Project.open(File.join(dir, 'App.xcodeproj'))
app = proj.targets.find { |t| t.name == 'App' }
abort 'no App target' unless app
group = proj.main_group.children.find { |g| g.respond_to?(:path) && g.path == 'App' }
abort 'no App group' unless group

FILES.each do |file|
  if group.files.any? { |f| f.path == file }
    puts "#{file} is already in the project"
    next
  end
  abort "App/#{file} is missing" unless File.exist?(File.join(dir, 'App', file))
  app.add_file_references([group.new_file(file)])
  puts "added #{file} to App"
end

unless ENV['NO_DUO'] == '1'
  app.build_configurations.each do |config|
    flags = config.build_settings['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] || '$(inherited)'
    flags = flags.join(' ') if flags.is_a?(Array)
    next if flags.split.include?('DUO_SDK')
    config.build_settings['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = "#{flags} DUO_SDK"
  end
  puts 'DUO_SDK is on for App'
end

proj.save
