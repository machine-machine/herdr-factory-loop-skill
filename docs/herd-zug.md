# herd-zug — Merge-Zug statt Einzelketten

`scripts/herd-zug` prüft alle mergefertigen Slices einer Herde **zusammen** nach und mergt sie als **ein**
`herd-merge`-Paket. Er ersetzt die Kette aus Schleife (`merge-plan30h.sh`), Einzelkette (`merge-kette-11.sh`) und
Nachprüfung (`reprobe.sh`), ohne sie zu ändern: Beide Wege lesen und schreiben dieselben Ereignisse und denselben
Cache, umgestellt wird zwischen zwei Merges.

## Warum

Heute braucht jeder Merge eine eigene Nachprüfung: frischer Worktree mit frischem venv bzw. `node_modules`, volle
Suite auf main (Cache nur bei gleichem Baum), volle Suite mit dem PR, dann `herd-merge`. Das dauert etwa 30 min je
Slice, läuft streng nacheinander, und jedes Setup kostet Platte. Nach jedem Merge ist das review_ok aller anderen
Slices veraltet, und die nächste Nachprüfung beginnt von vorn.

Der Zug prüft je Repo einmal main (meist aus dem Cache) und einmal main + alle PR-Köpfe. Vier API-Slices kosten so
zwei Suiten statt acht.

16.12.: Bei neuem Rot lief die Halbierung je Hälfte die volle API-Suite (26–30 min). Der Zug von 17:50Z brachte so in
2,5 h keinen Merge bei 20 mergefertigen Slices, und mehrere Rote ließen sich nur unter Last nachstellen. Seitdem laufen
bei Rot nur noch die roten Tests (siehe „Rot-Diagnose“), reine UI-Slices fahren in einer eigenen Spur, und ein Konflikt
mit main geht sofort als Restack an einen Worker.

## Was ein Zug tut

1. **Sammeln.** Mitfahren dürfen Slices, die in der Slice-Liste stehen (dort stehen nur Slices mit Merge-Wort;
   `#` am Zeilenanfang = auskommentiert) und `review_ok` sind. Ein Paket aus `together_with` fährt ganz oder gar
   nicht, und nur, wenn jeder Partner selbst auf der Liste steht: Gemergt wird nie etwas ohne eigenes Merge-Wort.
   Nicht mit fahren, mit Grund im Log:
   - PR-Kopf seit dem Review geändert oder PR nicht offen: volles Review nötig;
   - ein Partner ist nicht `review_ok` oder steht nicht auf der Liste;
   - `stacked_on` auf etwas, das weder gemergt ist noch mitfährt. Fährt die Basis mit, wird der Aufsatz mit ihr zu
     einem Paket wie `together_with` (fällt die Basis heraus, fällt er mit; eine UI auf einer API-Basis fährt damit in
     der vollen Spur);
   - kein Prüfrezept für ein Repo des Pakets;
   - `<slice>.merge-order` weicht von der des Zugs ab: fährt im nächsten Zug.
2. **Prüfen, je Repo.** Der feste Arbeitsbaum wird auf main ausgecheckt. Der main-Lauf kommt aus dem Cache oder
   wird frisch gefahren; dabei wird jeder rote Test einmal einzeln wiederholt, damit ein Wackler nicht in den Cache
   gerät. Danach werden alle PR-Köpfe mit `--no-ff` dazugemergt und die Suite läuft noch einmal. **Neu rot** heißt:
   rot mit den PRs, nicht rot auf main, und auch bei einer einzelnen Wiederholung noch rot.
3. **Konflikte.** Kollidiert ein PR-Kopf schon mit main allein, schreibt der Zug für die Slice mit diesem Kopf sofort
   `fix_queued` (`--by merge`) mit `befunde_file`, `prio=0` und `restack=true`, ohne Umweg über `review_befund`
   (siehe „Restack“). Nach `auto_fix.max` solchen Runden wird es wieder ein Befund für den Orchestrator. Kollidiert
   ein Kopf nur mit anderen PRs des Zugs, wird er zurückgestellt: Er bleibt `review_ok` und fährt im nächsten Zug
   auf dem neuen main.
