# Network config backup starter kit

Back up your switch, router and firewall configs every day, keep every version in Git, and get an alert when a backup fails.

This is a ready-to-run setup for [Oxidized](https://github.com/ytti/oxidized), the open source backup tool that supports more than 150 device types. Oxidized collects the configs. The kit adds the parts people often leave for later: failure alerts, a daily check that backups are really happening, and a check for passwords left in the files.

- **Reads only.** It logs in, runs show commands and saves the output. It never changes a device.
- **Every version kept.** Each change is a Git commit, so you can see what changed and when.
- **Secrets hidden** before anything is saved, on the device types that support it.
- **Alerts** to Slack, Microsoft Teams, Discord or email.

## What you need

- A Linux machine that can reach your devices over SSH, with Docker and Docker Compose.
- A dedicated read-only account on the devices. Some need extra rights to show the full config, so check your vendor's guide.

## Set it up

```bash
git clone https://github.com/zillinet/network-config-backup.git
cd network-config-backup
./setup.sh
```

Then fill in three files:

1. `oxidized/config`: the username and password for your devices.
2. `oxidized/router.db`: your devices, one per line, as `name;ip;model`. For example `core-sw-01;192.0.2.10;ios`. Find your model name in the [supported list](https://github.com/ytti/oxidized/blob/master/docs/Supported-OS-Types.md).
3. `oxidized/alerts.env`: where alerts go. For email, fill in `oxidized/msmtprc` too.

Start it, wait a few minutes, then check the result:

```bash
docker compose up -d
./check-backups.sh
./check-secrets.sh
```

These files hold passwords, so Git ignores them. Once it starts, the container takes ownership of the `oxidized` folder: edit the files with `sudo`, then run `docker compose restart`.

## Check it every day

`check-backups.sh` looks at every device and sends an alert if one has no recent backup, or if Oxidized isn't answering. Run it from cron:

```
0 7 * * * /opt/network-config-backup/check-backups.sh >/dev/null
```

To cover the whole machine going down, set `HEARTBEAT_URL` in `alerts.env` to a monitoring service that warns you when the daily call stops.

## Everyday use

| To do this | Run |
| --- | --- |
| Back up one device now, such as after a change | `./backup-now.sh core-sw-01` |
| Read the latest config | `./get-config.sh core-sw-01` |
| Read the config from a date | `./get-config.sh core-sw-01 2027-01-15` |
| See what changed last | `./get-config.sh core-sw-01 --diff` |
| List every version | `./get-config.sh core-sw-01 --history` |

There is also a web page on `http://127.0.0.1:8888`. It has no login, so it only listens on the machine itself. Reach it from your own computer through SSH:

```bash
ssh -L 8888:127.0.0.1:8888 you@backup-server
```

## Secrets

Hiding secrets depends on the device type. In Oxidized 1.0.0:

| Secrets | Device types |
| --- | --- |
| **Hidden** | Cisco IOS, NX-OS and ASA, Arista EOS, Juniper Junos, Fortinet FortiOS, HPE Aruba AOS-CX and ProCurve, VyOS, MikroTik RouterOS |
| **Not hidden** | Palo Alto PAN-OS, OPNsense |

For any other type, look for `cmd :secret` in its [model file](https://github.com/ytti/oxidized/tree/master/lib/oxidized/model).

Run `./check-secrets.sh` after the first backup and whenever you add a device type. It lists lines that look like readable secrets, without printing the secrets themselves. The filters and the check cover the usual patterns, so still treat the backups as sensitive.

**Hidden secrets aren't in the backup.** Keep the real values in a password manager, ready for a restore. If you need complete configs, set `remove_secret: false` and restrict who can reach the machine and its backups.

## Restore a config

1. Save the version you want: `./get-config.sh core-sw-01 2027-01-15 > core-sw-01.txt`
2. Put the hidden secrets back from your password manager.
3. Remove the lines Oxidized adds at the top, which start with a comment mark such as `!`.
4. Load it the way your vendor recommends.

Practise on a spare or lab device, so the steps are familiar when you need them.

## Good to know

- Backups run once a day, counted from the last start, not at a fixed time. Change `interval` in `oxidized/config`.
- Backups live on this machine, in `oxidized/configs.git`. Keep a second copy elsewhere: `oxidized/config` has an example that pushes them to a private Git server.
- Any SSH host key is accepted by default. The [Oxidized input guide](https://github.com/ytti/oxidized/blob/master/docs/Inputs.md) covers strict checking.
- To update Oxidized, read its [release notes](https://github.com/ytti/oxidized/releases), change `OXIDIZED_VERSION` in `.env`, then run `docker compose up -d`.

## More help

Our guide covers [network configuration backup](https://zillinet.com/resources/guides/automate-config-backups/) in plain English: what to back up, which tool fits and how to restore.

Found a problem? Open an issue. Please leave real configs, addresses and passwords out of it.

Made by [Zillinet](https://zillinet.com/). We set up and look after networks, including this kind of backup. MIT licence. Oxidized is a separate project by its own authors, under the Apache 2.0 licence.
