# Hunter Health (Hunter Gear)

แอปสุขภาพ (Flutter) ที่เชื่อมสายรัด **HBand / Veepoo** ผ่าน SDK ทางการ และมี **AI Health Coach (Claude)**
หน้าตาทำตามภาพร่าง `HUNTER-HEALTH-HANDOFF.md` (2026-11-25)

| Health | Monitor | Quest | Coach |
|---|---|---|---|
| ![](test/goldens/01-health.png) | ![](test/goldens/02-monitor.png) | ![](test/goldens/03-quest.png) | ![](test/goldens/04-coach.png) |

## ความสามารถ
- **Hunter Health:** ลูกแก้วอนุภาค + Hunter Score 0–100 (ก้าว 50% + นอน 30% + หัวใจขณะพัก 20%), เลือกวันย้อนหลัง 14 วัน, มาตรวัดก้าว, การ์ดสรุปจากประโยคสำเร็จรูป
- **Health Monitor:** HR + กราฟวันนี้, การนอน, SpO₂, ความเครียด, แคลอรี่ (และ BP/HRV/อุณหภูมิ ถ้ามี) แสดงเฉพาะค่าที่สายรัดส่งมาจริง, ท้ายจอมีข้อความ "ไม่ใช่การวินิจฉัยทางการแพทย์"
- **Health Quest:** ภารกิจรายวัน รีเซ็ตเที่ยงคืน + ปุ่มรับเหรียญ + การ์ดวิธีเชื่อมสายรัด 3 ขั้น (ตอนนี้เก็บเหรียญในเครื่อง ยังไม่มีเซิร์ฟเวอร์ตรวจ)
- **Coach:** "Insight วันนี้" (Claude structured outputs) + แชตแบบ streaming ภาษาไทย
- กราฟรายวัน/สัปดาห์/เดือน และวัดค่าสด (HR, SpO2, BP, อุณหภูมิ, HRV, ความเครียด)
- โหมดเดโม: มีข้อมูลจำลองให้ดู UI และลอง AI ได้โดยไม่ต้องมีสายรัด
- ข้อมูลเก็บใน SQLite บนเครื่อง ส่งให้ AI แค่ค่าสรุปรายวัน 14 วันล่าสุด
- ฟอนต์ Kanit + Exo 2 ฝังในแอป (`assets/google_fonts/`, สัญญาอนุญาต OFL) — ตัวตรงทั้งหมด ไม่ใช้ตัวเอียง

## ค่าที่ยังรอเจ้าของเคาะ (อยู่ใน `lib/data/hunter_logic.dart`)
- สูตร Hunter Score และภารกิจ/รางวัล (เดิน 5,000 +20 · นอน 7 ชม. +10 · เดิน 10,000 +30)
- เมื่อย้ายเข้า GO HUNTER: คะแนนและการจ่ายเหรียญต้องคิดฝั่งเซิร์ฟเวอร์ (`/health/sync`, `/health/day`, `/health/quest/claim`)

