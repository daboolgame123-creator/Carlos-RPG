# Carlos-RPG

## تجربة اللعبة البكسلية — PIXEL-03

من جذر المستودع: `python pixel_game/run.py`، ثم «لعبة جديدة» واختيار الفئة.
يفتح متصفحًا محليًا؛ الحركة بالأسهم أو `W A S D`، والإيقاف بـ`Esc`.
[دليل التشغيل](pixel_game/README.md) · [الرؤية وخارطة التطوير](engineering/PIXEL_RPG_VISION.md) ·
[أدلة التحقق والقيود](engineering/PIXEL_01_REPORT.md).

يتقدم الزمن ويتصرف السكان عبر المحرك، مع ليل ونهار وسفر فعلي بين المواقع.
اقترب واضغط `E` للمعلومات، واختر طريقًا أو اضغط `F` عند الحافة للسفر. تتحكم
بالسرعة والإيقاف من اللوحة الجانبية. [تقرير PIXEL-03](engineering/PIXEL_03_REPORT.md).

محرك محاكاة عالم كارلوس (Python + SQLite) يُطوّر في فروع مستقلة، ولا يحتوي الفرع `main` بالضرورة على نسخة المحرك النشطة.

## خطط هندسية — 10 نوفمبر 2026

- [فهرس خطتي الترحيل وتحسين CI/CD](engineering/INDEX.md)
- [خطة ترحيل ملفات SQLite والحفظ بين Schema/Rules](engineering/SAVE_MIGRATION_PLAN.md)
- [خطة تحسين GitHub Actions والأداء والاختبارات](engineering/CI_PERFORMANCE_PLAN.md)

**حالة الخطتين: PLAN_ONLY — لم يبدأ تنفيذهما.** مرجع الإغلاق التقني السابق: PLAY-47 على `feature/play47-npc-economic-endurance-20261109`، commit `38ef0049478e4d62fd465dadc7c1eaf406b9b4d2`، Schema 42 / Rules 57. بوابة `P0_PRODUCTION_NOT_APPROVED` ما زالت مفتوحة. لا تغيير في `main` ولا استيراد للقصة الأصلية.

للتطوير، اقرأ [تعليمات الوكلاء](AGENTS.md) و[بروتوكول المحرك](simulation/AGENTS.md) قبل تغيير أي ملف.
