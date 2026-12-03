"""Exercise the CI probe against an authentic, unchanged WEB-03 checkout."""
from __future__ import annotations

import importlib.util
from pathlib import Path
import subprocess

import pytest

from release_contract import CURRENT_VERSION


@pytest.fixture
def probe():
    path = (Path(__file__).resolve().parents[1] / "scenarios" / "test_village"
            / "verify_player_needs_compatibility.py")
    spec = importlib.util.spec_from_file_location("player_needs_compatibility_probe", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@pytest.fixture(scope="module")
def predecessor(tmp_path_factory):
    repo = Path(__file__).resolve().parents[2]
    checkout = tmp_path_factory.mktemp("web03-source") / "checkout"
    subprocess.run(["git", "clone", "--shared", "--no-checkout", str(repo), str(checkout)],
                   check=True, capture_output=True)
    subprocess.run(["git", "-C", str(checkout), "checkout", "--detach",
                    "985977b42fb41e4f56e751c70ef8cd3495c7f503"],
                   check=True, capture_output=True)
    return checkout


def test_authentic_player_save_is_rejected_unchanged_and_original_reader_reopens(probe, predecessor):
    report = probe.verify(predecessor)
    assert report["status"] == "AUTHENTIC_WEB03_SAVE_REJECTED_UNCHANGED"
    assert report["source_version"] == [45, 71]
    assert report["candidate_version"] == list(CURRENT_VERSION)
    assert report["source_time"] == 130
    assert report["genuine_player_meals"] == 1
    assert report["source_travel_pending"] is True
    assert report["original_reader_reopened"] is True
    assert report["migration"] is False


@pytest.mark.parametrize("schema,rules", [(49, 78), (50, 79), (50, 80), (51, 80), (50, 81), (51, 81), (51, 82), (52, 81), (52, 82), (52, 83), (53, 82), (53, 83), (53, 84), (54, 84)])
def test_probe_rejects_candidate_version_drift(probe, predecessor, monkeypatch, schema, rules):
    monkeypatch.setattr(probe, "SCHEMA_VERSION", schema)
    monkeypatch.setattr(probe, "RULES_VERSION", rules)
    with pytest.raises(AssertionError, match="candidate must use"):
        probe.verify(predecessor)


def test_probe_rejects_a_different_source_commit(probe):
    repo = Path(__file__).resolve().parents[2]
    with pytest.raises(ValueError, match="exact frozen WEB-03 SHA"):
        probe.verify(repo)


def test_probe_rejects_modified_historical_source(probe, predecessor):
    path = predecessor / "simulation" / "src" / "carlos_sim" / "domain.py"
    original = path.read_bytes()
    try:
        path.write_bytes(original + b"\n# deliberate test-only source modification\n")
        with pytest.raises(ValueError, match="simulation source must be unchanged"):
            probe.verify(predecessor)
    finally:
        path.write_bytes(original)


@pytest.mark.parametrize("reader", ["load", "verify"])
def test_probe_detects_silent_legacy_acceptance(probe, predecessor, monkeypatch, reader):
    class AcceptingStore(probe.SQLiteEventStore):
        pass

    monkeypatch.setattr(AcceptingStore, reader, lambda self, world_id: None)
    monkeypatch.setattr(probe, "SQLiteEventStore", AcceptingStore)
    with pytest.raises(AssertionError, match="silently accepted the old save"):
        probe.verify(predecessor)
