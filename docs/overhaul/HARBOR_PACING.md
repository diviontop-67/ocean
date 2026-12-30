# Ten-minute source simulation

Run `lune run tests/test_harbor_ten_minutes.luau`. Synthetic owner snapshots only.
The fixture uses the existing starter tank, Standard Pebblefin, one successful
capture per trip and the default profile. Time is assigned, not measured.
Construction-enabled starts need a separate timing pass with the incoming shell.

| Seconds | Prerequisite and action | Sell first | Display only | Display then sell |
|---|---|---:|---:|---:|
| 0 | Starting coins | 150 | 150 | 150 |
| 20–60 | Board, move, scan | 150 | 150 | 150 |
| 100–160 | Secure one fish and unload | 150 | 150 | 150 |
| 180 | Sell for 40 or use the free starter display | 190 | 150 | 150 |
| 280–360 | Second catch, unload and display or sell | 190 | idle | 190 |
| 560 | Collect accrued visitor income | 199 (+9) | 168 (+18) | 208 (+18) |
| 600 | Drive Fin costs 200 at Utility Dealer | 1 short | 32 short | 8 after purchase |

Each of three fixtures reaches each of the eight objectives. One completes the purchase.
Every snapshot is copied and re-evaluated. A repeated decision must preserve wallet and
first exhibit counters. No predicted rates or native funnel measurements are implied.
The active path avoids idle time. Suggest catching another fish while visitors arrive,
then collecting at the register. Keep the existing direct register hint when that covers the gap.
No price change is justified by this sample. Separate retention tests exercise quest proofs,
legacy counters, rollover, research and entitlement checks.
