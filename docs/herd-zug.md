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

## Was ein Zug tut

1. **Sammeln.** Mitfahren dürfen Slices, die in der Slice-Liste stehen (dort stehen nur Slices mit Merge-Wort;
   `#` am Zeilenanfang = auskommentiert) und `review_ok` sind. Ein Paket aus `together_with` fährt ganz oder gar
   nicht, und nur, wenn jeder Partner selbst auf der Liste steht: Gemergt wird nie etwas ohne eigenes Merge-Wort.
   Nicht mit fahren, mit Grund im Log:
   - PR-Kopf seit dem Review geändert oder PR nicht offen: volles Review nötig;
   - ein Partner ist nicht `review_ok` oder steht nicht auf der Liste;
   - `stacked_on` auf etwas, das weder gemergt ist noch mitfährt;
   - kein Prüfrezept für ein Repo des Pakets;
   - `<slice>.merge-order` weicht von der des Zugs ab: fährt im nächsten Zug.
2. **Prüfen, je Repo.** Der feste Arbeitsbaum wird auf main ausgecheckt. Der main-Lauf kommt aus dem Cache oder
   wird frisch gefahren; dabei wird jeder rote Test einmal einzeln wiederholt, damit ein Wackler nicht in den Cache
   gerät. Danach werden alle PR-Köpfe mit `--no-ff` dazugemergt und die Suite läuft noch einmal. **Neu rot** heißt:
   rot mit den PRs, nicht rot auf main, und auch bei einer einzelnen Wiederholung noch rot.
3. **Konflikte.** Kollidiert ein PR-Kopf schon mit main allein, ist das ein Befund. Kollidiert er nur mit anderen
   PRs des Zugs, wird er zurückgestellt: Er bleibt `review_ok` und fährt im nächsten Zug auf dem neuen main.
4. **Bisektion bei Rot.** Der Zug halbiert die Liste, bis er die Einheit findet, die das Rot bringt. Diese geht
   über `review_running` auf `review_befund` und bekommt eine Befunddatei `<slice>.befunde-zug-<lauf>.md` mit den
   neu roten Tests. Der Rest fährt weiter. Hat die Einheit PRs in mehreren Repos, verlässt sie den Zug in allen;
   ein schon sauberes Repo wird dann ohne sie neu geprüft. Lässt sich das Rot keiner Einheit zuordnen (es entsteht
   nur im Zusammenspiel oder wackelt), hält der Zug an und schreibt nichts.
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
   Worker dann fort. In einem Paket bekommt bei einem Konflikt nur die Slice mit dem kollidierenden Kopf die
   Fixrunde, rote Tests nur, wenn die Einheit eine einzige Slice ist.
8. **Cache.** Für den geprüften Baum (main + alle Köpfe) wird gemerkt, was dort und schon auf main rot war. Nach
   dem Squash-Merge ist genau das der neue main, und der nächste Zug spart sich den main-Lauf. Das gilt für jedes
   Repo, auch für die UI (rote Prüfpunkte sind dort `tsc` bzw. `lint`). Format und Ordner sind dieselben wie bei
   `reprobe.sh` (`~/.m2herd/state/reprobe-cache/<repo>/<baum>.rot`), beide nutzen also denselben Cache.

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
- **Vorrang:** `{parallel}` wird erst bestimmt, wenn der Testplatz da ist. Es wird `-n 6`, wenn mindestens
  `parallel.high_mb` (12000) MB frei sind, sonst `-n 3`, und unter `serial_below_mb` (5000) wird seriell
  geprüft. Auf die Nachprüfung warten die Merges, deshalb bekommt sie die Kerne, sobald der Speicher reicht.

## Konfiguration (`<herd>/zug.json`)

Vorlage mit den Rezepten für gst-gen-api, gst-gen-ui und artenschutz-ingest:
`templates/herd/zug.json.example`. Felder:

| Feld | Bedeutung |
|---|---|
| `worktree_root` | Ort der festen Bäume (`<root>/<repo>/_zug`) |
| `cache_dir` | Cache der main-Läufe (wie reprobe.sh) |
| `min_free_gb`, `disk_cleanup`, `disk_poll_s` | Plattenprüfung |
| `parallel` | `high_mb`, `high`, `low`, `serial_below_mb` |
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

Platzhalter in Befehlen: `{src}`, `{tmp}`, `{parallel}`, `{tests}`. Wörtliche geschweifte Klammern werden
verdoppelt (`{{` `}}`).

## Aufruf

    herd-zug <herd> --slices <liste> --dry-run                 # wer fährt mit, wer nicht, warum; Speicher, Platte
    herd-zug <herd> --slices <liste> --check-only              # prüft wirklich, schreibt keine Phase, mergt nicht
    herd-zug <herd> --slices <liste> --go "<Wortlaut>"         # ein Zug
    herd-zug <herd> --slices <liste> --go "<Wortlaut>" --loop --until <ISO-Zeit> --halt <datei>

Die Schleife liest die Liste jede Runde neu. Eine Einheit, deren PR-Köpfe und main sich seit dem letzten Versuch
nicht geändert haben, versucht sie nicht noch einmal (wie `merge-plan30h`: erst nach neuem review_ok oder neuem
main). Nach einem Stopp, etwa weil pytest nicht lief, wartet sie `stop_pause_s`. Es fährt immer nur ein Zug je
Herde (`<herd>/herd-zug.lock`); `herd-merge` hat seine eigene Sperre.

Zum Lesen: `<herd>/herd-zug.log` (eine Zeile je Schritt), `<herd>/herd-zug.detail.log` (Ausgaben der
Prüfläufe, je Runde neu) und `<herd>/herd-zug.state.json` (was gerade läuft, wer nicht mitfährt).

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

- Die Bisektion findet je Durchgang **eine** schuldige Einheit. Bringen zwei Einheiten je eigenes Rot, braucht der
  Zug zwei Bisektionen, immer noch weniger Läufe als zwei Einzelketten.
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
