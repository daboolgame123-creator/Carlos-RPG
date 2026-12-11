# Carlos RPG — P4A: تدقيق أولي للمشروع القائم

11 ديسمبر 2026. **P4 مفتوحة؛ هذا تدقيق قراءة فقط، وليس إثباتًا فنيًا أو إغلاقًا للمرحلة.** مرجع التصميم المعتمد [GDD 0.21](GDD.md) وخارطة [0.21](DEVELOPMENT_ROADMAP.md).

## أساس التدقيق
- فرع Godot المعني: `feature/godot-world-02c2-balance` عند [1c1f528e04ca244f110f9a965684636d215f7b11](https://github.com/daboolgame123-creator/Carlos-RPG/commit/1c1f528e04ca244f110f9a965684636d215f7b11) (10 ديسمبر). أظهر فحص المقارنة أنه يتقدم فرع combat-feel عند 46736276f817e88eba9d7c0bb5f2cb45a19580a2 بـ193 التزامًا، دون تأخر عنه. فرع التوثيق مبني على فرع pixel السابق وليس مصدرًا لشفرة Godot الأحدث.
- آخر تشغيل تشخيصي E2B مثبت على b374c5d4f9528eae8067992272c01744704281b8، [CI 48576070341](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48576070341) مكتمل وناجح؛ تقريره يسجل 1019/1019 فحصًا تشخيصيًا. مقارنة هذا الرأس مع رأس التدقيق: 4 التزامات إضافية، تغييرات في وثيقتين فقط، بلا تغيير في ملفات المنتج. لم تُرجع استعلامات push/pull_request تشغيل CI على رأس التدقيق نفسه.
- [E2A](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48574199014) عند 3c464dc41e22561ab608925b41466a29e1dd581f مكتمل وناجح؛ توثق الخارطة القديمة 3450/3450 موجهًا و42/42 انحدارًا و15/15 حفظًا قديمًا و2/2 حفظ بحث فعلي. هذه أرقام التقارير السابقة وليست اختبارات جديدة أو إعادة فحص سجلاتها كلها.

## نتائج قراءة الشفرة (تصنيف أولي)
روابط الملفات مثبتة على رأس التدقيق، لا الفرع المتحرك.

| النظام | الدليل | التصنيف |
| --- | --- | --- |
| الأسلحة والملكية | [weapons.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/weapons.gd)، [armory.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/armory.gd) | يحتفظ بفصل العائلة عن التعريف والملكية؛ خمس عائلات. يحتاج توسعة الوزن والخصائص والمعدات. المعرف axe التاريخي يشير للمطرقة؛ لا يعاد استخدامه للفأس الجديدة دون تصميم توافق. |
| القتال والموارد | [combat.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/combat.gd) | أساس قائم للمقذوفات والمراحل والدفاع والموارد؛ يحتاج تدقيق عقود القتال العامة، وعدم إعادة كتابة بلا دليل. |
| الزخم | [combat_momentum.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/combat_momentum.gd) | enabled=false افتراضيًا في الكلاس؛ نظام تجريبي موجود. اعتماد الزخم تصميميًا في GDD لا يعني تغيير الشفرة بعد. التكييف مع الحفظ والموارد مطلوب. |
| اختلال التوازن | [goblin_poise.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/goblin_poise.gd) | نموذج خاص بالكوبلن مع بناء/اختلال/مقاومة؛ يفيد كأساس للدراسة، ليس نظامًا عامًا مثبتًا. |
| تقدم الشخصية | [progression.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/progression.gd) | أربعة خصائص حاليًا: strength/vitality/agility/endurance؛ خبرة وإتقان ورفع خصائص. تكييف إلى الخمس بإضافة الذكاء وتوافق البيانات القديمة؛ لا اعتماد تلقائي للأرقام القديمة. |
| التحكم والتصويب | [game.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/game.gd) | وحدات تصويب مستقل ويد تحكم وتخصيص وقوائم موجودة؛ يحتفظ بها ويعاد التحقق أثناء التكييف. |
| الحصان | [mount.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/mount.gd) | ركوب وشراء وتتبع ومسارات؛ تكييف الاستدعاء والتحمل المستقل وقيود المناطق وفق GDD. |
| الحفظ | [save_store.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/save_store.gd)، [save_codec.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/save_codec.gd)، [snapshot.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/snapshot.gd) | ملف أساسي واحتياطي وملفات مرحلية وتحقق من المحتوى والبنية؛ حفظ آلي في game.gd. يحتفظ بالأساس وتدقق حدود الانقطاع والترحيل وعزل الشخصيات، ولا تفترض سلامة كل حالة بلا اختبار. |
| العالم والتنقل | [region_stream.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/region_stream.gd) | خمس مناطق سطحية وتحميل ديناميكي ومداخل وحواجز تحميل واستعادة؛ قابل لإعادة الاستخدام. |
| دورة المخلوقات | [monster_lifecycle.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/monster_lifecycle.gd) | تجدد قائم بقيمة 12 ساعة عالمية وحدود قرب واستثناء الحارس؛ تكييف حسب النوع والمنطقة والهيجان. |
| الزمن والهوية الفنية | [world_clock.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/world_clock.gd)، [project.godot](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/project.godot) | زمن وإضاءة ليلية متدرجة؛ GL Compatibility، 640×360 داخليًا، nearest filtering. ليست هذه الإعدادات دليلًا على جودة البكسل شبه الواقعي أو الأداء. |

هذه قراءة أولية لملفات مختارة، لا حصر لكل الوظائف. السحر العام والمقاومات والتعزيزات والعملتان والحقيبة المتكاملة والهيجان والملاحة العامة تبقى موضوع تدقيق تفصيلي؛ لا يصنف غيابها عن العينات كغياب مثبت من المشروع كله.

## عيوب قائمة بالأدلة السابقة
- [E2B](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/docs/WORLD-02C2E2B-PURSUIT-DIAGNOSIS.md): فقد اشتباك في 3/3 حالات حجب أثناء تعافي العدو رغم ذاكرة صالحة، وعائق طويل تسبب في عدم عودة ذئب وكوبلن خلال 240 خطوة (201/199 انعكاسًا). النجاح التشخيصي يثبت إعادة إنتاج العيب لا إصلاحه.
- Rect42: 74 اصطدامًا بجسم الكوبلن، صفر تضاريس؛ الالتفاف الجانبي نجح خلال 18 خطوة من بدايته. لا مبرر لحذف تصادم الوحوش بناء على تلك الحالة.
- ملاحظات التقرير المرئية: تداخل الأجسام، عمق الأشجار، HUD، الحد الأسود. لم تُعاين الصور أو الفيديو بصورة مستقلة في هذه الدفعة. لا تُعتبر العينة السابقة إثباتًا فنيًا للاتجاه الجديد.

## تعارض المراجع
[AGENTS.md](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/AGENTS.md)، [godot_game/AGENTS.md](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/godot_game/AGENTS.md) و[خارطة Godot السابقة](https://github.com/daboolgame123-creator/Carlos-RPG/blob/1c1f528e04ca244f110f9a965684636d215f7b11/docs/GODOT-DEVELOPMENT-ROADMAP.md) توجّه إلى خطة 10 ديسمبر وتعتبر قرار الزخم والسحر وأنواع الضرر مفتوحًا. القرارات التصميمية الأحدث معتمدة في GDD 0.21، لكن لم تدمج الوثائق في فرع اللعبة. لا تمح الأدلة القديمة. يُنسق توحيد الإحالات على الفرع الصحيح بإذن المالك وفق بروتوكول التوثيق، قبل التنفيذ.

## الاستئناف داخل P4
1. استكمال جرد الشفرة والتوافق التفصيلي، وخاصة الحفظ والترحيل والاقتصاد القديم وعقود القتال والملاحة وواجهة التحكم. ربط E2C المفتوحة بمختبر P5/P6 دون تكرار التشخيص أو بدء الإصلاح خارج نطاق P4.
2. إثبات فني صغير على Godot مع الإضاءة والعمق والشفافية والأنميشن والصوت، واختبار تشغيل وأداء موثق. لا تغيير محرك قبل دليل وموافقة المالك. لا إنتاج مناطق جديدة الآن.
3. تقرير الفجوات النهائي والبوابة. لا انتقال إلى P5 قبل قبول P4.

لم تشغّل هذه الدفعة Godot أو CI جديدًا أو اختبارًا بصريًا/أدائيًا، ولم تعدّل أي شفرة أو تدمج فروعًا. لا يترتب عليها اعتماد فني أو إغلاق P4.
