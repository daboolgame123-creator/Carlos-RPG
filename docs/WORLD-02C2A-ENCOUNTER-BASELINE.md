# WORLD-02C2A — قياس أساس المواجهات

10 ديسمبر 2026. حالة: تحليل خط أساس موثق؛ لا تعديل للمنتج ولا ادعاء قبول بشري. المالك وافق على بدء 02C2. الفرع المستقل مشتق من ee14e133820dc4475a16cd3885e79a02eb1b77e7، مع نقل توثيق 02C1 الأحدث وحده. لا دمج.

## الدليل والطريقة

[تشغيل Windows النهائي 48508001554، job 149018715970](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48508001554/job/149018715970). السجل يؤكد CARLOS_FINAL_WORLD_REGRESSION PASS suites=42 commit=ee14e133820dc4475a16cd3885e79a02eb1b77e7، game_tree=f4f033f6b6e45b9f5105710365c3ff47857ab8e2. استخرجت JSON من السجل نفسه، لا إعادة تشغيل بلا حاجة. verify_integrated_spacing.gd: 802 فحصًا بلا أخطاء؛ verify_combat_balance.gd: 523 بلا أخطاء. هذه فحوص عقود وقياسات لا بوابة قبول للصعوبة.

50 مواجهة مفردة (5 أسلحة × 5 أنواع × سياستين)، 12 قوسًا من 240px، 6 تشكيلات قوس، 6 بناءات/سياسات للزعيم ضمن 13 سطر cave encounters (ثلاثة سجلات برج مكررة من مراحل نفس التشغيل؛ لا تعدها تجارب مستقلة). محاكاة ثابتة 60Hz وليست زمن حائط. عينات spacing تبدأ في ساحة معزولة داخل مدى ملائم لكل سلاح، 8 HP وتحمل محدود، طلب هجوم كل ست خطوات، بلا دفاع أو Q، ولا منح حصانة؛ منح أسلحة أساسية للـfixture فقط، لا تجربة اقتصاد. القوس القريب يبدأ 75px. سجلات القتال الطبيعي في الهضبة والكهف لها طرق ومواقع مختلفة. لا مقارنة مطلقة للأزمنة عبر المسافات أو تعميم على مهارة بشرية.

## مصفوفة المواجهات الفردية

