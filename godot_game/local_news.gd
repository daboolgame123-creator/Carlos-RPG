extends RefCounted

## Public market records only. Production, private wallets and hunger never
## become public information merely because the simulation knows about them.
signal changed(village: StringName)
const LIMIT := 24
const GOODS := {&"iron_ore": "خام الحديد", &"grain": "قمح", &"wood": "خشب", &"bread": "خبز", &"tools": "أدوات", &"gel": "هلام", &"hide": "جلود"}
const PUBLIC_KINDS := [&"local_delivery", &"input_purchase", &"food_purchase", &"caravan_arrival", &"caravan_departure", &"caravan_buy", &"caravan_sale", &"player_buy", &"player_sell", &"order_placed", &"order_delivered"]
var entries := {&"oak": [], &"willow": []}
var _seen: Dictionary = {}

func accept_fact(record: Dictionary) -> void:
	var village: StringName = record.get("village", &"")
	var kind: StringName = record.get("kind", &"")
	if not entries.has(village) or kind not in PUBLIC_KINDS:
		return
	var sequence: int = record.get("sequence", -1)
	if sequence >= 0 and _seen.get(village, -1) >= sequence:
		return
	if sequence >= 0:
		_seen[village] = sequence
	var details: Dictionary = record.get("details", {})
	var message := _describe(kind, details)
	if message.is_empty():
		return
	entries[village].push_front({"hour": record.get("hour", 0.0), "message": message, "kind": kind, "sequence": sequence})
	if entries[village].size() > LIMIT:
		entries[village].pop_back()
	changed.emit(village)

func _describe(kind: StringName, details: Dictionary) -> String:
	var quantity: int = details.get("quantity", 0)
	var resource: StringName = details.get("resource", &"")
	var copper: int = details.get("copper", 0)
	match kind:
		&"order_placed":
			return "موّل السوق طلب إنتاج رقم %d بمواد وأجر محجوزين." % details.get("order_id", 0)
		&"order_delivered":
			return "وصل إنتاج الطلب رقم %d إلى مشتريه في السوق." % details.get("order_id", 0)
		&"local_delivery":
			return "وصل إلى البسطة %d من %s؛ ثمنها %d نحاس." % [quantity, GOODS.get(resource, "بضاعة"), copper]
		&"input_purchase":
			return "اشترت ورشة محلية %d من %s بـ%d نحاس." % [quantity, GOODS.get(resource, "بضاعة"), copper]
		&"food_purchase":
			return "بيع %d من الخبز في السوق بـ%d نحاس." % [quantity, copper]
		&"caravan_arrival":
			return "وصل %s إلى السوق عبر الطريق." % details.get("title", "تاجر متجول")
		&"caravan_departure":
			return "غادر %s السوق عبر الطريق." % details.get("title", "تاجر متجول")
		&"caravan_buy":
			if details.get("purpose", &"") == &"food":
				return "اشترى تاجر رغيفًا لطعامه بـ%d نحاس." % copper
			return "اشترى تاجر %d من %s للنقل بـ%d نحاس." % [quantity, GOODS.get(resource, "بضاعة"), copper]
		&"caravan_sale":
			return "باع تاجر وارد %d من %s بـ%d نحاس." % [quantity, GOODS.get(resource, "بضاعة"), copper]
		&"player_buy":
			return "اشترى كارلوس %d من %s بـ%d نحاس." % [quantity, GOODS.get(resource, "بضاعة"), copper]
		&"player_sell":
			return "بيع عرض كارلوس: %d من %s بـ%d نحاس." % [quantity, GOODS.get(resource, "بضاعة"), copper]
	return ""

func rows(village: StringName) -> Array:
	return entries.get(village, []).duplicate(true)
