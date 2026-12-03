extends RefCounted

signal changed

const BUY_PRICE := 6
const OFFER_PRICE := 8
const INSPECTION_HOURS := 1.0

var copper := 14
var ore := 0
var merchant_copper := 0
var merchant_ore := 3
var buyer_copper := 18
var buyer_ore := 0
var vein_ore := 3
var has_offer := false
var offer_hour := 0.0
var buyer_since := -1.0

func buy() -> bool:
	if merchant_ore < 1 or copper < BUY_PRICE:
		return false
	merchant_copper += BUY_PRICE
	copper -= BUY_PRICE
	merchant_ore -= 1
	ore += 1
	changed.emit()
	return true

func list(absolute_hour: float) -> bool:
	if ore < 1 or has_offer:
		return false
	ore -= 1
	has_offer = true
	offer_hour = absolute_hour
	changed.emit()
	return true

func cancel() -> bool:
	if not has_offer:
		return false
	ore += 1
	has_offer = false
	changed.emit()
	return true

func settle(absolute_hour: float, buyer_present: bool) -> bool:
	if not buyer_present:
		buyer_since = -1.0
		return false
	if buyer_since < 0.0:
		buyer_since = absolute_hour
	if not has_offer or buyer_copper < OFFER_PRICE:
		return false
	if absolute_hour < maxf(offer_hour, buyer_since) + INSPECTION_HOURS:
		return false
	buyer_copper -= OFFER_PRICE
	copper += OFFER_PRICE
	buyer_ore += 1
	has_offer = false
	changed.emit()
	return true

func mine() -> bool:
	if vein_ore < 1:
		return false
	vein_ore -= 1
	ore += 1
	changed.emit()
	return true

func totals() -> Vector2i:
	return Vector2i(copper + merchant_copper + buyer_copper,
		ore + merchant_ore + buyer_ore + vein_ore + int(has_offer))
