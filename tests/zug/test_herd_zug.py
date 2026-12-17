#!/usr/bin/env python3
"""herd-zug gegen temp-Repos, ein falsches gh und eine falsche Testsuite (kein Netz, kein herdr, keine echten PRs)."""
import fcntl
import importlib.machinery
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import time
import unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "mergectx"))
from world import World, he, SCRIPTS  # noqa: E402

_loader = importlib.machinery.SourceFileLoader("herd_zug", os.path.join(SCRIPTS, "herd-zug"))
zugmod = importlib.util.module_from_spec(importlib.util.spec_from_loader("herd_zug", _loader))
_loader.exec_module(zugmod)

# pytest-artig: tests/*.t mit „rot“ fällt immer, mit „wackel“ nur beim ersten Mal je Datei, mit „wackel2“ nur in den
# ersten beiden Läufen; „paar <pfad>“ fällt, wenn <pfad> im Baum liegt; „stumm“ lässt den vollen Lauf ohne Abschluss enden
# ZUG_EXKLUSIV: zwei --retry-Läufe zugleich hinterlassen „ueberlappt“ in $ZUG_RUNLOG.x
T_SH = r"""echo "lauf $* TMPDIR=$TMPDIR" >> "$ZUG_RUNLOG"
touch "$TMPDIR/spur"
if [ -n "$ZUG_HOOK" ] && [ -f "$ZUG_HOOK" ]; then bash "$ZUG_HOOK"; rm -f "$ZUG_HOOK"; fi
if [ "$1" != --retry ] && grep -q stumm tests/*.t; then echo "kaputt"; exit 2; fi
if [ "$1" = --retry ] && [ -n "$ZUG_EXKLUSIV" ]; then
  mkdir "$ZUG_STATE/busy" 2>/dev/null || echo ueberlappt >> "$ZUG_RUNLOG.x"; sleep 0.3; rm -rf "$ZUG_STATE/busy"; fi
if [ "$1" = --retry ]; then shift; files=""; for t in "$@"; do files="$files ${t%%::*}"; done
else files=$(ls tests/*.t); fi
fail=0; pass=0; err=0; code=0
for f in $files; do
  if grep -q abbruch "$f"; then code=3; pass=$((pass+1))
  elif grep -q fehler "$f"; then echo "ERROR $f::test - fixture"; err=$((err+1))
  elif grep -q rot "$f"; then echo "FAILED $f::test - boom"; fail=$((fail+1))
  elif grep -q '^paar ' "$f"; then need=""; while read -r k v; do [ "$k" = paar ] && need=$v; done < "$f"
    if [ -e "$need" ]; then echo "FAILED $f::test - paar"; fail=$((fail+1)); else pass=$((pass+1)); fi
  elif grep -q wackel2 "$f"; then st="$ZUG_STATE/$(basename "$f").n"; c=0; [ -f "$st" ] && c=$(cat "$st")
    c=$((c+1)); echo $c > "$st"
    if [ $c -le 2 ]; then echo "FAILED $f::test - wackel2"; fail=$((fail+1)); else pass=$((pass+1)); fi
  elif grep -q wackel "$f" && [ ! -e "$ZUG_STATE/$(basename "$f")" ]; then
    touch "$ZUG_STATE/$(basename "$f")"; echo "FAILED $f::test - wackel"; fail=$((fail+1))
  else pass=$((pass+1)); fi
done
echo "$pass passed, $fail failed, $err error"
[ $code -ne 0 ] && exit $code
[ $fail -eq 0 ] && [ $err -eq 0 ]
"""
LINT_SH = r"""echo "lint" >> "$ZUG_UILOG"
! grep -rq LINTERR --include='*.tsx' .
"""


class Base(unittest.TestCase):
    def setUp(self):
        w = self.w = World()
        sysbin = os.path.join(w.tmp, "sysbin")
        for tool in ("bash", "sh", "grep", "ls", "touch", "rm", "basename", "cat", "mkdir", "echo", "sleep", "pwd"):
            if shutil.which(tool) and not os.path.exists(os.path.join(sysbin, tool)):
                os.symlink(os.path.realpath(shutil.which(tool)), os.path.join(sysbin, tool))
        for d in ("zugwt", "cache", "state"):
            os.makedirs(os.path.join(w.tmp, d))
        self.runlog, self.uilog, self.depslog = (os.path.join(w.tmp, f) for f in ("runs.log", "ui.log", "deps.log"))
        self.hook = os.path.join(w.tmp, "hook.sh")
        w.env.update(ZUG_RUNLOG=self.runlog, ZUG_UILOG=self.uilog, ZUG_DEPSLOG=self.depslog,
                     ZUG_STATE=os.path.join(w.tmp, "state"), ZUG_HOOK=self.hook)
        w.repo("acme-api", {"t.sh": T_SH, "tests/base.t": "ok\n", "tests/alt.t": "rot\n", "deps.txt": "a==1\n"})
        w.repo("acme-ui", {"lint.sh": LINT_SH, "page.tsx": "u\n"})
        self.cfg = {
            "worktree_root": os.path.join(w.tmp, "zugwt"), "cache_dir": os.path.join(w.tmp, "cache"),
            "min_free_gb": 0, "disk_poll_s": 0.2,
            "repos": {
                "acme-api": {"src": os.path.join(w.tmp, "seed-acme-api"), "keep": ["keepdir"],
                             "deps": {"files": ["deps.txt"], "run": 'echo deps >> "$ZUG_DEPSLOG"; mkdir -p keepdir'},
                             "checks": [{"name": "pytest", "kind": "pytest", "slot": True,
                                         "run": "bash t.sh {parallel}", "retry": "bash t.sh --retry {tests}"}]},
                "acme-ui": {"src": os.path.join(w.tmp, "seed-acme-ui"),
                            "checks": [{"name": "lint", "run": "bash lint.sh"}]}}}
        self.slices_file = os.path.join(w.herd, "zug.slices")

    def tearDown(self):
        self.w.close()

    def mk(self, name, changes, header=None, listed=True):
        w, prs, mains, lines = self.w, [], [], []
        for repo, files in changes.items():
            wt = w.worktree(repo, name, f"{name}-{repo}")
            sha = w.commit(wt, files)
            n = w.open_pr(repo, f"{name}-{repo}")
            prs.append(f"{repo}#{n}@{sha}")
            mains.append(f"{repo}@{w.main_sha(repo)}")
            lines.append((repo, f"{name}-{repo}", "origin/main"))
        w.slice(name, lines, header, prs=prs, mains=mains)
        if listed:
            with open(self.slices_file, "a") as f:
                f.write(name + "\n")
        return prs

    def zug(self, *extra, go="Satie: merge what ready", cfg=None):
        path = os.path.join(self.w.herd, "zug.json")
        with open(path, "w") as f:
            json.dump(dict(self.cfg, **(cfg or {})), f)
        args = [self.w.herd, "--slices", self.slices_file] + (["--go", go] if go else []) + list(extra)
        return self.w.run("herd-zug", *args)

    def phase(self, s):
        return he.last(self.w.herd, s)["phase"]

    def runs(self, path=None):
        try:
            with open(path or self.runlog) as f:
                return [ln.strip() for ln in f if ln.strip()]
        except FileNotFoundError:
            return []

    def log(self):
        with open(os.path.join(self.w.herd, "herd-zug.log")) as f:
            return f.read()


