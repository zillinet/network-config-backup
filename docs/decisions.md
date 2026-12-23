# Decisions

What was decided, why and when. Update it in the same commit as the change.

| Decision | Why | Date |
| --- | --- | --- |
| Use the official Oxidized image, unchanged and pinned to a release | Nothing extra to build or patch, and an update is a choice, not a surprise | 23 Dec 2026 |
| Hide secrets by default | The history may be copied to a Git server, and some password formats are easily reversed. The README says what this costs at restore time | 23 Dec 2026 |
| The web page listens on 127.0.0.1 only | It has no login | 23 Dec 2026 |
| SSH only, no Telnet | Telnet sends the password in clear text | 23 Dec 2026 |
| Fields in `router.db` are split by `;`, not Oxidized's usual `:` | IPv6 addresses contain colons | 23 Dec 2026 |
| Alert settings live in a file, not in environment variables | Oxidized clears the environment before it runs a hook | 23 Dec 2026 |
| A separate daily check, besides the failure hook | The hook can't report that Oxidized itself is down | 23 Dec 2026 |
| The scripts need Docker only; `curl`, `jq` and `git` run inside the container | Fewer things to install on the host | 23 Dec 2026 |
