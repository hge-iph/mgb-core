# RS-hydro regression fixture

The two cases run the production executable on all 8,649 catchments for
168 hourly intervals, 15–21 May 2024. Their shared input and separate
prepared states retain the reviewed model setup. Reference values come from
source `7a59c607dc10b87c8ffc8bec730106d054624924`, GNU Fortran 13.3 Release.
Compact references select existing values; inputs, numerical baselines and
tolerances remain unchanged.

## Stored data

The pinned archive contains shared model inputs, each method's configuration
and station table, prepared hot-starts, numeric references and short provenance.
It contains no investigation reports or plots. The compressed archive is
8,758,876 bytes, compared with 70,674,294 bytes for full-network references.

Each case manifest lists 72 `reference_catchments`, in stored column order.
Selection includes all assimilation sites and outlets, representative wind
locations and open/overbank connection endpoints, downstream response sites,
and confluence inputs. The provenance record identifies the selection roles.
Every hourly value at those sites is compared. Whole-network output streams
retain full shape and finiteness checks; other catchments have no numerical
reference trajectory. Magdalena retains whole-network comparisons.

## Coverage

- Both methods: natural/plant Q, first readings, valid zero, shared series,
  per-station response factors, isolated and entirely missing observations,
  headwater and confluence updates.
- Observation history: regular samples, a 24-hour gap, six-hourly returns,
  regular recovery and a final 72-hour observation cutoff.
- Inertial: three H sites; instantaneous/interpolated stage and signed Q;
  slope/bankfull fallbacks and an ordinary outlet; binary wind speed with
  sparse/shared direction mappings; open/overbank connections, reversal,
  a dry sill and shared donor limitation.
- Restart: a 26-hour prefix writes a checkpoint inside the gap. A 24-hour
  continuation crosses the first returning observation. Both binary forcing
  streams are sliced at the restart offset.

The existing comparator supports optional selected reference columns and
reports original model catchment IDs. The RS validator checks water ledgers,
retained corrections, companion identities, connection conservation and
restart agreement. Hash verification establishes the frozen input contents;
CI does not revalidate their prescribed observation/wind patterns.

## Numerical checks

The manifest absolute/relative limits apply unchanged to main and replay
trajectories. Ledger differences have a fixed interval-average 0.01 m3/s
ceiling; internal water-accounting identities retain separate roundoff bounds.
All prepared and final state products retain their existing format.
REAL32 land serialization and inherited Muskingum source-component attribution
limit broader restart equivalence; the replay covers its stated gap/recovery
window. Current-patch Windows validation remains pending.