| weapon | enemy | policy | seconds | contacts | damage received | tell starts | min stamina | enemy HP |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| sword | wolf | stationary | 0.833 | 3 | 1 | 1 | 76.000 | 0 |
| sword | wolf | retreat | 0.833 | 3 | 0 | 0 | 76.000 | 0 |
| sword | slime | stationary | 0.433 | 2 | 0 | 1 | 84.000 | 0 |
| sword | slime | retreat | 0.433 | 2 | 0 | 0 | 84.000 | 0 |
| sword | bear | stationary | 1.533 | 5 | 2 | 1 | 60.000 | 0 |
| sword | bear | retreat | 1.533 | 5 | 2 | 1 | 60.000 | 0 |
| sword | armored | stationary | 1.933 | 6 | 2 | 2 | 52.000 | 0 |
| sword | armored | retreat | 1.933 | 6 | 2 | 1 | 52.000 | 0 |
| sword | goblin | stationary | 0.833 | 3 | 0 | 1 | 76.000 | 0 |
| sword | goblin | retreat | 0.833 | 3 | 0 | 1 | 76.000 | 0 |
| axe | wolf | stationary | 0.733 | 2 | 1 | 1 | 72.000 | 0 |
| axe | wolf | retreat | 0.733 | 2 | 0 | 1 | 72.000 | 0 |
| axe | slime | stationary | 0.733 | 2 | 1 | 1 | 72.000 | 0 |
| axe | slime | retreat | 0.733 | 2 | 0 | 0 | 72.000 | 0 |
| axe | bear | stationary | 1.517 | 3 | 2 | 1 | 66.333 | 0 |
| axe | bear | retreat | 1.517 | 3 | 2 | 1 | 66.333 | 0 |
| axe | armored | stationary | 2.817 | 5 | 4 | 2 | 44.667 | 0 |
| axe | armored | retreat | 2.817 | 4 | 4 | 2 | 44.667 | 0 |
| axe | goblin | stationary | 0.733 | 2 | 1 | 1 | 72.000 | 0 |
| axe | goblin | retreat | 2.817 | 3 | 2 | 2 | 44.667 | 0 |
| spear | wolf | stationary | 1.133 | 3 | 1 | 1 | 73.333 | 0 |
| spear | wolf | retreat | 1.133 | 3 | 0 | 0 | 73.333 | 0 |
| spear | slime | stationary | 0.483 | 2 | 0 | 0 | 80.000 | 0 |
| spear | slime | retreat | 0.483 | 2 | 0 | 0 | 80.000 | 0 |
| spear | bear | stationary | 1.483 | 4 | 2 | 1 | 62.333 | 0 |
| spear | bear | retreat | 1.483 | 4 | 2 | 1 | 62.333 | 0 |
| spear | armored | stationary | 2.483 | 6 | 2 | 1 | 44.667 | 0 |
| spear | armored | retreat | 2.483 | 6 | 2 | 2 | 44.667 | 0 |
| spear | goblin | stationary | 1.483 | 4 | 1 | 1 | 62.333 | 0 |
| spear | goblin | retreat | 1.133 | 3 | 0 | 0 | 73.333 | 0 |
| bow | wolf | stationary | 1.317 | 3 | 1 | 1 | 76.000 | 0 |
| bow | wolf | retreat | 1.350 | 3 | 0 | 1 | 76.000 | 0 |
| bow | slime | stationary | 0.767 | 2 | 0 | 0 | 84.000 | 0 |
| bow | slime | retreat | 0.867 | 2 | 0 | 0 | 84.000 | 0 |
| bow | bear | stationary | 3.183 | 5 | 4 | 2 | 76.000 | 0 |
| bow | bear | retreat | 3.183 | 5 | 4 | 2 | 76.000 | 0 |
| bow | armored | stationary | 3.817 | 6 | 4 | 2 | 70.000 | 0 |
| bow | armored | retreat | 3.817 | 6 | 4 | 2 | 70.000 | 0 |
| bow | goblin | stationary | 1.367 | 3 | 1 | 1 | 76.000 | 0 |
| bow | goblin | retreat | 1.433 | 3 | 0 | 0 | 76.000 | 0 |
| dagger | wolf | stationary | 0.850 | 5 | 1 | 1 | 78.000 | 0 |
| dagger | wolf | retreat | 0.850 | 5 | 0 | 1 | 78.000 | 0 |
| dagger | slime | stationary | 0.433 | 3 | 0 | 1 | 86.000 | 0 |
| dagger | slime | retreat | 0.433 | 3 | 0 | 1 | 86.000 | 0 |
| dagger | bear | stationary | 1.550 | 8 | 2 | 1 | 64.000 | 0 |
| dagger | bear | retreat | 1.550 | 8 | 2 | 1 | 64.000 | 0 |
| dagger | armored | stationary | 1.833 | 9 | 2 | 2 | 58.000 | 0 |
| dagger | armored | retreat | 1.833 | 9 | 2 | 2 | 58.000 | 0 |
| dagger | goblin | stationary | 1.133 | 6 | 0 | 1 | 72.000 | 0 |
| dagger | goblin | retreat | 1.133 | 6 | 0 | 1 | 72.000 | 0 |

## القوس من مسافة 240px

| enemy | policy | seconds | hits | damage received | first warning tick | min gap px |
| --- | --- | --- | --- | --- | --- | --- |
| wolf | stationary | 1.650 | 3 | 0 | -1 | 124.805 |
| wolf | retreat | 1.717 | 3 | 0 | -1 | 187.835 |
| slime | stationary | 1.300 | 2 | 0 | -1 | 222.000 |
| slime | retreat | 1.300 | 2 | 0 | -1 | 227.940 |
| bear | stationary | 3.300 | 5 | 0 | 86 | 59.568 |
| bear | retreat | 3.300 | 5 | 0 | 138 | 59.866 |
| armored | stationary | 3.967 | 6 | 0 | 126 | 64.804 |
| armored | retreat | 5.333 | 7 | 0 | 197 | 64.837 |
| goblin | stationary | 1.683 | 3 | 0 | -1 | 140.000 |
| goblin | retreat | 1.750 | 3 | 0 | -1 | 206.430 |
| archer | stationary | 1.883 | 3 | 0 | 56 | 207.200 |
| archer | retreat | 1.883 | 3 | 0 | 62 | 228.279 |

## التشكيلات الثلاثية

