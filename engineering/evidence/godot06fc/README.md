# أدلة06F-C

الأساس المقبول: `8ba087dd8310239e672f2c5e0baffd1a6b2fa4b7`.
قراءة النتائج والقيود في[التقرير](../../CARLOS_GODOT_06FC_REPORT.md).

- `review-06fb.md`: نسخة التقرير المستقل الذي قُرئ قبل التنفيذ.
- `baseline-90.json`: إعادة إنتاج انهيار الأساس المقبول،60Hz،90 يومًا.
- `baseline_harness.gd`: سكربت إعادة الإنتاج؛ يُشغّل على مصدر الأساس المقبول
  المعزول فقط. يضيف حفظ اليومين5 و30 إلى سكربت المراجع دون تغيير قرارات المحاكاة.
- `baseline-day5.carlos` و`baseline-day30.carlos`: الحفظان الناتجان، للقراءة فقط.
- `recovery-collapse-30.json`:30 يومًا جديدة من حفظ الانهيار نفسه.
- `recovery-90.json`:90 يومًا من عالم جديد بعد الإصلاح.
- `summary.json` و`analyze.py`: فروق نوافذ1 و7 و30 يومًا، ومؤشرات التسليم
  والوجبات والحفظ. شغّل `python engineering/evidence/godot06fc/analyze.py`.
- `SHA256SUMS.txt`: بصمات بايتات Git بنهاياتLF للأدلة ومصادر الإصلاح؛ لا تشمل
  حفظ المالك. قد تختلف بايتات ملفات النص المحلية علىWindows بسببCRLF؛ ملفات
  الحفظ الثنائية لا تخضع لتحويل السطور.

بصمة تقرير المراجع الأصلي:
`9dd848dafde6b97238e03d6acffe331a3891230258564192c1354f9d94c349ce`.
بصمة حزمة `Carlos-06F-B-8ba087d-Evidence.zip` الأصلية:
`344837a2835817390edbd5bc1c4dd661e8a2d661a28e040e9ebed9966dd81e6d`.

لإعادة فحوص النسخة الحالية من Godot4.7.2، معAPPDATA تجريبي معزول:

```text
--headless --fixed-fps 60 --path godot_game --script res://verify_economic_recovery.gd
--headless --fixed-fps 60 --path godot_game --script res://verify_economic_endurance.gd -- --30 --from-day=5 --output=user://saves/tests/collapse-30.json
--headless --fixed-fps 60 --path godot_game --script res://verify_economic_endurance.gd -- --output=user://saves/tests/fresh-90.json
```

`PASS` في اختبار التحمل يعني سلامة المحاسبة والملكية والحفظ ومنع التكرار؛
لا يعني اجتياز شرط استمرار النشاط. آخر الفترات ما زالت راكدة كما يوضح التقرير.
تحتوي ملفاتJSON على الحالات اليومية والأحداث الخام، فلا تعتمد على الإجماليات وحدها.
