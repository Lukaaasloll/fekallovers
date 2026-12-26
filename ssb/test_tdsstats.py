import json
import tdsstats


def snap(t0, **kw):
    d = {"player": "Riczi234", "where": "lobby", "job": "lobby", "_age": 1, "coins": 100, "gems": 10,
         "triumphs": 5, "loses": 3, "level": 50, "xp": 10}
    d.update(kw)
    return d


def test_hourly_and_results(tmp_path):
    tr = tdsstats.Tracker(tmp_path)
    t = 1_000_000.0
    tr.update("Riczi234", snap(t), now=t)
    # one match: 20 minutes, ends in a win, coins +400 after it
    for i in range(1, 21):
        tr.update("Riczi234", snap(t, where="match", job="J1", match={"mode": "Survival", "difficulty": "Fallen",
                  "map": "Lay By", "wave": i, "maxWave": 40}), now=t + 60 * i)
    tr.update("Riczi234", snap(t, where="match", job="J1", triumphs=6,
              match={"mode": "Survival", "difficulty": "Fallen", "map": "Lay By", "wave": 40, "maxWave": 40, "over": True,
                     "triumph": True}), now=t + 1260)
    tr.update("Riczi234", snap(t, coins=500, gems=15, triumphs=6), now=t + 1320)
    # spending coins is not "earned"
    tr.update("Riczi234", snap(t, coins=300, gems=15, triumphs=6), now=t + 1400)
    s = tr.summary("Riczi234", snap(t, coins=300, gems=15, triumphs=6), now=t + 1400)
    assert s["winsH"] == 1 and s["lossesH"] == 0 and s["winRate"] == 100
    assert s["coinsH"] == round(400 * 3600 / 1400)
    assert s["lastMatches"][0]["result"] == "win" and s["lastMatches"][0]["map"] == "Lay By"
    assert s["avgMatchS"] == 1260 - 60
    # history survives a Hub restart
    saved = json.loads((tmp_path / "tds_hist_Riczi234.json").read_text())
    assert saved["matches"][0]["result"] == "win"


def test_read_game_checks_player(tmp_path):
    (tmp_path / "tds_Riczi234.json").write_text(json.dumps({"player": "Someone"}))
    assert tdsstats.read_game(tmp_path, "Riczi234") is None
    (tmp_path / "tds_Riczi234.json").write_text(json.dumps({"player": "Riczi234", "coins": 5}))
    assert tdsstats.read_game(tmp_path, "Riczi234")["coins"] == 5


def test_loss_from_counter(tmp_path):
    tr = tdsstats.Tracker(tmp_path)
    t = 2_000_000.0
    tr.update("A", snap(t, player="A", where="match", job="J", match={"wave": 3}), now=t)
    tr.update("A", snap(t, player="A", where="match", job="J", loses=4, match={"wave": 12}), now=t + 600)
    s = tr.summary("A", None, now=t + 700)
    assert s["lastMatches"][0]["result"] == "loss" and s["lastMatches"][0]["wave"] == 12
    assert s["running"] is False


def test_ornaments_from_collector_only(tmp_path):
    tr = tdsstats.Tracker(tmp_path)
    t = 3_000_000.0
    for i, total in enumerate((1000, 1030, 1030, 1090)):
        g = tdsstats.merge_orn(None, {"player": "A", "total": total, "startTotal": 1000, "_age": 1, "job": "J"}, "A")
        tr.update("A", g, now=t + 300 * i)
    s = tr.summary("A", g, now=t + 900)
    assert s["ornaments"] == 1090 and s["ornamentsMatch"] == 90
    assert s["ornamentsH"] == round(90 * 3600 / 900)
    assert s["running"] is False and s["collector"] is True      # stats script not running, collector is


def test_merge_keeps_stats_snapshot(tmp_path):
    g = tdsstats.merge_orn({"player": "A", "_age": 2, "coins": 5}, {"player": "A", "total": 7, "_age": 1}, "A")
    assert g["coins"] == 5 and g["ornaments"] == 7 and not g.get("_ornOnly")
