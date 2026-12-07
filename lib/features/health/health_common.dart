const _thaiMonths = ['ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'];

/// 25 พ.ย.
String thaiShortDate(DateTime d) => '${d.day} ${_thaiMonths[d.month - 1]}';

/// "อัปเดต 2 นาทีที่แล้ว"
String updatedAgo(DateTime? t, {DateTime? now}) {
  if (t == null) return 'ยังไม่เคยซิงก์';
  final diff = (now ?? DateTime.now()).difference(t);
  if (diff.inMinutes < 1) return 'อัปเดตเมื่อสักครู่';
  if (diff.inMinutes < 60) return 'อัปเดต ${diff.inMinutes} นาทีที่แล้ว';
  if (diff.inHours < 24) return 'อัปเดต ${diff.inHours} ชั่วโมงที่แล้ว';
  return 'อัปเดต ${diff.inDays} วันที่แล้ว';
}

/// 430 นาที → "7:10"
String hoursColon(int minutes) => '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}';
