# Clockwire as a UWM app

This repository packages `timeservice` from
[scion-time](https://github.com/marcfrei/scion-time) as an app for UWM,
the web management software of NetTimeLogic devices.

`buildhive-app` builds an unsigned package that you install on your own
device. NetTimeLogic signs the packages for release.

## How UWM runs an app

- An app is one executable plus a `manifest.json`, packed as a gzipped tar
  (the bundle).
- UWM extracts the bundle to `/data/apps/<name>/` and runs the executable
  as the systemd unit `uwm-app-<name>.service`, as root, inside a sandbox.
- The manifest states everything the app needs: arguments, device nodes,
  network access, Linux capabilities, config file, metrics.
- The operator starts, stops and configures the app on its page in the UWM
  web UI.
- A new install is stopped. The operator starts it on the app page.
  *Enabled* is a separate switch: an enabled app starts at boot.
- A crashed app restarts after 2 s. Stop sends `SIGTERM`, then `SIGKILL`
  after 5 s.

## Repository

| File | Content |
|---|---|
| `scion-time/` | The upstream sources, as a git submodule. |
| `manifest.json` | The app manifest (see below). |
| `config.default.toml` | The config UWM uses until the operator saves one. |
| `config.schema.json` | JSON schema of the config keys. UWM renders the config form from it. |
| `Dockerfile` | The build image: the NetTimeLogic SDK image plus Go. |
| `buildhive-app.json` | The build command and the files of the bundle. |

`sdk` in `buildhive-app.json` is the firmware release the app is built
for. `timeservice` is built with cgo and links against the C library of
that firmware. It needs glibc 2.34 or newer on the device.

## Develop and test

You get `buildhive-app` from NetTimeLogic. It runs on Windows, Linux and
macOS (Apple Silicon) and needs Docker. The build runs in a container.
The device needs UWM 0.20.0 or newer.

The download has two programs. `buildhive-app` is the command line tool.
`buildhive-app-gui` does the same in a window: open this repository in
it and select *Build*. The steps below use the command line.

1. Run `buildhive-app app build` in this repository. It builds the image
   from `Dockerfile`, builds `timeservice` in it, checks the manifest
   with the rules of UWM and writes
   `out/clockwire-update-<version>.tar.gz`. The first run pulls the SDK
   image (about 2.5 GB).
2. On your device, switch on *Settings > Security > Unsigned apps*. This
   needs an administrator.
3. Upload the package under *Settings > Maintenance > System update*.
   UWM keeps running during the install.
4. Open the app page, check the config and start the app.

The app page marks the app as *unsigned*. An unsigned app has the same
sandbox as a signed one. Use the setting on development devices only: it
lets every user who may upload an update run unchecked code as root.

`buildhive-app app build --no-build` packs an `out/timeservice` you built
yourself, without Docker. Build with cgo for linux/arm64 against glibc
2.34 or older.

The build command in `buildhive-app.json` uses `-buildvcs=false`. Keep
it. Without it, `go build` reads the git state of the checkout, and that
fails in the container on Windows.

## Release

1. Set `version` in `manifest.json` and move the submodule to the wanted
   commit.
2. Push, and ask NetTimeLogic for a signed build of that commit.
3. NetTimeLogic builds, signs and returns the update package. It installs
   on every device, without the setting *Unsigned apps*.

## Manifest

```json
{
  "name": "clockwire",
  "version": "0.1.0",
  "description": "Clockwire time service",
  "exec": "timeservice",
  "args": ["server", "-config", "config.toml"],
  "permissions": [],
  "devices": ["char-ptp", "char-ntl_cts"],
  "network": "full",
  "capabilities": ["CAP_SYS_TIME", "CAP_NET_BIND_SERVICE", "CAP_NET_ADMIN"],
  "configFile": "config.toml",
  "configFormat": "toml",
  "defaultConfig": "config.default.toml",
  "configSchema": "config.schema.json",
  "metrics": {
    "source": { "port": 9464 },
    "series": [
      { "name": "timeservice_sync_corr", "label": "Clock correction", "unit": "s" }
    ]
  }
}
```

| Field | Meaning |
|---|---|
| `name` | `^[a-z0-9][a-z0-9_-]{0,31}$`. Directory and unit name. |
| `version` | Shown in UWM. Raise it with each release. |
| `exec`, `args` | Executable at the top level of the bundle and its arguments. The working directory is the app directory. |
| `permissions` | Rights on the UWM API. Empty, because `timeservice` does not call UWM. |
| `devices` | `/dev` nodes or device classes the app may open, with an optional `:r` or `:rw` suffix. UWM hides every other node. `char-ptp` allows all `/dev/ptp*`. `char-ntl_cts` allows the NTL cross-timestamper. |
| `network` | `loopback` (default) or `full`. An NTP server needs `full`. |
| `capabilities` | Default: none. Allowed: `CAP_NET_BIND_SERVICE`, `CAP_NET_ADMIN`, `CAP_NET_RAW`, `CAP_IPC_LOCK`, `CAP_SYS_RAWIO`, `CAP_SYS_NICE`, `CAP_SYS_TIME`. |
| `memoryMax` | Memory limit in MiB. Default 256. |
| `configFile` | File UWM writes the saved config to before every start. |
| `configFormat` | `json` (default), `toml` or `yaml`. |
| `defaultConfig`, `configSchema` | Files in the bundle (see *Configuration*). |
| `metrics` | Values UWM shows (see *Metrics*). |
| `maintainer`, `noticeFile`, `eulaFile` | Who maintains the app, and its notice and license texts (see *About page*). |
| `console` | `true` when the app reads commands from its standard input (see *Console*). |

UWM rejects a manifest with unknown fields. The operator sees the
permissions, the network access and the capabilities on the app page.

## Sandbox rules

- Only the app directory is writable. The rest of the file system is
  read-only. `/tmp` is private to the app.
- Relative paths in the config (`ntske_cert_file`, `ntske_key_file`,
  `scion_topo_file`) resolve against the app directory.
- An upgrade replaces the app directory. Only the config file is kept. Ship
  certificates and topology files in the bundle.
- The device runs from an SD card. Do not write files periodically.
- At most 512 tasks.

## Configuration

- UWM writes the saved config to `config.toml` before every start. Until
  the operator saves one, UWM uses `config.default.toml`.
- Saving a config restarts a running app.
- The operator can store several configs and choose which one runs.

### Config form

`config.schema.json` is a JSON schema (draft 2020-12) of one object. UWM
renders a form from it, with fields in schema order. A second tab edits the
TOML text. Without a schema the operator edits the text only.

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["local_address"],
  "properties": {
    "local_address": {
      "type": "string", "title": "Local address", "x-group": "Network",
      "description": "ISD-AS and IP address the server binds to."
    },
    "ntp_reference_clocks": {
      "type": "array", "items": { "type": "string" },
      "title": "NTP reference clocks", "x-group": "References"
    },
    "dscp": { "type": "integer", "title": "DSCP", "minimum": 0, "maximum": 63 }
  }
}
```

A field has the type `string`, `number`, `integer`, `boolean`, or `array`
of strings.

| Keyword | Effect |
|---|---|
| `title`, `description` | Label and help text. |
| `x-group` | Section heading the field goes under. |
| `enum` | Choices of a string field. |
| `minimum`, `maximum` | Range of a number. |
| `pattern` | Regular expression a string must match. |
| `default` | Shown as placeholder. |
| `required` (on the object) | The field must have a value. |
| `writeOnly: true` | Secret string field. |

Rules:

- Clearing a field removes the key from the document, so the app uses its
  own default.
- Keys the schema does not list stay in the document. The operator edits
  them in the text tab. Add new upstream keys to the schema.
- Nested objects disable the form. Lists of objects need extra keywords
  that this guide does not cover.

### Secrets

Do not put secrets in the config. Two options:

- The operator sets environment variables on the app page. A variable
  marked *secret* is write-only.
- A `writeOnly` field in the schema. The config then holds the name of an
  environment variable, and the app reads the value from its environment.

### Reference clocks

`config.default.toml` uses `time.facebook.com` as NTP reference clock.
`timeservice` resolves the name at start and exits when that fails. UWM
then starts it again every 2 seconds. On a device without internet
access, set `ntp_reference_clocks` to a server the device reaches before
you start the app. An IP address needs no DNS.

## Logs

`timeservice` writes log lines to stderr. They go to the journal and show
under *Logs* in UWM and on the app page.

- UWM reads the level from a line prefix: `<3>` error, `<4>` warning, `<6>`
  info, `<7>` debug. Lines without a prefix count as info. This is the case
  for `timeservice` today.
- The journal keeps at most 1000 lines per 30 s from one app.

## Metrics

UWM reads metrics in the Prometheus text format. `metrics.source` in the
manifest selects one of two ways. An app uses one of them, not both.

### Option 1: HTTP endpoint

```json
"metrics": { "source": { "port": 9464 }, "series": [ ... ] }
```

- UWM reads `http://127.0.0.1:9464/metrics` twice per second. Each read
  is one sample.