| formation | policy | seconds | defeated | damage received | survivors |
| --- | --- | --- | --- | --- | --- |
| bear_wolf_archer | stationary | 8.300 | 3 | 4 | {"archer":0,"bear":0,"wolf":0} |
| bear_wolf_archer | retreat | 12.000 | 2 | 2 | {"archer":0,"bear":10,"wolf":0} |
| bear_wolf_archer | maneuver | 12.000 | 2 | 2 | {"archer":0,"bear":10,"wolf":0} |
| armored_goblin_archer | stationary | 8.967 | 3 | 4 | {"archer":0,"armored":0,"goblin":0} |
| armored_goblin_archer | retreat | 12.000 | 2 | 2 | {"archer":0,"armored":12,"goblin":0} |
| armored_goblin_archer | maneuver | 12.000 | 2 | 1 | {"archer":0,"armored":12,"goblin":0} |

## الزعيم وتطور اللاعب الحقيقي

من حفظ ما قبل الزعيم بعد اكتساب 260 XP وإتقان سيف 260؛ المستوى 3، نصل الرحّال المكتسب فعليًا، إنفاق قانوني للنقاط والتحقق من الحفظ. ليست أرقام ضرر مخترعة أو شخصية معدلة مباشرة.

| build | policy | normal damage | focus damage | seconds | hits | damage received | warnings | won |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| base | normal-only | 3 | 5 | 4.450 | 6 | 2 | 2 | true |
| base | focus-first | 3 | 5 | 4.467 | 5 | 2 | 2 | true |
| balanced | normal-only | 5 | 8 | 3.517 | 4 | 2 | 2 | true |
| balanced | focus-first | 5 | 8 | 2.517 | 3 | 0 | 2 | true |
| damage | normal-only | 7 | 11 | 2.367 | 3 | 0 | 2 | true |
| damage | focus-first | 7 | 11 | 2.233 | 2 | 0 | 1 | true |

## عينات اللعب في العالم الفعلي (سجلات برج مكررة مدمجة)

| enemy | weapon | seconds | hits | damage received | warnings |
| --- | --- | --- | --- | --- | --- |
| wind_tower_goblin | starter_sword | 1.150 | 3 | 1 | 1 |
| goblin_cave | starter_sword | 0.833 | 3 | 1 | 1 |
| cave_mine_goblin | starter_sword | 1.217 | 3 | 1 | 1 |
| cave_archer | starter_sword | 1.117 | 3 | 1 | 1 |
| cave_deep_archer | starter_sword | 1.600 | 3 | 2 | 2 |
| cave_guardian | wayfarer_blade | 4.450 | 6 | 2 | 2 |
| cave_guardian | wayfarer_blade | 4.467 | 5 | 2 | 2 |
| cave_guardian | wayfarer_blade | 3.517 | 4 | 2 | 2 |
| cave_guardian | wayfarer_blade | 2.517 | 3 | 0 | 2 |
| cave_guardian | wayfarer_blade | 2.367 | 3 | 0 | 2 |
| cave_guardian | wayfarer_blade | 2.233 | 2 | 0 | 1 |

## التشخيص

- 50/50 انتصار فردي دون وفاة اللاعب. السيف القريب: السلايم 0.433ث؛ الذئب والكوبلن 0.833ث؛ الدب 1.533ث؛ المدرع 1.933ث. السلايم يجب أن يبقى ضعيفًا. البرج 1.15ث وثلاث إصابات في المشهد الحقيقي. الكوبلن يموت غالبًا قبل إظهار دورته السلوكية. ليست المشكلة الوحيدة HP: المدرع ضد المطرقة يستغرق 2.817ث ويأخذ اللاعب 4/8 HP، والدب والمدرع ضد القوس القريب يأخذان 4/8 HP؛ لا رفع عام للضرر أو السرعة.
- القوس من مداه البعيد فاز 12/12 دون ضرر، لكنه يتضرر من التشكيلات: سياستا الثبات قتلت كل الأعداء في 8.3/8.967ث مع 4 ضرر؛ السياسات المتحركة انتهت عند حد 12ث مع بقاء الثقيل كامل الصحة. لا nerf للقوس المقبول من المالك ولا استنتاج أن المجموعات كلها سهلة. حدود الساحة والسياسة مؤثرة.
- الزعيم: 4.45ث/6 إصابات دون صرف نقاط، مقابل 2.233ث/إصابتين ببناء الضرر مع Q دون ضرر. هذا اختلال محتمل في عمق مواجهة الزعيم، لا دليل أن كل لاعب يجدها سهلة.
- فجوات القياس: لا مصفوفة Q لكل الأسلحة والبناءات، لا زمن تحذير مكتمل/إلغاء/استعادة بالتفصيل لكل نوع، لا معدل بشري أو بيانات أداء أجهزة جديدة. لا قياس جديد أو تصوير جديد في 02C2A؛ استُخدم سجل الإصدار نفسه.

