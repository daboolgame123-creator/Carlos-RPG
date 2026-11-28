"""Arabic local work terms and explicit player-controlled work actions."""
from __future__ import annotations

from html import escape
from shlex import quote
from typing import Any, Callable


ROLE_NAMES = {"baker": "خباز", "woodcutter": "حطاب", "miner": "عامل منجم", "blacksmith": "حداد", "farmer": "مزارع", "carpenter": "نجار", "fisher": "صياد", "toolmaker": "صانع الأدوات"}
RECIPE_NAMES = {"carlos-east-plant": "زراعة البذور", "carlos-east-harvest": "حصاد القمح",
                "carlos-ridge-install-hoe": "تركيب المعول",
                "carlos-ridge-plant": "زراعة البذور",
                "carlos-ridge-harvest": "حصاد القمح",
                "carlos-ridge-bread": "خبز العجين"}


def render_work_contracts(details: dict[str, Any], *,
                          work_button: Callable[[str, str], str] | None = None) -> str:
    """Use the caller's trusted POST builder only while the player is idle."""
    contracts = details.get("work_contracts", ())
    if not contracts:
        return ""
    pieces = [
        '<section class="work-contracts" aria-label="عقود العمل المحلية">',
        '<h3>عقود العمل المحلية</h3>',
        '<p class="muted">هذه شروط العقد؛ يتحقق المحرك من توفر العمل عند البدء، '
        'ولا يُحتسب الأجر قبل دفعه فعليًا.</p>',
        '<ul>',
    ]
    busy = details.get("activity") is not None
    for contract in contracts:
        name = RECIPE_NAMES.get(contract["recipe_id"], ROLE_NAMES.get(contract["role"], contract["role"]))
        role = escape(name, quote=True)
        recipe_id = escape(contract["recipe_id"], quote=True)
        duration = contract["duration_seconds"]
        wage = contract["wage_coin"]
        pieces.append(f'<li><strong>{role}</strong> · {duration} ثانية · '
                      f'الأجر المتفق عليه: {wage} نحاس · <bdi>{recipe_id}</bdi>')
        if work_button is not None and not busy:
            pieces.append(work_button("اعمل " + quote(contract["recipe_id"]),
                                      "ابدأ العمل: " + name))
        pieces.append('</li>')
    pieces.append('</ul></section>')
    return ''.join(pieces)


def work_wait_notice(details: dict[str, Any]) -> str:
    """Report only actual receipt transitions, even when pay arrives later."""
    messages = []
    for update in details.get("work_updates", ()):
        if update["kind"] == "completed":
            messages.append("اكتمل عمل كارلوس.")
            if not update["wage_recorded"]:
                messages.append("لم يُسجّل دفع أجر هذا العمل حتى الآن.")
        elif update["kind"] == "paid":
            messages.append(f'استلم كارلوس أجرًا فعليًا: {update["amount"]} نحاس.')
    if "work_remaining_seconds" in details:
        messages.append(f'ما زال كارلوس يعمل. المتبقي: {details["work_remaining_seconds"]} ثانية.')
    return " ".join(messages)