class Zug(Base):
    def test_inbox_befund(self):
        inbox = os.path.join(self.w.tmp, "post", "eingang")
        self.w.env.update(HERD_ORCH_INBOX=inbox, HERD_ORCH_PANE="w1:p8")
        fake = os.path.join(self.w.bin, "herdr")
        with open(fake, "w") as f:
            f.write('#!/bin/sh\necho "$*" > "$0.log"\n')
        os.chmod(fake, 0o755)
        self.mk("alpha", {"acme-api": {"tests/a.t": "rot\n"}})
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        self.assertFalse(os.path.exists(fake + ".log"))
        self.assertIn(inbox, self.log())
        with open(inbox) as f:
            row = json.load(f)
        self.assertEqual((row["von"], row["herd"], row["slice"], row["art"]),
                         ("herd-zug", "herd", "alpha", "Befund"))
        self.assertIn("tests/a.t::test", row["text"])

    def test_clean_train_one_run_per_repo_and_one_package(self):
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        self.mk("b", {"acme-api": {"tests/b.t": "ok\n"}, "acme-ui": {"b.tsx": "b\n"}})
        api_main, ui_main = self.w.main_sha("acme-api"), self.w.main_sha("acme-ui")
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        for s in "ab":
            self.assertEqual(self.phase(s), "merged", s)
        # je Repo: einmal main, einmal main + alle Köpfe (alt.t ist schon auf main rot und hält nichts auf)
        self.assertEqual(len([r for r in self.runs() if not r.startswith("lauf --retry")]), 2, self.runs())
        self.assertEqual(len(self.runs(self.uilog)), 2)
        ev = [e for e in he.read(self.w.herd) if e["slice"] == "b" and e["phase"] == "review_ok"][-1]
        self.assertTrue(ev["run_id"].startswith("zug-"))
        self.assertEqual(sorted(ev["main"]), [f"acme-api@{api_main}", f"acme-ui@{ui_main}"])
        self.assertEqual(len(ev["prs"]), 2)
        hdr = he.task_header(self.w.herd, "a")
        self.assertEqual(sorted(hdr["together_with"]), ["b"])
        merges = self.w.calls(["pr", "merge"])
        self.assertEqual(len(merges), 3)
        # API vor UI, ein einziger herd-merge-Lauf
        repos = [c[c.index("--repo") + 1] for c in merges]
        self.assertEqual(repos, ["acme/acme-api", "acme/acme-api", "acme/acme-ui"])
        with open(os.path.join(self.w.herd, "herd-merge.log")) as f:
            self.assertEqual(len(f.readlines()), 1)

    def test_bisection_finds_the_culprit_and_the_rest_merges(self):
        for s in "abde":
            self.mk(s, {"acme-api": {f"tests/{s}.t": "ok\n"}})
        self.mk("c", {"acme-api": {"tests/c.t": "rot\n"}})
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("c"), "review_befund")
        ev = he.last(self.w.herd, "c")
        self.assertTrue(os.path.exists(os.path.join(self.w.herd, ev["befunde_file"])))
        with open(os.path.join(self.w.herd, ev["befunde_file"])) as f:
            self.assertIn("tests/c.t::test", f.read())
        for s in "abde":
            self.assertEqual(self.phase(s), "merged", s)
        full = [r for r in self.runs() if not r.startswith("lauf --retry")]
        # main, alle fünf, Hälften bis zum Schuldigen, Rest: deutlich weniger als 2 Läufe je Slice
        self.assertLessEqual(len(full), 6, full)

    def test_cross_repo_culprit_takes_its_api_pr_out_too(self):
        self.mk("x", {"acme-api": {"tests/x.t": "ok\n"}, "acme-ui": {"x.tsx": "LINTERR\n"}})
        self.mk("y", {"acme-api": {"tests/y.t": "ok\n"}})
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("x"), "review_befund")
        self.assertEqual(self.phase("y"), "merged")
        self.assertEqual(self.w.pr("acme-api", 1)["state"], "OPEN")  # x's API-PR
        ev = [e for e in he.read(self.w.herd) if e["slice"] == "y" and e["phase"] == "review_ok"][-1]
        self.assertTrue(ev["run_id"].startswith("zug-"))

    def test_conflict_with_train_defers_conflict_with_main_is_befund(self):
        self.mk("p", {"acme-api": {"shared.txt": "p\n"}})
        self.mk("q", {"acme-api": {"shared.txt": "q\n"}})
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("p"), "merged")
        self.assertEqual(self.phase("q"), "review_ok")  # zurückgestellt, nicht bestraft
        self.assertIn("zurückgestellt q", self.log())
        # im nächsten Zug kollidiert q mit dem neuen main → sofort fix_queued mit prio=0 und restack, ohne Befund
        rc, out, err = self.zug()
        evs = [e for e in he.read(self.w.herd) if e["slice"] == "q"]
        self.assertEqual([e["phase"] for e in evs[-2:]], ["review_ok", "fix_queued"], out + err)
        last = evs[-1]
        self.assertEqual((last["by"], last["prio"], last["restack"]), ("merge", 0, True))
        self.assertIn("Konflikt mit main", last["note"])
        with open(last["befunde_file"]) as f:
            self.assertIn("acme-api#2 (acme-api)", f.read())
        self.assertIn("HERD_ORCH_PANE fehlt", self.log())   # no pane to wake in the test: logged only

    def test_auto_fix_max_zero_leaves_the_finding_to_the_orchestrator(self):
        self.mk("p", {"acme-api": {"shared.txt": "p\n"}})
        self.mk("q", {"acme-api": {"shared.txt": "q\n"}})
        off = {"auto_fix": {"max": 0}}
        self.zug(cfg=off)
        rc, out, err = self.zug(cfg=off)
        self.assertEqual(self.phase("q"), "review_befund", out + err)
        self.assertIn("schon 0 automatische Fixrunden", self.log())

    def test_changed_head_does_not_ride(self):
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        wt = os.path.join(self.w.wtroot, "acme-api", "a")
        self.w.commit(wt, {"tests/a2.t": "ok\n"})
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("a"), "review_ok")
        self.assertIn("volles Review nötig", self.log())
        self.assertEqual(self.w.calls(["pr", "merge"]), [])

    def test_main_moving_during_the_check_is_rechecked_not_merged_stale(self):
        # 09.12.: #600 landete mitten im Zug; herd-merge lehnte danach alles als veraltet ab
        pusher = os.path.join(self.w.tmp, "pusher")
        self.w.sh(self.w.tmp, "git", "clone", "-q", os.path.join(self.w.tmp, "acme-api.git"), pusher)
        with open(self.hook, "w") as f:
            f.write(f"cd {pusher} && echo neu > neu.txt && git add -A && git commit -qm neu && "
                    "git push -q origin HEAD:main\n")
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        self.assertIn("main hat sich während der Prüfung bewegt", self.log())
        self.assertEqual(self.phase("a"), "merged")
        ok = [e for e in he.read(self.w.herd) if e["slice"] == "a" and e["phase"] == "review_ok"][-1]
        moved = self.w.sh(pusher, "git", "rev-parse", "HEAD")
        self.assertEqual(ok["main"], [f"acme-api@{moved}"])

    def test_flaky_red_is_retried_not_blamed(self):
        self.mk("w", {"acme-api": {"tests/w.t": "wackel\n"}})
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("w"), "merged")
        self.assertTrue(any(r.startswith("lauf --retry tests/w.t::test") for r in self.runs()), self.runs())


    def test_halt_after_the_check_writes_and_merges_nothing(self):
        # Review MED-1: eine vor dem Halt begonnene Prüfung darf danach weder review_ok schreiben noch mergen
        tree = self.w.sh(self.w.tmp, "git", "-C", os.path.join(self.w.tmp, "acme-api.git"), "rev-parse", "main^{tree}")
        os.makedirs(os.path.join(self.w.tmp, "cache", "acme-api"))
        with open(os.path.join(self.w.tmp, "cache", "acme-api", f"{tree}.rot"), "w") as f:
            f.write("tests/alt.t::test\n")  # main aus dem Cache: der einzige Lauf ist der gemeinsame
        with open(self.hook, "w") as f:
            f.write(f"touch {os.path.join(self.w.herd, 'herd-zug.halt')}\n")
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        rc, out, err = self.zug()
        self.assertEqual(rc, 3, out + err)
        self.assertEqual(len(self.runs()), 1, self.runs())
        self.assertEqual(self.phase("a"), "review_ok")
        self.assertFalse([e for e in he.read(self.w.herd) if str(e.get("run_id", "")).startswith("zug-")])
        self.assertNotIn("together_with", he.task_header(self.w.herd, "a"))
        self.assertEqual(self.w.calls(["pr", "merge"]), [])

    def test_partner_not_on_the_list_keeps_the_package_out(self):
        # Review MED-2: nie etwas mergen, das selbst kein Merge-Wort hat
        self.mk("b", {"acme-api": {"tests/b.t": "ok\n"}}, header={"together_with": "d"})
        self.mk("d", {"acme-ui": {"d.tsx": "d\n"}}, listed=False)
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("b"), "review_ok")
        self.assertEqual(self.phase("d"), "review_ok")
        self.assertIn("Partner d steht nicht auf der Liste", self.log())
        self.assertEqual(self.w.calls(["pr", "merge"]), [])

    def test_pytest_error_and_abnormal_exit_are_red(self):
        # Review MED-3: Fixture-Fehler (ERROR) und ein Abbruch (Exit 3) gelten nie als grün
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        self.mk("e", {"acme-api": {"tests/e.t": "fehler\n"}})
        self.mk("x", {"acme-api": {"tests/x.t": "abbruch\n"}})
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("a"), "merged")
        self.assertEqual(self.phase("e"), "review_befund")
        self.assertIn("tests/e.t::test", he.last(self.w.herd, "e")["note"])
        self.assertEqual(self.phase("x"), "review_befund")
        self.assertIn("pytest: Exit 3", he.last(self.w.herd, "x")["note"])


