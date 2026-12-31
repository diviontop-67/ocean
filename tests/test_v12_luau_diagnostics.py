"""Exercise the actual analyzer policy; no platform service calls."""
from collections import Counter
import importlib.util
from pathlib import Path
import tempfile
from unittest.mock import patch
import subprocess

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("diagnostics", ROOT/"tools/check_luau_diagnostics.py")
d = importlib.util.module_from_spec(spec)
spec.loader.exec_module(d)

# Stable source paths and line-drift normalization; actual repeated diagnostics
# are counted, not hidden by a total or a better overall warning count.
one = f"{ROOT}/src/subcapture/Foo.luau [game/ServerScriptService/Foo](3,2): TypeError: incompatible type"
same = "src/subcapture/Foo.luau(97,12): TypeError: incompatible type"
old, _ = d.parse_output(one, ROOT)
new, _ = d.parse_output(same, ROOT)
assert old == new and not d.compare(new, old)[0]
dup, _ = d.parse_output(same + "\n" + one, ROOT)
assert d.compare(dup, old)[0][0][1] == 1
bad, _ = d.parse_output("src/subcapture/Foo.luau(7,1): TypeError: Unknown global 'oops'", ROOT)
assert len(bad) == len(old) and d.compare(bad, old)[0], "same total cannot hide a new bug"
fixture_bug, _ = d.parse_output("tests/test_fake.luau(6,2): TypeError: Unknown global 'aquarium'", ROOT)
assert d.compare(fixture_bug, Counter())[0], "fixture global errors are blocking too"
multi, _ = d.parse_output(one+"\ncaused by:\n  Expected number, got string", ROOT)
assert "Expected number, got string" in next(iter(multi))[3]
assert d.compare(multi, old)[0], "different type detail stays a different signature"
shadow1, _ = d.parse_output("src/Foo.luau(22,1): LocalShadow: previous declaration at line 18", ROOT)
shadow2, _ = d.parse_output("src/Foo.luau(42,1): LocalShadow: previous declaration at line 38", ROOT)
assert shadow1 == shadow2 and d.compare(shadow1, Counter())[0]
syntax, _ = d.parse_output("src/Foo.luau(3,1): SyntaxError: broken", ROOT)
assert d.compare(syntax, syntax)[0], "syntax failure never grandfathered"

adapter, _ = d.parse_output(f"tests/test_fake.luau(2,1): TypeError: Unknown require: {ROOT}/tests/@lune/roblox.lua", ROOT)
assert not d.compare(adapter, Counter())[0] and d.compare(adapter, Counter())[1]
unknown, _ = d.parse_output(f"tests/test_fake.luau(2,1): TypeError: Unknown require: {ROOT}/tests/@lune/not-a-real-module.lua", ROOT)
assert d.compare(unknown, Counter())[0], "do not blanket ignore unknown requires"
fixture_write, _ = d.parse_output("tests/test_fake.luau(3,1): BuiltinGlobalWrite: Built-in global 'Vector3' is overwritten here; consider using a local", ROOT)
assert not d.compare(fixture_write, Counter())[0]
prod_write, _ = d.parse_output("src/Foo.luau(3,1): BuiltinGlobalWrite: Built-in global 'Vector3' is overwritten here; consider using a local", ROOT)
assert d.compare(prod_write, Counter())[0], "fixture exception cannot hide runtime write"
other_write, _ = d.parse_output("tests/test_fake.luau(3,1): BuiltinGlobalWrite: Built-in global 'print' is overwritten here", ROOT)
assert d.compare(other_write, Counter())[0]
style, _ = d.parse_output("src/Foo.luau(4,1): LocalUnused: Variable 'x' is never used", ROOT)
assert d.compare(style, Counter())[1] and not d.compare(style, Counter())[0]
assert len((old | new)) == 1 and sum((old | new).values()) == 1, "transitive duplicate analyzed twice counted once"
for invalid in ("[WARN] Missing Roblox definitions\n"+one,
                "[WARN] sourcemap is disabled\n"+one,
                "[ERROR] analyzer crashed",
                "non-diagnostic engine output"):
    try:
        d.parse_output(invalid, ROOT)
    except ValueError:
        pass
    else:
        raise AssertionError(f"Invalid analyzer startup ignored: {invalid}")

