## Vertical slices

A vertical slice is a thin change through every layer it needs, such as storage, logic and interface. It gives a working, testable result by itself, unlike a horizontal layer that works only once the other layers land.

- Each slice is one pull request that works by itself and passes the repo's checks by itself.
- Put a prefactor that makes the change easy first. For a change that touches many callers, plan expand, migrate, contract.
- For each slice, give its title, its changes, its check, its estimated changed lines, and the slices it builds on.