class Arbeitsbaum(Base):
    def test_fixed_tree_kept_deps_only_on_change_tmp_removed(self):
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        wt = os.path.join(self.w.tmp, "zugwt", "acme-api", "_zug")
        self.assertTrue(os.path.isdir(os.path.join(wt, "keepdir")))
        self.assertEqual(len(self.runs(self.depslog)), 1)
        self.assertFalse(os.path.exists(os.path.join(self.w.tmp, "zugwt", "acme-api", "_zug.tmp")))
        self.assertTrue(all("_zug.tmp" in r for r in self.runs()))
        with open(os.path.join(wt, "junk.txt"), "w") as f:
            f.write("x")
        self.mk("b", {"acme-api": {"tests/b.t": "ok\n"}})
        rc, out, err = self.zug()
        self.assertEqual(self.phase("b"), "merged", out + err)
        self.assertEqual(len(self.runs(self.depslog)), 1, "deps neu, obwohl unverändert")
        self.assertTrue(os.path.isdir(os.path.join(wt, "keepdir")))
        self.assertFalse(os.path.exists(os.path.join(wt, "junk.txt")))
        self.mk("c", {"acme-api": {"deps.txt": "a==2\n"}})
        rc, out, err = self.zug()
        self.assertEqual(self.phase("c"), "merged", out + err)
        self.assertEqual(len(self.runs(self.depslog)), 2)

    def test_fixed_tree_must_be_our_worktree(self):
        # Review LOW-2: ein Ordner _zug ohne eigenen Git-Bezug liegt hier in einem fremden Repo — nie dort aufräumen
        other = os.path.join(self.w.tmp, "fremd")
        self.w.sh(self.w.tmp, "git", "init", "-q", other)
        os.makedirs(os.path.join(other, "acme-api", "_zug"))
        with open(os.path.join(other, "wichtig.txt"), "w") as f:
            f.write("bleibt\n")
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        rc, out, err = self.zug(cfg={"worktree_root": other})
        self.assertEqual(rc, 1, out + err)
        self.assertIn("kein Worktree von", self.log())
        self.assertTrue(os.path.exists(os.path.join(other, "wichtig.txt")))
        self.assertEqual(self.phase("a"), "review_ok")

    def test_low_disk_cleans_up_then_waits(self):
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        halt = os.path.join(self.w.herd, "herd-zug.halt")
        stale = os.path.join(self.w.tmp, "zugwt", "acme-api", "_zug.tmp")
        os.makedirs(stale)
        rc, out, err = self.zug(cfg={"min_free_gb": 10 ** 9, "disk_cleanup": [f"touch {halt}"]})
        self.assertEqual(rc, 3, out + err)
        self.assertIn("räume auf", self.log())
        self.assertIn("warte", self.log())
        self.assertFalse(os.path.exists(stale))
        self.assertEqual(self.runs(), [])
        self.assertEqual(self.phase("a"), "review_ok")
        self.assertEqual(self.w.calls(["pr", "merge"]), [])


