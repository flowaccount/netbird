# FlowAccount release tooling

Added by FlowAccount. Not upstream — keep it separate so rebasing on
`netbirdio/netbird` stays clean.

## Why the fork builds its own packages

The fork exists as insurance against an upstream licence change — the pattern
HashiCorp, Redis, Elastic and MongoDB all followed. Holding the code as of the
fork date preserves the right to it.

**Building from the fork is a separate decision from having the fork**, and it
carries a real cost: NetBird is what stands between an attacker and the internal
network, so running our own build makes a NetBird CVE our rebuild-and-redeploy
emergency rather than a package update. See ADR-010 in
`flowaccount.infrastructure`, which declined forking for exactly that reason.

If the fleet is deployed from these artifacts, someone owns tracking upstream
security releases and cutting a build promptly. That ownership should be named
before the first machine is deployed from here.

## Headless vs GUI packaging

| | upstream `darwin_pkg/` | this `darwin_pkg_headless/` |
|---|---|---|
| Installs | `/Applications/NetBird.app` + daemon | daemon only |
| Launches UI | yes, as the console user | no |
| For | laptops | `mm-1/2/3`, `ryzen`, deployment terminals |

Upstream's scripts assume a console user and quit/relaunch the UI around the
install. On a headless host there is no console user, so those steps are noise
at best. This variant installs the binary, registers the launchd service via
`netbird service install`, and stops there.

## What it does NOT do

**It does not run `netbird up`.** Joining the mesh needs a setup key, and baking
one into a package makes it a reusable bearer credential shipped to every
machine — anything that can read the package can join the network. Enrolment is
a separate per-host step with a one-off key: see
`docs/workloads/netbird-client.md` in `flowaccount.infrastructure`.

## Prerequisites

An **Apple Developer Program membership** ($99/yr). Without it there is no
Developer ID to sign with, and an unsigned or un-notarized package is blocked by
Gatekeeper — it will not install on a fleet machine, and would also be refused
by the Santa rules and the System Extensions profile.

That membership also unblocks signing the CrewOps daemon and Tray, which
ADR-009 requires before Santa can move to Lockdown. One purchase, two blockers.

## Version pinning

The client version must match the management server. `flowaccount.infrastructure`
pins `netbirdio/netbird-server:0.76.3`. A client ahead of its server is
unsupported and fails quietly — the peer connects, looks healthy, and does not
route correctly. Upgrade both in the same change.
