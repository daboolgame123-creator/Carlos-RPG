# PIXEL-07C — إصلاح توافق الاختبارات

2 ديسمبر 2026. وكيل واحد. التصنيف `CHAT_EXECUTABLE`.
الفرع `fix/pixel07-compatibility` من
`9e9b8e250bf0edfd3e618aa7e2c26792c8fd5933`، دون دمج.
الحالة `LOCAL_TARGETED_PASS / CI_NOT_VERIFIED`؛ لا إغلاق مرحلة أو اعتماد P0.

## السبب والعقد

فشل [فحص احتياجات اللاعب على الأساس](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46907268130)
في `verify_player_needs_compatibility.py` قبل إنشاء الحفظ التاريخي، لأن شرط
المرشح وتقرير النتيجة بقيا عند Schema49/Rules78. العقد الحالي في
`simulation/tests/release_contract.py` هو **50/80**، مطابق لـ`domain.py`
ولـ[تقرير PIXEL-07B](PIXEL_07_REPAIR_REPORT.md): أضاف07 البنية50 والقواعد79،
ثم غيّر07B رد الوحوش إلىRules80. لا تغيير جديد في Schema أوRules هنا.

[سياسة التوافق](../simulation/docs/SAVE_COMPATIBILITY_POLICY.md) و
[خطة الترحيل](SAVE_MIGRATION_PLAN.md) تلزمان رفض الحفظ غير المتوافق دون تغيير
المصدر، والتحقق بقارئه التاريخي. الحفظ الدائم والترحيل خارج نطاق هذا الإصلاح.

## التغيير وشروط القبول

تحديث توقع المرشح الصريح إلى50/80، وإظهار الإصدار الفعلي في JSON بعد التحقق
منه. يبقى توقع الإصدار مستقلًا عن قيم المحرك، وليس مقارنة ذاتية تجتاز أي رقم.
مصدرWEB-03 ثابت عند45/71 والالتزام
`985977b42fb41e4f56e751c70ef8cd3495c7f503`، مع رفض مصدر مختلف أو معدل.
لم تتغير خطوات إنشاء عالم حقيقي بأكل وسفر معلق، ورفضه عبر`load` و`verify`
بـ`UnsupportedVersion`، ومقارنةSHA-256، وإعادة فتحه بالقارئ الأصلي مع فحص
سلامةSQLite والمفاتيح الخارجية وتطابق كامل الحالة. لا تعطيل اختبار أو تغيير محرك.

أضيفت9حالات انحدار تشغّل السكربت نفسه: نجاح الرفض الحقيقي وإعادة الفتح،
ورفض49/78 و50/79 و51/80 و50/81 كإصدار مرشح، ورفضSHA مختلف أو مصدر تاريخي
معدل، وكشف قبول الحفظ القديم صامتًا عبر كل من`load` و`verify` على حدة.
يستخدم الاختبار نسخةGit محلية مؤقتة من المصدر؛ لا شبكة أو حفظ لاعب حقيقي.

## الأدلة المحلية

البيئة Windows، Python **3.14.1**، pytest **9.2.0** من أدوات الاختبار المحلية.
ليس هذا إثبات تشغيل محلي لـ3.10/3.13؛ نتائجهما على SHA الجديد تبقى غير متحققة.
أُعيد إنتاج العطل قبل الإصلاح: **3 failed, 5 passed** في النسخة الأولى من
اختبارات الانحدار، بسبب رفض50/80 وقبول توقع49/78 ومنع الوصول لفحص القبول الصامت.

بعد الإصلاح: **44 passed in 64.02s** للحزمة التالية، مع ملفات مؤقتة معزولة
داخل`.pixel-qa/` وتعطيل مخبأpytest فقط، دون تعطيل أي اختبار:

```text
python -m pytest -q -p no:cacheprovider --basetemp=.pixel-qa/pixel07c-targeted --tb=short
  simulation/tests/test_player_needs_compatibility_probe.py
  simulation/tests/test_play48_frozen_save_contract.py
  simulation/tests/test_play48x_version_transition_gate.py
  simulation/tests/test_player_needs_store.py
  simulation/tests/test_knowledge_compatibility.py
```

تشمل الحزمة11مصدر حفظ أصليًا، ومنها49/78 و50/79: رفض دون تغيير الملف
ثم إعادة قراءة الحالة بقارئ المصدر. بقيت جميع الشواهد التاريخية كما هي.

نجح أيضًا تشغيلCLI الفعلي للسكربت مع نسخةWEB-03 المؤقتة:

```json
{"candidate_version":[50,80],"source_version":[45,71],"source_revision":126,"source_time":130,"source_sha256":"6e2a8f779a74e6870b5d25e4ce9fc5762fe23c07c4ac685def75d9bd80942972","genuine_player_meals":1,"source_travel_pending":true,"original_reader_reopened":true,"migration":false,"status":"AUTHENTIC_WEB03_SAVE_REJECTED_UNCHANGED"}
```

مراجعة ذاتية فقط؛ `EXTERNAL_REVIEW_DEFERRED_BY_OWNER` و
`P0_PRODUCTION_NOT_APPROVED` باقيان. يُطلبCI عبرPR مسودة إلى
`feature/carlos-pixel-rpg`؛ تُسلّم روابط التشغيل دون مراقبة متكررة أو ادعاء نجاحه.
