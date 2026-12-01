# كارلوس — PIXEL-01

واجهة RPG بكسلية محلية، عربية بالكامل، مع أربع فئات وقرية قابلة للاستكشاف.
تجربة مرئية مستقلة عن المحرك؛ القتال والاقتصاد والحفظ لم تُربط بعد.

من جذر المستودع على Windows:

```powershell
python pixel_game/run.py
```

يفتح المتصفح تلقائيًا على `http://127.0.0.1:8765/`. إن لم يفتح، افتح العنوان يدويًا.
Python 3.10 أو أحدث ومتصفح حديث مثل Chrome/Edge يكفيان؛ لا تثبيت حزم أو Node للتشغيل.
بديل Windows عند عدم توفر أمر `python`: `py pixel_game/run.py`.

إذا كان المنفذ مشغولًا: `python pixel_game/run.py --port 8766`.
للتشغيل دون فتح المتصفح: أضف `--no-browser`. الإيقاف بـ`Ctrl+C` في نافذة التشغيل.
لا تفتح `index.html` مباشرة لأن الواجهة تستخدم JavaScript modules.

- «لعبة جديدة» ثم اختيار المحارب أو الرامي أو الساحر أو الكوبلن، ثم «ابدأ».
- الحركة بالأسهم أو `W A S D`؛ تعمل مواقع المفاتيح أيضًا مع تخطيط عربي.
- `Esc` للإيقاف والمتابعة؛ تبديل النافذة يوقف الحركة تلقائيًا.
- البيوت والأشجار والبئر والصخور والماء عوائق، والجسر قابل للعبور.
- يمكن تغيير الفئة من الإيقاف؛ يبدأ الموضع من جديد. لا تُحفظ الجلسة عند تحديث الصفحة.
- القدرات المعروضة تصور أولي؛ لا أزرار قتال أو متاجر أو دخول مبانٍ في هذه الشريحة.

[الرؤية وخارطة التطوير](../engineering/PIXEL_RPG_VISION.md) ·
[تقرير الاختبارات والقيود](../engineering/PIXEL_01_REPORT.md)

## تحقق المطور

```powershell
node --test pixel_game/tests/core.test.mjs
python -m unittest discover -s pixel_game/tests -p test_server.py -v
```

في بيئة تمنع إنشاء عملية Node فرعية، استخدم
`node --test --test-isolation=none pixel_game/tests/core.test.mjs`.
تجربة Chrome الآلية اختيارية للمطور فقط:

```powershell
python -m pip install playwright
python pixel_game/tests/browser_probe.py
```

تستخدم Chrome المثبت (`channel=chrome`) وتكتب صورًا في `pixel_game/artifacts/`،
وتغلق خادم الاختبار تلقائيًا. Playwright ليس اعتمادًا للعبة. يحافظ Workflow
`pixel-rpg.yml` على الاختبارات نفسها في Python 3.10/3.13.