class Cache(Base):
    def test_main_run_cached_per_tree_for_api_and_ui(self):
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}, "acme-ui": {"a.tsx": "a\n"}})
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        api1, ui1 = len(self.runs()), len(self.runs(self.uilog))
        self.mk("b", {"acme-api": {"tests/b.t": "ok\n"}, "acme-ui": {"b.tsx": "b\n"}})
        rc, out, err = self.zug()
        self.assertEqual(self.phase("b"), "merged", out + err)
        # main nach dem ersten Zug = geprüfter Baum des ersten Zugs → nur der Lauf mit dem neuen PR
        self.assertEqual(len(self.runs()) - api1, 1, self.runs())
        self.assertEqual(len(self.runs(self.uilog)) - ui1, 1)
        self.assertEqual(self.log().count("aus dem Cache"), 2)
        cached = os.listdir(os.path.join(self.w.tmp, "cache", "acme-ui"))
        self.assertTrue(cached)


class Vorrang(Base):
    def test_parallel_by_free_memory(self):
        free = zugmod.mem_available_mb()
        z = zugmod.Zug(self.w.herd, zugmod.load_config_dict(dict(self.cfg, parallel={"high_mb": 0})), "", None, None)
        self.assertEqual(z.parallel()[0], "-n 6")
        z = zugmod.Zug(self.w.herd, zugmod.load_config_dict(dict(self.cfg, parallel={"high_mb": free + 10 ** 6,
                                                                                    "serial_below_mb": 0})), "", None,
                       None)
        self.assertEqual(z.parallel()[0], "-n 3")
        z = zugmod.Zug(self.w.herd, zugmod.load_config_dict(dict(self.cfg, parallel={"high_mb": free + 10 ** 6,
                                                                                    "serial_below_mb": free + 10 ** 6})),
                       "", None, None)
        self.assertEqual(z.parallel()[0], "")

    def test_parallel_three_steps(self):
        free = zugmod.mem_available_mb()
        big = free + 10 ** 6
        z = zugmod.Zug(self.w.herd, zugmod.load_config_dict(dict(self.cfg, parallel={
            "high_mb": big, "mid_mb": 0, "mid": 5, "serial_below_mb": 0})), "", None, None)
        self.assertEqual(z.parallel()[0], "-n 5")
        z = zugmod.Zug(self.w.herd, zugmod.load_config_dict(dict(self.cfg, parallel={
            "high_mb": big, "mid_mb": big, "mid": 5, "serial_below_mb": 0})), "", None, None)
        self.assertEqual(z.parallel()[0], "-n 3")
        z = zugmod.Zug(self.w.herd, zugmod.load_config_dict(dict(self.cfg, parallel={"high_mb": 0, "high": 8,
                                                                                    "mid_mb": 0, "mid": 5})), "", None,
                       None)
        self.assertEqual(z.parallel()[0], "-n 8")

    def test_suite_slot_shared_and_n6_when_memory_free(self):
        lock = os.path.join(self.w.tmp, "suite.lock")
        held = open(lock, "a")
        fcntl.flock(held, fcntl.LOCK_EX | fcntl.LOCK_NB)  # Platz 1 belegt ein Worker
        try:
            self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
            rc, out, err = self.zug(cfg={"slot": {"lock": lock, "slots": 2, "min_free_mb": 0},
                                         "parallel": {"high_mb": 0}})
            self.assertEqual(rc, 0, out + err)
            self.assertIn("Testplatz 2/2", self.log())
            self.assertTrue(all("-n 6" in r for r in self.runs() if not r.startswith("lauf --retry")), self.runs())
        finally:
            held.close()


