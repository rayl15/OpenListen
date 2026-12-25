# Proactive and review features for a personal second brain (without becoming noise)

Scope: evidence on which proactive features (reviews, nudges, briefings, reminders) people keep using, how to time and dose them, and how to avoid notification fatigue. This feeds the design of OpenListen's proactive layer. OpenListen is an iPhone companion for the Bee wearable. It transcribes on device, writes a daily digest, can post local notifications (including when the phone is locked), and has Gmail and Calendar access.

Research date: 2026-12-25. Sources from 2014 to 2019 are flagged as foundational or older. About 18 tool calls were used. Several sub-topics (Day One, Apple Journal, Rosebud, Reflectly, expressive writing, MyLifeBits, Microsoft/Google briefings) could not be verified in that budget. They are listed under Gaps rather than stated from memory.

---

## 1. Daily and weekly reviews: formats, length, timing

### Takeaway
The strongest evidence points to a weekly reflective ritual (GTD's review every 7 to 10 days, and weekly rather than three-times-weekly gratitude) plus a light daily recap. Doing the reflective part more often can backfire. Commercial AI wearables (Bee, Omi) lead with segmented conversation summaries and extracted tasks. Reviewers say the most useful part is "summarizing commitments", and the most damaging part is confidently wrong facts and tasks.

### Cited Findings
- **GTD weekly review structure.** David Allen's weekly review has three phases. Get Clear: collect loose papers and get inboxes to zero. Get Current: review action lists, past and upcoming calendar, the Waiting For list and project lists. Get Creative: review Someday/Maybe, "Be creative & courageous". — [GTD Weekly Review Checklist PDF (gettingthingsdone.com, c. 2014)](https://gettingthingsdone.com/wp-content/uploads/2014/10/Weekly_Review_Checklist.pdf); [The GTD Weekly Review (gettingthingsdone.com, 2009-05)](https://gettingthingsdone.com/2009/05/the-gtd-weekly-review/)
- Allen recommends doing the review every 7 to 10 days and calls it the "critical success factor" of GTD. He has also said any frequency beats none. Third-party guides suggest a 1 to 2 hour block. — [GTD Best Practices: Review part 4 of 5 (gettingthingsdone.com, 2011-11)](https://gettingthingsdone.com/2011/11/gtd-best-practices-review-part-4-of-5/); [Todoist, "The Weekly Review" (undated, accessed 2026-12)](https://todoist.com/productivity-methods/weekly-review). Uncertainty: this is practitioner doctrine, not controlled research.
- **The checklist's "past and upcoming calendar" step** maps directly onto OpenListen's data. It means looking back over last week's meetings for loose ends and ahead at next week's for preparation. — [GTD Weekly Review Checklist PDF](https://gettingthingsdone.com/wp-content/uploads/2014/10/Weekly_Review_Checklist.pdf)
- **Dose matters for reflection (older study, flag age: c. 2005).** In Lyubomirsky's study, students listed five things they were grateful for over six weeks, either once a week or three times a week. The once-a-week group reported more gratitude and became significantly happier. The three-times-a-week group got no benefit, and some accounts report a slight decrease. Lyubomirsky's explanation: "When people do anything too often it loses the freshness and meaning." Confound: the study ran during an exam period. The primary paper was not retrieved; these are secondary reports. — [APA Monitor, Oct 2006](https://www.apa.org/monitor/Oct06/key); [TIME, 2007](https://content.time.com/time/specials/2007/article/0,28804,1631176_1630611,00.html); [Wikipedia: Gratitude journal (accessed 2026-12)](https://www.wikipedia.org/wiki/Gratitude_journal), which notes the debate over the best frequency continues.
- **Bee's recap format (Jan 2026).** Bee splits the day's conversations into sections and summarizes each one, rather than giving a single overview or a raw transcript. Tapping a section opens its transcript. There is also a Memories view for past days, a "Grow" insights section that "improves as Bee learns about you", and a "facts" section where the user confirms facts about themselves. — [TechCrunch, Sarah Perez, "Hands-on with Bee, Amazon's latest AI wearable", 2026-01-12](https://techcrunch.com/2026/01/12/hands-on-with-bee-amazons-latest-ai-wearable)
- **What reviewers value and distrust in recaps.** One review calls Bee's recaps "surprisingly useful, especially for summarizing commitments after a busy day". Another found that facts, tasks, speaker attributions and daily memories "can be confidently wrong". TechCrunch's reviewer was "intrigued and slightly creeped out". — [ticnote.com Bee review (2025/2026, vendor of a competing product, so possibly biased)](https://ticnote.com/en/blog/bee-wearable-ai-review); [watchranker.com Bee review (2025/2026)](https://watchranker.com/bee-review-i-outsourced-my-memory-to-ai-and-all-i-got-was-fanfiction/); [TechCrunch, 2026-01-12](https://techcrunch.com/2026/01/12/hands-on-with-bee-amazons-latest-ai-wearable)
- **Bee proactive to-dos.** Bee Pro suggests to-dos, for example calling the dentist you mentioned at lunch. Amazon added email and calendar connections, and through Google services Bee may suggest follow-ups after meeting someone, such as "friend them on LinkedIn or research their product". — [layer3labs Bee review (2026)](https://www.layer3labs.io/gear/reviews/bee-ai-pendant); [TechCrunch, 2026-01-12](https://techcrunch.com/2026/01/12/hands-on-with-bee-amazons-latest-ai-wearable)
- **Omi's daily recap.** The Omi app advertises a "Daily Recap (your day at a glance)" and automatically generates summaries, tasks and memories, with action items syncing to other apps. A launch listing says Omi can notify you "when something you saw or heard comes up again". These are marketing listings, not documentation. — [Omi on the App Store (accessed 2026-12)](https://apps.apple.com/app/id6502156163); [Omi on Product Hunt](https://www.producthunt.com/products/open-source-ai-necklace-friend/launches); [Omi GitHub README (MIT, open source)](https://cdn.jsdelivr.net/gh/basedhardware/omi@main/README.md)
- **Limitless (formerly Rewind) is gone as a standalone product.** Meta acquired it on 2025-12-05. Pendant sales stopped, existing users get support for at least a year, and Rewind capture was disabled from 2025-12-19. — [TechCrunch, 2025-12-05](https://www.techcrunch.com/2025/12/05/meta-acquires-ai-device-startup-limitless/); [Neowin, 2025-12](https://www.neowin.net/news/meta-acquires-ai-startup-limitless-ending-sales-of-its-popular-pendant-wearable)
- **Recaps of periods and real content beat raw stats.** Facebook's research found that showing raw statistics (such as like counts) "felt lacking" in testing, so the product was changed to show the actual posts. Recaps of recent periods (such as "a summer") gave people an easy way to summarize chapters of their lives. — [Meta Research blog, Artie Konrad, 2017-09-06 (older)](https://research.facebook.com/blog/2017/09/facebook-memories-the-research-behind-the-products-that-connect-you-with-your-past/)

### Inferences
- A good split for OpenListen:
  - **Daily digest:** short and operational. Lead with commitments you made and commitments made to you, then open loops, then two or three highlights. Each item links to its source transcript segment, matching Bee's section-to-transcript pattern.
  - **Weekly review:** reflective and structured like GTD. Clear the open-loops inbox, get current (last week's meetings and their loose ends, next week's calendar and prep), and get creative (ideas and someday items mentioned in conversation).
- Because recaps are known to be "confidently wrong", every extracted commitment or fact should be shown with its quote or source and be quick to confirm or dismiss. That review step also produces feedback data (see section 5).
- The gratitude dose result suggests not asking for a reflective prompt every day. Weekly reflection, with an optional daily recap, is better supported than daily journaling prompts. This is extrapolated from a different domain.
- Show concrete content (quotes, names, the actual promise) rather than metrics ("you talked 4.2 hours today"), per Facebook's finding.

### Gaps
- No primary sources were retrieved for Day One "On This Day", Apple Journal's suggestion and prompt engine, Rosebud, or Reflectly retention data and prompt formats. No verified evidence on their timing or length.
- Pennebaker's expressive writing research (typically 15 to 20 minutes on 3 to 4 consecutive days) was not retrieved in this session. Treat it as unverified here.
- No published retention or engagement data from Bee, Limitless or Omi on recap open rates or best recap length.
- No controlled evidence on whether a morning or evening digest works better. Timing guidance comes from the notification literature (section 3).

---

## 2. Nudges: promise follow-ups, open loops, meeting prep, relationship reminders, dates, resurfacing (valued vs creepy)

### Takeaway
People value nudges that are concrete, tied to an event happening now, and under their control. Examples are commitments, prep before a meeting, and a person's own fond memories. Nudges feel creepy or hurtful when they resurface painful content, imply surveillance the user did not opt into, or are generic. Facebook's multi-year Memories research is the best evidence on resurfacing. Its main lesson is that control over what gets resurfaced is required, and its absence feels like "a boundary crossing".

### Cited Findings
- **What people valued in On This Day (older, 2017).** Facebook ran more than a dozen studies over two years. People wanted "reminders of fun, interesting, and important life moments". Family photos were especially valued, particularly of children, for the "surprised delight" of seeing them grow. Memories that used longing language such as "miss" were shared more. Food memories were seen as no longer relevant. — [Meta Research blog, Konrad, 2017-09-06](https://research.facebook.com/blog/2017/09/facebook-memories-the-research-behind-the-products-that-connect-you-with-your-past/); [Business Insider India, c. 2016](https://www.businessinsider.in/How-Facebook-decides-which-memories-to-show-you-in-one-of-its-most-sensitive-features/articleshow/51545126.cms)
- **What hurt.** Posts about violence, accidents or failed ventures were unpleasant to revisit. "Contamination sequences", where a once-positive post turns painful (for example a new-job post after the person has left that job), can slip through filters. People wanted control over what they see and considered its absence "a boundary crossing". Facebook added filters for specific people and dates. — [Meta Research blog, 2017-09-06](https://research.facebook.com/blog/2017/09/facebook-memories-the-research-behind-the-products-that-connect-you-with-your-past/)
- Facebook at one point said it had no plans for a full off-switch for On This Day and relied on filters instead. — [Daily Dot (date uncertain, c. 2015-2016)](https://dailydot.com/?p=140418)
- **Memory-distortion critique.** A memory researcher argues that repeatedly resurfacing chosen memories can distort them while reinforcing the ones the algorithm picked. This is an opinion piece. — [Scientific American guest blog (date not confirmed)](https://blogs.scientificamerican.com/mind-guest-blog/how-facebook-learns-while-you-forget/)
- **Technology-mediated reflection** (Isaacs, Konrad et al., CHI 2013) is cited as evidence that resurfaced recent memories can improve mood through savoring. Konrad's adviser was Steve Whittaker. Only seen via secondary citation. — [Meta Research blog, 2017](https://research.facebook.com/blog/2017/09/facebook-memories-the-research-behind-the-products-that-connect-you-with-your-past/); [APA Monitor profile of Konrad, 2019-03](https://www.apa.org/monitor/2019/03/job-konrad)
- **Personal CRMs and relationship reminders:**
  - **Dex** is built around a "keep in touch" board with per-contact reminders. Vendor comparisons say its reminders are automatic, drawing on email, calendar and LinkedIn.
  - **Monica** (open source, self-hostable) uses per-contact reminder intervals plus birthdays, gift logs and journals. Data is entered by hand, so it stays accurate only as long as the user keeps it up.
  - **Clay (renamed Mesh)** uses AI to suggest a reconnect cadence.

  Most of these comparisons come from Dex's own blog, so they are vendor-biased. — [Dex vs Monica (getdex.com, 2026-07-07)](https://getdex.com/blog/dex-vs-monica/); [Dex vs Clay (getdex.com, 2025)](https://getdex.com/blog/dex-vs-clay); [Zapier, personal CRM roundup (accessed 2026-12)](https://zapier.com/blog/personal-crm/); [Happenstance, best personal CRMs 2026](https://happenstance.ai/guides/best-personal-crm)
- **Meeting-context suggestions in AI wearables.** Bee, through its Google integration, can connect a conversation to a follow-up task, such as connecting with someone met at a conference. — [TechCrunch, 2026-01-12](https://techcrunch.com/2026/01/12/hands-on-with-bee-amazons-latest-ai-wearable)
- **Concrete beats generic in proactive agents.** In a field user study of a proactive LLM agent (ProAgent), participants preferred concrete information over generic "do you need help?" questions, which they often saw as needless interruptions. This is a preprint, not peer reviewed. — [ProAgent, arXiv 2512.06721 (2025-12)](https://arxiv.org/pdf/2512.06721)
- **Social discomfort with always-on recording** colours how nudges are received. Reviewers note that people may self-censor around recording wearables. The TechCrunch reviewer called the premise for non-professional consumers "still largely untested". — [TechCrunch, 2026-01-12](https://techcrunch.com/2026/01/12/hands-on-with-bee-amazons-latest-ai-wearable)

### Inferences
- **Likely valued, and should be the default:**
  1. "You told Priya you'd send the deck by Friday". This is a commitment follow-up, delivered in the daily digest and, if due, as one well-timed reminder.
  2. A meeting prep brief about 10 to 30 minutes before a Calendar event with a known attendee: the last conversation with that person, open promises in both directions, and recent email threads.
  3. Birthdays and important dates that the user mentioned or confirmed.
- **Likely creepy unless opted in:**
  - Commenting on third parties' emotional states or health.
  - Inferring relationship status.
  - Surfacing what someone else said in a way that feels like surveillance.
  - "On this day" for anything older than a few months without filters.
- Resurfacing ("on this day", "a year ago you were...") should be off by default or only in the weekly review. It needs per-person and per-date exclusions, and it should avoid content an on-device classifier marks as negative (conflict, illness, breakups, job loss), following Facebook's lessons.
- Relationship reminders should come from the user's own data (people they actually talk to, as seen in transcripts and Calendar) rather than manual entry. This addresses Monica's manual-entry weakness, which is plausibly why it decays, but cadence should be user-set per person.

### Gaps
- No peer-reviewed study was found on how users perceive "you promised X" commitment-tracking nudges built from ambient audio. This area is new and unstudied.
- No retention or efficacy data for Clay/Mesh, Dex or Monica reminders. Only vendor marketing and roundups were found.
- No evidence was found on the best lead time for meeting prep briefs. The 10 to 30 minute figure is a design guess, consistent with Apple's "within an hour" rule for Time Sensitive notifications (section 3).
- The original paper on painful resurfacing (Konrad, Isaacs, Whittaker on technology-mediated memory, c. 2016) was not retrieved.

---

## 3. Notification fatigue and interruption research

### Takeaway
People get dozens of notifications a day (about 63 in Pielot's 2014 study). Being interrupted mid-task is what hurts most. Batching notifications about three times a day measurably improved attention, productivity, mood and sense of control, while hourly batching did little and no notifications at all increased anxiety and FOMO. Relevance matters as much as timing: suppressing irrelevant notifications is a separate problem from timing them well. Apple's platform rules require honest interruption levels, reserve Time Sensitive for things happening now or within an hour, and let users downgrade an app that misuses it.

### Cited Findings
- **Volume (older, 2014).** In a one-week study of 15 users, people received about 63.5 notifications a day, mostly from messengers and email, and usually triaged them within minutes. — [Pielot, Church, de Oliveira, "An in-situ study of mobile phone notifications", MobileHCI 2014 (PDF)](https://ic.unicamp.br/~oliveira/doc/MHCI2014_An-in-situ-study-of-mobile-phone-notifications.pdf). The exact number was confirmed only through secondary citation.
- **Interruptibility (older, 2016).** Mehrotra et al. logged 10,372 notifications and 474 experience-sampling responses from 20 users. Notifications were rated most disruptive when the user was in the middle of a task, and least disruptive before starting a new task or when idle. High-priority notifications got much faster responses. — [Mehrotra et al., "My Phone and Me", CHI 2016 (PDF)](https://discovery.ucl.ac.uk/1502364/1/CHI16.pdf). Some of these details come from a secondary summary ([arXiv 2207.03405, 2022](https://arxiv.org/pdf/2207.03405)), so check against the original.
- **Relevance, not just timing (older, 2016).** Mehrotra's PrefMiner work argues that notification management should also learn which kinds of notifications a user finds irrelevant and suppress them, not just pick a good moment to deliver. — [Mehrotra et al., PrefMiner, UbiComp 2016 / GetMobile (PDF)](https://discovery.ucl.ac.uk/id/eprint/10051130/1/Mehrotra_PrefMiner_GetMobile.pdf)
- **Batching RCT (2019).** In a randomized field experiment (N=237, two weeks), batching notifications three times a day was associated with greater attentiveness, productivity, mood and sense of control compared with normal delivery. The group with no notifications got few of those benefits and reported higher anxiety and fear of missing out. Hourly batching "had few benefits". All outcomes were self-reported in daily diaries. — [Fitz, Kushlev, Jagannathan, Lewis, Paliwal & Ariely, Computers in Human Behavior 101:84-94, 2019 (PDF)](https://static1.squarespace.com/static/57a40c19414fb54f51f8095f/t/614a55faa7b89e25f4e48ad1/1632261627146/2019+Fitz+Batching.pdf); [Springer Nature Community summary](https://communities.springernature.com/posts/batching-notifications-can-improve-attention-well-being-and-productivity)
- **24 hours without notifications (2017).** In the Do Not Disturb Challenge, 30 volunteers disabled alerts for 24 hours. They reported less distraction and higher productivity, but also anxiety and loneliness, as the paper's title says. — [Pielot & Rello, "Productive, Anxious, Lonely: 24 Hours Without Push Notifications", MobileHCI 2017 (arXiv)](https://arxiv.org/pdf/1612.02314); [Quartz coverage, 2017](https://qz.com/1046312/scientists-made-people-turned-off-their-notifications-for-a-day-and-saw-an-effect-years-later)
- **Proactive AI timing (2025-2026):**
  - **Pu et al., CHI 2025** (N=18, within-subjects). Proactive coding agents improved efficiency but caused workflow disruptions. Presence indicators and interaction context reduced those disruptions. They recommend adapting proactivity to where the user is in the task. — [Pu et al., "Assistance or Disruption?", arXiv 2502.18658, rev. 2025-09](https://arxiv.org/abs/2502.18658)
  - **"Goldilocks Time Window" (CHI 2025).** Intervening too early raises false positives and needless interruptions. — [search-result abstract, arXiv 2504.09332](https://export.arxiv.org/pdf/2504.09332)
  - **ProAIDE field study (IUI 2026, 15 developers, 229 interventions).** Receptivity depended on timing, and poorly timed or intrusive prompts "risk undermining the user experience". — [arXiv 2601.10253](https://arxiv.org/html/2601.10253)

  All three were seen only at abstract level, and all are in coding contexts, so transfer to daily life is uncertain.
- **Apple HIG, interruption levels (current page, accessed 2026-12):**
  - **Passive:** "information people can view at their leisure". Not delivered immediately and does not break Focus.
  - **Active:** the default.
  - **Time Sensitive:** "directly impacts the person and requires their immediate attention". It overrides scheduled summary delivery and breaks through Focus.
  - **Critical:** "extremely rare" and requires an entitlement.
  - Best practice: "Build trust by accurately representing the urgency of each notification." Use Time Sensitive only when "the notification is about an event that's happening now or will happen within an hour".
  - The system explains Time Sensitive notifications the first time one arrives, offers a way to turn them off, and "periodically gives people additional opportunities to evaluate" them.
  - Users can receive alerts "immediately or in a summary that's delivered at times they choose".
  - Apps "must also provide an in-app settings screen" for notification choices.
  - No promotional content without explicit opt-in.

  — [Apple HIG, Managing notifications (accessed 2026-12-25)](https://developer.apple.com/design/human-interface-guidelines/managing-notifications.md)
- **relevanceScore.** A value from 0 to 1 that ranks an app's notifications within the Notification Summary. Third-party documentation says it affects only ordering, not interruption. — [Apple developer docs, UNNotificationInterruptionLevel](https://developer.apple.com/tutorials/data/documentation/usernotifications/unnotificationinterruptionlevel.md); [OneSignal docs (third party)](https://documentation.onesignal.com/docs/ios-relevance-score)

### Inferences
- OpenListen's default should be a few scheduled batches: a morning brief, an optional midday prep window, and an evening digest. That matches the roughly three-a-day batching that helped in Fitz et al. Individual pings should be reserved for items that are truly time-bound.
- Interruption levels by type:
  - **Time Sensitive:** only meeting prep briefs (event within an hour) and commitment reminders due today, if the user has set a specific time.
  - **Passive:** everything else. Digests, resurfacing and relationship suggestions stay out of the Time Sensitive budget entirely.
- Never send nothing: the "no notifications" condition increased anxiety and FOMO. A user who wants silence should still get a pull-based review inbox.
- Use `threadIdentifier` grouping and `relevanceScore` so that, in Apple's own Notification Summary, OpenListen shows one grouped item and the most important one comes first.
- Since a Bee user is often mid-conversation when a "you just promised X" item is detected, delay delivery until the conversation ends (silence or the segment closes). This follows Mehrotra's finding that interruptions mid-task are the most disruptive.

### Gaps
- Iqbal & Horvitz (Microsoft Research, CSCW 2010) on notification awareness, Kushlev et al. 2016 "Silence your phones", and Okoshi's Attelia breakpoint detection were not retrieved. They are cited here only as known literature to check.
- No study found on interruption cost for wearable-triggered notifications on iPhone specifically.
- Apple documents no numeric thresholds for how often Time Sensitive notifications are re-evaluated.

---

## 4. What drives long-term retention in lifelogging, quantified-self and AI-memory products

### Takeaway
"Capture everything" alone has repeatedly failed to keep users. The 2010 Sellen & Whittaker critique argued that design should target specific memory needs rather than total capture. The Narrative Clip camera sold about 25,000 units and shut down in 2016. Limitless was absorbed into Meta in 2025. Personal-informatics research treats lapsing and stopping as normal stages, sometimes a "happy abandonment" once goals are met. Retention is more likely when capture produces a concrete, regular payoff (commitments caught, meetings prepared) than when it relies on occasional "wow" moments.

### Cited Findings
- **Sellen & Whittaker, "Beyond total capture" (CACM, 2010, older).** They argue lifelogging systems should be designed around the psychology of human memory and specific use cases rather than trying to capture everything. — [Microsoft Research page](https://www.microsoft.com/en-us/research/?p=159460); [PDF via CORE](https://core.ac.uk/download/16510365.pdf)
- **Wearable camera experience (2016, older).** In interviews with 18 older adults after 7 days of wearing a camera, themes included "Intrusiveness", "Importance of others", "Remembering the wearable camera" and "Ease of use". Expectations and experiences differed considerably. This was a short study, not a long-term abandonment study. — [Wilson, Jones, Schofield, Martin, 2016 (PDF)](https://www.pure.ed.ac.uk/ws/files/30213090/Wilson_Jones_Schofield_Martin_2016_.pdf)
- **Lived informatics model (Epstein et al., UbiComp 2015, older).** This model treats lapsing, resuming and stopping as major parts of how people actually use tracking tools. A related study surveyed 141 people who had lapsed in Fitbit use and found three use patterns and four perspectives on tracking. — [Epstein et al. 2015 (PDF)](https://my.eng.utah.edu/~cs5540/au16/readings/PersonalInformatics-Epstein2015.pdf); [Epstein et al. 2016 (UbiComp, PDF)](https://homes.cs.washington.edu/~jfogarty/publications/ubicomp2016.pdf)
- **Happy abandonment and post-tracking.** Clawson et al. introduced "happy abandonment". Researchers argue that some people who abandon tracking did so because the tool succeeded, and that tools should support people who no longer want to track. A 2017 study (Epstein et al., HCI journal) examined abandonment of financial, location and health tracking. — [Ayobi et al., "Reflections on 5 Years of Personal Informatics" (UCL, c. 2016)](https://discovery-pp.ucl.ac.uk/id/eprint/1490266/2/Ayobi_Reflections%20on%205%20Years%20of%20Personal%20Informatics%20-%20Rising%20Concerns%20and%20Emerging%20Directions.pdf); [Epstein et al., Human-Computer Interaction, 2017](https://www.tandfonline.com/doi/10.1080/07370024.2016.1276456)
- **Narrative Clip shutdown (2016).** Narrative filed for voluntary dissolution in September 2016 after a failed reorganization. Reports said about 25,000 units were sold. Commentators said the lifelogging category "wasn't something many want to participate in" and that the value was marginal compared with taking out a phone. Shortly afterwards, former staff tried to revive it. — [TechCrunch, 2016-09-28](https://techcrunch.com/2016/09/28/narrative); [Engadget, 2016-09-28](https://www.engadget.com/2016/09/28/narrative-shuts-down-its-lifelogging-camera-business/); [Fast Company, 2016](https://www.fastcompany.com/3064785/why-some-wearable-cameras-work-and-others-are-just-plain-creepy); [TechCrunch, 2016-10-31](https://techcrunch.com/2016/10/31/narrative-2). The claim that users never looked at their photos is not supported by these sources.
- **The AI-memory wearable category is consolidating.** Amazon acquired Bee in July 2025, and Meta acquired Limitless in December 2025. Bee reviewers report battery life of 1.5 to 2 days under active listening against an advertised 7, and disagreement about subscription and pricing. — [TechCrunch, 2025-12-05](https://www.techcrunch.com/2025/12/05/meta-acquires-ai-device-startup-limitless/); [bigguyonstuff.com, 2026](https://bigguyonstuff.com/ai-wearables-2026-honest-review/); [ticnote.com review](https://ticnote.com/en/blog/bee-wearable-ai-review) (competitor, possibly biased)
- **Trust erodes when outputs are wrong.** One Bee review is titled "I outsourced my memory to AI and all I got was fanfiction", citing confidently wrong tasks, facts and speaker attributions. — [watchranker.com](https://watchranker.com/bee-review-i-outsourced-my-memory-to-ai-and-all-i-got-was-fanfiction/)

### Inferences
- Retention is more likely to come from a reliable daily utility loop (commitments caught, meeting prep, "what did X say about Y?" answered) than from occasional magic moments. Magic moments still matter for word of mouth and should show up in the weekly review, but they cannot be the habit.
- Accuracy is a retention feature. A wrong "you promised" nudge does more harm than a missed one, because it trains the user to ignore the whole channel. High-confidence-only notifications, plus a review inbox for lower-confidence items, is the safer design.
- Design for lapses. If the user doesn't wear Bee for days, the app should not nag. When they return, it should offer a "welcome back" catch-up rather than a backlog of stale nudges (Epstein's lived informatics). A "pause" or "vacation mode" supports happy abandonment.

### Gaps
- No primary retention or churn data from Bee, Limitless, Omi or Humane was found.
- Gordon Bell's MyLifeBits lessons (e.g., *Total Recall*, 2009) were not retrieved in this session and are not cited.
- No direct verification of Lazar et al. (UbiComp 2015) "Why we use and abandon smart devices" or Clawson et al. (2015) "No longer wearing". They are known titles but were not retrieved.
- No study was found that directly compares magic moments with habit formation for memory products.

---

## 5. Concrete design patterns: review inbox, digest at chosen time, quiet hours, per-feature controls, feedback buttons, adaptive frequency

### Takeaway
The evidence supports a pull-first, batched design: a review inbox plus one to three scheduled digests at times the user picks. Push only for items happening now. Every proactive feature should have its own switch, honest interruption levels, and feedback that learns what the user finds irrelevant (PrefMiner-style), not just when to interrupt.

### Cited Findings
- **Scheduled digests at user-chosen times.** iOS already lets people choose "a summary that's delivered at times they choose". Batching about three times a day improved well-being in an RCT, while hourly batching did not. — [Apple HIG](https://developer.apple.com/design/human-interface-guidelines/managing-notifications.md); [Fitz et al. 2019](https://static1.squarespace.com/static/57a40c19414fb54f51f8095f/t/614a55faa7b89e25f4e48ad1/1632261627146/2019+Fitz+Batching.pdf)
- **Per-feature in-app settings are required.** Apps "must also provide an in-app settings screen that lets people change their choice". — [Apple HIG](https://developer.apple.com/design/human-interface-guidelines/managing-notifications.md)
- **Quiet hours and Focus.** Focus filters alerts during sleep, work and driving. Only Time Sensitive and Critical notifications break through, and the system periodically asks users to re-evaluate an app's Time Sensitive notifications. — [Apple HIG](https://developer.apple.com/design/human-interface-guidelines/managing-notifications.md)
- **Learning relevance from feedback.** PrefMiner mines users' notification preferences so irrelevant categories can be suppressed. — [Mehrotra et al., PrefMiner](https://discovery.ucl.ac.uk/id/eprint/10051130/1/Mehrotra_PrefMiner_GetMobile.pdf)
- **User control over resurfaced content.** Facebook added filters for specific people and dates after research showed that lacking control felt like "a boundary crossing". — [Meta Research blog, 2017](https://research.facebook.com/blog/2017/09/facebook-memories-the-research-behind-the-products-that-connect-you-with-your-past/)
- **Presence indicators reduce disruption from proactive AI.** — [Pu et al., CHI 2025](https://arxiv.org/abs/2502.18658)
- **Confirm before trusting.** Bee's "facts" section asks users to confirm facts about themselves before they enter memory. — [TechCrunch, 2026-01-12](https://techcrunch.com/2026/01/12/hands-on-with-bee-amazons-latest-ai-wearable)
- **Frequency adapts downward.** Gratitude practice done too often lost "freshness and meaning". — [APA Monitor, 2006](https://www.apa.org/monitor/Oct06/key)

### Inferences: a proposed proactive layer for OpenListen (design synthesis, not directly tested)

**Review Inbox (pull, always available).** Every candidate item lands here first:
- commitments made by and to the user
- open questions
- follow-ups
- people to reconnect with
- resurfaced memories

Each item has Confirm / Edit / Dismiss / "Not useful" buttons plus a link to the source quote. Lower-confidence items never push; they only appear here.

**Scheduled batches (push, user-set times, Passive or Active level):**
- **Morning brief.** Today's calendar with a one-line prep per meeting, commitments due today, and items waiting on others.
- **Evening digest.** This is the existing daily digest, reordered: commitments first, then open loops, then two or three highlights with quotes.
- **Optional weekly review.** Default Sunday evening, guided through GTD's three phases: clear the inbox, review last and next week's calendar, then ideas and someday items. Optionally one "on this day" memory with filters.

**Real-time pushes (Time Sensitive, few):**
- A meeting prep brief about 15 minutes before an event with a known attendee.
- A commitment reminder at a time the user explicitly set.

Both respect Apple's "now or within an hour" rule.

**Quiet hours and Focus.** Honour iOS Focus. Add in-app quiet hours that default to nights. Never push during an active recorded conversation; wait for the segment to end.

**Per-feature switches with sensible defaults:**

| Feature | Default |
|---|---|
| Commitments | On |
| Meeting prep | On (requires Calendar) |
| Daily digest | On |
| Weekly review | On, but asked at onboarding |
| Relationship nudges | Off until the user picks people and cadence |
| "On this day" | Off |
| Birthdays | On only for dates the user confirmed |

**Adaptive frequency.**
- Track "Not useful" and dismissals per category. After repeated dismissals, demote the category from push to inbox-only and tell the user ("I'll stop pinging about X; it's still in your inbox").
- Track opens per digest slot. If one slot is never opened, suggest moving or dropping it.

**Accuracy guardrails.**
- Push only high-confidence extractions with a speaker attribution.
- Show the verbatim quote in every nudge.
- Never resurface content an on-device classifier flags as negative (conflict, illness, death, breakup, job loss) without opt-in.

**Lapse handling.** After several days without data, send no nags. On return, offer one "catch-up" view.

### Gaps
- No A/B evidence was found on useful / not-useful feedback buttons for personal AI assistants specifically.
- No quantitative benchmark was found for a "sustainable" number of proactive notifications per day for a memory app. Fitz et al.'s "three batches a day" is the closest evidence-based anchor, and it covered all notifications, not one app's.
- Microsoft Viva/Cortana daily briefing emails and Google Now cards (discontinued) would be useful precedents for briefing format and engagement, but none were retrieved in this session.
