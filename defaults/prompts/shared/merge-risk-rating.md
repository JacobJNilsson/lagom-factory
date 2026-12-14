## Rate the merge risk

The sensitive paths are auth, permissions, secrets, data schemas, CI, deploy, and prompts that other factories load.

Rate the overall risk by these rules:

- Impact and verification weigh most.
- A change with a one-way door is at least medium.
- A change to auth, secrets or another sensitive path without a test is high.