class Schleife(Base):
    def test_loop_runs_train_and_stops_on_halt(self):
        halt = os.path.join(self.w.herd, "herd-zug.halt")
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        rc, out, err = self.zug("--loop", "--pause", "0.2", cfg={"after_merge": f"touch {halt}"})
        self.assertEqual(rc, 3, out + err)
        self.assertEqual(self.phase("a"), "merged")
        self.assertIn("Ende (halt-Datei)", self.log())

    def test_loop_does_not_retry_an_unchanged_failed_unit(self):
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        self.w.set_pr("acme-api", 1, fail_merge=True)
        # genug Zeit für die erste Runde auch auf einer ausgelasteten Maschine, danach nur noch Leerlaufrunden
        until = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 20))
        rc, out, err = self.zug("--loop", "--pause", "0.3", "--until", until, cfg={"stop_pause_s": 0.3})
        self.assertEqual(rc, 3, out + err)
        self.assertEqual(self.log().count("Zug zug-"), 1, self.log())
        self.assertIn("herd-merge Exit 1", self.log())
        self.assertEqual(self.log().count("kein Slice wartet auf den Zug"), 1, self.log())

    def test_idle_loop_reports_a_waiting_reason_once(self):
        # sonst schreibt die Schleife jede Minute eine Zeile je nicht fertiger Slice ins Log
        self.w.slice("n", [("acme-api", "n-acme-api", "origin/main")], phase="working")
        with open(self.slices_file, "a") as f:
            f.write("n\n")
        until = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 3))
        rc, out, err = self.zug("--loop", "--pause", "0.2", "--until", until)
        self.assertEqual(rc, 3, out + err)
        self.assertEqual(self.log().count("nicht im Zug: n — ist working"), 1, self.log())
        self.assertEqual(self.log().count("kein Slice wartet auf den Zug"), 1, self.log())

    def test_loop_ends_at_until(self):
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        rc, out, err = self.zug("--loop", "--until", "2000-01-01T00:00:00Z")
        self.assertEqual(rc, 3, out + err)
        self.assertIn("Ende (Zeitende)", self.log())
        self.assertEqual(self.phase("a"), "review_ok")


class Aufruf(Base):
    def test_never_without_go(self):
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        rc, out, err = self.zug(go=None)
        self.assertEqual(rc, 2)
        self.assertIn("--go", err)
        self.assertEqual(self.w.calls(), [])

    def test_dry_run_and_check_only_write_nothing(self):
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        self.mk("c", {"acme-api": {"tests/c.t": "rot\n"}})
        before = he.read(self.w.herd)
        rc, out, err = self.zug("--dry-run", go=None)
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.runs(), [])
        rc, out, err = self.zug("--check-only", go=None)
        self.assertEqual(rc, 0, out + err)
        self.assertIn("BEFUND c", self.log())
        self.assertEqual(he.read(self.w.herd), before)
        self.assertEqual(self.w.calls(["pr", "merge"]), [])
        self.assertFalse([f for f in os.listdir(self.w.herd) if ".befunde-" in f])

    def test_unlisted_and_partner_not_ready_stay_out(self):
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}}, listed=False)
        self.mk("b", {"acme-api": {"tests/b.t": "ok\n"}}, header={"together_with": "d"})
        self.w.slice("d", [("acme-ui", "d-acme-ui", "origin/main")], phase="accepted")
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("a"), "review_ok")
        self.assertEqual(self.phase("b"), "review_ok")
        self.assertIn("Partner d ist accepted", self.log())