## مانع تعديل الصحة المباشر (مثبت بالشفرة، ليس إخفاق حفظ جديدًا مشغّلًا)

[progression.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/ee14e133820dc4475a16cd3885e79a02eb1b77e7/godot_game/progression.gd#L82-L117): reward = int(KILL_XP * contribution / SPECIES[kind].hp). كل ضرر مؤكد يمنح إتقانًا بمعدل 10 لكل HP. [validation](https://github.com/daboolgame123-creator/Carlos-RPG/blob/ee14e133820dc4475a16cd3885e79a02eb1b77e7/godot_game/progression.gd#L230-L275) يعيد احتساب الخبرة المكتسبة من encounters المستقرة، ويفرض archived_xp == archived_damage * 10. مثلًا قتل كوبلن 7/7 قديم يعطي 70 XP؛ رفع hp إلى 14 مع إبقاء 70 XP يجعل المكافأة المعاد حسابها 35، ورفع XP إلى 140 للحفاظ على النسبة يضاعف اقتصاد التقدم للمواجهات الجديدة. [snapshot.gd](https://github.com/daboolgame123-creator/Carlos-RPG/blob/ee14e133820dc4475a16cd3885e79a02eb1b77e7/godot_game/snapshot.gd#L244-L259) يربط حدود archived_damage بصحة الأنواع والأجيال، وpose.max_hp يتطلب التطابق مع القيمة الجديدة في _pose. لا تغيير أو تجاوز لمدقق الحفظ أو إعادة كتابة الخبرة التاريخية اعتباطيًا.

## النطاق المقترح للدفعة التالية 02C2B (ليس تنفيذًا)

1. قبل أي أرقام إنتاج، اختبار ملفات حفظ حقيقية اصطناعية من SHA الأساس: حي كامل الصحة/مصاب/ميت مدفوع وغير مدفوع/تجدد متعدد/مطالبة نقابة/زعيم دائم/سلاح مكتسب. إثبات حفظ الملكية والموارد والخبرة والإتقان والجيل والحركة؛ اختبار فشل التعديل الساذج أولًا إذا اختير تغيير الصحة. لا تخفيض للشروط.
2. تجربة معزولة لمواجهة كوبلن اختياري قوي واحد بدل buff جميع الأنواع. الحفاظ على السلايم والخصوم العاديين وخيارات اللاعب. مقارنة توقيت حقيقي للتحذير والاستعادة/المناورة، سيف ومطرقة ورمح وخنجر وقوس، دفاع/Q وعادي، بناء ابتدائي ومتقدم. حد تجربة مبدئي لا معيار نهائي: نريد فرصة لعدة قرارات قتالية لا إسفنجة HP؛ عدم فرض إصابة اللاعب الماهر. إذا لزم تعديل HP، ادرس نموذج نسخة أقوى بهوية/نوع ثابت مستقل عن الحفظ القديم، أو عقد ترحيل صريح للحياة/المكافأة؛ لا تنفيذ متسرع. لا مضاعفة XP/إتقان بلا تقييم.
3. عزل تجربة الزعيم لاحقًا عن الكوبلن؛ لا تعميم إحصاءات أو تعديل حارس الصخر في دفعة أولى. افصل اختبارات الموازنة عن اختبارات الحفظ والعالم المفتوح والعبور والملكية. لا سحر أو دروع أو أنواع ضرر أو خرائط إضافية.
4. احتفظ بملاحظات الماء والسحاب والواجهة والرسومات وتحذيرات تحرير الموارد؛ لا تشخيص تسرب أو نجاح بصري دون أدلة. راجع مصادر التصميم المثبتة سابقًا في COMBAT-FEEL-ROADMAP.md عن تمايز الأدوار والتحذير المقروء؛ لا تعتبر نتائج بحث جديدة مثبتة دون مصدر متاح.

حالة 02C2A: استخراج ومراجعة وتوثيق خط الأساس، لا تغيير gameplay، لا تصدير، لا دمج. 02C2B يحتاج تجربة تشخيصية وتحديد عقد حفظ قبل أي تعديل إنتاجي.
