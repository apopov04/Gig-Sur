# Getting started with Gig Sur

## Install

1. [Download Gig Sur](https://github.com/apopov04/gig-sur/releases/latest) and extract the ZIP.
2. Move **Gig Sur.app** to your Applications folder.
3. The first time, right-click **Gig Sur.app** and choose **Open**, then confirm. Gig Sur isn't notarized by
   Apple, so a plain double-click shows a warning the first time. If macOS still refuses, run this once in
   Terminal:
   ```bash
   xattr -dr com.apple.quarantine "/Applications/Gig Sur.app"
   ```

Gig Sur needs macOS 15 or later and runs on Apple silicon and Intel Macs.

## Set it up

1. **Profile:** drop your CV PDFs into the grid. There's a slot for full-time and internship CVs for Spain,
   the Netherlands and the US; fill only the ones you use. Check the skills Gig Sur found in them, your years
   of experience, the languages you speak with their level (A1 to C2 or Native), and where you can work.
2. **Cover letters:** at the bottom of Profile, write one body paragraph per job type (software, AI, data,
   customer-facing, systems, games). For each job you then only write the opening.
3. **Fetch:** press ⌘R. The first fetch takes about a minute.

## Fetch in the background (optional)

Gig Sur fetches when you open it (if the last fetch is over 6 hours old) and whenever you press ⌘R. To also
fetch every 3 hours between 07:00 and 22:00 while it's closed, with a notification when something new
appears, run once:

```bash
"/Applications/Gig Sur.app/Contents/MacOS/gigsur" setup
```

This also adds the `gigsur` command to `~/.local/bin`. Undo it with `gigsur setup --remove`.

## Let ChatGPT or Claude update your applications

- **ChatGPT with Gmail:** paste [the email sweep prompt](email-sweep-prompt.md). ChatGPT reads your
  application emails and gives you `gigsur-applications.json`. Download it, and Gig Sur imports it from your
  Downloads folder within a few seconds. You can also use **File › Import Applications…** (⇧⌘I).
- **Claude Code or another assistant that runs commands:** point it at [AGENTS.md](../AGENTS.md). It explains
  the `gigsur` command, how to update statuses, find people on a hiring team and write cover-letter openings.

## Common questions

**Where is my data?** In `~/Library/Application Support/GigSur/`: a SQLite database, your profile
(`config.json`), cover-letter paragraphs, and copies of your CVs and letters. Nothing leaves your Mac.

**Why don't I see jobs from a company I like?** Gig Sur reads about 550 job boards. Add more in
`sources.custom.json` in the data folder; see the [development guide](DEVELOPMENT.md#job-sources).

**Why is a job hidden?** The list shows the last 30 days, rated Okay or better, and hides roles that are too
senior or need a language two or more levels above yours. Jobs you hid with ✕ stay hidden.

**Can I use it for other cities or roles?** Yes, with a small code change. See
[Made for one job search](../README.md#made-for-one-job-search-easy-to-make-yours).

**How do I uninstall it?**
```bash
gigsur setup --remove                          # only if you turned on background fetching
rm -rf "/Applications/Gig Sur.app"
rm -rf ~/Library/Application\ Support/GigSur   # also deletes your data
```