4. **Diagnose bei Rot.** Der Zug sucht die Einheit, die das Rot bringt, und lässt dabei nur die roten Prüfpunkte
   laufen (siehe „Rot-Diagnose“). Die schuldige Einheit geht über `review_running` auf `review_befund` und bekommt
   eine Befunddatei `<slice>.befunde-zug-<lauf>.md` mit den neu roten Tests. Der Rest fährt weiter. Hat die Einheit
   PRs in mehreren Repos, verlässt sie den Zug in allen. Ein schon sauberes Repo wird ohne sie nur dann neu geprüft,
   wenn sie dort mehr als Tests geändert hat. Rot, das sich nur im Gesamtbaum unter Last zeigt, ist ein Wackler: Er
   kommt auf die Wackel-Liste, und der Zug fährt ohne Befund weiter. Lässt sich Rot auch bei geringer Last im
   Gesamtbaum nachstellen, aber keiner Einheit zuordnen, hält der Zug an und schreibt nichts.
5. **main bewegt?** Vor dem Schreiben holt der Zug main noch einmal. Hat sich main während der Prüfung bewegt
   (09.12.: #600 landete mitten im Hand-Zug, und herd-merge lehnte danach alles als veraltet ab), prüft er das
   betroffene Repo neu, höchstens `main_moved_retries` Mal (Vorgabe 2).
6. **Schreiben und Mergen.** Jede verbliebene Slice bekommt `review_running` und `review_ok` mit `prs` (die geprüften
   Köpfe), `main` (der geprüfte main je Repo), `run_id` (`zug-<MMTTThhmmss>`) und den `lows` ihres letzten
   review_ok. In jede Aufgabe kommt eine Kopfzeile `together_with: … # zug <lauf>`; eine schon vorhandene
   `together_with`-Zeile wird dabei in `vorher: …` aufgehoben. Der nächste Zug stellt den alten Stand wieder her,
   bevor er sammelt. Dann läuft **ein** `herd-merge <herd> <slice> --go "<Wortlaut>"` für das ganze Paket, API vor
   UI. Gilt eine `.merge-order`, wird sie als `HERD_MERGE_ORDER` übergeben. Für jede gemergte Slice läuft danach
   `after_merge`.
7. **Nach einem Befund.** Ist `HERD_ORCH_INBOX` gesetzt, schreibt der Zug den Befund in diese Datei.
   `herd-inbox follow` meldet ihn in der Orchestrator-Sitzung, ohne ins Eingabefeld zu tippen.
   Sonst gilt `herdr agent prompt $HERD_ORCH_PANE`, ohne Pane nur das Log.
   Ist der Befund mechanisch (siehe `auto_fix`), schreibt er selbst
   `fix_queued` mit der Befunddatei (`--by merge`), höchstens `auto_fix.max` Mal je Slice; herd-watch setzt den
   Worker dann fort. Rote Tests in den Dateien aus `auto_fix.tests` gelten nur als mechanisch, wenn die Einheit eine
   einzige Slice ist. Wackler, Restacks und Triage-Ergebnisse gehen mit `art` „Wackler“, „Restack“ bzw. „Triage“
   in dieselbe Inbox.
8. **Cache.** Für den geprüften Baum (main + alle Köpfe) wird gemerkt, was dort und schon auf main rot war. Nach
   dem Squash-Merge ist genau das der neue main, und der nächste Zug spart sich den main-Lauf. Das gilt für jedes
   Repo, auch für die UI (rote Prüfpunkte sind dort `tsc` bzw. `lint`). Format und Ordner sind dieselben wie bei
   `reprobe.sh` (`~/.m2herd/state/reprobe-cache/<repo>/<baum>.rot`), beide nutzen also denselben Cache.

## Rot-Diagnose

Ist nach dem Gesamtlauf (main + alle Köpfe eines Repos) etwas neu rot und auch bei der einzelnen Wiederholung im
Gesamtbaum noch rot, laufen von da an **nur die roten Prüfpunkte**: rote Test-IDs mit dem `retry`-Befehl des
pytest-Rezepts, rote Prüfungen ohne Testliste (UI: `tsc`, `lint`) als Ganzes. Dafür hat jedes Repo eigene Bäume
`<worktree_root>/<repo>/_zug.d1` … `_zug.d<diagnose_plaetze>`, mit behaltenem venv bzw. `node_modules` wie `_zug`.
Bis zu `diagnose_plaetze` (Vorgabe 3) Läufe gehen gleichzeitig. Jeder Lauf eines Repos mit `"slot": true` nimmt
wie der Gesamtlauf einen Platz der Test-Sperre (im Log „Testplatz i/n (_zug.d1)“); sind weniger Plätze frei, laufen
entsprechend weniger zugleich. Eine Test-ID, deren Datei im geprüften Baum fehlt
(ein anderer PR bringt sie mit), gilt dort als nicht rot.

1. **main allein.** Was schon auf main rot ist, war nie neu (der Cache war veraltet): Es kommt zu den roten Punkten
   von main.
2. **Jede Einheit allein,** main + Einheit, parallel. Wer das Rot so wiederholt, bekommt den Befund.
3. **Paare.** Bleibt Rot übrig, prüft der Zug Paare der Einheiten, deren Diff die Datei eines roten Tests, eine
   conftest.py darüber oder ein vom Test importiertes Modul ändert (höchstens `diagnose_paare_max`, Vorgabe 15).
   Ist ein Paar rot, verlässt die spätere Einheit den Zug („nur zusammen mit …“ im Befund); die frühere fährt weiter.
4. **Gegenprobe.** Bleibt immer noch Rot übrig, wartet der Zug, bis die Last unter `ruhig_last` liegt (Vorgabe:
   Zahl der Kerne; höchstens `ruhig_warten_s`, Vorgabe 600 s), und lässt die roten Prüfpunkte seriell im Gesamtbaum
   laufen. Sind sie dort grün, ist das ein **Wackler**: eine Zeile je Test in `<herd>/wackel-tests.txt`
   (Test, Zeit, Lauf, Repo, durch Tabulatoren getrennt) und eine Meldung in die Inbox. Der Zug fährt ohne Befund
   weiter. Freisprechen kann nur ein Lauf mit Exit 0, der den Test auch fand. Lässt sich die Gegenprobe nicht fahren
   (Konflikt beim Auschecken, git- oder Systemfehler), gilt nichts als Wackler: Der Zug halbiert wie vor dem 16.12.
   mit vollen Läufen.
5. **Halbierung.** Ist das Rot im Gesamtbaum auch bei geringer Last da, halbiert der Zug wie früher, aber ebenfalls
   nur mit den roten Prüfpunkten.

Lässt sich ein roter Punkt nicht allein wiederholen (pytest bricht mit einem Exit außer 0/1 ab), halbiert der Zug
wie vor dem 16.12. mit vollen Läufen.

**Nach dem Entfernen** der Schuldigen genügt für den Rest ein Lauf der roten Prüfpunkte, und der volle Lauf, der
sonst grün war, bleibt gültig. Hat eine entfernte Einheit in diesem Repo Dateien außerhalb der Tests geändert,
läuft für den Rest die volle Suite wie bisher. Als Test zählt eine Datei unter `tests/`, `test/` oder `__tests__/`
oder mit dem Namen `test_*.py`, `*_test.py`, `*.test.*`, `*.spec.*`; `conftest.py` zählt nicht, weil eine Fixture
fremde Tests ändert.

**Triage (beratend).** Ist `triage_cmd` gesetzt, startet der Zug zu Beginn der Diagnose daneben einen Lese-Agenten.
`{prompt}` im Befehl ist eine Datei mit den roten Tests, dem Fehlertext des Gesamtlaufs und den Diffs der Einheiten.
Die Ausgabe landet in `<herd>/<lauf>.triage.md`, ein Hinweis geht in die Inbox. Die Triage entscheidet nichts, und der
Zug wartet nicht auf sie. Der Befehl läuft in einem eigenen Baum `<repo>/_zug<s>.triage-*/baum` auf genau dem geprüften
Stand (main + Köpfe), nie im Live-Checkout, ohne `OPENAI_*` (nur Plan, nie API); der Baum wird danach entfernt. Nach
`triage_timeout_s` (1200 s) wird er abgebrochen. Vorlage: `opencode run --standalone --archived --agent plan -m
openai/gpt-6.3-astra --file {prompt} '…'` (der Agent `plan` darf nichts ändern).

## Spur je Repo

Eine Einheit ist mergefertig, wenn alle **ihre** Repos grün sind. Einheiten, die nur schnelle Repos berühren, fahren
in einer eigenen Spur vorweg: Prüfen, review_ok und ein eigener `herd-merge`-Lauf, ohne auf die API-Suite zu warten.
Schnell ist ein Repo, dessen Prüfungen keinen Testplatz brauchen (kein `"slot": true`), in herde-aga-r3 also
gst-gen-ui. Danach fährt die volle Spur mit den übrigen Einheiten. Sie holt main neu und prüft eine UI-Änderung
einer gemischten Einheit gegen den main nach der schnellen Spur, sonst lehnte herd-merge sie als veraltet ab.
Pakete aus `together_with` bleiben eine Einheit. Die Lauf-ID der Spuren endet dann auf `-schnell` bzw. `-voll`. Hält
eine Spur an (Stopp), fährt die andere trotzdem; der Zug meldet den Stopp danach.

## Restack nach Konflikt mit main

Der Zug schreibt `fix_queued` mit `prio=0`, `restack=true` und der Befunddatei. herd-watch startet eine Slice mit
`prio` 0 vor allen anderen. Die Last-Grenze gilt dafür nicht (`herd-limits --ignore-load`), Plätze und freier
Speicher schon. herd-spawn startet dafür eine **neue** opencode-Sitzung mit astra (`HERD_RESTACK_MODEL`, Vorgabe
gpt-6.3-astra, effort medium) unter den opencode-Regeln (`~/.config/herd/codex-regeln.md`) im selben Worktree. Ihr
Auftrag: main in den Zweig mergen, Konflikte lösen, die berührten Tests laufen lassen, pushen, nichts sonst.
Die Claude-Sitzung des Workers bleibt; die nächste Fixrunde setzt sie fort. Liegt die OpenAI-Limit-Datei
(`HERD_OPENAI_LIMIT`), setzt stattdessen der Worker selbst fort.

## Platte, Speicher, Testplatz

- **Fester Arbeitsbaum je Repo:** `<worktree_root>/<repo>/_zug`, ein Git-Worktree des Hauptcheckouts `src`.
  Zwischen den Läufen gibt es nur `checkout` und `git clean -fdx` mit Ausnahme der `keep`-Ordner (venv,
  `node_modules`), dann `copy`/`write` und `prepare` (API: `pip install -e .`). `deps` läuft nur, wenn
  `keep` fehlt oder sich eine der `deps.files` geändert hat; der Fingerabdruck liegt in
  `<worktree_root>/<repo>/_zug.deps`. Es entstehen keine reprobe-Bäume mehr (je API-Baum ~0,9 G, je UI-Baum
  ~0,65 G).
- **Temp-Ordner:** Jede Prüfung läuft mit `TMPDIR=<worktree_root>/<repo>/_zug.tmp`. Derselbe Pfad steht als
  `{tmp}` im Rezept, etwa für `--basetemp={tmp}/basetemp`. Nach jedem Lauf wird der Ordner gelöscht.
- **Platte vor dem Lauf:** Sind unter `min_free_gb` (Vorgabe 8) frei, räumt der Zug zuerst auf: Er löscht die
  eigenen `_zug.tmp`-Ordner liegengebliebener Läufe und führt die Befehle aus `disk_cleanup` aus. Danach wartet er
  und schaut alle `disk_poll_s` Sekunden nach. Im Log steht dann „Platte: … warte“.
- **Testplatz:** Prüfungen mit `"slot": true` belegen einen Platz der Test-Sperre der Herde, also dieselben Dateien
  wie `suite-slot.sh` (`suite.lock`, `suite.lock.2`, …). `SUITE_SLOTS` und `SUITE_MIN_FREE_MB` liest der Zug je
  Runde neu aus `limits_env`.
- **Vorrang:** `{parallel}` wird erst bestimmt, wenn der Testplatz da ist. Es wird `-n <high>` (Vorgabe 6), wenn
  mindestens `parallel.high_mb` (12000) MB frei sind, `-n <mid>` ab `mid_mb` (nur wenn beide gesetzt sind), sonst
  `-n <low>` (3), und unter `serial_below_mb` (5000) wird seriell geprüft. Auf die Nachprüfung warten die Merges,
  deshalb bekommt sie die Kerne, sobald der Speicher reicht.
- **Diagnose-Bäume:** je Repo bis zu `diagnose_plaetze` weitere Bäume `_zug.d<i>`; jeder Lauf darin nimmt einen
  Testplatz wie der Gesamtlauf. Je API-Baum ~0,6 G plus venv, angelegt erst beim ersten Rot.

## Konfiguration (`<herd>/zug.json`)

Vorlage mit den Rezepten für gst-gen-api, gst-gen-ui und artenschutz-ingest:
`templates/herd/zug.json.example`. Felder:

| Feld | Bedeutung |
|---|---|
| `worktree_root` | Ort der festen Bäume (`<root>/<repo>/_zug`) |
| `cache_dir` | Cache der main-Läufe (wie reprobe.sh) |
| `min_free_gb`, `disk_cleanup`, `disk_poll_s` | Plattenprüfung |
| `parallel` | `high_mb`, `high`, `mid_mb`, `mid` (optional), `low`, `serial_below_mb` |
| `diagnose_plaetze`, `diagnose_paare_max` | Bäume und Parallelität der Rot-Diagnose (3), höchstens so viele Paare (15) |
| `ruhig_last`, `ruhig_warten_s` | Gegenprobe eines Wacklers erst unter dieser Last (Vorgabe: Kerne), höchstens so lange warten (600 s) |
| `triage_cmd`, `triage_timeout_s` | beratender Lese-Agent bei Rot, `{prompt}` = Auftragsdatei; ohne `triage_cmd` keine Triage |
| `slot` | `lock` (Pfad von Platz 1), `slots`, `min_free_mb`, `limits_env` (optional) |
| `after_merge` | Shell-Befehl je gemergter Slice, `{slice}` wird ersetzt |
| `auto_fix` | `max` (Vorgabe 2): so viele automatische Fixrunden je Slice für einen mechanischen Befund; `tests` (Vorgabe leer): Testdateien, deren Rot allein als mechanisch gilt (z. B. eine Routentabelle). Ein Konflikt mit main ist immer mechanisch. `max: 0` schaltet das ab |
| `main_moved_retries`, `stop_pause_s` | Neuprüfung bei bewegtem main; Pause der Schleife nach einem Stopp (600 s) |
| `repos.<name>.src` | Hauptcheckout (Remote `origin`) |
| `repos.<name>.keep` | Ordner, die `git clean` stehen lässt |
| `repos.<name>.copy` / `write` | Dateien aus `src` kopieren / mit festem Inhalt schreiben |
| `repos.<name>.deps` | `files` (Fingerabdruck) + `run` |
| `repos.<name>.prepare` | nach jedem Checkout |
| `repos.<name>.checks[]` | `name`, `run`, optional `kind: "pytest"` (rot = `FAILED`- und `ERROR`-Zeilen, daher `-rfE`; ein Exit außer 0/1 ist zusätzlich ein eigener roter Punkt; ohne `N passed/failed/error` gilt der Lauf als nicht gelaufen → Stopp), `retry` mit `{tests}`, `slot` |

Platzhalter in Befehlen: `{src}`, `{tmp}`, `{parallel}`, `{tests}`, in `triage_cmd` `{prompt}`. Wörtliche geschweifte
Klammern werden verdoppelt (`{{` `}}`).

Die Datei wird **je Runde neu gelesen**: Eine geänderte Einstellung wirkt ab der nächsten Runde der Schleife, ohne
Neustart. Ist sie gerade unlesbar, bleibt die vorige und das Log sagt es einmal.

## Aufruf

    herd-zug <herd> --slices <liste> --dry-run                 # wer fährt mit, wer nicht, warum; Speicher, Platte
    herd-zug <herd> --slices <liste> --check-only              # prüft wirklich, schreibt keine Phase, mergt nicht
    herd-zug <herd> --slices <liste> --go "<Wortlaut>"         # ein Zug
    herd-zug <herd> --slices <liste> --go "<Wortlaut>" --loop --until <ISO-Zeit> --halt <datei>
    nice -n 10 herd-zug <herd> --slices <liste> --check-only --baum-suffix _schatten [--probe name=repo@sha]

Die Schleife liest die Liste jede Runde neu. Eine Einheit, deren PR-Köpfe und main sich seit dem letzten Versuch
nicht geändert haben, versucht sie nicht noch einmal (wie `merge-plan30h`: erst nach neuem review_ok oder neuem
main). Nach einem Stopp, etwa weil pytest nicht lief, wartet sie `stop_pause_s`. Es fährt immer nur ein Zug je
Herde (`<herd>/herd-zug.lock`); `herd-merge` hat seine eigene Sperre.

Zum Lesen: `<herd>/herd-zug.log` (eine Zeile je Schritt, mit der Dauer jedes Laufs und der Diagnose),
`<herd>/herd-zug.detail.log` (Ausgaben der Prüfläufe, je Runde neu) und `<herd>/herd-zug.state.json` (was gerade
läuft, wer nicht mitfährt).

**Schattenbetrieb.** `--baum-suffix <s>` gibt einem zweiten Zug eigene Bäume (`<repo>/_zug<s>`, `_zug<s>.d<i>`),
eigene Dateien (`herd-zug<s>.log`, `.detail.log`, `.state.json`, `.lock`, `.halt`, `wackel-tests<s>.txt`) und
damit eine eigene Sperre, dazu einen eigenen Klon `<repo>/_zug<s>.git` (bare, Objekte per alternates aus `src`)
für fetch, Refs und Worktrees: Er läuft neben dem echten Zug, ohne Klon, Refs oder Live-Checkout mit ihm zu teilen;
aus `src` liest er nur Dateien (`copy`, `{src}`). Die Test-Sperre teilt er bewusst. Zusammen mit `--check-only`
schreibt er keine Phase, mergt nicht und weckt niemanden. Den Cache teilt er nur, wenn `cache_dir` gleich bleibt;
für einen Schattenlauf eine eigene `--config` mit eigenem `cache_dir` nehmen. `--probe name=repo@sha` (nur mit
`--check-only`) lässt einen lokalen Commit ohne PR als Einheit mitfahren, etwa einen gestellten Rotfall aus einem
eigenen Worktree des Hauptcheckouts (nicht gepusht).

Exit: 0 gemergt oder nichts zu tun · 1 Stopp (Grund im Log) · 2 Aufruf falsch · 3 halt/Zeitende, auch in der
Schleife. Halt-Datei und Zeitende werden auch direkt vor dem Schreiben der review_ok und vor `herd-merge` geprüft:
Eine Runde, die vor dem Ende begann, mergt danach nichts mehr.

## Umstellen von merge-plan30h (herde-aga-r3)

Der Orchestrator stellt zwischen zwei Merges um. Laufende Skripte werden nicht geändert.

1. **herd-zug bereitstellen.** Nach dem Merge dieses PRs bringt das Selbst-Update `scripts/herd-zug` nach
   `~/.cache/herdr-factory-loop-skill/scripts/`. Den Link legt `bash ~/.cache/herdr-factory-loop-skill/scripts/install.sh --claude`
   an, oder von Hand:
   `ln -s ~/.cache/herdr-factory-loop-skill/scripts/herd-zug ~/.local/bin/herd-zug`.
2. **Rezepte ablegen.** `H=/workspace/.m2herd/dispatch/herde-aga-r3`, dann
   `cp ~/.cache/herdr-factory-loop-skill/templates/herd/zug.json.example $H/zug.json`. Danach die Pfade prüfen:
   `src`, `slot.lock`, `limits_env` und `after_merge`.
3. **Probe ohne Wirkung.** `herd-zug $H --slices $H/merge-plan30h.slices --dry-run`. Die Ausgabe muss die
   wartenden review_ok-Slices nennen und für alle anderen einen Grund.
4. **Alte Schleife anhalten.** `touch $H/merge-plan30h.halt`. Die Schleife beendet noch ihre laufende Kette.
   Warten, bis `XDG_RUNTIME_DIR=/run/user/1000 systemctl --user is-active merge-plan30h` nicht mehr `active` meldet
   und `ps -eo pid,args | grep '[m]erge-kette-11'` leer ist.
5. **Hand-Züge entfernen.** Die Kommentarzeilen „(Zug 09.12. abends, von Hand)“ in `merge-plan30h.slices` stehen
   für Slices, die der Hand-Zug fahren sollte. Wer davon noch nicht gemergt ist, wird wieder einkommentiert.
6. **Zug starten,** mit demselben Halt-Befehl wie bisher:

       rm $H/merge-plan30h.halt
       XDG_RUNTIME_DIR=/run/user/1000 systemd-run --user --unit merge-zug --setenv=PATH="$PATH" \
         --setenv=HOME="$HOME" herd-zug $H --slices $H/merge-plan30h.slices \
         --go "Satie 09.12.: merge what ready until tomorrow 23h" \
         --loop --until 2026-12-10T22:00:00Z --halt $H/merge-plan30h.halt

   `PATH` muss `gh`, `git`, `uv` und `npm` enthalten (17.11.: im systemd-run-PATH fehlte herd-phase).
7. **Beobachten.** `tail -f $H/herd-zug.log`. Der erste Zug fährt in der Regel den API-main aus dem Cache und
   danach eine volle Suite mit allen wartenden PR-Köpfen.

**Rückweg:** `touch $H/merge-plan30h.halt`, warten, bis die Einheit `merge-zug` beendet ist, dann
`rm $H/merge-plan30h.halt` und `merge-plan30h.sh` so starten wie vorher. Beide Wege schreiben dieselben Ereignisse.
Die `together_with`-Zeilen mit `# zug` stören `merge-kette-11` nur, wenn ein Zug mitten im Merge stehen blieb:
Dann hielte die alte Kette die Slices des Zugs weiter für ein Paket. Ein Lauf ohne Kandidaten stellt die alten
Kopfzeilen wieder her und mergt nichts: `herd-zug $H --slices /dev/null --go "nur Kopfzeilen"`. Ein Trockenlauf
tut das nicht.

## Grenzen

- Die Rot-Diagnose findet alle Einheiten, die ihr Rot allein bringen, in einem Durchgang. Paare sucht sie nur unter
  den Einheiten, deren Diff die roten Tests oder ihre Importe berührt (Python-Importe, ohne sys.path-Auflösung);
  sonst halbiert sie. Rot nur aus drei oder mehr Einheiten zugleich findet die Halbierung, wenn es auch bei geringer
  Last bleibt.
- Ein Wackler wird nicht korrigiert, nur gelistet. Wer die Liste abarbeitet, entscheidet der Orchestrator.
- Die Triage ist nur ein Hinweis; ihr Ergebnis fließt in keine Entscheidung des Zugs ein.
- Der Zug prüft dieselben Dinge wie `reprobe.sh`: API die volle Suite, UI `tsc` und `lint`. Ein Build oder
  Staging-Check kommt erst nach dem Merge.
- Gestapelte PRs fahren nur mit, wenn ihr Elter gemergt ist oder mitfährt. Das Umhängen macht `herd-merge` wie
  bisher.
- Bleibt `herd-merge` mitten im Paket stehen und hat eine Slice mit API- und UI-PR nur einen davon gemergt, steht
  sie wie bei `reprobe.sh` auf „volles Review nötig“. Sie fährt nicht mehr mit, bis der Orchestrator sie von Hand
  zu Ende mergt (Memory gst-stacked-pr-merge, 12.11.).
- `--dry-run` schreibt nur die eigenen Dateien `herd-zug.log` und `herd-zug.state.json`; Phasen und Aufgaben bleiben
  unberührt.
- In der Schleife steht der Grund, warum eine Slice nicht mitfährt, nur dann im Log, wenn er sich ändert, und
  einmal je Zug.
