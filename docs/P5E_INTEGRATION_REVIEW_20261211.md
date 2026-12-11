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

## P5E1 وP5E2 — نتيجة مثبتة نهائية
[CI 48879141133](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48879141133)، عند [c564d04](https://github.com/daboolgame123-creator/Carlos-RPG/commit/c564d04dccf9bd8e63f0c53de7caa3f83fcf6745)، SUCCESS 3/3 jobs.
| البوابة | الفحوص | job | artifact |
|---|---:|---|---|
| functional | 1119/1119 = 1011+71+5+32 | 150315733060 | [16572070396](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48879141133/artifacts/16572070396) |
| migration | 226/226 = 17×3 + 89 + 86 | 150315733794 | [16571223569](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48879141133/artifacts/16571223569) |
| live | 15/15 | 150315733328 | [16570188052](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48879141133/artifacts/16570188052) |
1360/1360 فحصًا جديدًا/معادًا (لا جمعها باعتبارها فحوصًا فريدة مع المراحل السابقة)، 25/25 سياسة السجل في كل job، 0 unexpected. 8/8 native forest routes، طريق آمن، مجموعة ثنائية وعودة دون مكافأة زائفة، قتال مباشر/reactive يفوزان بضرر 2/0، 130 XP ومكافآت مرة واحدة، 3 checkpoints exact وrenewal. 15/15 ترحيل exact من 3 رؤوس، 5 حالات fresh/full/wounded/unpaid/paid لكل رأس، hash المصدر محفوظ؛ verify_saves 86/86. لا حفظ مالك. 
انتقال الكهف: 32/32، stage_transitions=2 وdistinct_rendered_poses=2 في كل اتجاه، unique poses=4/3، visible_ms=1014.547/1200.673، max observed frame_ms=170.971/57.033 (في التشغيل الأول 136.592/40.245)، الحد الأدنى المرئي ثانية، توقف الإدخال والزمن، وجهة محملة وصحة وحفظ صحيح. [الأثر الأول functional 16570047964](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48878654980/artifacts/16570047964) استُرجع ZIP كاملًا وتحقق SHA256 مستقل ec4d134caf600ebba775d84f63e766d49d81d28de3b6736f400a4848f234e632؛ فُحصت الصور العشر فعليًا (ست انتقال، اثنتان ملاحقة، اثنتان مجموعة). ليست فيديو أو ضمان سلاسة على كل جهاز. 
| 1280×720 وcap60، ANGLE Microsoft Basic Render Driver، actual frame_post_draw | seam | forest combat |
|---|---:|---:|
| عينات | 292 | 260 |
| FPS متوسط | 60.037 | 59.991 |
| p95 ms | 17.30 | 17.399 |
| max ms | 18.314 | 26.236 |
| فوق 33.4ms | 0 | 0 |
| أجسام حية/engaged ذروة | 7/0 | 11/2 |
| مناطق محملة ذروة | 2 | 3 |
| ticks طلب تحميل | 2 | 1 |
| ticks خارج تحميل/overlap | 0/0 | 0/0 |
| draw calls mean | 62.26 | 67.31 |
| activation_max_ms | 1.757 | 1.387 |
السفر 669 وحدة من x1000 قبل prefetch إلى الغابة المحملة فعليًا، HP8. القتال 6 ضربات عادية، 13 ضرر موزع (7 كوبلن/6 ذئب)، تلقى 2، HP6، دون نقل الجسم أو تجميد المحاكاة. قياس حي قصير 552 interval، ليس benchmark hardware شاملًا. قيم monitor TIME_PROCESS الخام بلغت p95 44.875/198.155ms رغم أن draw intervals أقل؛ لا نعدها زمن CPU لكل إطار أو دليلًا على ميزانية أداء؛ احتفظنا بها في JSON للمراجعة. TIME_PHYSICS_PROCESS كذلك قراءات monitor وليست توقيتًا مستقلًا لكل tick. نؤجل مقارنة العتاد والتحميل/الرسم الطويل إلى P8/P10، وتحتاج تجربة المالك الحالية رصد الفواصل.
الدين الموروث: functional ObjectDB=10+9+3+3، migration=3+3+3+18+12، live=4؛ جميعها بصمة combat_audio ضمن حدود البوابة، لا تشخيص غير متوقع. لم نغير runtime عن P5D. النتائج السابقة P5D 401/401، P5B 8095/8095، P5C 242/242 و29/29، 42/42 انحدار و65227 فحص/عينة على شجرة المنتج نفسها؛ لم نعد جميعها في P5E لأن diff godot_game صفر، ولا ادعاء إعادة تشغيل جديدة لها.
## P5E3 — مرجع الخرائط
[P5_ENGINEERING_METRICS_20261211.md](P5_ENGINEERING_METRICS_20261211.md): قياسات مثبتة وتوصيات مؤقتة وديون ومراحل مقترحة للمعالجة. لا إنتاج خرائط أو دمج P4C-2.
## P5E4 — تصدير مرشح للمراجعة
[P5E_REVIEW_GUIDE_AR.md](P5E_REVIEW_GUIDE_AR.md). التصدير يُشترط عليه CI ناجح عند c564d04 وشجرة godot_game مطابقة لـP5D؛ نسخة stage خارج المستودع تغيّر فقط config/custom_user_dir_name إلى CarlosRPG-P5-Review (حفظ/تفضيلات منفصلة)، لا تحديث أو تثبيت. verify_saves على stage ثم تحقق exe الفعلي وstartup مرئي، مع ملفات sentinel اصطناعية في namespace العادي. لا إعلان حزمة صالحة حتى CI والـSHA. لا P6، انتظار المالك.

### بوابة التصدير الأولى: إيقاف صحيح ثم إصلاح بيئة الاختبار
- CI 48879840503: فشل تكرار اختبار الحفظ في staging (لم تُرفع نسخة). سبب مثبت في `verify_saves.gd`: يقرأ العينة التاريخية خارج جذر المشروع `res://../engineering/evidence/godot05/b_pending_work.carlos` ببصمة ثابتة، بينما نُسخ مجلد `godot_game` وحده. أعاد اختبار الحفظ الأصلي 86/86 في CI 48879141133. إصلاح المعبئ ينسخ العينة ذات SHA256 `ef6fbd60a8cf56ce79538bce47403023d4a9c238e375e8afd4a61dd5da52cb9c` إلى الموضع النسبي نفسه خارج جذر مشروع staging، دون تعديل الاختبار أو قواعد اللعبة أو تضمين العينة في الحزمة. تبقى بوابة 86/86 إلزامية.

- CI 48880293720: استعادة العينة صححت staging إلى 86/86 (جميع فئات الالتزامات). أُنتج executable ولكن smoke عاد exit=1 عند استخدام `--log-file user://...` ولم يُرفع؛ لم يحتفظ المعبئ السابق بسجل exe عند الفشل. التعديل التالي يعيد مسار log مطلقًا مطابقًا لتشغيل updater، ويحفظ stderr/stdout والسجل عند الفشل، ويتحقق بصورة مستقلة من إنشاء `logs/godot.log` الجديد عند تشغيل exe المرئي دون override؛ لا يزيل بوابة smoke أو sentinel. سبب exit=1 قيد الإثبات.

- فحص مصدر `verification.gd:18-20` كشف assertion صريحًا للاسم `CarlosRPG`، وهو متعارض عمدًا مع namespace المراجعة. أُضيف override في staging فقط لهذا التوقع الواحد ليطالب تحديدًا بـ`CarlosRPG-P5-Review` مع بقاء `use_custom_user_dir` وجميع فحوص الدخان الأخرى. يُفحص عكس الاستبدال لمطابقة النص الأصلي، ولا يُعدل أي ملف منتج في المستودع؛ يسجل BUILD الاستثناءين (إعداد namespace وتوقع اختبار الدخان). لا يُخفف اختبار العزل ولا يُحتسب نجاح قبل تشغيل exe.

## P5E4 — تسليم مرشح Windows مؤكد / بانتظار مراجعة المالك
- CI [48880628301](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48880628301) أثبت أن إخفاق smoke الوحيد هو `player data directory is not configured independently`، نتيجة توقع الاسم القديم. لا إخفاق في باقي رحلة smoke. لم تنشر تلك المحاولة حزمة.
- CI [48880781800](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48880781800)، job 150321446683، SUCCESS كامل عند `60a02c06db0a245626d62d64eeb953cec7a4f441`. تم التصدير الرسمي x86_64 embedded PCK بـGodot 4.7.2.stable.official.ed1daf0bf، لا تثبيت ولا استبدال.
- [الحزمة الوحيدة Carlos-P5-Windows-Review](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48880781800/artifacts/16571677160)، 40,998,326 bytes؛ SHA256 `cbb0fd4ab89b8f8a8fc9536562122f94a0aaa658559af875e0d0865b391081f1`. أُعيد تنزيلها بالكامل، مطابقة hash مستقل، ZIP CRC صحيح، أربع ملفات BUILD.json/EXE/SHA256SUMS.txt/README-AR.md. executable PE (MZ)، 111,378,136 bytes، SHA256 `b7969b023160f5622f10c47fc4ab42598573ca145e2dfba9aa0e2d82d926dcd7` مطابق BUILD والملف.
- [أثر التصدير](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48880781800/artifacts/16570209290) ZIP 17,960 bytes، SHA256 مستقل `7a47f440dfb3482a15756cdf3c1ac2afc9353cf39a5c7a17dff3d574acf0ab5b`. BUILD في الأثر والحزمة متطابق في القيم، game_tree `7c973b51c0b22df74ddd94972ae7a40f6d1b9f63`؛ 295 ملفًا متطابقًا وoverride اثنان في staging فقط: إعداد namespace، وتوقع الاسم الواحد في verifier. مستودع المنتج بلا تغيير. العينة التاريخية خارج جذر المشروع لم تُضمّن في الحزمة.
- staging verify_saves PASS 86/86، 9 ملفات حفظ اختبارية في `CarlosRPG-P5-Review/saves/tests`؛ actual EXE CARLOS_VERIFY PASS (movement, clock, 8 routines, finite trade, aimed input, equipment, loot, bridges, 4 regions, atlas, combat, round trip)، exit 0؛ startup عادي rendered 120 frames requested 960×540، exit 0، ANGLE Microsoft Basic Render Driver. أُنشئ default logs/godot.log داخل namespace المراجعة فعليًا، وبقيت ملفات sentinel الثلاثة في namespace المعتاد ببصماتها دون ملفات إضافية. عزل اختبار في CI، لا بيانات شخصية للمالك.
- تدقيق مستقل للأثر الكامل بعد CI: سجل الملف التنفيذي لا يتضمن رسائل cleanup النهائية؛ لذلك لا نعتمد على audit.json ذي reported_leaks=0 بوصفه غياب التحذيرات. قرأنا stdout/stderr معًا: smoke يحتوي على 3 ObjectDB، Node واحد بلا مسار، GDScript ref=1 وGDScriptNativeClass=1، resource الوحيد combat_audio.gd، رسالة get_path واحدة exact node.cpp:2431 و7 أسماء موروثة، بلا SCRIPT ERROR أو تشخيص زائد. startup العادي stderr فقط 3 ObjectDB و1 resource still in use عند الإغلاق؛ دون verbose لا يمكن تعيين المورد بشكل مستقل في تلك العينة. staging 12 ObjectDB من البصمة المعروفة. لا تعديل لمعالجة الدين الآن. توصية أدوات مستقبلية: توحيد stdout/stderr وترتيب التنظيف آليًا عند تدقيق exe، وعدم اعتبار غياب التحذير من log دليلاً كافيًا. 
- قيد الأداء: أعلى قفزة cave في التشغيل النهائي 170.971ms للدخول؛ لا ضمان على جهاز المالك؛ القياس الحي قصير. الرسومات مخبوزة، نظام العمق الجديد مثبت بالمختبر لا مطبق على الخرائط. لم يُختبر يد Xbox ماديًا أو على العتاد المستهدف. 
- [دليل تجربة المالك](P5E_REVIEW_GUIDE_AR.md): ابدأ لعبة جديدة في مجلد مستقل، لا updater. اختبر الحركة والملاحقة والقتال والممرات والحصان والكاميرا والكهف والحفظ. الحزمة artifact تبقى 30 يومًا حتى 2027-01-10 (بحسب metadata)، تنزيل نسخة محلية للاحتفاظ.
- **الحالة P5E review delivered / P5 acceptance pending. لا إغلاق P5، لا P6، لا دمج.** التزام التوثيق اللاحق لا يعيد بناء EXE، مرجع البناء أعلاه ثابت.
