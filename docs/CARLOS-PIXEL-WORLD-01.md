# CARLOS-PIXEL-WORLD-01 | تشغيل السطح المستقل

اعتماد مبدئي من المالك بعد المراجعة. الأساس `feature/carlos-pixel-ui-01` عند `c677613e126bb063fd92372f3874933e687a5bc3`. فرع الاستئناف `feature/carlos-pixel-world-01`.

## استئناف العمل على جهاز آخر

1. من نسخة المستودع استخدم `git fetch --depth=1 origin refs/heads/feature/carlos-pixel-world-01:refs/remotes/origin/feature/carlos-pixel-world-01` ثم `git switch --track origin/feature/carlos-pixel-world-01` عند أول استلام للفرع. يمكن أيضًا استنساخ الفرع مباشرة بأمر `git clone --depth 1 --single-branch --branch feature/carlos-pixel-world-01 https://github.com/daboolgame123-creator/Carlos-RPG.git`.
2. استخدم Godot 4.7.2 محليًا. عيّن متغير الجهاز `GODOT_EDITOR` إلى ملف المحرك التنفيذي، أو اجعل `Godot.exe` متاحًا عبر PATH. يدعم المشغّل أيضًا نسخة في `tools/godot/Godot.exe` والاسم الرسمي لنسخة Windows في مجلد Downloads. يكفي المحرك لتشغيل المصدر. يحتاج أول استيراد إلى وقت وقد يعيد المحرك كتابة بيانات استيراد وتوليد ملفات UID، فراجع حالة Git قبل إضافة تغييراتك.
3. افتح [Play Carlos Pixel World.cmd](../Play%20Carlos%20Pixel%20World.cmd) من جذر المشروع، أو افتح [مشروع Godot](../godot_game/project.godot) ثم [مشهد السطح](../godot_game/world_blockout/surface.tscn) واضغط F6. يشغّل F5 في المحرر العالم البكسلي الأصلي عبر `game.tscn`. يحتفظ السطح بحفظه في `user://saves/surface-blockout`.
4. عند الحاجة للمراجع، أنشئ `references/world-authoring/` وانسخ المقاطع يدويًا من الجهاز السابق. يتجاهل Git المجلد كله. تشغيل العالم مستقل عن هذه الملفات.

استخدم الأسهم أو WASD، وShift للركض، وعجلة الفأرة للتقريب وHome لإعادته. افتح الأطلس بـ M أو Tab. يتيح زر وضع التطوير جولة سريعة بالمفاتيح 1–4 والانتقال من الأطلس.

## ما تحقق محليًا

أضفنا مشغّلًا منفصلًا وقاعدة استثناء المراجع. يستخدم المشغّل مسارًا نسبيًا من موقعه. تحققنا من مطابقة ملفات اللعبة والتخطيط للأساس. يعرض السطح هندسة أولية بمقاس 75,000 × 75,000 وحدة في خمسة أقاليم و149 معلمًا.

| الفحص | نتيجة جلسة Windows المحلية |
|---|---|
| مشغّل سطح المكتب | إقلاع مستقل ناجح على النسخة الفعلية بوضع headless |
| [السطح](../godot_game/world_blockout/verify_surface.gd) | 3,144 فحصًا ناجحًا، 1,369 جزءًا، 249,153 وحدة عبور فعلي للطرق. يعتمد natural_07 وfarm_15 نقطتي وصول على الضفة |
| [الاستطلاع](../godot_game/world_blockout/verify_survey.gd) | 74 فحصًا ناجحًا بجلسة مستقلة شملت التقريب والتصادم. اجتياز 210,149 وحدة، ذروة 11 جزءًا، 486 تحميلًا و480 تفريغًا وصفر توقف لانتظار الأجزاء |
| الرسم | على GeForce 820M عبر ANGLE بدقة 1280 × 720، عينة 180 إطارًا أثناء الحركة. الوسيط 16.66 مللي ثانية والمئين 95 يساوي 18.01 مللي ثانية |

أجريت فحوص الفيزياء واللقطات على نسخة اختبار محلية من ملفات اللعبة نفسها. أخفقت ثلاثة تحققات للبوابة والحفظ عند مشاركة الاختبارين مجلد الحفظ. نجح الاستطلاع كاملًا عند عزله. لإعادة الفحص استخدم مجلدَي APPDATA وLOCALAPPDATA مؤقتين جديدين لكل اختبار، مع `CARLOS_BLOCKOUT_TEST=1` داخل جلسة الاختبار فقط، ثم شغّل Godot بوسائط `--headless --path godot_game --fixed-fps 60 --script res://world_blockout/verify_surface.gd` وبدّل اسم الملف إلى `verify_survey.gd` في الجلسة الثانية.

يظهر قصّ في عنوان الأطلس وتذييله العربي عند دقة الالتقاط. تبقى هذه الملاحظة مفتوحة. قياسات الأداء تخص جلسة قصيرة على الجهاز المذكور.

[عين السنديان](evidence/carlos-pixel-world-01/01-oak-spawn.png) · [الجسر](evidence/carlos-pixel-world-01/02-river-crossing.png) · [الأطلس](evidence/carlos-pixel-world-01/03-world-atlas.png)