class Diagnose(Base):
    """Neues Rot: nur die roten Tests laufen noch, je Einheit auf eigenem Baum, dann Paare, dann Gegenprobe."""

    def full_runs(self):
        return [r for r in self.runs() if not r.startswith("lauf --retry")]

    def test_one_culprit_found_with_red_tests_only(self):
        for s in "abd":
            self.mk(s, {"acme-api": {f"tests/{s}.t": "ok\n"}})
        self.mk("c", {"acme-api": {"tests/c.t": "rot\n"}})
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("c"), "review_befund")
        self.assertIn("tests/c.t::test", he.last(self.w.herd, "c")["note"])
        for s in "abd":
            self.assertEqual(self.phase(s), "merged", s)
        # main und einmal alle zusammen — keine Hälfte mit der vollen Suite, kein zweiter Volllauf (c brachte nur Tests)
        self.assertEqual(len(self.full_runs()), 2, self.runs())
        self.assertIn("c allein rot", self.log())
        diag = [r for r in self.runs() if "_zug.d" in r]
        self.assertTrue(diag and all(r.startswith("lauf --retry tests/c.t::test") for r in diag), self.runs())
        for i in (1, 2, 3):
            self.assertTrue(os.path.isdir(os.path.join(self.w.tmp, "zugwt", "acme-api", f"_zug.d{i}")))

    def test_pair_red_only_together_takes_the_later_one_out(self):
        self.mk("p", {"acme-api": {"tests/pq.t": "from lib import q\npaar lib/q.py\n"}})
        self.mk("r", {"acme-api": {"tests/r.t": "ok\n"}})
        self.mk("q", {"acme-api": {"lib/q.py": "x = 1\n"}})
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("q"), "review_befund", self.log())
        ev = he.last(self.w.herd, "q")
        self.assertIn("nur zusammen mit p", ev["note"])
        self.assertIn("tests/pq.t::test", ev["note"])
        self.assertEqual(self.phase("p"), "merged")
        self.assertEqual(self.phase("r"), "merged")
        self.assertIn("Paar p + q rot", self.log())
        # q änderte Code außerhalb der Tests: für den Rest ein Volllauf wie bisher
        self.assertEqual(len(self.full_runs()), 3, self.runs())

    def test_red_only_under_load_is_flaky_listed_and_the_train_goes_on(self):
        inbox = os.path.join(self.w.tmp, "post", "eingang")
        self.w.env.update(HERD_ORCH_INBOX=inbox)
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        self.mk("w", {"acme-api": {"tests/w.t": "wackel2\n"}})
        rc, out, err = self.zug(cfg={"ruhig_warten_s": 0})
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("w"), "merged", self.log())
        self.assertEqual(self.phase("a"), "merged")
        self.assertFalse([e for e in he.read(self.w.herd) if e["phase"] == "review_befund"])
        with open(os.path.join(self.w.herd, "wackel-tests.txt")) as f:
            row = f.read().strip().split("\t")
        self.assertEqual(row[0], "tests/w.t::test")
        self.assertTrue(row[2].startswith("zug-"))
        with open(inbox) as f:
            rows = [json.loads(ln) for ln in f]
        self.assertEqual([r["art"] for r in rows], ["Wackler"])
        self.assertIn("tests/w.t::test", rows[0]["text"])
        self.assertIn("Gegenprobe Gesamtbaum seriell", self.log())

    def test_abnormal_exit_falls_back_to_bisection_with_full_runs(self):
        for s in "ab":
            self.mk(s, {"acme-api": {f"tests/{s}.t": "ok\n"}})
        self.mk("x", {"acme-api": {"tests/x.t": "abbruch\n"}})
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("x"), "review_befund")
        self.assertNotIn("Diagnose nur mit", self.log())
        self.assertGreater(len(self.full_runs()), 2)

    def test_triage_runs_beside_the_diagnosis_and_decides_nothing(self):
        inbox = os.path.join(self.w.tmp, "post", "eingang")
        self.w.env.update(HERD_ORCH_INBOX=inbox, OPENAI_API_KEY="nie-weitergeben")
        seen = os.path.join(self.w.tmp, "triage-env")
        cmd = f'cat {{prompt}}; echo "key=$OPENAI_API_KEY" > {seen}'
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        self.mk("c", {"acme-api": {"tests/c.t": "rot\n"}})
        rc, out, err = self.zug(cfg={"triage_cmd": cmd})
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("c"), "review_befund")
        self.assertEqual(self.phase("a"), "merged")
        tri = [f for f in os.listdir(self.w.herd) if f.endswith(".triage.md")]
        self.assertEqual(len(tri), 1, os.listdir(self.w.herd))
        with open(os.path.join(self.w.herd, tri[0])) as f:
            text = f.read()
        self.assertIn("tests/c.t::test", text)
        self.assertIn("### acme-api#", text)          # die Diffs der Einheiten
        self.assertIn("du bist beratend", text.lower())
        with open(seen) as f:
            self.assertEqual(f.read().strip(), "key=")
        with open(inbox) as f:
            arts = sorted(json.loads(ln)["art"] for ln in f)
        self.assertEqual(arts, ["Befund", "Triage"])
        # kein Rest im Arbeitsordner der Triage
        self.assertFalse([d for d in os.listdir(os.path.join(self.w.tmp, "zugwt", "acme-api")) if "triage" in d])

    def test_cross_check_that_cannot_run_acquits_nothing(self):
        """Lässt sich die Gegenprobe nicht auschecken, gilt der Test nicht als Wackler: Halbierung wie vor der Diagnose."""
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        self.mk("w", {"acme-api": {"tests/w.t": "wackel2\n"}})
        # zweiter Merge in einem Diagnose-Baum scheitert (nur die Gegenprobe mischt dort zwei Einheiten)
        hook = os.path.join(self.cfg["repos"]["acme-api"]["src"], ".git", "hooks", "pre-merge-commit")
        with open(hook, "w") as f:
            f.write('#!/bin/sh\ncase "$PWD" in *_zug.d*) git rev-parse -q --verify HEAD^2 >/dev/null && exit 1;; '
                    'esac\nexit 0\n')
        os.chmod(hook, 0o755)
        rc, out, err = self.zug(cfg={"ruhig_warten_s": 0})
        log = self.log()
        self.assertEqual(rc, 0, out + err)
        self.assertIn("Gegenprobe lief nicht", log)
        # wie vor der Diagnose: Halbierung mit vollen Läufen findet w (der Gesamtbaum war rot), Befund statt Wackler
        self.assertEqual(self.phase("w"), "review_befund", log)
        self.assertEqual(self.phase("a"), "merged")
        self.assertFalse(os.path.exists(os.path.join(self.w.herd, "wackel-tests.txt")))
        self.assertNotIn("WACKLER", log)

    def test_each_diagnosis_run_takes_a_test_slot(self):
        """Diagnose-Läufe nehmen je einen Platz der Test-Sperre; ist nur einer frei, laufen sie nacheinander."""
        lock = os.path.join(self.w.tmp, "suite.lock")
        held = [open(lock, "a"), open(lock + ".2", "a")]
        for fd in held:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)   # zwei Worker-Suiten laufen
        try:
            for s in "abd":
                self.mk(s, {"acme-api": {f"tests/{s}.t": "ok\n"}})
            self.mk("c", {"acme-api": {"tests/base.t": "rot\n"}})   # der rote Test liegt in jedem Baum
            self.w.env.update(ZUG_EXKLUSIV="1")
            rc, out, err = self.zug(cfg={"slot": {"lock": lock, "slots": 3, "min_free_mb": 0}})
            log = self.log()
            self.assertEqual(rc, 0, out + err)
            self.assertEqual(self.phase("c"), "review_befund", log)
            self.assertFalse(os.path.exists(self.runlog + ".x"), "Diagnose-Läufe liefen zugleich")
            self.assertIn("Testplatz 3/3 (_zug.d", log)
        finally:
            for fd in held:
                fd.close()