# A tool that exits cleanly but silently omits definitions is just as
# untrustworthy as a failed analyzer process.
info = "[INFO] Loading definitions file: @roblox - pinned.d.luau"
assert d.analyze_result("production", 0, info, ROOT)[0] == Counter()
for exit_code, output in ((0, ""), (1, info), (2, info+"\n"+one)):
    try:
        d.analyze_result("production", exit_code, output, ROOT)
    except ValueError:
        pass
    else:
        raise AssertionError("silent/unrecognized analyzer result accepted")

baseline = d.load_baseline(ROOT/"tools/luau_lsp_baseline.json")
assert {key[0] for key in baseline} == {"production", "fixture"}
assert not any("Unknown global 'near'" in k[3] or "Unknown global 'aquarium'" in k[3]
               for k in baseline), "known fixed fixture defects must not be grandfathered"
assert all(k[2] != "SyntaxError" for k in baseline)
measured_sites = d.load_sites(ROOT/"tools/luau_lsp_baseline_sites.json",baseline)
assert sum(measured_sites.values()) == 97 and len(measured_sites) == 93
fixture_sites = d.load_fixture_sites(ROOT/"tools/luau_lsp_fixture_baseline_sites.json",baseline)
assert sum(fixture_sites.values()) == 59 and len(fixture_sites) == 59
# The count-only policy used to admit a replacement fixture diagnostic with
# the same message. An exact source site is necessary in both source groups.
with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    (root/"tests").mkdir()
    f=root/"tests/Foo.luau"
    def sample(text, location, category="TypeError", message="same message"):
        f.write_text(text,encoding="utf-8")
        sites=Counter()
        counts,_=d.parse_output(f"tests/Foo.luau({location}): {category}: {message}", root, sites)
        return counts, sites
    prior, original=sample("local x = original()\n","1,11")
    same, shifted=sample("-- moved\n\tlocal x = original()\n","2,12")
    assert same==prior and shifted==original and not d.compare_sites(shifted,original)
    new, different=sample("local x = different()\n","1,11")
    assert prior==new and not d.compare(new,prior)[0] and d.compare_sites(different,original)
    assert d.compare_sites(original,Counter()), "stale fixture site cannot fund reappearance"
    ignored, ignored_sites=sample("local x = 1\n","1,7","LocalUnused","unused")
    assert ignored and not ignored_sites, "historical informational lint remains informational"
    # A newly added approval may not widen any historical count.
    import json
    fixture_document=json.loads((ROOT/"tools/luau_lsp_fixture_baseline_sites.json").read_text())
    fixture_document["fixture_blocking_sites"][0]["count"] += 100000
    tampered=root/"site-baseline.json"
    tampered.write_text(json.dumps(fixture_document),encoding="utf-8")
    try:
        d.load_fixture_sites(tampered,baseline)
    except ValueError:
        pass
    else:
        raise AssertionError("widened historical fixture approval accepted")

with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    (root/"src").mkdir()
    f=root/"src/Foo.luau"
    first=Counter()
    f.write_text("local x = original()\n",encoding="utf-8")
    a,_=d.parse_output("src/Foo.luau(1,11): TypeError: same message",root,first)
    moved=Counter()
    f.write_text("-- comment\n\tlocal x = original()\n",encoding="utf-8")
    b,_=d.parse_output("src/Foo.luau(2,12): TypeError: same message",root,moved)
    assert a==b and first==moved and not d.compare_sites(moved,first)
    f.write_text("local y = different()\n",encoding="utf-8")
    different=Counter()
    now,_=d.parse_output("src/Foo.luau(1,11): TypeError: same message",root,different)
    assert now==a and not d.compare(now,a)[0], "illustrate historical equal-count blind spot"
    assert d.compare_sites(different,first), "different source site must not inherit old approval"
    assert d.compare_sites(first,Counter()), "missing/stale site cannot fund later reappearance"

with tempfile.TemporaryDirectory() as directory:
    tmp = Path(directory)
    wrong = tmp/"wrong.d.luau"
    wrong.write_text("declare anything: any")
    fake = tmp/"fake-analyzer"
    for version, expected in (("1.70.1", "SHA-256"), ("2.0.0", "1.70.1")):
        reply = subprocess.CompletedProcess([str(fake), "--version"], 0, stdout=version+"\n", stderr="")
        with patch.object(d.subprocess, "run", return_value=reply) as runner:
            try:
                d.verify_tools(str(fake), wrong)
            except ValueError as error:
                assert expected in str(error)
            else:
                raise AssertionError("unverified analyzer version/definitions must fail closed")
            runner.assert_called_once_with([str(fake), "--version"], capture_output=True, text=True, timeout=15)
print("PASS analyzer signature policy, exact baseline, fixture/production separation, startup/version/definitions guards")
