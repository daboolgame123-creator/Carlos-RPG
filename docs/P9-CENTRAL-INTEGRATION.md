# P9 — سياسة التكامل المركزي ونقطة الاستئناف

## سياسة التطوير

`integration/godot-p9-central` أساس تطوير P9. تبدأ كل دفعة من آخر رأس مركزي راجعته الإدارة، وتعود عبر طلب دمج إليه بعد نجاح البوابات ومراجعة التغييرات. بعد تسليم التأسيس، تضبط الإدارة حماية الفرع من الدفع المباشر والإجباري. يبقى `main` خارج نطاق هذه المصالحة.

- تُخصص `feature/...` للعمل القابل للتكامل، و`experiment/...` للمختبرات المعزولة، و`docs/...` للقرارات الحديثة. قبول المختبر لا يجيز تعميمه، وتصل الوثائق إلى المركز انتقائيًا بعد اعتمادها. يُحفظ تاريخ الفروع السابقة.
- تبقى مصادر Blender في [مستودع الإنتاج الفني](https://github.com/daboolgame123-creator/Carlos-RPG-Art-Production/commit/4693f16ea2ef55ab7e396464a66249ba9b3e2c6d). يُنقل أصل تشغيل معتمد فقط مع المصدر والبصمة والترخيص والمراسي والمصادمات المطلوبة.
- تُحمى مشاهد التأليف والحفظ والقوالب المحلية للمالك بالعمل في Worktree مستقل، وفحص الفرق والبصمات قبل أي تعديل معتمد فيها. تُعزل بيانات الاختبارات عن حفظ المالك.
- يسجل تسليم كل دفعة أساسها ورأسها وقرار المالك وروابط CI وأسماء الاختبارات المتخطاة وأسبابها وحالة القبول الفني والهندسي ونقطة الاستئناف. تُبنى نسخة Windows عندما تؤدي البوابة إلى عينة ذات قيمة لعب قابلة للتجربة.

## نقطة الاستئناف بعد ABC

تبدأ السلسلة من `c77d44cb1f7c0fee058c7bd6b8731095dc07c2d4`، رأس Village Integration 01R بعد PR #222. أُدخل تحسين أداء القرية `a9c932042c5c5f2a2be10db54b30dd4301e04ec4` مرة واحدة. تضبط وثائق `815f6c78a2c0531e52ac6921a2c89274e8a636c6` العقود المنقولة انتقائيًا، وتضبط خلاصة `2efb3d322015417081884e7f84559e89eb7bd329` الهوية الناعمة وزاوية 40° المرحلية والخطة الستية. [CI لأساس 01R](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/51981119211) · [CI لتحسين الأداء الأصلي](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/50699617518) · [CI الفرع المركزي](https://github.com/daboolgame123-creator/Carlos-RPG/actions/workflows/godot-p9-adventure.yml?query=branch%3Aintegration%2Fgodot-p9-central)

اعتمدت الإدارة ABC عند `3f37a2749275ed4eca3ad6eba667145a84d2c83d` أساسًا لدفعة D/E. نموذج التجول في `surface.gd` ومسار اللعب والحفظ في `game.gd` مساران منفصلان حاليًا. وصل عينة لعب محدودة بينهما يتطلب تكليفًا لاحقًا. [الخطة الستية](P9-REFERENCE-REVIEW-20261227.md#خطة-العمل-الستية) · [خارطة التطوير](DEVELOPMENT_ROADMAP.md)

## إغلاق المصالحة بعد D/E

أجازت الإدارة إدماج الرأس `ed71fa33ddd97435caa7f0ac490a09d2cd307036` قبولًا هندسيًا مشروطًا. اجتاز المختبر المعزول الملاحة 111/111 وإزاحة القتال 224/224. نجحت حزمة الزخم الافتراضي 10/10 وبوابة المغامرة التراكمية. تستمر البوابات عند الدفع إلى المركز وعلى رؤوس الدمج التجريبية لطلبات الدمج الموجهة إليه. [أدلة D/E المعتمدة](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/52020245852) · [بوابة المغامرة المعتمدة](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/52020245909)

بوابات الحماية هي `Windows / elevation` و`Windows / default` و`windows-adventure`. تُراجع تغييرات المركز عبر طلب دمج بموافقة واحدة على الأقل بعد آخر تحديث للمحتوى، مع نجاح البوابات على أساس مركزي حديث ومنع الحذف والدفع القسري. تعمل `Windows / historical` و`Windows / probes` في وظيفتين مستقلتين، وتظل النتائج الخام مرفقة. [تشغيلات الارتفاعات والعقود على المركز](https://github.com/daboolgame123-creator/Carlos-RPG/actions/workflows/godot-p9-recon-de.yml?query=branch%3Aintegration%2Fgodot-p9-central) · [تشغيلات المغامرة على المركز](https://github.com/daboolgame123-creator/Carlos-RPG/actions/workflows/godot-p9-adventure.yml?query=branch%3Aintegration%2Fgodot-p9-central)

**P9-DEBT-001 — عقد `optional-momentum` التاريخي.** أعاد `verify_combat_momentum.gd` رمز خروج 1 بعد 1,199 فحصًا على أساس ABC والرأس المعتمد لـD/E، مع إخفاق `default timer HUD only` و`original timer restored`. الأثر المثبت هو عرض واجهة المؤقت التاريخي في البداية وعند العودة إليه ضمن اختبار تبديل النمط في المحرر مع `CARLOS_LEGACY_TIMER_TEST=1`. يظل العقد التاريخي صارمًا وتبقى نتيجته حمراء. تغطي حزمة الزخم الافتراضي المستقلة نمط المنتج بـ`CARLOS_LEGACY_TIMER_TEST=0`. وأثبت التشخيص تطابق إخفاقات الاختبارات التاريخية الثمانية عند تشغيلها بالسياسة الافتراضية. يبقى إصلاح العقد ومراجعة التبديل التاريخي لدفعة اختبار قتال مخصصة. [الإخفاق الموروث على الرأسين](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/52020245852/job/160842684395) · [التشخيص](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/52020245852/job/160842684733)
