# Gig Sur — guide for AI agents (Claude, ChatGPT, …)

Gig Sur is a personal job-application tracker on this Mac. You can read and update it with the
`gigsur` command-line tool. The Gig Sur app picks up your changes within about 3 seconds.

- CLI: `~/.local/bin/gigsur` (also `~/Applications/Gig Sur.app/Contents/MacOS/gigsur`)
- Database: `~/Library/Application Support/GigSur/gigsur.sqlite` (SQLite, WAL mode). **Use the CLI for
  writes.** Use `sqlite3` only for read-only queries.
- Always pass `--by claude` (or `--by chatgpt`) when you change something, so the user can see who did it.
- Run `gigsur` with no arguments for the full command list.

**Ground rules.** Never submit an application, send an email or message, or connect with anyone on the user's
behalf. Only mark a job applied (`gigsur job-apply`) when the user says they applied. Don't delete anything
the user didn't ask you to. Never record personal phone numbers, home addresses or personal (gmail etc.) emails.

## Application statuses

`applied` → `assessment` (OA / take-home / HireVue) → `interviewing` → `offer`
Closed: `rejected`, `ghosted` (no reply for 6+ weeks; only set this when the user asks), `withdrawn`

## Task: sweep email and update applications

1. Get the open applications:
   `gigsur apps --open --json`
   Each one has `id`, `company`, `title`, `applied_at`, `status`.
2. Search the user's email from the earliest `applied_at` onward for messages from those companies or their
   applicant-tracking systems (greenhouse.io, lever.co, ashbyhq.com, myworkday, smartrecruiters, workable,
   teamtailor, icims, …). Useful searches: "unfortunately", "not moving forward", "other candidates",
   "next steps", "assessment", "coding challenge", "HackerRank", "CodeSignal", "interview", "schedule", "offer".
3. Match each email to an application by company and, if the company has several, by role title.
   Use `gigsur find "<company or title words>" --json` to check.
4. Update it, with the date of the email and a short note that cites it:
   ```
   gigsur app-set 42 rejected --by claude --date 2026-12-10 --note "Rejection email from Greenhouse 'Update on your application'"
   gigsur app-set 17 assessment --by claude --date 2026-12-09 --note "CodeSignal OA link, due Dec 16"
   gigsur app-set 23 interviewing --by claude --note "Recruiter screen request from Jane Doe"
   ```
5. If a "thank you for applying" email has no application in Gig Sur, add one (this is how the user's
   older applications get backfilled):
   ```
   gigsur app-add --company "Stripe" --title "Solutions Engineer, New Grad" --date 2026-11-02 --by claude --url "<link if present>"
   ```
6. Don't send emails, reply to anyone, or delete anything. Report back with a short list of what changed
   (id, company, old → new status, evidence).