class Spur(Base):
    def test_ui_unit_merges_in_its_own_lane_despite_a_red_api(self):
        self.mk("u", {"acme-ui": {"u.tsx": "u\n"}})
        self.mk("x", {"acme-api": {"tests/x.t": "stumm\n"}})
        rc, out, err = self.zug()
        self.assertEqual(rc, 1, out + err)
        self.assertEqual(self.phase("u"), "merged", self.log())
        self.assertEqual(self.phase("x"), "review_ok")
        log = self.log()
        self.assertIn("STOPP", log)
        self.assertLess(log.index("gemergt: u"), log.index("acme-api: Prüfung mit x"))
        ok = [e for e in he.read(self.w.herd) if e["slice"] == "u" and e["phase"] == "review_ok"][-1]
        self.assertTrue(ok["run_id"].endswith("-schnell"))

    def test_mixed_unit_rechecks_ui_on_the_new_main(self):
        self.mk("u", {"acme-ui": {"u.tsx": "u\n"}})
        self.mk("m", {"acme-api": {"tests/m.t": "ok\n"}, "acme-ui": {"m.tsx": "m\n"}})
        ui_main0 = self.w.main_sha("acme-ui")
        rc, out, err = self.zug()
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("u"), "merged")
        self.assertEqual(self.phase("m"), "merged")
        # m wurde in der UI gegen den main nach u geprüft, sonst lehnte herd-merge es als veraltet ab
        ok = [e for e in he.read(self.w.herd) if e["slice"] == "m" and e["phase"] == "review_ok"][-1]
        ui = [x for x in ok["main"] if x.startswith("acme-ui@")]
        self.assertEqual(len(ui), 1)
        self.assertNotEqual(ui[0], f"acme-ui@{ui_main0}")
        with open(os.path.join(self.w.herd, "herd-merge.log")) as f:
            self.assertEqual(len(f.readlines()), 2)   # zwei Spuren, zwei herd-merge-Läufe

    def test_ui_stacked_on_api_in_the_train_rides_with_its_base(self):
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        self.mk("u", {"acme-ui": {"u.tsx": "u\n"}}, header={"stacked_on": "a"})
        rc, out, err = self.zug()
        log = self.log()
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(self.phase("a"), "merged", log)
        self.assertEqual(self.phase("u"), "merged", log)
        self.assertIn("u ist auf a gestapelt: fährt mit a als Paket", log)
        self.assertNotIn("Spur schnell", log)
        with open(os.path.join(self.w.herd, "herd-merge.log")) as f:
            self.assertEqual(len(f.readlines()), 1)


class Konfig(Base):
    def test_config_reread_every_round(self):
        mark = os.path.join(self.w.tmp, "after.log")
        halt = os.path.join(self.w.herd, "herd-zug.halt")
        cfg_path = os.path.join(self.w.herd, "zug.json")
        zwei = os.path.join(self.w.tmp, "zwei.sh")
        with open(zwei, "w") as f:
            f.write(f'echo "zwei $1" >> {mark}; touch {halt}\n')
        neu = os.path.join(self.w.tmp, "neu.json")
        with open(neu, "w") as f:
            json.dump(dict(self.cfg, after_merge=f"bash {zwei} {{slice}}"), f)
        eins = os.path.join(self.w.tmp, "eins.sh")
        with open(eins, "w") as f:
            f.write(f'echo "eins $1" >> {mark}; cat {neu} > {cfg_path}; echo b >> {self.slices_file}\n')
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        self.mk("b", {"acme-api": {"tests/b.t": "ok\n"}}, listed=False)
        until = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 120))
        rc, out, err = self.zug("--loop", "--pause", "0.2", "--until", until,
                                cfg={"after_merge": f"bash {eins} {{slice}}"})
        self.assertEqual(rc, 3, out + err)
        with open(mark) as f:
            self.assertEqual(f.read().split("\n")[:2], ["eins a", "zwei b"])

    def test_broken_config_keeps_the_previous_one(self):
        cfg_path = os.path.join(self.w.herd, "zug.json")
        hook = os.path.join(self.w.tmp, "kaputt.sh")
        with open(hook, "w") as f:
            f.write(f"echo '{{kaputt' > {cfg_path}\n")
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        until = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 15))
        rc, out, err = self.zug("--loop", "--pause", "0.2", "--until", until, cfg={"after_merge": f"bash {hook}"})
        self.assertEqual(rc, 3, out + err)
        self.assertEqual(self.phase("a"), "merged")
        self.assertEqual(self.log().count("unlesbar, bleibe bei der vorigen"), 1, self.log())
        self.assertIn("Ende (Zeitende)", self.log())


class Schatten(Base):
    def test_shadow_run_shares_nothing_and_sees_a_staged_red(self):
        held = open(os.path.join(self.w.herd, "herd-zug.lock"), "w")
        fcntl.flock(held, fcntl.LOCK_EX | fcntl.LOCK_NB)   # der laufende Zug
        try:
            src = self.cfg["repos"]["acme-api"]["src"]
            probe = os.path.join(self.w.tmp, "probe")
            self.w.sh(src, "git", "fetch", "-q", "origin")
            self.w.sh(src, "git", "worktree", "add", "-q", "--detach", probe, "origin/main")
            # lokaler Commit im Objektspeicher von src, nicht gepusht
            with open(os.path.join(probe, "tests", "probe.t"), "w") as f:
                f.write("rot\n")
            self.w.sh(probe, "git", "add", "-A")
            self.w.sh(probe, "git", "commit", "-qm", "gestellter Rotfall")
            sha = self.w.sh(probe, "git", "rev-parse", "HEAD")
            self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
            before = he.read(self.w.herd)
            refs = self.w.sh(src, "git", "for-each-ref")
            seen = os.path.join(self.w.tmp, "triage-pwd")
            rc, out, err = self.zug("--check-only", "--baum-suffix", "_schatten", "--probe", f"rotfall=acme-api@{sha}",
                                    go=None, cfg={"triage_cmd": f"pwd > {seen}; ls tests >> {seen}"})
            self.assertEqual(rc, 0, out + err)
            with open(os.path.join(self.w.herd, "herd-zug_schatten.log")) as f:
                log = f.read()
            self.assertIn("BEFUND probe:rotfall", log)
            self.assertIn("tests/probe.t::test", log)
            self.assertIn("nur geprüft: sauber a", log)
            self.assertFalse(os.path.exists(os.path.join(self.w.herd, "herd-zug.log")))
            self.assertTrue(os.path.exists(os.path.join(self.w.herd, "herd-zug_schatten.state.json")))
            root = os.path.join(self.w.tmp, "zugwt", "acme-api")
            self.assertTrue(os.path.isdir(os.path.join(root, "_zug_schatten")))
            self.assertTrue(os.path.isdir(os.path.join(root, "_zug_schatten.d1")))
            self.assertFalse(os.path.exists(os.path.join(root, "_zug")))
            self.assertEqual(he.read(self.w.herd), before)
            self.assertEqual(self.w.calls(["pr", "merge"]), [])
            # eigener Klon: keine Refs im Live-Klon geholt, die Schattenbäume hängen nicht an ihm
            self.assertEqual(self.w.sh(src, "git", "for-each-ref"), refs)
            common = self.w.sh(os.path.join(root, "_zug_schatten"), "git", "rev-parse", "--path-format=absolute",
                               "--git-common-dir")
            self.assertNotEqual(os.path.realpath(common), os.path.realpath(os.path.join(src, ".git")))
            self.assertNotIn("_zug_schatten", self.w.sh(src, "git", "worktree", "list"))
            # die Triage las im geprüften Stand (mit der Probe), nicht im Live-Checkout, und räumte auf
            with open(seen) as f:
                lines = f.read().split()
            self.assertTrue(lines[0].startswith(os.path.join(root, "_zug_schatten.triage")), lines)
            self.assertIn("probe.t", lines)
            self.assertFalse([d for d in os.listdir(root) if "triage" in d])
        finally:
            held.close()

    def test_probe_needs_check_only(self):
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}})
        rc, out, err = self.zug("--probe", "x=acme-api@abcdef1")
        self.assertEqual(rc, 2)
        self.assertIn("--check-only", err)


