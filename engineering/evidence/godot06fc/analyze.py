"""Read-only late-window metrics for the immutable06F-C evidence JSON files."""
import json
from collections import Counter
from pathlib import Path

HERE = Path(__file__).resolve().parent

def delta(end, start):
    return {key: end.get(key, 0) - start.get(key, 0) for key in end.keys() | start.keys()}

def summarize(path):
    result = json.loads(path.read_text(encoding="utf-8"))
    daily = result["daily"]
    end = daily[-1]
    windows = {}
    for days in (1, 7, 30, len(daily)-1):
        if days >= len(daily): continue
        start = daily[-1-days]
        windows[str(days)] = {
            "from_day": start["day"], "to_day": end["day"],
            "production_batches": delta(end["economy"]["completed"], start["economy"]["completed"]),
            "produced_goods": delta(end["economy"]["produced"], start["economy"]["produced"]),
            "wages": end["economy"]["wages"]-start["economy"]["wages"],
            "meals": end["economy"]["meals"]-start["economy"]["meals"],
            "events": delta(end["counters"], start["counters"]),
            "caravan_sold_units": sum(c["sales"] for c in end["caravans"].values())-sum(c["sales"] for c in start["caravans"].values()),
        }
    return {
        "file": path.name, "days": end["day"], "hours": end["hour"],
        "windows": windows, "violations": result["violations"],
        "world_valid": end["explanation"]["valid"],
        "explained_copper": end["explanation"]["explained"]["copper"],
        "live": end["economy"]["live"], "sources": end["sources"],
        "tool_receipts": result.get("tool_receipts", {}),
        "eater_meals": result.get("eater_meals", {}),
        "last_events_hour": result["last"],
        "last_events_elapsed_day": {key:(hour-daily[0]["hour"])/24 for key,hour in result["last"].items()},
        "checkpoints": result["checkpoints"],
        "escort_directions": {"/".join(k):v for k,v in Counter((c["origin"],c["destination"],c["status"]) for c in result["contracts"].values()).items()},
        "ticks": result["ticks"],
        "mean_step_us": result["loop_usec"]/result["ticks"],
        "player_unchanged": result["player_assets_unchanged"],
    }

if __name__ == "__main__":
    files = [HERE/name for name in ("baseline-90.json", "recovery-collapse-30.json", "recovery-90.json")]
    data = [summarize(path) for path in files if path.exists()]
    (HERE/"summary.json").write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    for item in data:
        last = item["windows"]["7"]
        print(item["file"], "last7 batches=", last["production_batches"], "wages=", last["wages"], "meals=", last["meals"], "sold=", last["caravan_sold_units"], "violations=", item["violations"])
