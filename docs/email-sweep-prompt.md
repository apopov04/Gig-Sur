You are updating my job-application tracker (a Mac app called Gig Sur) from my Gmail. Do the whole job yourself, from searching my email to handing me the import file, then report back. My Gmail is read-only for you: don't send, reply to, label, archive or delete anything.

STEP 1: FIND EVERY APPLICATION EMAIL FROM THE PAST 2 MONTHS
Cover the whole period, not just the first page of results. Run all of these searches and page through each one:
- "thank you for applying" OR "application received" OR "we received your application" OR "thanks for your interest" OR "application submitted" OR "your application to"
- from:(greenhouse.io OR lever.co OR ashbyhq.com OR myworkday.com OR myworkdayjobs.com OR smartrecruiters.com OR workable.com OR teamtailor.com OR icims.com OR jobvite.com OR recruitee.com OR personio.de OR rippling.com OR successfactors.com OR taleo.net OR breezy.hr OR join.com)
- "unfortunately" OR "not moving forward" OR "other candidates" OR "decided not to proceed" OR "position has been filled" OR "not selected"
- "next steps" OR "assessment" OR "coding challenge" OR "take-home" OR "HackerRank" OR "CodeSignal" OR "HireVue" OR "Codility" OR "online test"
- "interview" OR "schedule a call" OR "your availability" OR "phone screen"
- "offer" OR "offer letter"
- Spanish: "gracias por tu candidatura" OR "hemos recibido tu solicitud" OR "lamentablemente" OR "proceso de selección" OR "entrevista"
- Dutch: "bedankt voor je sollicitatie" OR "helaas" OR "sollicitatie" OR "gesprek"
Skip job alerts, newsletters, LinkedIn or Indeed "jobs you may like" emails, and recruiter cold outreach about roles I never applied to.

STEP 2: BUILD ONE ENTRY PER APPLICATION
Group all emails about the same company and role into one entry. The status is the latest one the emails show:
- applied: confirmation only
- assessment: online test, coding challenge, take-home or video interview
- interviewing: an interview or call was scheduled or requested
- offer: an offer was made
- rejected: they said no
- withdrawn: I withdrew
Use the exact company name and job title from the emails, or "Unknown role" if the role isn't named. Dates are YYYY-MM-DD: applied_date is the first email about the application, status_date is the email that set the current status. Fill location and url only if the email states them; the url must be the job posting, never a login link or a link containing a token. evidence is short: the sender, the subject line and the date. Don't copy email bodies, phone numbers or anyone's personal details.

STEP 3: MAKE THE IMPORT FILE
Create a downloadable file named exactly gigsur-applications.json with this structure and nothing else in it:

{"applications": [
  {"company": "Stripe",
   "title": "Software Engineer, New Grad",
   "location": "Barcelona",
   "url": "",
   "applied_date": "2026-10-20",
   "status": "rejected",
   "status_date": "2026-11-15",
   "evidence": "Greenhouse 'Thank you for applying' 20 Oct; 'Update on your application' 15 Nov"}
]}

Before giving me the file, check that it is valid JSON, that every status is one of the six words above, and that there are no duplicate company + title pairs.

STEP 4: HAND IT OVER AND REPORT
Give me the download link for gigsur-applications.json and tell me: "Click to download. Gig Sur imports it from your Downloads folder automatically within a few seconds." Importing is safe to repeat: Gig Sur matches applications it already has, merges duplicates and never moves a status backwards.
If you can't create files, put the JSON in a single code block and tell me to save it as gigsur-applications.json in my Downloads folder. Gig Sur picks it up from there.

Then give me a short report:
- how many applications you found, and how many in each status
- the ones that moved forward (assessment, interviewing, offer), with dates
- anything you weren't sure about, and why