- The port must be 1024 or higher.
- This is the current setup. `timeservice` serves the endpoint when
  `local_metrics_address` is set. The default config sets
  `127.0.0.1:9464`.
- The operator can edit `local_metrics_address`. When it no longer
  matches the port in the manifest, UWM shows no metrics.

### Option 2: file

```json
"metrics": { "source": "file", "series": [ ... ] }
```

- UWM sets the environment variable `UWM_APP_METRICS` to a file path in
  `/run/uwm-app-clockwire/`. The directory is in RAM, so this does not
  write to the SD card.
- The app writes the full metric text to a temporary file in that
  directory and renames it over `UWM_APP_METRICS`. The rename keeps UWM
  from reading a half-written file.
- Write at most twice per second. Each new file is one sample, stamped
  with its modification time.
- UWM ignores a file that is older than 5 s, so write at a steady
  interval even when no value changed.
- This needs new code in `timeservice`: a timer that gathers the
  Prometheus registry and writes it in the text format
  (`prometheus/common/expfmt`).

The rest of this section is the same for both options.

Each `series` entry becomes a card on the app page. The operator can pin a
card to the dashboard. Metrics that `series` does not list are not shown,
but UWM includes all of them in its OTLP export.

| Key | Meaning |
|---|---|
| `name` | Metric name. |
| `label` | Title of the card. |
| `unit` | Optional. |
| `show` | Kind of card, see the next table. |
| `value` | `false` leaves out the current-value card of a graph. |
| `per` | A label name. The entry gets one card per label value. |

