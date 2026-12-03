# تحديث نسخة Carlos RPG المحلية

هذا المجلد هو مشروع Godot التجريبي على فرع `prototype/godot-rpg`.

قرار المالك في 4 ديسمبر 2026 يجعل التسليم المحلي جزءًا من كل دفعة تطوير مكتملة.

- ارفع الشفرة المصدرية إلى GitHub بعد كل دفعة مكتملة، وتحقق من CI على SHA الفعلي.
- شغّل `powershell.exe -NoProfile -ExecutionPolicy Bypass -File godot_game/tools/update-local.ps1` بعد التحقق من الدفعة لتصدير النسخة وفحصها وتثبيتها محليًا.
- مجلد التشغيل الثابت هو `%LOCALAPPDATA%\CarlosRPG\Game`. يشير اختصار سطح المكتب `Carlos RPG` إلى `Carlos-RPG.exe` داخله.
- انتظر إغلاق النسخة المشغلة عند التحديث. يحتفظ المثبت بالملف التنفيذي السابق في `%LOCALAPPDATA%\CarlosRPG\Previous`.
- Godot 4.7.2 وقالب Windows مثبتان في `%LOCALAPPDATA%\CarlosRPG\Tools\Godot\4.7.2`.
- استخدم `user://` لبيانات اللاعب المستقبلية. ضبط المشروع يوجّهها إلى `%APPDATA%\CarlosRPG`، مع `user://saves/` للحفظ و`user://settings.cfg` للإعدادات.
- يجب أن تحافظ التحديثات على بيانات اللاعب. النموذج الحالي يبدأ جلسة جديدة عند التشغيل، وتنفيذ حفظ التقدم نطاق لاحق.
