<img src="docs/icon.png" width="80" alt="Gig Sur icon: a green Big Sur ridge above Pacific waves">

# Gig Sur

**Find the jobs worth applying to. Keep track of every one you send.** Fresh tech roles straight from company
job boards, rated against your CV, with everything you need to apply in one place.

## Download

| Your computer | Download v1.0.0 | Open the app |
| --- | --- | --- |
| Mac · Apple silicon or Intel · macOS 15+ | **[Download for Mac](https://github.com/apopov04/gig-sur/releases/download/v1.0.0/GigSur-1.0.0.zip)** | Extract the ZIP, move **Gig Sur.app** to Applications, then right-click it and choose **Open** the first time. |

**First time? [Follow the quick setup guide](docs/GETTING_STARTED.md).** No coding or developer tools needed.

[All downloads and release notes](https://github.com/apopov04/gig-sur/releases/tag/v1.0.0)

## What can you do with it?

- **See new roles first.** Gig Sur checks about 550 company job boards every few hours and lists the last
  month's intern, new-grad and junior tech roles, linked straight to the employer rather than a reposted ad.
- **Know which ones fit.** Every job is rated from Terrible to Excellent against your CV, skills, experience,
  work authorization and language levels, with the reasons spelled out. Roles that need fluent Dutch when you
  speak B1 don't clutter the list.
- **Send the right CV, with a cover letter.** Keep a CV for each country and job type, and Gig Sur shows the
  one to send, ready to drag into the upload box. Cover letters reuse your own paragraphs, so you only write a
  short opening.
- **Reach the team that's hiring.** Note the hiring manager and engineers on the team, with their likely work
  email, instead of a generic recruiter.
- **Never lose track.** Follow each application from applied to assessment, interview and offer. ChatGPT or
  Claude can read your application emails and update every status for you.

### Made for one job search, easy to make yours

Gig Sur is currently tuned to one person's search: entry-level technical roles in Spain, the Netherlands,
Silicon Valley and New York, with CV slots for those three countries. Every one of those choices is a few lines
of plain Swift, so an AI coding assistant (Claude Code, Codex, Cursor and the like) can adapt it to your own
cities, roles, languages or CV setup in one conversation. Open the project and ask, for example, *"make this
search Berlin and London for product design roles."* The [development guide](docs/DEVELOPMENT.md) shows where
everything lives.

## How it works

1. Open **Profile** and drop in your CVs. Check your skills, languages and where you can work. Skills found in
   your CVs are suggested for you.
2. Gig Sur fetches new jobs when you open it and every few hours. **Jobs** shows the best fits. Use the
   chips at the top to pick a place.
3. Select a job to see the CV to send, its cover letter, the people on the team and why it fits. Press
   **Apply** to open the posting, then mark it as applied.

<table>
  <tr><th>Jobs</th><th>Applied</th></tr>
  <tr>
    <td width="50%"><a href="docs/images/jobs.png"><img src="docs/images/jobs.png" alt="Gig Sur's Jobs page: intern roles rated Excellent, filtered by place, with the selected job's CV, cover letter, hiring team and fit on the right"></a></td>
    <td width="50%"><a href="docs/images/applied.png"><img src="docs/images/applied.png" alt="Gig Sur's Applied page: five applications with statuses from Applied to Interviewing, and the selected one's history on the right"></a></td>
  </tr>
</table>

*Example data. Click either screenshot to enlarge.*

★ saves a job for later and ✕ hides it. **Answers** keeps the replies you write for application forms
("Why do you want to work here?"), so next time you search and copy instead of starting over.

Everything stays on your Mac: no account, no server, no tracking. The coastline in the sidebar rolls its waves
while new jobs are coming in.

## Need a hand?

[Setup and common questions](docs/GETTING_STARTED.md) · [Report a problem](https://github.com/apopov04/gig-sur/issues) · [Development guide](docs/DEVELOPMENT.md)

Gig Sur only reads public job boards. It never applies, sends messages or contacts anyone for you.

Open source under the [MIT license](LICENSE).
