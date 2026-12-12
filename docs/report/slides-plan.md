# Presentation plan: Little Bloom

Target: 12 slides, about 12 minutes + live demo (3 min) + Q&A.
Marking: "Presentation and demo" 3 marks; Q&A (individual understanding) 2 marks.
The spec rewards Design → Implement → Measure → Compare → Analyse → Conclude, so slides 8–11
(experiments and *why*) get the most time.

Rules for every slide: one message per slide (the title says it), at most 4 short bullets,
a figure where possible, synthetic data only, no official logos or the CHDR cover.

| # | Title (the message) | On the slide | Figure | Speaker | Time | Ready? |
|---|---|---|---|---|---|---|
| 1 | Little Bloom: offline-first maternal and child health records | App name, icon, both names and IDs, module | App icon | Both | 0:20 | Yes |
| 2 | PHMs record health data where there is no signal | PHM home visits in villages; weak or no mobile signal; clinic staff edit the same records; health data must never be lost or silently overwritten | Phone with "no signal" + village/clinic sketch, or the opening illustration | Maleesha | 1:00 | Yes |
| 3 | Goal: compare three ways to sync, and lose nothing | Objectives: work fully offline; sync efficiently on poor networks; no lost or duplicated updates. S1 full, S2 delta, S3 versioned delta + field merge (small table) | S1/S2/S3 table | Maleesha | 1:00 | Yes |
| 4 | One app, three roles | PHM (main, offline), MOH supervisor/admin, mother. Nobody signs up: admin → staff → mothers | Users diagram (`architecture-figures.md` §1) | Madhawie | 0:50 | Yes |
| 5 | The phone works offline; only the sync engine needs the network | View → ViewModel → Repository → SQLite + outbox; sync engine; connectivity watcher; .NET API + SQL Server | Architecture diagram (§2) | Madhawie | 1:10 | Yes |
| 6 | Every change goes to an outbox first | Save locally, version + 1, outbox row with `operation_id`; push then pull; server stores `operation_id` → retries never duplicate | 5-step growth-measurement example as a small timeline; ERD thumbnail (§3) | Madhawie | 1:00 | Yes |
| 7 | S3: the server detects conflicts and merges field by field | Version check; different fields → both kept; same field → newest kept, older saved in `record_history` and flagged; delete vs update → keep update, flag | Two devices editing one mother record → merged result | Maleesha | 1:10 | Yes (her design) |
| 8 | How we measured | Real phone (Redmi, Android 16), profile build; .NET API + SQL Server; Toxiproxy 4G / 3G / 2G (delay + bandwidth); 5 runs per setting; mean, median, p95; bytes counted in the app | Setup diagram: phone –USB– Mac (Toxiproxy) – PC (API) + table of the three network profiles | Madhawie | 1:00 | Yes |
| 9 | S1 grows with all records; S2/S3 only with changes | E1 (50 / 500 / 5000 records) and E2 (1 / 10 / 50 % changed): time and bytes per strategy. One sentence of *why* | `analyse.py` graphs e1, e2 | Madhawie | 1:20 | After runs |
| 10 | Slow networks make the gap biggest | E3 (4G / 3G / 2G): time per strategy; on 2G bandwidth dominates, so sending less matters most | `analyse.py` graph e3 | Madhawie | 0:50 | After runs |
| 11 | S3 loses no updates; the outbox loses nothing on drops | E4: drops every 2 / 5 / 10 s → records lost, duplicates, retries. E5: 10 / 50 / 100 conflicting edits → S1/S2 lose updates, S3 none. (E6 HTTPS + JWT overhead if done) | Her E4/E5 graphs or a results table | Maleesha | 1:20 | After runs |
| 12 | Conclusions, limits, next steps | 2–3 conclusions with numbers; limitations: emulated network not real 2G, M4 Mac/one phone, no battery data, one server, synthetic data; future: bulk staff import, regional read-only role, battery tests | Text only | Maleesha | 0:50 | Partly |
| – | Live demo (or video if the network fails) | See below | – | Both | 3:00 | Practise |

## Live demo script (3 min)

1. PHM on the phone, **airplane mode on**: add a growth measurement → it saves; Sync tab shows 1 pending.
2. MOH user on the emulator edits the **same child's** record (another field).
3. Phone: airplane mode off → auto-sync starts → pending 0; both changes kept (S3 merge).
4. Same field edited on both → conflict appears on the conflict review screen; older value in history.
5. (If asked) Admin → Staff → add a supervisor account, sign in with it.

Backup: record the demo video first and keep it on the laptop, in case Wi-Fi fails in the room.

## Who prepares what

| Madhawie | Maleesha |
|---|---|
| Slides 4, 5, 6, 8, 9, 10 + demo on the phone | Slides 2, 3, 7, 11, 12 + server running for the demo |
| Graphs from `analyse.py` | E4/E5 graphs or tables |

Both: slide 1, one rehearsal with a timer, and each person reads the other's slides so either can
answer questions on them.

## Likely examiner questions (prepare answers)

- Why is S3 slower than S2 in some runs, and is the extra cost worth it?
- What happens if the connection drops in the middle of a push? (outbox + `operation_id`)
- Why UUIDs made on the phone instead of server ids?
- How do you know the measurements are fair? (same data, same order, overlap 0, 5 runs, profile build)
- What does Toxiproxy not simulate compared with a real 2G network? (packet loss patterns, radio wake-up, battery)
- Why SQLite on the phone and SQL Server on the server?
- Who creates accounts, and how does an admin get created?

## Before the day

- [ ] Real E1–E5 results in the graphs (slides 9–11)
- [ ] Demo video recorded (backup)
- [ ] Phone charged, USB cable, emulator started, server running, `adb reverse` done
- [ ] Slides exported to PDF as a second copy
