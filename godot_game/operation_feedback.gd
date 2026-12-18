extends RefCounted

const MESSAGES := {
	&"protected_item": "هذه القطعة محمية من البيع؛ أزل المفضلة أولًا إن كانت قابلة للبيع.",
	&"enhancement_slot_empty": "لا يوجد تعزيز مجهّز في هذه الخانة.",
	&"mana_low": "الطاقة السحرية غير كافية؛ انتظر تجددها أو استرح.",
	&"stamina_low": "التحمّل غير كافٍ؛ امشِ أو استرح قليلًا.",
	&"momentum_low": "الزخم غير مكتمل؛ أصب الأعداء بهجمات عادية.",
	&"cave_horse": "يبقى الحصان في الخارج. عد إلى المدخل لاستخدامه.",
	&"horse_owned": "هذا الحصان مملوك لك بالفعل.", &"horse_not_owned": "لا تملك هذا الحصان.",
	&"horse_ridden": "انزل قبل إصدار أمر المتابعة أو الانتظار.",
	&"horse_far": "اقترب من حصانك؛ يظهر موقعه في نافذة التنقل.", &"no_landing": "لا يوجد موضع آمن للنزول هنا.",
	&"in_combat": "لا يمكنك الركوب أثناء القتال.", &"mount_blocked": "لا توجد مساحة كافية للركوب هنا.",
	&"mounted_combat": "انزل عن الحصان قبل القتال.",
	&"mounted_work": "انزل عن الحصان قبل العمل.",
	&"funds": "رصيدك غير كافٍ.", &"merchant_funds": "رصيد التاجر غير كافٍ.",
	&"merchant_absent": "التاجر غير موجود حاليًا.", &"closed": "المتجر مغلق.",
	&"too_far": "اقترب من موقع العملية.", &"not_owned": "لا تملك هذا السلاح.",
	&"stock": "المخزون غير متاح.", &"busy": "انتظر انتهاء حركة السلاح.",
	&"no_ranks": "لم تُنفق نقاط خصائص بعد.",
	&"at_flame": "يمكن تعديل الخصائص قرب الشعلة أثناء الأمان.",
	&"points": "نقاط التطوير غير كافية.", &"limit": "بلغت الترقية حدها الحالي.",
	&"materials": "لا توجد مواد كافية للإنتاج.", &"left_work": "ابتعدت عن موقع العمل؛ أُعيد الحجز.",
	&"work_pending": "لديك عمل جارٍ بالفعل.", &"no_work": "لا يوجد عمل لإلغائه.",
	&"tools": "لا توجد أداة صالحة للعمل.", &"employer_funds": "ميزانية صاحب العمل لا تكفي للأجر.",
	&"offer_exists": "لديك عرض مفتوح لهذه السلعة.", &"no_offer": "لا يوجد عرض لإلغائه.",
	&"no_food": "لا تملك خبزًا.", &"not_hungry": "لست بحاجة إلى الطعام الآن.",
	&"no_gel": "لا تملك هلامًا علاجيًا.", &"full_health": "صحتك مكتملة.",
	&"dead": "لا يمكن تنفيذ العملية أثناء الإصابة.", &"invalid": "هذا الأمر غير متاح.",
	&"selected": "هذا هو الاختيار الحالي.", &"equipped": "هذه القطعة مجهزة بالفعل.",
	&"select": "اختر قطعة أو ترقية أولًا.", &"no_session": "ابدأ جلسة أولًا.",
	&"no_save": "لا توجد نسخة محفوظة متاحة.", &"member": "أنت عضو بالفعل.",
	&"not_member": "انضم إلى النقابة أولًا.", &"contract_active": "لديك عقد جارٍ بالفعل.",
	&"no_contract": "لا يوجد عقد جارٍ.", &"offer_expired": "العرض لم يعد متاحًا.",
}

static func message(code: StringName) -> String:
	return "" if code == &"" else MESSAGES.get(code, MESSAGES[&"invalid"])

static func button(control: Button, code: StringName) -> void:
	control.disabled = code != &""
	control.tooltip_text = message(code)
	control.set_meta(&"rejection_code", code)
	if not control.has_meta(&"rejection_bound"):
		control.set_meta(&"rejection_bound", true)
		control.gui_input.connect(func(event: InputEvent) -> void:
			if control.disabled and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				control.get_tree().call_group(&"operation_feedback", &"reject", control.get_meta(&"rejection_code")))
