# Uncomment the next line to define a global platform for your project
platform :ios, '17.0'

target 'rewind poc' do
  # Comment the next line if you don't want to use dynamic frameworks
  use_frameworks!

  # Pods for rewind poc
  pod 'Google-Mobile-Ads-SDK'

  target 'rewind pocTests' do
    inherit! :search_paths
    # Pods for testing
  end

end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
    end
  end
end