| `show` | Value | Card |
|---|---|---|
| `graph` (default) | number | graph and the current value |
| `number` | number | current value |
| `integer` | number | current value as a whole number |
| `flag` | 0 or 1 | checkbox |
| `state` | index into `states` | name of the state |
| `bits` | bit mask | one checkbox per name in `bits` |
| `text` | number | the value as written |

```json
{ "name": "timeservice_ip_server_reqs_served", "label": "NTP requests served", "show": "integer" },
{ "name": "sync_state", "label": "State", "show": "state", "states": ["Unlocked", "Locked"] }
```

Limits: 128 entries, 128 graphs, 32 values per `per` label, 256 KiB per
report. A graph keeps up to 100000 samples in RAM.

## About page

The *About* button on the app page shows the maintainer, the notices and
the license agreement of the app. All three fields are optional and not
set here.

```json
"maintainer": { "name": "...", "email": "...", "url": "..." },
"noticeFile": "NOTICE.txt",
"eulaFile": "EULA.txt"
```

- `maintainer`: `email` and `url` are optional. Each value is one line of
  at most 256 characters.
- `noticeFile`: a text file with the notices of the software the app
  contains, for example the licenses of the Go modules.
- `eulaFile`: a text file with the license agreement of the app. A user
  must accept it under *About* before the app can be started. UWM records
  who accepted which text and when. A new text in an upgrade needs a new
  acceptance. A running app keeps running.
- Both files are part of the bundle, so add them to `files` in
  `buildhive-app.json`. A file has at most 4 MiB. UWM shows it as plain
  text.

## Console

With `"console": true` in the manifest, the *Logs* section of the app
page has an input line. UWM writes each line to the standard input of the
app. The answer of the app appears in its log.

- A line has at most 1024 bytes and no control characters except the tab.
- The app must run. UWM refuses a line for a stopped app.
- The user needs the permission `use_app_console`.
- Without `console`, the standard input is `/dev/null`.

`timeservice` does not read its standard input, so the manifest does not
set `console`.

The *About* fields and `console` need UWM 0.21.0 or newer.

## Talking to UWM (optional)

Use this when the app must read device state, for example FPGA core
registers.

- UWM serves its REST API on the Unix socket in `UWM_APP_SOCKET`
  (`/run/uwm/app.sock`).
- UWM identifies the app by its systemd unit and grants the `permissions`
  of the manifest. The app sends no token.
- At boot the app can start before the socket exists. Retry the connection.

```sh
curl --unix-socket /run/uwm/app.sock http://uwm/api/settings/version
```

## Known gaps

State at `scion-time` commit `b968b8e`:

- `config.schema.json` lists `remote_address`, which `svcConfig` in
  `timeservice.go` does not have.
- The manifest shows 3 of the 32 metrics. The other 29 are packet and
  request counters.
- `CAP_NET_BIND_SERVICE` covers NTP on port 123. NTS-KE uses 4460 and
  SCION uses 10123 and 14460.
- `CAP_NET_ADMIN` covers hardware timestamping (`SIOCSHWTSTAMP`).
- `mbg_reference_clocks` opens a Meinberg device node. It is not in
  `devices`, so the key does not work in UWM.
- `scion_persist_trcs` writes TRC files to `scion_certs_dir`. That is a
  write to the SD card, and an upgrade deletes the files.

## Open points

| Point | State |
|---|---|
| Test on a device | The package installs and `timeservice` starts on a Hive-M. Time transfer, capabilities and the device list are not confirmed. |
| SCION daemon and dispatcher | An app is one executable. To agree: where these run. |
| `sync_clock` | The default is `/dev/ptp0`. The right PHC depends on the FPGA design. |
| Second time service | Two services must not steer the same clock. To agree: what else runs on the device. |

## License

Apache License 2.0, see `LICENSE`. `scion-time` has its own license in
its repository.
