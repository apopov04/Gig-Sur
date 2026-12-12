<p align="center"><img src="docs/icon.png" width="128" alt="Gig Sur icon: a green Big Sur ridge above Pacific waves"></p>

# Gig Sur

A native macOS app for finding entry-level tech jobs and keeping track of every application. It pulls fresh
postings straight from about 550 company job boards, rates each one against your CVs and skills, and tracks
what you applied to. It also ships a command-line tool, so AI assistants like Claude or ChatGPT can keep it up
to date for you.

Everything stays on your Mac. There is no account, no server and no tracking.

## What it does

- **Finds jobs:** intern, new-grad, junior, forward-deployed, solutions/sales engineer and software roles. Sources:
  - About 550 company job boards: Greenhouse, Ashby, Lever, Workday, SmartRecruiters, Teamtailor and others.
  - The SimplifyJobs internship and new-grad lists.
  - A few regional boards.

  Links go to the employer's own posting, and jobs that only appear on aggregators are labelled as such.
- **Filters by place:** Spain, the Netherlands, Silicon Valley / Bay Area and New York, in English, Spanish and
  Dutch postings.
- **Rates the fit:** every job is rated Terrible to Excellent against your profile. The rating weighs:
  - required years of experience and seniority;
  - skill overlap with your CVs;
  - languages, including the CEFR level a posting asks for compared with yours (A1–C2 or Native);
  - visa, clearance and degree requirements.

  The details panel shows the reasons.
- **Picks your CV:** keep up to six CVs (full-time or internship × Spain, the Netherlands or the US). Each job
  shows which CV to send, ready to drag into the upload form.
- **Drafts cover letters:** keep one body paragraph per job type and write only a short opening for each job.
  Gig Sur fills in the company and the hiring manager's name, then exports an A4 or US Letter PDF.
- **Tracks the hiring team:** record the hiring manager and engineers on each team. Gig Sur opens LinkedIn,
  Google and company-page searches for you and guesses work emails from the company's address pattern.
- **Tracks applications:** statuses run from applied → assessment → interviewing → offer, or rejected, ghosted
  and withdrawn. You can also set a limit on how many applications to send per company.
- **Stores answers:** save answers to application questions you get asked again and again, then search and
  copy them.
- **Works with AI assistants:** [AGENTS.md](AGENTS.md) teaches an assistant how to use the `gigsur` CLI.
  [docs/email-sweep-prompt.md](docs/email-sweep-prompt.md) is a ready-made prompt for ChatGPT that reads your
  application emails and produces an import file. Gig Sur picks up `gigsur-applications*.json` from Downloads
  on its own.

## Install

Requires macOS 15 or later.

### Download

1. Download `GigSur-<version>.zip` from [Releases](../../releases), unzip it and move **Gig Sur.app** to
   Applications.
2. The app is not notarized by Apple, so the first time you open it, right-click it and choose **Open**.
   Alternatively, run:
   ```bash
   xattr -dr com.apple.quarantine "/Applications/Gig Sur.app"
   ```
3. Optional: put the `gigsur` command in `~/.local/bin` and fetch jobs every 3 hours in the background:
   ```bash
   "/Applications/Gig Sur.app/Contents/MacOS/gigsur" setup
   ```
   Without this, the app still fetches when you open it (if the last fetch is over 6 hours old) and when you
   press ⌘R.

### Build from source

Needs Swift 6 (Xcode 16 or later, or the Command Line Tools).

```bash
git clone <this repo> && cd GigSur
./install.sh
```

`install.sh` builds the app into `~/Applications` and runs `gigsur setup`. Run
`scripts/build-app.sh` if you only want `dist/Gig Sur.app`.

## Getting started

1. Open **Profile**. Drop your CV PDFs into the grid, then check your skills, languages and levels, years of
   experience and work authorization. Skills found in your CVs are suggested for you.
2. Press ⌘R to fetch. **Jobs** lists the best fits from the last 30 days. Choose a place with the chips next to
   the title.
3. Select a job to see the CV to send, a cover letter, people on the hiring team and why it's rated the way it
   is. ★ saves a job and ✕ hides it. **Apply** opens the posting.
4. Mark a job as applied, then track its status in **Applied**.

## Command line

```bash
gigsur help                       # every command
gigsur jobs --region spain --min-fit good
gigsur apps                       # your applications
gigsur app-set 12 interviewing --by me
gigsur apps-import gigsur-applications.json --dry-run
```

The app picks up CLI changes within about 3 seconds. See [AGENTS.md](AGENTS.md) for the full guide written
for AI agents.

## Your data

Your data lives in `~/Library/Application Support/GigSur/`:

| File | What |
|---|---|
| `gigsur.sqlite` | Jobs, applications, contacts, answers (plain SQLite) |
| `config.json` | Your profile and filters |
| `coverletters.json` | Your cover-letter paragraphs |
| `CVs/`, `CoverLetters/` | Copies of your CVs and generated letters |
| `sources.custom.json` | Job boards you add yourself (never overwritten) |

To add a company, put an entry such as `{"type": "greenhouse", "slug": "<board>", "name": "Company"}` in
`sources.custom.json`. Supported types:

- `greenhouse`, `ashby`, `lever`, `smartrecruiters`, `workable`, `recruitee`, `personio`
- `teamtailor` (with `url` = the jobs.rss feed)
- `workday` (with `host`, `tenant` and `site`)

Gig Sur only reads public job-board APIs and feeds. It never applies, sends messages or connects with anyone
for you. The contact tools open searches in your browser; what you do there is up to you, within each site's
terms.

## Uninstall

```bash
gigsur setup --remove                                   # stop background fetches, remove the CLI link
rm -rf ~/Applications/"Gig Sur.app" "/Applications/Gig Sur.app"
rm -rf ~/Library/Application\ Support/GigSur            # only if you also want to delete your data
```

## Development

```
Sources/GigSurCore   fetching, parsing, fit rating, SQLite store, cover letters (no UI)
Sources/GigSurApp    SwiftUI app
Sources/gigsur       CLI
Tests/                unit tests for the core
```

- `swift build` builds everything and `scripts/test.sh` runs the tests (plain `swift test` works with full Xcode).
- `GIGSUR_HOME=/tmp/jh` runs the app or CLI against a separate data folder, so you can test without touching
  your own data.

Regions are defined in `Region` in `Sources/GigSurCore/Analysis.swift`. Adding a new one means adding its city
pattern there and its job boards in `Resources/sources.json`. Issues and pull requests are welcome.

## License

[MIT](LICENSE)
