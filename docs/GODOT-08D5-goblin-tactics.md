# GODOT-08D5A — Player-facing goblin tactics
Base 5f2547e3f193f1f0d5357a0946cbd172596ba809, CI 47673520010 passed (61 roll transitions, 39 impact feedback, 84 complete cave).

## Research and design
- Combat designer interviews: https://www.gamedeveloper.com/design/enemy-design-and-enemy-ai-for-melee-combat-systems — distinctive tells, attack spacing and varied abilities; regulate overlapping attacks to maintain readable threats.
- Naughty Dog GDC discussion: https://www.gamedeveloper.com/design/how-naughty-dog-defined-melee-attacks-and-behaviors-in-i-the-last-of-us-part-ii-i- — tactical melee and anticipation.
- CrossCode developer discussion with a player: https://steamcommunity.com/app/368340/discussions/0/1642038749332935750/ — learning enemy behavior is valuable, but requiring too much waiting/complexity frustrated some players. Interview: https://itch.io/blog/53052/how-crosscode-modernizes-classic-design-an-interview-with-felix-of-radical-fish — balance improved through repeated community feedback.
- Implementation is Carlos-specific; values are provisional and human playtest is required.

## Contract
First committed attack remains the familiar 0.44s, 46px, one-damage directed quick strike. When close (<=34px) following a quick strike, a goblin can choose a 0.64s, 38px wider two-damage sweep, with longer 1.24s recovery and a visibly raised club. Direction and mode are fixed from preparation to impact. No floor telegraph, input reading, immunity, free damage or mid-attack tracking. A 0.24s rest after contact is followed by bounded retreat, alternate side-step, or faster approach. All destinations respect terrain and territory/leash; if no physical route exists the goblin waits. Nearby player-facing melee goblins do not start overlapping attacks while another goblin is committed. Other enemy species are unchanged; this is not yet general crowd AI. 
Existing step_clock stores the species-specific attack mode (0=legacy, 1=quick, 2=heavy); no new save extension or independent damage timer. Legacy in-flight mode-zero attack finishes the old quick strike; road-claimed goblins retain the original guild profile, with mode zero during road synchronization. The guild/economy rules, monster health, roster, loot and XP remain unchanged.
Tests use x1 for new behavior. Existing regression suite remains. Before owner acceptance, verify CI and normal cave playthrough, then ask for a single integrated playtest of 08D3–08D5; do not claim human combat balance from scripted encounters.
