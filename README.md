# Monsoon-Leaf-Blight-Risk-Index

Parametric cover for leaf blight risk driven by monsoon rainfall intensity, canopy wetness, and nighttime temperatures.

This repository contains two Clarity smart contracts intended for deployment on the Stacks blockchain using Clarinet:

- canopy-wetness-oracle: A simple oracle-style contract that stores and computes a daily Canopy Wetness Index (CWI) from humidity, rainfall, and wind inputs. It supports per-day submissions by an authorized operator, aggregated statistics, and integrity checks. No cross-contract calls.
- severity-payouts: A parametric payouts contract that mints deterministic payouts when provided an external risk score (e.g., the CWI or a derived infection pressure score). Policies are account-bound with tiered payout thresholds. No cross-contract calls.

Notes and constraints:
- No cross-contract calls or trait usage as requested.
- Clean, self-contained logic in each contract.
- Clarity syntax validated with clarinet check.

## Project layout

- Clarinet.toml: Clarinet configuration.
- contracts/: Clarity source files (added on the development branch).
- tests/: Vitest-based test harness (optional; scaffolded by Clarinet).
- settings/: Clarinet network settings.
- package.json: JS test tooling from Clarinet scaffold.

## Contract summaries

### canopy-wetness-oracle

Purpose: Store daily observations and compute a Canopy Wetness Index (CWI) that approximates leaf wetness duration risk conditions using only integer arithmetic.

Key features:
- Roles: contract owner and operator. Owner can set the operator. Operator can submit daily observations.
- Inputs per day (uint): humidity (0–10000 = 0.00–100.00%), rainfall (mm x100), wind-speed (m/s x100), night-min-temp (C x100).
- Derived index (uint): A weighted sum producing a score in basis points (bp). Includes simple caps and guards for sane ranges.
- Queries: get-by-day, get-latest, rolling-average, percentile-like rank approximation via histogram buckets.
- Events: print logs for submissions and operator changes.

### severity-payouts

Purpose: Manage parametric insurance-style payouts based on a provided severity score. Users acquire one policy each, then may claim once when they present a score that meets tier thresholds.

Key features:
- Policy lifecycle: buy-policy -> file-claim -> settle.
- Thresholds: Three payout tiers with configurable amounts and minimum-score thresholds.
- Safeguards: One policy per principal, one claim per policy, replay protection via claim nonce.
- Admin controls: owner can set thresholds and amounts, pause claims, and withdraw accumulated reserves.

## Development workflow

1. Main branch
   - Contains only Clarinet project initialization and this README.
2. Development branch
   - Adds the two contracts and PR docs.
3. Checks
   - Run clarinet check to validate Clarity syntax.

## Basic usage (conceptual)

- canopy-wetness-oracle
  - The operator submits daily observations. Consumers can query the latest score or historical values.
- severity-payouts
  - A user buys a policy (locks funds or registers intent). Later, the user submits a severity score (e.g., infection pressure) and receives a tiered payout if eligible.

## Security and assumptions

- The oracle uses integer math and simple formulae; it is not a scientific model. All values are sanitized and bounded.
- No external calls; consumers should integrate off-chain or via separate contracts if needed (out of scope here).
- Owner/operator authority is transparent and intentionally simple.

## Commands

- Initialize (already done): clarinet new Monsoon-Leaf-Blight-Risk-Index
- Add a new contract on development branch: clarinet contract new canopy-wetness-oracle
- Lint/type-check: clarinet check

## License

MIT (or your preferred license).
