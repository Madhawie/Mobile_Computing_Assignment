# Report material: users, architecture, data model, accounts

Notes and figures for the report sections "System design and architecture" and
"Implementation". The diagrams are Mermaid: GitHub draws them; for the report, export
them as images (for example with https://mermaid.live) or redraw them in draw.io.

## 1. Users

One app serves three roles. The role in the sign-in token decides which screens are shown.

| User | Where they work | What they do in the app |
|---|---|---|
| PHM (Public Health Midwife), main user | Villages, often no signal | Registers mothers and newborns, records visits, growth and vaccines offline; syncs later |
| MOH supervisor / clinic staff | Office or clinic, good network | Area overview, PHM workload, reports; can edit the same records, which creates conflicts |
| MOH office admin | Office | As supervisor, plus adding and blocking staff accounts |
| Mother / parent | Home | Reads her child's record, growth chart, vaccine card, advice |

Mothers and children are the data subjects. Only synthetic data is used.

```mermaid
flowchart TB
  M["Mother / parent<br/>reads child record"]
  P["PHM (main user)<br/>records offline"]
  S["MOH supervisor / admin<br/>oversees, edits too"]
  A["Little Bloom app<br/>one app, role picks screens"]
  B[".NET API + SQL Server<br/>shared records, sync"]
  M --> A
  P --> A
  S --> A
  A --> B
```

## 2. App architecture (MVVM + Repository, offline-first)

```mermaid
flowchart LR
  subgraph Phone["Phone (works offline)"]
    direction TB
    V["Screen (View)"] --> VM["ViewModel (Provider)"] --> R["Repository"] --> DB[("SQLite<br/>records + outbox")]
    C["Connectivity watcher"] --> SE["Sync engine<br/>S1 / S2 / S3"]
    DB --> SE
  end
  SE -- "push / pull (REST, JWT)" --> API[".NET API"]
  API --> SQL[("SQL Server<br/>records + history")]
```

| Layer | Job | Code |
|---|---|---|
| Screen (View) | Shows data, takes input | `lib/features/<role>/<screen>/` |
| ViewModel | Screen logic and validation (Provider) | `*_view_model.dart` |
| Repository | Only code that reads/writes data. Every change: save record, `version + 1`, `is_dirty`, outbox row with a unique `operation_id` | `lib/data/repositories/` |
| SQLite (sqflite) | Local database; all reads are local, so the app works offline | `lib/core/storage/` |
| Sync engine | Push outbox, then pull server changes; strategy S1/S2/S3; logs time and bytes to `sync_log` | `lib/core/sync/sync_engine.dart` |
| Connectivity watcher | Starts a sync when the network returns | `lib/core/network/connectivity_watcher.dart`, `lib/core/sync/sync_controller.dart` |

Example, recording a growth measurement with no signal:

1. Screen → ViewModel checks the values.
2. Repository saves to SQLite at once (version + 1, outbox row). The PHM sees it saved.
3. Signal returns → the connectivity watcher starts the sync engine.
4. Push: the outbox goes to the API. The server stores each `operation_id`, so a retry after a dropped
   connection never saves twice. Confirmed rows leave the outbox.
5. Pull: changes made by others come down. With S3 the server compares versions; on a conflict it merges
   field by field and keeps the older value in `record_history`, so nothing is silently lost.

| Design decision | Reason |
|---|---|
| All reads and writes local | Works fully offline (villages) |
| Outbox + `operation_id` | No lost or duplicated changes when the connection drops |
| View / ViewModel / Repository separated | Each part tested alone (259 tests), changed without breaking others |
| Strategy is swappable (S1/S2/S3) | The same app runs all three, which the experiments compare |

## 3. Data model (local SQLite, `lib/core/storage/schema.dart`)

```mermaid
erDiagram
  MOTHERS ||--o{ MATERNAL_VISITS : "has visits"
  MOTHERS ||--o{ CHILDREN : "has children"
  CHILDREN ||--o{ GROWTH_MEASUREMENTS : "is measured"
  CHILDREN ||--o{ VACCINATIONS : "is vaccinated"
  MOTHERS {
    uuid id PK
    text full_name
    text phone
    int age
    text address
    text area_id
    bool is_pregnant
    int gestation_weeks
    date due_date
  }
  MATERNAL_VISITS {
    uuid id PK
    uuid mother_id FK
    date visit_date
    int gestation_weeks
    real weight_kg
    int bp_systolic
    int bp_diastolic
    text notes
    date next_visit
  }
  CHILDREN {
    uuid id PK
    uuid mother_id FK
    text name
    text sex
    date date_of_birth
    real birth_weight_kg
    text chdr_number
  }
  GROWTH_MEASUREMENTS {
    uuid id PK
    uuid child_id FK
    date measured_on
    real weight_kg
    real height_cm
    text notes
  }
  VACCINATIONS {
    uuid id PK
    uuid child_id FK
    text vaccine
    int dose
    date given_on
    text batch_no
  }
  OUTBOX {
    int id PK
    uuid operation_id UK
    text entity
    text op
    uuid record_id
    int base_version
    json changed_fields
    json payload
    int attempts
    text status
  }
  CONFLICTS {
    uuid id PK
    text entity
    uuid record_id
    text kind
    json fields
    text status
    text resolution
  }
  SYNC_LOG {
    int id PK
    text strategy
    int duration_ms
    int record_count
    int changed_count
    int bytes_sent
    int bytes_received
    text network_profile
    bool success
    int conflicts
    text run_label
  }
```

Fields on every health record (left out of the diagram):

| Field | Why |
|---|---|
| `id` (UUID made on the phone) | Records can be created offline without asking the server for an id |
| `version` | +1 on every edit; S3 compares it with the server's to detect conflicts |
| `server_version` | Last version the server confirmed |
| `updated_at`, `device_id` | Which change is newest, and which device made it |
| `deleted` | Soft delete (tombstone): the delete syncs and a pull does not bring the record back |
| `is_dirty` | Changed on the phone, not yet confirmed by the server |

Sync tables (not health data):

- `outbox`: one row per change waiting to be sent; unique `operation_id` stops duplicates on retry.
  `record_id` can point to any of the five health tables, so it has no fixed foreign key.
- `conflicts`: same field changed on two devices; shown on the conflict review screen.
- `sync_log`: one row per sync; the experiment data exported as CSV.

Server side (SQL Server, backend): the same health tables, plus `record_history` (older values, never lost)
and `processed_operations` (`operation_id`s already applied, for idempotency).

## 4. Who creates accounts

Nobody signs up; each level adds the level below (`docs/architecture/api.md` section 9).

| Who adds | Whom | How |
|---|---|---|
| System installation | MOH office admin | Created in the server database (dev: `DevDataSeeder.cs`, `+94700000001`) |
| MOH admin | PHMs and supervisors | MOH app → Staff tab; `POST /api/staff` with role `phm` or `supervisor` (admin role only) |
| PHM or MOH office | Mothers (and children) | Add mother in the app, offline too; the server creates the mother's login from her phone number when the record syncs |

- An admin cannot create another admin: the API accepts only `phm` or `supervisor`.
- A supervisor sees and edits the whole MOH division but cannot add staff.
- Sign-in: phone number + one-time SMS code; staff then set a 4-digit PIN (stored only as a salted hash
  on the phone) to open the app offline.
- Lost phone: the admin revokes the account's devices (`POST /api/staff/{id}/revoke`).