class Mechanisch(unittest.TestCase):
    def test_test_files_and_imports(self):
        self.assertTrue(zugmod.is_test_file("tests/api/test_x.py"))
        self.assertTrue(zugmod.is_test_file("src/foo/bar.test.ts"))
        self.assertFalse(zugmod.is_test_file("tests/conftest.py"))
        self.assertFalse(zugmod.is_test_file("src/gst_gen_api/x.py"))
        d = self.enterContext(__import__("tempfile").TemporaryDirectory())
        os.makedirs(os.path.join(d, "tests", "aga"))
        with open(os.path.join(d, "tests", "aga", "test_v.py"), "w") as f:
            f.write("import json\nfrom gst_gen_api.aga import vorschlag as v\nfrom . import hilfe\n")
        imp = zugmod.imported_paths(d, "tests/aga/test_v.py")
        t = "tests/aga/test_v.py"
        self.assertTrue(zugmod.touches({"src/gst_gen_api/aga/vorschlag.py"}, t, imp))
        self.assertTrue(zugmod.touches({"tests/aga/hilfe.py"}, t, imp))
        self.assertTrue(zugmod.touches({"tests/conftest.py"}, t, imp))
        self.assertFalse(zugmod.touches({"other/conftest.py"}, t, imp))
        self.assertFalse(zugmod.touches({"src/gst_gen_api/karte.py"}, t, imp))

    def test_only_conflicts_and_configured_test_files_are_mechanical(self):
        m = zugmod.mechanisch
        self.assertEqual(m("Konflikt mit main abc", {"acme-api#2 (acme-api)"}), "Konflikt mit main")
        red = {"tests/test_routes.py::test_table"}
        self.assertIsNone(m("neu rot: 1", red))   # default: no test file counts as mechanical
        self.assertEqual(m("neu rot: 1", red, ["tests/test_routes.py"]), "nur tests/test_routes.py")
        self.assertIsNone(m("neu rot: 2", red | {"tests/test_x.py::t"}, ["tests/test_routes.py"]))
        self.assertEqual(zugmod.load_config_dict({})["auto_fix"], {"max": 2, "tests": []})

    def test_befund_file_round_trip(self):
        path = os.path.join(self.enterContext(__import__("tempfile").TemporaryDirectory()), "b.md")
        with open(path, "w") as f:
            f.write("# s: Merge-Zug zug-1 — neu rot: 1\n\n## Neu rot bzw. Konflikt\n\n- `tests/a.py::t`\n\n## Prüfen\n")
        self.assertEqual(zugmod.befund_lesen(path), ("neu rot: 1", {"tests/a.py::t"}))


class Kopfzeilen(Base):
    def test_train_header_written_and_restored(self):
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}}, header={"together_with": "e", "tickets": "1"})
        self.mk("b", {"acme-api": {"tests/b.t": "ok\n"}})
        h = self.w.herd
        zugmod.set_train_headers(h, ["a", "b"], "zug-1")
        self.assertEqual(sorted(he.task_header(h, "a")["together_with"]), ["b", "e"])
        self.assertEqual(he.task_header(h, "b")["together_with"], ["a"])
        self.assertEqual(he.task_header(h, "a")["tickets"], ["1"])
        zugmod.strip_train_headers(h)
        self.assertEqual(he.task_header(h, "a")["together_with"], ["e"])
        self.assertNotIn("together_with", he.task_header(h, "b"))
        with open(os.path.join(h, "b.task.md")) as f:
            self.assertIn("# b task", f.read())


    def test_run_without_candidates_restores_headers_and_merges_nothing(self):
        self.mk("a", {"acme-api": {"tests/a.t": "ok\n"}}, header={"together_with": "e"})
        self.mk("b", {"acme-api": {"tests/b.t": "ok\n"}})
        zugmod.set_train_headers(self.w.herd, ["a", "b"], "zug-1")
        self.slices_file = os.devnull
        rc, out, err = self.zug(go="nur Kopfzeilen")
        self.assertEqual(rc, 0, out + err)
        self.assertEqual(he.task_header(self.w.herd, "a")["together_with"], ["e"])
        self.assertNotIn("together_with", he.task_header(self.w.herd, "b"))
        self.assertEqual(self.w.calls(["pr", "merge"]), [])


if __name__ == "__main__":
    prog = unittest.main(exit=False, verbosity=1)
    r = prog.result
    print(f"herd-zug tests: {r.testsRun - len(r.failures) - len(r.errors)} passed, "
          f"{len(r.failures) + len(r.errors)} failed")
    sys.exit(0 if r.wasSuccessful() else 1)
