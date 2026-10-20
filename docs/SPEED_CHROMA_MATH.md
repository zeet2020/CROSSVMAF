# Certified Speed Chroma arithmetic reductions

The reference CPU graph remains the independent sequential integer-binary
implementation. GPU optimizations must produce its binary32 results, including
values that later control singularity and the model's zero branch.

## Displacement covariance with a rounding certificate

Means keep their upstream row-major binary32 addition order. The means kernel
also finds a common exact dyadic grid for the samples and means. Write every
input as an integer times `2^g`, with absolute magnitude below `M = 2^e`.
Let `b = e - g`, `t = ceil(log2(N))`. The fast path requires:

* finite inputs, `-120 <= e <= 120`, `0 < b <= 60`, `N <= 2^19`;
* `b + t <= 61` for signed 64-bit sums and `N * mean`;
* `2*b + t <= 122` for signed 128-bit moments and their four-term correction.

Thus row sums, window sums, products and the following numerator are exact:

```
S = sum(x*y) - mean_y*sum(x) - mean_x*sum(y) + N*mean_x*mean_y
C = S * 2^(2*g) / N
```

The 325 independent entries share 41 displacement product fields. Each group
forms row sums, slides them horizontally, and shares them across the component
windows. No full-image integral buffer or task-ring stride change is needed.

This exact mathematical covariance is not itself the upstream answer. With
`u = 2^-53`, `gamma(k) = k*u/(1-k*u)`, the upstream binary64 subtraction,
multiplication, sequential accumulation and division satisfy

```
|upstream64 - C| <= gamma(N+4) * sum(|(x-mean_x)*(y-mean_y)|) / N
                < (4*N+17)*u*M^2.
```

The last inequality uses `N <= 2^19`. The guard makes all these binary64
operations free of overflow and underflow.
The two roundings used to convert the exact numerator to binary64 and divide
by N contribute less than `9*u*M^2`. Each subsequently rounded endpoint adds
less than `5*u*M^2`. Use the exactly representable power-of-two radius

```
E = 8 * max(2^t, 8) * u * M^2 = 2^(2*e + max(t,3) - 50).
```

Since `4*N + 31 < 8*max(2^t,8)` for every positive N, even round-to-nearest endpoints
`fl64(center-E)` and `fl64(center+E)` enclose the upstream binary64 result.
Accept only when both endpoints narrow to the same finite, nonzero binary32
bit pattern. Otherwise execute the original sequential graph for that entry.
Zero results deliberately fall back to retain signed-zero semantics. Inputs
outside the integer-grid domain also fall back, including nonfinite inputs.

The covariance high word records whether the entry was certified; downstream
arithmetic reads only the low word after completion. Between the candidate and
planning passes, uncertain off-diagonal upper-triangle cells instead hold
binary64 candidates; the lower triangle retains the authoritative flags.
Planning/completion restores both symmetric binary32 entries before any
downstream consumer or diagnostic copy. Scratch slots 650/651 hold the grid guard
and error-bound exponents. These slots precede the compatible tridiagonal data
and do not increase scratch storage.

Ignoring row/window boundary work, the sample-product count changes from
`325*N` to `41*N + 325*p*N`, where p is the fraction requiring fallback.
The main-term limit is 7.93 times fewer products at zero fallback. This is not
a prediction of elapsed time or a count of the integer instructions inside
each arithmetic primitive.

Validation of the first implementation: 15,566 of 15,600 independent entries
in the 12 upstream golden cases were certified; all 48 covariance hashes and
downstream statistics/scores matched. Separate tests cover row batches beyond
64, odd operating sizes, singleton windows, signed zero, wide exponents,
subnormal/nonfinite samples, and an exact binary32 rounding midpoint. The
midpoint and exceptional domains use the sequential fallback. The existing
208-case, eight-model corpus also retained U/V/UV Q32 values and singular flags.

## Shared centering in the sequential fallback

The displacement pass publishes certified entries and marks uncertain entries.
A completion pass partitions independent entries across four or eight workgroups per stream
by `entry % group_count`. Ownership is checked before reading the certificate
flag, so different groups never read or write each other's entries. Each group
collects its F uncertain entries and their K distinct vector components.
If `K < 2*F`, it centers a 16-sample tile once per used
component and shares those exact binary64 bits. Every entry still multiplies
and accumulates its samples in the original row-major order, across tile
boundaries. If there is no reuse, the pass uses the original scalar loop; if
F is zero it exits without sample arithmetic.

Centering subtractions per group fall from `2*F*N` to `min(K,2*F)*N`, with
`K <= 25`. For a full pending set, a four-group partition would require
`100*N` centering subtractions instead of `650*N`; the current planner chooses
eight groups (`200*N`) to keep each lane on a single dot product.
A single group would require only `25*N`,
but serializes too many independent dot products on too few workgroups.
Multiplication and accumulation counts, order and rounding stay unchanged.

The tile and pending-entry list use about 4.5 KiB of workgroup shared storage;
there is no full-image centered buffer or per-frame allocation. The fallback
dispatch is included in the covariance timestamp phase and is recorded in
both standalone evaluation and streaming prefixes. Each group exclusively
owns two diagnostic slots starting at `654 + 2*group`, recording F, K, the
centering count per sample and the chosen path. There are no cross-group
diagnostic writes or reductions during the fallback dispatch.
Tests force all entries, a single off-diagonal entry, and a single diagonal
entry through fallback and compare every output with the sequential CPU graph.

