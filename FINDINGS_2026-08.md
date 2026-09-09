# August 2026 findings

Drawn from the September 4 data pull (Salesforce Q1–Q3 exports, DFSS bed export
dated September 1). Requests are counted by creation date, August 1–31.

## Demand

Flat. 4,264 requests, against 4,389 in July.

| type | Jun | Jul | Aug |
|---|---|---|---|
| Shelter request (TBC) | 3,613 | 3,823 | 3,829 |
| Senior well-being check (TBH) | 408 | 388 | 275 |
| Crisis referral (TBG) | 122 | 163 | 143 |
| Fire assistance (TBA) | 7 | 7 | 11 |
| Relocation request (TBE) | 4 | 8 | 6 |

Senior well-being checks fell 29% from July, the only type that moved.

## Response time on shelter requests

The month's clearest movement, and it survives the obvious challenge.

| shelter requests | May | Jun | Jul | Aug |
|---|---|---|---|---|
| met the 20-hour bar, all cases | 27.5% | 30.9% | 28.3% | **13.2%** |
| met it, closed cases only | 42.1% | 47.1% | 42.8% | **22.1%** |
| median hours to close, closed only | 95.9 | 34.8 | 55.2 | **93.1** |
| still open at the pull | 34.7% | 34.5% | 33.8% | **40.5%** |

The all-cases row counts requests that have not closed yet as failures, and
August had less time to close before the pull, so that row overstates the drop.
The closed-only row does not have that problem, and it halves. If anything 22.1%
is generous: slow August cases are still open and therefore excluded.

The August book reports this as 86.8% non-compliant, which is the all-cases
framing.

## Shelter capacity

Average utilization 95.2% across 4,171 beds, with 199.5 open beds on an average
day. No day in August recorded zero available beds, and none fell to five or
fewer. 66 site-days had no latest bed count recorded.

| population group | avg capacity | avg open | utilization |
|---|---|---|---|
| Men | 1,195.7 | 29.1 | 97.6% |
| Women | 412.7 | 10.6 | 97.4% |
| Families | 2,011.5 | 75.1 | 96.3% |
| Men/Women | 85.0 | 0.8 | 99.1% |
| Youth | 257.2 | 61.2 | 76.1% |
| DV | 169.2 | 2.8 | 98.3% |
| Low Barrier | 40.0 | 19.9 | 50.3% |

Men/Women and DV both reached zero available beds on at least one day.

## Who is requesting

Among shelter requests, 55.2% female and 43.8% male. Senior well-being checks
run 58.5% female. This summary only became available with the full quarterly
exports; the previous slim export did not carry the question.

## Time to placement, and why the curve has its shape

407 placements. Verified against the August data:

- **Measured from midnight, before the September 9 fix.** `created_dt` was
  parsed as a date while `end_dt` kept its time, so elapsed ran from midnight of
  the request day. That method reproduces the book's printed 1.84 median and
  3.83 mean exactly. Timestamp to timestamp the figures are 1.21 and 3.29 days.
  The median request arrives at 12:51pm, so roughly half a day was added to
  every case. Fixed in both books on September 9.
- **Within day one it is a hump, not a spike.** By hour from the request: 9, 13,
  22, 5, 22, 19, then a peak of 46 in the 8–12 hour band, then 33 and 21. 190 of
  407 placements land inside 24 hours.
- **That hump is the intake cycle.** 185 placements close between 3pm and 10pm,
  46 more in the 11pm hour, 79 overnight. 76% close between 3pm and 7am. Requests
  arrive near midday and resolve that evening, which puts the mode at 8–12 hours
  rather than at zero.
- **The tail is censored, so it is heavier than drawn.** Median hours by week of
  creation: 53.0, 43.7, 26.9, 22.1, while weekly placement rates stay flat at
  13.1%, 9.1%, 11.4%, 9.5%. Cases created August 22–31 had only 4–13 days before
  the pull. The 14+ day bucket is an undercount.
- **The decay after day one is consistent with bed scarcity**, at 95.2%
  utilization a placement not resolved the first evening waits on a discharge.
  Consistent with the data, not demonstrated by it.

## Carried caveats

- Salesforce `Status` is live with no historical snapshot, so re-running any
  month later shows more closed and fewer in-progress cases. See
  REPORT_STANDARDS.md.
- The placement metric counts the exact outcome `Client(s) Placed in Shelter`.
  The strings `Placed in Shelter` and `Taken to Shelter` exist but belong to
  crisis referrals, fire assistance and relocation requests, never to shelter
  requests, so they are correctly outside this count.
