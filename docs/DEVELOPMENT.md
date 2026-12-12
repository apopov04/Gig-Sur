# Development guide

Gig Sur is a Swift package: a SwiftUI app, a command-line tool and a core library they share.

```
Sources/GigSurCore   fetching, parsing, fit rating, SQLite store, cover letters (no UI)
Sources/GigSurApp    SwiftUI app
Sources/gigsur       command-line tool
Tests/               unit tests for the core
Resources/           job-board list, app icon, sidebar coastline layers, brand artwork
scripts/             build, test and artwork scripts
```

## Build and run

Needs Swift 6: Xcode 16 or later, or the Command Line Tools.

```bash
./install.sh               # build, install to ~/Applications, link the CLI, schedule background fetches
scripts/build-app.sh       # only build dist/Gig Sur.app
scripts/test.sh            # unit tests (plain `swift test` works with full Xcode)
```

`GIGSUR_HOME=/tmp/gs` runs the app or CLI against a separate data folder, so you can experiment without
touching your own data. `GIGSUR_PAGE=applications` opens the app on that page.

## Make it yours

The search is tuned to one person's job hunt. These are the places to change, and an AI coding assistant can
do any of them from a plain request:

| To change | Look at |
| --- | --- |
| Places (Spain, Netherlands, Silicon Valley, New York) | `Region` in `Sources/GigSurCore/Analysis.swift`: name, icon and a city pattern each |
| Job boards per place | `Resources/sources.json` |
| Which roles count (intern, new grad, FDE, solutions engineer…) | `RoleFamily` and the title filters in `Analysis.swift` and `Config.swift` |
| How fit is scored | `FitScorer` in `Analysis.swift` |
| CV slots (full-time / internship × three countries) | `Sources/GigSurCore/CV.swift` |
| Cover-letter job types | `CoverType` in `Sources/GigSurCore/CoverLetter.swift` |
| Languages Gig Sur recognises in postings | `languageNames` in `Analysis.swift` |

After changing scoring or filters, `gigsur rescore` re-rates every saved job.

## Job sources

`Resources/sources.json` ships with the app and is copied into the data folder on launch. Your own additions go
in `sources.custom.json` in the data folder, which is never overwritten. Each entry looks like
`{"type": "greenhouse", "slug": "<board>", "name": "Company"}`. Supported types:

- `greenhouse`, `ashby`, `lever`, `smartrecruiters`, `workable`, `recruitee`, `personio`
- `teamtailor` (with `url` = the jobs.rss feed)
- `workday` (with `host`, `tenant` and `site`)

## Command line

```bash
gigsur help                        # every command
gigsur jobs --region spain --min-fit good
gigsur apps                        # your applications
gigsur app-set 12 interviewing --by me
gigsur apps-import gigsur-applications.json --dry-run
```

The app picks up CLI changes within about 3 seconds. [AGENTS.md](../AGENTS.md) is the full guide for AI
agents.

## Artwork

The app icon is `Resources/AppIcon.icns`, made from `Resources/brand/GigSur-1024.png`. The sidebar coastline is
the same artwork split into two transparent layers; after changing the artwork, rebuild them with:

```bash
swift scripts/make_coast_layers.swift Resources/brand/GigSur-1024.png Resources
```

## Releasing

1. Update `VERSION` and `CHANGELOG.md`.
2. Commit, then tag and push: `git tag -a v1.0.1 -m "Gig Sur 1.0.1" && git push origin v1.0.1`.
3. The release workflow tests the code, builds the app for Apple silicon and Intel, and attaches
   `GigSur-<version>.zip` and its checksum to a GitHub release with `CHANGELOG.md` as the notes.
4. Update the download link and version in the README.
