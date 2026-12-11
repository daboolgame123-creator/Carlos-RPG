# P5E — تكامل المرحلة الخامسة / نقطة الاستئناف
المالك اعتمد P5D عند [3dff17f](https://github.com/daboolgame123-creator/Carlos-RPG/commit/3dff17f64d37aa833708b12ecb241098c8d5171a). فرع مستقل feature/godot-p5e-review. لا دمج، لا P6، لا إعلان إغلاق P5 قبل تجربة المالك. لا تعديل الخرائط أو القتال أو الحفظ أو الأصول. رأس المنتج مطابق لـP5D.
## P5E1/P5E2 — بوابات مرشحة
- إعادة استخدام verify_forest_pursuit_e2 (8 مسارات أصلية، rendered) وverify_group_canonical (طريق، دخول/انسحاب، قتالان ومكافآت وحفظ، rendered pair) وverify_cave_loading (E الفعلي، مرحلتا animation، حجب الإدخال والزمن، استعداد المورد/عرض الوجهة، دخول وخروج كاملان). لا تغيير للعينات القديمة.
- إعادة توليد 3×5 حفظ حقيقي من الالتزامات ee14e13/e6e2ee5/348b7f8 بالاختبار التاريخي نفسه؛ 15 استعادة exact، فحص hash قبل/بعد، عزل APPDATA/LOCALAPPDATA، لا بيانات مالك. حفظ وترحيل P5B/C السابقة يبقى كما هو.
- اختبار جديد حي: Engine process/physics طبيعيان، نافذة 1280×720 و60fps cap، دون fixed-fps، قياس wall-clock frame_post_draw وTIME_PROCESS/TIME_PHYSICS_PROCESS وdraw calls وlive/engaged/stream/overlap ووقت mount؛ مشي عبر oak/forest واشتباك زوج الغابة الأصلي. لا تعطيل AI أو HP أو teleport بعد البداية المضبوطة. أداء runner وليس أداء الأجهزة المستهدفة.
- سياسة سجل P5A نفسها، سقوف موروثة مثبتة من CI 48574199014 لكل من migration/group/forest؛ لا تجاهل تشخيص مجهول. 
الحالة: نتائج معلقة حتى CI. بعد تحققها وثّق المقاييس من P5A-D، وديون التقنية والفن؛ أعد بوابات الحفظ المتأثرة، ثم تصدير Windows من نسخة staging مع namespace حفظ منفصل، تحقق actual exported exe وملف hash ودليل تجربة. لا installer ولا overwrite لنسخة المستخدم. توقف للمراجعة.

[CI 48878654980](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48878654980)، job 150314032087: فشل السكربت الحي قبل القياس لعدم استنتاج نوع initial_hp من Node. إصلاح int صريح. بداية seam نُقلت إلى x=1000 قبل prefetch forest (1536-520=1016)، لا تغيير منتج. أضيفت إعادة verify_saves الصريحة 86/86 إلى بوابة الترحيل دون تغيير الاختبار التاريخي.

[CI 48878862794](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48878862794) فشل parser PowerShell بسبب إدراج regex النصي غير الصحيح في بوابة جديدة، قبل أي فحص. أصلحنا سطر قراءة marker، لا تغيير المنتج أو الاختبارات القديمة. التشغيل الأول أثبت functional 1119/1119 (1011 forest، 71 group، 5 visual group، 32 cave)، migration 140/140 (17×3 +89)، 15/15 parity ومطابقة hash المصدر. لا تُعد نتائج التشغيل الثاني نجاحًا.

[CI 48878994784](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48878994784) كشف تكرار ذيل runner عند إدراج النص. أعدنا إنشاء الملف من النسخة التي اجتازت functional/migration (1117de3)، بإدراجين محددين حرفيين ومراجعة عدد الدوال والأسطر. لا تغيير المنتج، ولا يُحتسب CI الفاشل نجاحًا.
