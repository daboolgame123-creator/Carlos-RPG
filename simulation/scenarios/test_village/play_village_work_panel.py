"""Read-only Arabic presentation of the player's own local contract terms."""
from __future__ import annotations

from html import escape
from typing import Any


ROLE_NAMES = {"baker": "خباز", "woodcutter": "حطاب"}


def render_work_contracts(details: dict[str, Any]) -> str:
    """No new offers, availability guarantees, actions or world-state reads."""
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
    for contract in contracts:
        role = escape(ROLE_NAMES.get(contract["role"], contract["role"]), quote=True)
        recipe_id = escape(contract["recipe_id"], quote=True)
        duration = contract["duration_seconds"]
        wage = contract["wage_coin"]
        pieces.append(f'<li><strong>{role}</strong> · {duration} ثانية · '
                      f'الأجر المتفق عليه: {wage} نحاس · <bdi>{recipe_id}</bdi></li>')
    pieces.append('</ul></section>')
    return ''.join(pieces)
