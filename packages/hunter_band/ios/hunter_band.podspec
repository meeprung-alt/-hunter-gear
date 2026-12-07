#
# ห่อ HBand/Veepoo iOS SDK (https://github.com/HBandSDK/iOS_Ble_SDK @ ed50118, SDK 2.2.117.15)
# framework ทั้งหมดคัดลอกมาจาก iOS_sdk_source/Demo/VeepooBleSDKDemo/VeepooBleSDKDemo/
#
Pod::Spec.new do |s|
  s.name             = 'hunter_band'
  s.version          = '0.1.0'
  s.summary          = 'Flutter bridge for HBand / Veepoo BLE bands (iOS).'
  s.homepage         = 'https://github.com/HBandSDK/iOS_Ble_SDK'
  s.license          = { :type => 'Apache-2.0' }
  s.author           = { 'Hunter Gear' => 'dev@localhost' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*.swift'
  s.platform         = :ios, '13.0'
  s.swift_version    = '5.0'

  s.dependency 'Flutter'
  # ตาม Podfile ของ Demo ทางการ
  s.dependency 'FMDB'
  s.dependency 'MJExtension'
  # VeepooBleSDK อ้างคลาส ZZArchive และ JLDialUnit ลิงก์ @rpath/ZipZap.framework — ไม่มีใน repo ของ SDK จึงดึงจาก CocoaPods
  s.dependency 'ZipZap'

  # VeepooBleSDK / DFUnits / JL_BLEKit = static, ABParTool / GRDFUSDK / JLDialUnit = dynamic (CocoaPods ฝังให้เอง)
  s.vendored_frameworks = [
    'Frameworks/VeepooBleSDK.framework',
    'Frameworks/ABParTool.framework',
    'Frameworks/DFUnits.framework',
    'Frameworks/GRDFUSDK.framework',
    'Frameworks/JLDialUnit.framework',
    'Frameworks/JL_BLEKit.framework',
  ]
  s.frameworks = 'CoreBluetooth'
  s.libraries  = 'z', 'c++'

  # Demo ทางการใช้ -ObjC (SDK มี category) และปิด bitcode
  # ABParTool มีแค่ arm64 ของเครื่องจริง → รันบน Simulator ไม่ได้ ต้องทดสอบบน iPhone จริง
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'OTHER_LDFLAGS' => '$(inherited) -ObjC',
    'ENABLE_BITCODE' => 'NO',
  }
end
