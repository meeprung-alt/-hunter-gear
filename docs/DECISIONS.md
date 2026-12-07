# Hunter Gear — Architecture Decisions (ADR log)

อ้างอิงสเปก: `Go_Hunter_Health_PRD.md` v1.0 (2026-12-04) · เอกสารนี้บันทึกจุดที่สเปกขัดกับโค้ดจริงตาม PRD §0 ข้อ 4

## ADR-001 · Repository audit (FOUND-01) — 2026-12-04

**สิ่งที่มีอยู่จริงใน repo นี้**

| ส่วน | สถานะ |
|---|---|
| แพลตฟอร์ม | Flutter 3.50 / Dart 3.14, Riverpod 3, `material_ui`; Android ใช้งานจริง (K101, Android 9, 32-bit); iOS plugin เขียนไว้แต่ยังไม่เคย build |
| อุปกรณ์ | สายรัด Veepoo/VANTA ผ่าน native bridge (`VeepooBridge.kt`) — HR/SpO2/BP/HRV/อุณหภูมิ/การนอนแบบละเอียด/ก้าว/ปลุก/สั่น |
| ข้อมูล | SQLite บนเครื่อง (`health_db.dart` v2: samples, sleep, activity) — **ไม่มี backend, ไม่มีบัญชีผู้ใช้, ไม่มี sync ขึ้น server** |
| AI | เรียก Claude API ตรงจากแอป (prototype, key เก็บใน secure storage ของเครื่อง) |
| เกม Go Hunter (Daily/Ranked/Family/Passport/payment) | **ไม่อยู่ใน repo นี้** — ตาม handoff เดิม repo เกมคือ `c:\dev\gohunter-v2` (Capacitor/เว็บ) ซึ่งไม่ได้อยู่บนเครื่องนี้; PRD §15.1 ระบุว่าแอปเว็บอย่างเดียวบันทึก GPS ตอนปิดจอไม่ได้ → แอป Flutter นี้เหมาะเป็น "native companion" ของเกม |

**ผลต่อ PRD**

- ACC-01 (shared account), API `/api/v1/health`, outbox/queue, league/challenge server-authoritative, admin portal, payment — **ทำไม่ได้ใน repo นี้** จนกว่าจะได้ repo/backend ของเกม หรืออนุมัติสร้าง backend ใหม่ (ดู ADR-002)
- ทำได้ทันทีแบบ local-first: Record (ACT-01/03/04/05/08/10/13/15), manual log (DEV-09), source label (DEV-12), Today (HLT-01), sleep (HLT-03), privacy/export/delete บนเครื่อง (ACC-04 บางส่วน, DEV-11), safety notice (SAFE-03)

## ADR-002 · Local-first ก่อน backend — **รออนุมัติจากเจ้าของ**

- **ทางเลือก A (เสนอ):** ทำ P0 บนเครื่องก่อน ออกแบบ model ให้ตรง DTO ใน PRD §16.1 (UTC, SI units, `null` เมื่อไม่มีข้อมูล, `source`, `revision`, `verificationStatus`) เพื่อ sync ขึ้น backend ภายหลังได้โดยไม่ต้องย้ายข้อมูล
- **ทางเลือก B:** หยุดรอ repo/backend ของเกม Go Hunter แล้วต่อ auth เดิม
- **ผลกระทบของ A:** ยังไม่มี verification ฝั่ง server → ทุกกิจกรรมเป็น `verificationStatus = PENDING` / personal-only ห้ามใช้แข่งขัน (สอดคล้อง PRD §4.1 "saved ≠ verified")

## ADR-003 · AI Coach ขัดกับ PRD §5.2 — **ต้องแก้ก่อนเปิดใช้จริง**

- ตอนนี้แอปส่งสรุปข้อมูลสุขภาพ (ไม่มี GPS) ไปที่ Claude API จากเครื่องโดยตรง; PRD ต้องการให้ server คำนวณก่อนและเรียก LLM ฝั่ง server, มี consent แยก, output schema `summary/observations/suggested_options/limitations`
- **ระหว่างนี้:** คงเป็น prototype ส่วนตัวของเจ้าของ, ห้ามส่ง GPS path ไป AI (Record slice จะไม่ใส่ route ใน AI context), ก่อน production ต้องย้ายไป server + consent

## ADR-004 · Hunter Score vs Health Score v1

- แอปมี `HunterScore` (รวมก้าว/การนอน/HR) แสดงในหน้า Health; PRD §6.1 กำหนด Health Score v1 (Movement 30 / Sleep 30 / Habit 25 / Recovery 15, coverage < 60% → `null`)
- **เสนอ:** ปรับ HunterScore ให้เป็นสูตร v1 ใน slice ถัดไป (ต้องมี habit plan + recovery check-in ก่อน) — ไม่ใช้ในการจัดอันดับ

