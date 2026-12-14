# Privacy

This document says what HWP2DOC sends, why, and for how long. It is the
text that the owner publishes, and it is the text the app refers to.

## The short version

HWP2DOC converts a HWPX file into a DOCX file on the Mac it runs on. The
document is read on the Mac and written on the Mac. Nothing about a
document is ever sent.

The app makes two kinds of network request, and no other:

1. The check for a newer version.
2. The report of the installation, which the license compliance needs.

Both happen only after the license and privacy notice of the first launch
has been answered.

**The builds published on GitHub send neither request.** The disk images
on the releases page of https://github.com/drjcho/HWP2DOC are built with
the installation report and the update check compiled out
(`COMPLIANCE_ENABLED` and `UPDATE_CHECK_ENABLED` off), so the app makes no
network request at all. The rest of this document describes the report
for builds that have it turned on.

## The report of the installation

The report tells the owner how many installations of the software are in
use and where, so the owner can offer a license to an organization that
needs one. It aims at the organization, not at the person.

The report is sent once at the first launch and once again after each
update of the app. The user sees the notice and the exact payload before
the first report, and the app sends nothing before the user has agreed.

### What the report holds

The report is a small JSON object with these fields and no others:

| Field | What it is | Example |
| --- | --- | --- |
| `app` | The name of the app | `HWP2DOC` |
| `version` | The version of the app | `1.0.0` |
| `build` | The build of the app | `42` |
| `install_id` | A random identifier made at the first launch | `a1b2c3...` |
| `os` | The version of the system | `macOS 15.2` |
| `model` | The model of the Mac | `MacBookPro18,3` |
| `arch` | The architecture of the Mac | `arm64` |
| `locale` | The language of the system | `ko_KR` |
| `timezone` | The time zone of the system | `Asia/Seoul` |
| `managed` | Whether the Mac is under a management system | `true` |
| `mdm_host` | The host name of the management server | `example.jamfcloud.com` |
| `directory_domain` | The directory domain the Mac is bound to | `EXAMPLE` |
| `dns_search` | The search domains of the network, at most five | `["example.ac.kr"]` |
| `declared_use` | The choice the user made in the first launch dialog | `personal` |
| `notice_version` | The version of the notice the user saw | `1` |

The `install_id` is a random string. It is not derived from anything about
the Mac or the person, so it cannot be traced back to either.

### What is never collected

Under any circumstance, the app does not collect and the server does not
receive: the login name, the full name, the Apple ID, the email address,
the Mac's own computer name and host name, the serial number, the
hardware UUID, the MAC address, the local IP address, the name of the
Wi Fi network, file names, file paths, document content, document counts
and document passwords.

### The address of the request

The report does not carry the address of the request, but **the server
records the address the report arrives from**. Privacy law can treat an
IP address as personal data, so this is stated plainly here.

The address is stored in the row of the report and nowhere else. It is
not joined with any other record, and it is not used to look up who owns
the network: the service performs no lookup of the owner of the network.

### Why the report is sent

To count the installations of the software and to see which
organizations use it, so the owner can offer a license where one is
needed. The conversion of a document never depends on the report: a
report that fails or is blocked changes nothing for the user, and the
report is tried again at the next launch.

## How long the data is kept

- The rows of the reports are kept for 365 days. A daily job deletes the
  rows that are older, and adds them to a monthly count table.
- The monthly count table holds a month and a count. It holds no address
  and no identifier, so the number of the installations of a month
  survives the rows and names nobody.
- The backups of the database follow the same retention: a backup is
  kept for as long as the rows it holds would have been kept.

## The check for a newer version

The check for a newer version runs only when all of the following are
true:

- The license and privacy notice of the first launch has been answered.
- The check is turned on in the settings window.
- The check has not run in the last day.

The request is:

```
GET https://academetry.ai/hwp2doc/latest.json
```

It carries no headers of its own, no identifier, no version, and nothing
about the document. The server sees the request that any browser makes
for that one file, so it sees the address of the request and the usual
headers that the system sends with every request.

## Deleting the data of an installation

Write to **app@academetry.ai** with the `install_id` of the installation.
The identifier is in the settings window of the app, under the label
"Install id". The rows of that installation are deleted on request, and
the monthly counts are not changed, because a count names nobody.

## Contact

Questions about this document, and requests about the data, go to
**app@academetry.ai**.