**Bulk import** (for assistants that can't run commands, such as ChatGPT reading Gmail): produce a file named
`gigsur-applications.json` for the user to download. The Gig Sur app imports any `gigsur-applications*.json`
that appears in ~/Downloads within a few seconds, then moves it to the data folder's `Imported/` folder with a log.
File › Import Applications… (⇧⌘I) does the same for a file anywhere else. From a terminal:
`gigsur apps-import file.json --by chatgpt --dry-run`, then again without `--dry-run`. Format:
```
{"applications": [
  {"company": "Stripe", "title": "Software Engineer, New Grad", "applied_date": "2026-10-20",
   "status": "rejected", "status_date": "2026-11-15", "location": "", "url": "",
   "evidence": "Greenhouse 'Update on your application', Nov 15"}
]}
```
The import matches existing applications by company and title, merges duplicates, links the application to the
job in the list when one matches, and never moves a status backwards.

Never downgrade a status (for example, interviewing → applied). If you're unsure about a match, add a note with
`gigsur app-note <id> "<what you saw>" --by claude` and leave the status as it is.

## Task: find hiring contacts

Goal: someone **on the exact team that is hiring, in the place the job is based**. Either
1. the **hiring manager**: the person the role reports to (engineering manager / team lead / head of that team), or
2. a **team lead or senior engineer on that same team**.

Never recruiters, HR, talent acquisition, or executives from other departments. At a startup of roughly
under 50 people, the founders or CTO count, because they run the team directly.

Start from the list of jobs that still have nobody:
```
gigsur contacts-needed --json --limit 20    # gives team, reports_to, city, roles to look for and a LinkedIn search URL
gigsur job <job-id> --json                  # full posting: team, reports_to, requirements, description
```
How to find people: read the posting first. The team often appears in the title ("…, Identity and Access
Management"), and the description may say "you'll report to the Head of X". Then search for people whose
current title names that team and whose location is the job's city: LinkedIn (signed in, in the user's
browser), the company's engineering blog and team pages, conference talks, GitHub org members.

Record each person against the job, with how they relate to it and how sure you are:
```
gigsur contact-add --company "Roblox" --name "Jane Doe" --role "Engineering Manager, Identity & Access" \
  --job "<job-id>" --relation "hiring manager" --confidence high \
  --linkedin https://linkedin.com/in/... --evidence "https://..." --source claude --note "Manages IAM in San Mateo"
```
- `--relation`: `hiring manager` | `team lead` | `senior engineer`
- `--confidence`: `high` if their current title names the team and the city; `medium` if it's the right team but the location is unconfirmed, or the right person at a small company; `low` if it's a guess (the app shows these as "unverified").
- Only put an email in `--email` if you saw that exact address published. Don't guess per-person addresses:
  record the company's format instead (below), and the app works out each person's likely address.
- Never invent names. Leaving a job with nobody is better.
- Postings for the same team share their people, so don't search the same team twice.
- Fix or remove people with `gigsur contact-set <id> --linkedin ... --confidence ...` and `gigsur contact-delete <id>`.
  Remove anyone whose headline shows they've left the company.

**LinkedIn etiquette** (in the user's signed-in browser): read people-search result pages only. Don't open
individual profiles, because LinkedIn tells people who viewed them. Never click Connect, Message or Follow.
Stop using LinkedIn if it shows a limit warning or CAPTCHA. Take the profile URL from the result link,
without the query string.

### Email formats

For companies with contacts, find the corporate email domain and its address format from public evidence:
addresses published on the company's own site, press pages or docs, commits to its public GitHub repos, or
email-format listing sites. Record only the format, never a list of people's addresses:
```
gigsur email-pattern "Docusign" docusign.com first.last --confidence high --evidence "https://github.com/docusign/..."
```
Formats: `first.last` `first` `flast` `firstlast` `first_last` `firstl` `f.last` `last`. Confidence:
`high` = several real addresses on the company domain agree; `medium` = one address or a listing site;
`low` = conflicting or weak evidence. The app shows each contact's likely address with a "likely" or
"guess" tag. `gigsur contacts --json` includes it as `likely_email`.

To add many at once, use `gigsur contact-import file.json` with:
`[{"job_id": "...", "company": "...", "domain": "", "source": "claude", "contacts": [{"name": "", "role": "", "relation": "", "confidence": "", "linkedin": "", "email": "", "evidence": "", "why": ""}]}]`

## Task: write a cover letter

Every letter has the same structure: a greeting (addressed to the team's hiring manager when one was found),
an **opening written for this job**, the user's **reusable body paragraph for the job type**, and a fixed closing.
Usually only the opening needs writing:
```
gigsur job <job-id> --json                  # read the posting first
gigsur cover <job-id>                       # see the letter and what's missing
gigsur cover-opening <job-id> "I am applying for … because …"
gigsur cover <job-id> --pdf                 # writes "<Name> – Cover Letter – <Company>.pdf" and prints the path
```
The opening is 2–3 sentences: the role and team, then one specific, true reason this company appeals
(its product, a problem it solves, something in the posting), then how that connects to the user's work.
Don't repeat the body, and don't invent experience, numbers or availability. Job types: software, ai, data,
customer (FDE / solutions / value engineering), systems (embedded / audio), games. The type is picked
automatically; override it with `gigsur cover-type <job-id> <type>`. Change a body only if the user asks:
`gigsur cover-body <type> @file.txt`.

## Job fit and requirements

Every prospect is rated **terrible / poor / okay / good / excellent** against the user's profile (in
`config.json` → `profile`: years of experience, languages, skills, CV text, work authorization).
`gigsur jobs --region spain --min-fit good --json` lists the good ones (regions: spain, netherlands, bayarea, newyork); `gigsur job <id> --json` shows
required years, languages, degree, sponsorship, the requirement bullets and the full description.
After editing `config.json` by hand, run `gigsur rescore`.
`gigsur job <id>` also prints which of the user's six CVs to send (`cv` in JSON: full-time vs internship,
Spain / Netherlands / US). The user only wants technical roles; non-technical sales is filtered out.

## Other commands

```
gigsur stats                       # counts by status, open prospects, last fetch
gigsur jobs --days 1 --json        # fresh prospects from the last 24h
gigsur apps --status interviewing  # filter
gigsur app 42 --json               # one application + history + contacts
gigsur limit "Google" 3 --days 30  # per-company application limit
gigsur qa "why us" --json          # saved application answers
gigsur qa-add --question "..." --answer "..." --tags "motivation"
gigsur fetch                       # pull new jobs now (~1 min)
gigsur job-skip <job-id>           # hide a job the user isn't interested in
gigsur job-apply <job-id> --by claude  # only after the user confirms they applied
```