## GPU workload planning and direct small windows

Windows with at most 96 samples use the original entrywise sequential kernel,
avoiding the candidate/completion overhead on the measured small geometries.
Larger windows use a planning dispatch between candidates and completion. The
planner counts pending entries in each of the four `entry % 4` partitions. It
selects four dense-completion groups if every partition fits 64 lanes, eight
otherwise, and zero when all entries were certified. Small remaining sets use
the sparse path described below. The full 325-entry triangle fits eight groups
with at most 64 entries per group. Completion consequently needs just one
private dot-product accumulator per lane, not an array of six.

The planner publishes `{pending_count, group_count}` in slot 652 and the global
component count and refined-certificate count in slot 653. It clears all eight per-group diagnostic records
before completion. Inactive workgroups exit uniformly before their first
barrier. Separate dispatch barriers prevent planning from racing with result
publication; there is no CPU readback or change to task-ring strides.

Calibration on the 1080p inputs varied pending sets from 32 through 325 entries
per stream. Four groups were preferable for most moderate workloads, while
eight avoided the latency jump when a four-way partition exceeded 64 entries.
The policy uses that actual partition occupancy instead of an assumed total
count threshold. Tests exercise exactly 64 and 65 entries in one partition,
as well as full, empty, single-diagonal and single-off-diagonal pending sets.

## Refinement using centered square sums

The zero-displacement group already computes each exact diagonal numerator
`V_i = sum((x-mean_i)^2)` on the common integer grid. It stores an upper binary64
bound for `V_i/N` at slots 700..724: round the exact numerator, advance a nonzero
positive result to its successor, divide by N, and advance again. This encloses
both rounding steps. Exact zero remains zero. Diagonal candidate centers use
slots 725..749; uncertain off-diagonal centers use their otherwise redundant
upper-triangle cells. No buffer size or task-ring stride changes are required.

The planning pass tries a second certificate only for entries rejected by the
coarse bound. From the two stored variance bounds it constructs, with upward
rounding of their sum and exact halving,

```
A >= (V_i + V_j)/(2*N) >= sum(|(x-mean_i)*(y-mean_j)|)/N >= |C|.
```

Within the existing safe-grid domain, the upstream graph differs from C by
less than `(N+5)*u*A`; candidate conversion/division contributes less than
`3*u*A`; each round-to-nearest endpoint contributes less than `2*u*A`.
Use `E = 4*max(2^ceil(log2(N)),4)*u*A`. Scaling by this power of two is exact
in the guarded exponent range, and its coefficient exceeds `N+10` for every
positive N. Thus the rounded endpoints still enclose the upstream binary64
result. Accept only an identical finite, nonzero binary32 endpoint encoding.
Zero/exceptional outputs and unresolved rounding midpoints retain the original
sequential fallback. This refines a proof, not a numerical tolerance.

Each planning lane reads and publishes only its own independent lower-triangle
entry and mirror. The variance bounds are read-only during planning. The
candidate/plan/completion dispatch barriers protect these temporary layouts.

## Sparse completion after refinement

When refinement leaves 1..32 pending entries, assigning each to a scalar lane
still exposes a full-length subtraction/multiplication/addition chain. The
planner instead selects one 64-lane workgroup per entry. Lanes independently
compute the original rounded binary64 products for a 64-sample tile; lane zero
then adds those product bits in the original order. Tiles are folded in order.
There is no tree reduction, FMA, reordered addition, or altered precision.

Slot 670 selects sparse completion. Up to 32 compacted entry indices occupy
slots 750..765; slots 780..811 hold one diagnostic record per sparse task.
The existing scratch allocation covers all of these slots. The planner clears
both dense and sparse diagnostics; inactive paths exit uniformly. The sparse
dispatch and dense completion dispatch are both recorded, but only the chosen
one performs arithmetic. Empty pending sets perform no completion arithmetic.
Sparse diagonal entries reuse their one centered value; signed-zero and
nonfinite products retain the sequential integer-binary semantics.

## Repair validation

On Intel Arc 130T, the 1080p synthetic benchmark's coarse pending set decreased
from 350 to 7 independent entries across four streams. The cooperative sparse
path completed those entries in about 1.21 ms; the production covariance phase
was about 1.69--1.70 ms, versus 5.39 ms for the original entrywise kernel and
9.80 ms for the earlier single-group shared-centering implementation.

Three alternating Release runs against public commit `9228cd9` measured standalone Speed
Chroma medians of 12.048 -> 12.118 ms (216x216), 11.851 -> 11.831 ms (640x360),
and 20.129 -> 16.312 ms (1920x1080). Each geometry has 120 measured calls plus
warmups. The same 150-frame 1080p clip retained identical feature bit patterns
and scores; software decoding with queue/thread settings 4/4 improved median
throughput from 79.96 to 116.02 fps, while 1/1 stayed near 60.8 fps. These are
device/workload measurements, not universal throughput guarantees.

The 208 model/format comparisons retained U/V/UV Q32 values and singular flags.
Related CPU, Vulkan, stream and end-to-end tests passed (77 cases, with two
hardware-conditional stream cases skipped). Coverage includes the precise
rounding midpoint, signed zero, nonfinite inputs, sparse diagonal/off-diagonal
tasks, the 64/65 partition boundary and full completion against the independent
sequential CPU arithmetic. Shader builds retain the integer-only SPIR-V audit.