## ADR-005 · Record slice v1 — ขอบเขตที่ทำใน repo นี้

- กีฬา P0: เดิน วิ่ง เดินป่า ปั่นจักรยาน ลู่วิ่ง ออกกำลังทั่วไป เวท
- State machine ตาม PRD §4.1 (Idle → Preparing → Recording ⇄ Paused → Review → Saved/Discarded); session เก็บ checkpoint ลง DB ทุก 15 วินาที กู้คืนได้หลังแอปถูกปิด
- HR สดจากสายรัด + **HR Zones 1–5** (ค่าเริ่มต้น HRmax = 220 − อายุ, ระบุว่าเป็นค่าประมาณ) + **สายรัดสั่นเตือนเมื่อเข้าโซนใหม่** (`startFindDeviceByPhone` ~5 วินาที แล้ว stop) — ตามที่เจ้าของขอ
- GPS โทรศัพท์ผ่าน Android foreground service (บันทึกต่อได้ตอนปิดจอ); ทิ้งจุดความแม่นยำต่ำ/กระโดดผิดปกติ ไม่ลากเส้นข้ามช่องว่าง (ACT-08)
- ไม่มี map tiles ใน v1 (ต้องเลือกผู้ให้บริการแผนที่ที่มี license ก่อน — PRD §8.1) → แสดงเส้นทางแบบ polyline บนพื้นเรียบเฉพาะเจ้าของ และตัดช่วงต้น/ท้าย 200 ม. เมื่อแชร์ (SAFE-04)
- แคลอรี่แสดงเป็นค่าประมาณเท่านั้น ไม่ใช้แข่งขัน

## คำถามที่ต้องให้เจ้าของตัดสิน (PRD §21.2)

1. ADR-002: local-first (A) หรือรอ backend เกม (B)
2. Repo/backend ของเกม Go Hunter อยู่ที่ไหน ใช้ auth อะไร
3. ผู้ให้บริการแผนที่ (มี license อยู่แล้ว หรือเลือก MapLibre + tiles เชิงพาณิชย์)
4. กีฬาที่เปิดใน pilot และอายุผู้ใช้ (ผู้ใหญ่เท่านั้นก่อน?)

## ADR-006 · แผนที่ + เส้นทาง (2026-12-04) — เจ้าของเลือกแล้ว

- **แผนที่: OpenStreetMap** (ไม่ใช้ Google Maps) — แสดงผลด้วย `flutter_map` (raster tiles, Dart ล้วน ทำงานบนแท็บเล็ต 32-bit และพรีวิวเว็บได้โดยไม่ต้องคอมไพล์ native) แทน MapLibre native; เปลี่ยนเป็น MapLibre/vector tiles ได้ภายหลังโดยไม่กระทบข้อมูล — ระหว่างต้นแบบใช้ tiles ของ OSM แบบใช้น้อย พร้อมข้อความ "© OpenStreetMap contributors" ตาม tile usage policy; ก่อนเปิดผู้ใช้จริงต้องเลือกผู้ให้บริการ tiles เชิงพาณิชย์หรือ host เอง (ห้ามดึง tiles ของ openstreetmap.org จำนวนมาก/แบบ offline)
- แอปอ่านประวัติเส้นทางจาก Google Maps Timeline ไม่ได้ → เส้นทางทั้งหมดมาจาก GPS ที่แอปบันทึกเอง
- **เฟส A (ในเครื่อง, สร้างแล้ว 2026-12-04):** บันทึกเส้นทางจากกิจกรรม, วิ่งตามเส้นทางแข่งกับ "เงา" สถิติตัวเอง, เช็กพอยต์/ออกนอกเส้นทาง (จอสั่น + สายรัดสั่น), ท้าเพื่อนด้วยไฟล์ .gpx/QR (ตัด 200 ม. แรก-ท้าย, ไม่ส่งข้อมูลสุขภาพ)
- **เฟส B (ต้องมี backend — ADR-002):** วิ่งพร้อมกันสด, ตำแหน่งเพื่อนสด (ต้องยินยอม), กลุ่ม, อันดับต่อเส้นทาง
- เฟส A ที่ยังไม่ทำ: สแกน QR (ต้องใช้กล้อง) — ตอนนี้แชร์/รับคำท้าด้วยไฟล์ .gpx ผ่าน LINE/แอปอื่น; เวลาในไฟล์เริ่ม 2000-01-01 เสมอ (ไม่เผยวัน/เวลาที่วิ่งจริง)
