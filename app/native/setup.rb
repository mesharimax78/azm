# Adds Azm native code + RestWidget (Live Activity) extension to the Capacitor iOS project.
require 'xcodeproj'
require 'fileutils'
root = 'ios/App'
proj = Xcodeproj::Project.open("#{root}/App.xcodeproj")
app = proj.targets.find { |t| t.name == 'App' }
grp = proj.main_group['App']

%w[AzmPlugin.swift BarcodeScanner.swift MainViewController.swift AppDelegatePush.swift RestAttributes.swift App.entitlements].each do |f|
  FileUtils.cp("native/#{f}", "#{root}/App/#{f}")
end
FileUtils.mkdir_p("#{root}/RestWidget")
%w[RestWidgetBundle.swift HomeWidget.swift SuppWidget.swift Info.plist RestWidget.entitlements].each { |f| FileUtils.cp("native/RestWidget/#{f}", "#{root}/RestWidget/#{f}") }

attr_ref = nil
%w[AzmPlugin.swift BarcodeScanner.swift MainViewController.swift AppDelegatePush.swift RestAttributes.swift].each do |f|
  ref = grp.new_reference(f)
  attr_ref = ref if f == 'RestAttributes.swift'
  app.source_build_phase.add_file_reference(ref)
end
grp.new_reference('App.entitlements')

w = proj.new_target(:app_extension, 'RestWidget', :ios, '16.2', nil, :swift)
wg = proj.main_group.new_group('RestWidget', 'RestWidget')
w.source_build_phase.add_file_reference(wg.new_reference('RestWidgetBundle.swift'))
w.source_build_phase.add_file_reference(wg.new_reference('HomeWidget.swift'))
w.source_build_phase.add_file_reference(wg.new_reference('SuppWidget.swift'))
wg.new_reference('RestWidget.entitlements')
wg.new_reference('Info.plist')
w.source_build_phase.add_file_reference(attr_ref)
%w[WidgetKit SwiftUI ActivityKit AppIntents].each do |fw|
  ref = proj.frameworks_group.new_file("System/Library/Frameworks/#{fw}.framework", :sdk_root)
  w.frameworks_build_phase.add_file_reference(ref)
end
w.build_configurations.each do |c|
  s = c.build_settings
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.mesharimax78.azm.RestWidget'
  s['INFOPLIST_FILE'] = 'RestWidget/Info.plist'
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['SWIFT_VERSION'] = '5.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '16.2'
  s['SKIP_INSTALL'] = 'YES'
  s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  s['CODE_SIGN_STYLE'] = 'Automatic'
  s['MARKETING_VERSION'] = '1.0.0'
  s['CURRENT_PROJECT_VERSION'] = '1'
end
app.build_configurations.each do |c|
  c.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'App/App.entitlements'
end
app.add_dependency(w)
emb = app.new_copy_files_build_phase('Embed Foundation Extensions')
emb.symbol_dst_subfolder_spec = :plug_ins
bf = emb.add_file_reference(w.product_reference)
bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
proj.save

# use our view controller (registers the Azm plugin)
sb = "#{root}/App/Base.lproj/Main.storyboard"
x = File.read(sb)
x2 = x.sub(/customClass="CAPBridgeViewController" customModule="Capacitor"/, 'customClass="MainViewController" customModule="App" customModuleProvider="target"')
File.write(sb, x2)
puts(x2 == x ? 'WARN: storyboard not patched' : 'storyboard patched')
# register AzmPlugin the same way npm plugins are (packageClassList, read by the bridge at launch)
require 'json'
cfgp = "#{root}/App/capacitor.config.json"
cfg = JSON.parse(File.read(cfgp))
cfg['packageClassList'] = ((cfg['packageClassList'] || []) + ['AzmPlugin']).uniq
File.write(cfgp, JSON.pretty_generate(cfg))
puts "packageClassList: #{cfg['packageClassList'].join(', ')}"
puts 'native setup done'