## วิธีรัน (Android)
1. ติดตั้ง [Flutter](https://docs.flutter.dev/get-started/install) และ [Android Studio](https://developer.android.com/studio) (มี Android SDK มาด้วย)
2. **ดาวน์โหลด SDK ของสายรัด** (ไม่ได้รวมไว้ใน repo นี้ — ดูหัวข้อด้านล่าง)
3. รันคำสั่ง
   ```
   flutter doctor --android-licenses
   flutter pub get
   flutter run
   ```
4. เปิดแอป กรอกข้อมูลส่วนตัว แล้วเข้าแท็บ **ตั้งค่า** เพื่อใส่ Claude API key ของคุณเอง (เก็บใน secure storage ของเครื่อง ไม่อยู่ในโค้ด)
5. ถ้าจะใช้นาฬิกาจริง ให้ไปแท็บ **อุปกรณ์** ปิด "โหมดเดโม" กด "ค้นหานาฬิกา" แล้วเลือกเครื่อง (รหัสเริ่มต้นคือ 0000)

### SDK ของสายรัด HBand / Veepoo (ต้องดาวน์โหลดเอง)
ไฟล์ SDK เป็นของผู้ผลิตสายรัด จึงไม่ได้รวมไว้ใน repo นี้ ดาวน์โหลดจาก GitHub ทางการของ HBandSDK แล้ววางตามนี้ (ไม่มีไฟล์เหล่านี้ build Android/iOS ไม่ผ่าน แต่เทสต์ `flutter test` รันได้)

| ที่มา | วางที่ |
|---|---|
| [HBandSDK/Android_Ble_SDK](https://github.com/HBandSDK/Android_Ble_SDK) → `android_sdk_source/jar_base` และ `jar_core`: `vpprotocol-2.3.98.15.aar`, `vpbluetooth-1.20.aar`, `JL_Watch_*.aar`, `jl_rcsp_*.aar`, `jl_bt_ota_*.aar`, `BmpConvert_*.aar`, `abpartool-release.aar`, `gson-2.2.4.jar`, `libcomx-0.5.jar` | `android/app/libs/` |
| Android_Ble_SDK → `libnative-lib.so`, `libopus.so`, `libopusJni.so` | `android/app/src/main/jniLibs/<abi>/` |
| [HBandSDK/iOS_Ble_SDK](https://github.com/HBandSDK/iOS_Ble_SDK) → `VeepooBleSDK`, `ABParTool`, `DFUnits`, `GRDFUSDK`, `JLDialUnit`, `JL_BLEKit` (`.framework`) | `packages/hunter_band/ios/Frameworks/` |

> ⚠️ **นาฬิกาจริงต้องทดสอบบนมือถือ Android จริง** เพราะ emulator ไม่มี Bluetooth

## โครงสร้าง
```
lib/
  ai/                 claude_client.dart (HTTP + SSE), ai_coach_service.dart (prompt + schema)
  core/               theme (design tokens) + widgets (GlassCard, ScoreRing, Sparkline, ...)
  data/
    device/           DeviceService (interface), VeepooDeviceService (platform channel), MockDeviceService
    db/               SQLite
    health_summary.dart  สรุปรายวัน, readiness score, context สำหรับ AI
  features/           dashboard, metric_detail, measure, ai_coach, device, settings, onboarding
android/app/
  libs/               AAR/JAR ของ Veepoo SDK (ดาวน์โหลดเอง ดูหัวข้อ SDK ของสายรัด)
  src/main/kotlin/.../veepoo/VeepooBridge.kt   สะพานไป VPOperateManager
```

### Channel contract (`hunter/veepoo`)
| method | args | คืนค่า |
|---|---|---|
| `startScan` / `stopScan` | – | event `scan {name, mac, rssi}` |
| `connect` | `mac, name, password, is24h` | event `connection {phase}`; คืนค่าเมื่อยืนยันรหัสผ่านสำเร็จ |
| `readBattery` | – | `int` % |
| `syncPersonInfo` | `male, height, weight, age, stepGoal` | – |
| `readSteps` | – | `{steps, dist, kcal}` |
| `readSleep` | `days` | `[{date, start, end, total, deep, light, wake, quality}]` |
| `readOrigin` | `days` | `[{ts, hr, sys, dia, spo2, stress, temp, steps}]` (ราย 5 นาที) |
| `startMeasure` / `stopMeasure` | `type: hr\|spo2\|bp\|temp\|hrv\|stress` | event `measure {type, value, value2, progress, done, error}` |

| `prepareSync` | `days` | iOS: ให้ SDK ดึงข้อมูลเข้าฐานข้อมูลภายในก่อน query · Android: คืนค่าทันที |

## iOS (สายรัดรุ่นที่ใช้จริง — HBandSDK/iOS_Ble_SDK)
- โค้ดอยู่ใน local plugin [packages/hunter_band/](packages/hunter_band/) ซึ่ง Flutter ลงทะเบียนให้อัตโนมัติ ไม่ต้องแก้ `AppDelegate` หรือ `project.pbxproj`
  - `ios/Classes/HunterBandPlugin.swift` ห่อ `VPBleCentralManage` + `VPDataBaseOperation`
  - `ios/hunter_band.podspec` ฝัง framework จาก SDK (commit `ed50118`, 2.2.117.15) และดึง FMDB, MJExtension, **ZipZap** จาก CocoaPods
    (ZipZap ไม่มีใน repo ของ SDK แต่ VeepooBleSDK กับ JLDialUnit ต้องใช้)
- **ต้องทดสอบบน iPhone จริงเท่านั้น** เพราะ `ABParTool.framework` มีแค่ arm64 ของเครื่องจริง (Simulator ลิงก์ไม่ผ่าน และไม่มีบลูทูธอยู่แล้ว)
- รันบน Mac: `cd hunter_gear && flutter pub get && cd ios && pod install && cd .. && flutter run` (ตั้ง Signing Team ใน Xcode ก่อน)
- ขั้นตอน sync บน iOS: `veepooSdkStartReadDeviceAllData` → (ถ้ารุ่นนั้นมีออกซิเจน) `veepooSdkStartReadDeviceOxygenData` → query รายวันด้วย `VPDataBaseOperation`
- วันที่ทุกตัวบังคับใช้ปฏิทินเกรกอเรียน เพราะเครื่องที่ตั้งปฏิทินพุทธจะได้ปี 25xx แล้ว query ไม่เจอ

## ข้อควรรู้
- **API key**: แอปเรียก Claude API จากเครื่องโดยตรง (prototype) ก่อนขึ้น store ต้องย้ายไปเรียกผ่าน backend proxy
- โมเดลที่ใช้คือ `claude-opus-5-5` และเปิด server-side refusal fallback ไว้ (`fallbacks: "default"`)
- แอปนี้ไม่ใช่อุปกรณ์การแพทย์ AI ถูกกำหนดให้ไม่วินิจฉัยโรค และให้แนะนำพบแพทย์เมื่อค่าผิดปกติ

## ทดลองกับสายรัดจริง (Android)
1. ลง `HunterHealth-test.apk` บนมือถือ Android 7+ (64 บิต)
2. ปิดหรือตัดการเชื่อมต่อในแอป HBand เดิม
3. แท็บ Quest → ค้นหาสายรัด → ปิดโหมดเดโม → ค้นหาสายรัด → เลือกสายรัด
4. ปุ่ม **"ตรวจสอบสายรัด / ดู log"** มีไว้เช็กสถานะบลูทูธ/Location, ทดสอบทีละขั้น (แบต, ข้อมูลส่วนตัว, ซิงก์, วัดหัวใจ) และ**คัดลอก log ของ SDK** ส่งให้นักพัฒนา
- แอปขอจำนวนวันย้อนหลังไม่เกินที่สายรัดเก็บไว้ (`FunctionDeviceSupportData.getWathcDay()`) ตามแบบ Demo ทางการ

## พรีวิวบน PC (เว็บในกรอบมือถือ)
ใช้ทดสอบหน้าจอ/ระบบ/AI ได้โดยไม่ต้องมีมือถือ — สายรัดเป็นข้อมูลจำลอง, ข้อมูลเก็บในหน่วยความจำ
```
flutter build web --release --no-tree-shake-icons
cd build/web && python -m http.server 8080
```
แล้วเปิด http://127.0.0.1:8080 (`--no-tree-shake-icons` เพราะ Smart App Control บล็อก `font-subset.exe`)

## ทดสอบ
```
flutter analyze
flutter test
```
