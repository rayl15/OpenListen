# Open-source email assistant agents and Gmail agent tooling (reference survey for a Muse-like Gmail assistant in an MIT Swift iOS app)

Research date: 2026-12-25. Repo metadata (stars, license, last push, archived flag) was pulled live with `gh api repos/<owner>/<repo>` on that date. Prompt and code quotes come from reading the default branch of each repo through the GitHub API. Treat star counts as approximate.

## Which projects exist, and what is their license, stack and activity?

### Takeaway
There are two reference designs worth studying. LangChain's EAIA plus Agent Inbox is the cleanest HITL (human-in-the-loop) design and is MIT, but both repos are now archived. inbox-zero has the most mature production prompts, but its license is AGPL-3.0 plus a commercial restriction, so its code cannot go into an MIT app. Mail-0/Zero (MIT) and taylorwilsdon/google_workspace_mcp (MIT) are the best actively maintained sources of permissively licensed tool schemas. I found no mature open-source iOS/Swift Gmail agent.

### Cited Findings
| Project | Stars | License | Stack | Last push | Status |
|---|---|---|---|---|---|
| langchain-ai/executive-ai-assistant (EAIA) | ~2,210 | MIT | Python / LangGraph | 2026-07-27 | **Archived** |
| langchain-ai/agent-inbox | ~1,094 | MIT | TypeScript (Next.js) | 2026-09-18 | **Archived** |
| elie222/inbox-zero | ~13,446 | AGPL-3.0 + extra commercial terms (GitHub shows NOASSERTION) | TypeScript / Next.js | 2026-12-24 | Active |
| Mail-0/Zero (Mail0) | ~10,941 | MIT | TypeScript (Cloudflare server + web) | 2026-11-15 | Active |
| GongRzhe/Gmail-MCP-Server | ~1,171 | MIT | JavaScript | 2025-08-06 | **Archived** |
| taylorwilsdon/google_workspace_mcp | ~3,694 | MIT | Python | 2026-12-23 | Active |
| ComposioHQ/composio | ~31,742 | MIT | TypeScript | 2026-12-25 | Active |
| googleworkspace/cli | ~32,929 | Apache-2.0 | Rust | 2026-12-15 | Active |
| ankitvgupta/exo (Electron email client with AI drafts) | ~507 | NOASSERTION (unclear) | TypeScript | 2026-12-08 | Active |
| vishalquantana/senani (macOS, Swift, local Gemma via MLX) | 0 | AGPL-3.0 | Swift | 2026-05-31 | Tiny / hobby |
| tymrtn/U1F4E7 "Envelope" (email API with approval gate) | 8 | NOASSERTION | Rust | 2026-11-12 | Tiny |

Sources: [EAIA](https://github.com/langchain-ai/executive-ai-assistant), [agent-inbox](https://github.com/langchain-ai/agent-inbox), [inbox-zero](https://github.com/elie222/inbox-zero), [Zero](https://github.com/Mail-0/Zero), [GongRzhe Gmail MCP](https://github.com/GongRzhe/Gmail-MCP-Server), [google_workspace_mcp](https://github.com/taylorwilsdon/google_workspace_mcp), [Composio](https://github.com/ComposioHQ/composio), [googleworkspace/cli](https://github.com/googleworkspace/cli), [exo](https://github.com/ankitvgupta/exo), [senani](https://github.com/vishalquantana/senani), [Envelope](https://github.com/tymrtn/U1F4E7)

- inbox-zero LICENSE: "GNU AFFERO GENERAL PUBLIC LICENSE Version 3" with "ADDITIONAL TERMS FOR INBOX ZERO": "COMMERCIAL MONETIZATION RESTRICTION: You may not use this Program or any derivative work ... for commercial purposes ... without explicit written permission from Inbox Zero Inc." Also "ENTERPRISE USE LIMITATION" for orgs with 5+ users — [inbox-zero LICENSE](https://github.com/elie222/inbox-zero/blob/main/LICENSE)
- Google now runs an **official remote Gmail MCP server** at `https://gmailmcp.googleapis.com/mcp/v1`. It has 30 tools, including `search_threads`, `get_thread`, `get_message`, `create_draft`, `update_draft`, `reply`, `forward`, `send_message`, and label, trash and spam tools. Its scopes are gmail.readonly, gmail.compose and gmail.modify, plus gmail.settings.basic for filters. The OAuth client must have "Use this client for an AI-powered agent" selected. The page gives no GA or preview status or date — [Google: Configure the Gmail MCP server](https://developers.google.com/workspace/gmail/api/guides/configure-mcp-server); [MCP reference](https://developers.google.com/workspace/gmail/api/reference/mcp)
- Google says its Workspace MCP servers "use form elicitation for approvals ... before an AI agent performs sensitive actions, such as sending emails". It also says developers "must screen prompts and responses for malicious content or prompt injection attacks" — [Google: Configure the Gmail MCP server](https://developers.google.com/workspace/gmail/api/guides/configure-mcp-server)
- Google's docs call Gmail, Drive, Docs, Sheets, Slides, Calendar, Chat, Tasks and People the nine generally available Workspace MCP servers — [Configure the Google Workspace MCP servers](https://developers.google.com/workspace/guides/configure-mcp-servers) (from a search snippet, page not fetched in full)
- Other small projects (Angel Mail, NeatMail) showed up in search but I did not verify them — [search: NeatMail article](https://korben.info/en/neatmail-open-source-ai-assistant-gmail-outlook.html)
- Brevity (iOS, on-device, "drafts three replies you can edit and send") and Filo Mail are closed-source App Store apps — [Brevity](https://apps.apple.com/app/id6773986184), [Filo](https://apps.apple.com/app/id6740307388)

### Inferences
- LangChain archived both EAIA and Agent Inbox. Use them as design references only. Their HITL schema still matches what LangGraph's `interrupt()` produces.
- An open-source Swift iOS Gmail agent would fill a real gap. The nearest Swift project (senani) is macOS-only, AGPL and has no stars.

### Gaps
- I did not verify Composio's Gmail toolkit tool names and auth model. The main Composio repo is MIT, but Composio's managed auth is a hosted SaaS, which an on-device app probably does not want.
- I did not research n8n email-agent templates. The n8n license (Sustainable Use License) would also need checking.
- I did not check Superhuman-like OSS clients beyond Zero and exo. exo's license is unclear (NOASSERTION).

## What tools/actions do they expose (low-level vs high-level)?

### Takeaway
The MCP servers (Google's official one, GongRzhe, taylorwilsdon) expose only **low-level Gmail API wrappers**: search, get thread, draft, send, label. The agents (EAIA, Zero, inbox-zero) add **high-level tools** on top: triage classification, thread summary, compose/draft, ask the user a question. For a small on-device model, the EAIA pattern fits best: fixed pipeline steps, each with one structured-output call, and a small set of draft tools.

### Cited Findings
- **EAIA graph:** triage (structured output `RespondTo` with `response: Literal["no","email","notify","question"]` plus a `logic` string), then draft_response, which uses tools `NewEmailDraft{content, recipients}`, `ResponseEmailDraft{content, new_recipients}`, `Question{content}`, `MeetingAssistant`, `SendCalendarInvite` and `Ignore`. A rewrite step then applies the user's tone (`ReWriteEmail{tone_logic, rewritten_content}`), followed by a human interrupt — [eaia/schemas.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/schemas.py), [eaia/main/draft_response.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/main/draft_response.py)
- EAIA forces exactly one tool call (`tool_choice="required"`, `parallel_tool_calls=False`). It retries up to 5 times, sending "Please call a valid tool call." when the model returns anything other than exactly one call — [draft_response.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/main/draft_response.py)
- **Zero ("Fred") chat agent tools:** GetThread, GetThreadSummary, ComposeEmail, SendEmail, MarkThreadsRead/Unread, ModifyLabels, GetUserLabels, CreateLabel, DeleteLabel, BulkDelete, BulkArchive, BuildGmailSearchQuery, GetCurrentDate, WebSearch, InboxRag — [apps/server/src/routes/agent/tools.ts](https://github.com/Mail-0/Zero/blob/main/apps/server/src/routes/agent/tools.ts)
- Zero has a dedicated **natural language → Gmail search query** sub-prompt (`GmailSearchAssistantSystemPrompt`), which says to "expand with synonyms and related keywords joined by OR" — [apps/server/src/lib/prompts.ts](https://github.com/Mail-0/Zero/blob/main/apps/server/src/lib/prompts.ts)
- **inbox-zero chat assistant** has a large tool set split across files, for example `chat-inbox-tools.ts` (searchInbox, account overview, sender categorization with bounded polling), `chat-label-tools.ts`, `chat-memory-tools.ts` and `chat-calendar-tools.ts` — [apps/web/utils/ai/assistant/](https://github.com/elie222/inbox-zero/tree/main/apps/web/utils/ai/assistant)
- **GongRzhe Gmail MCP** (archived) tools: send_email, draft_email, read_email, download_attachment, search_emails, modify_email, delete_email, label CRUD, batch_modify/delete, filter CRUD — [README](https://github.com/GongRzhe/Gmail-MCP-Server)
- **taylorwilsdon/google_workspace_mcp:** "Gmail: 15 tools - search, send, draft, labels, filters, attachments", with "three progressive tool tiers" (core/extended/complete) and a `--read-only` mode. The README presents the tiers as a way to keep "context windows lean". It is "MIT licensed with no CLA" — [README](https://github.com/taylorwilsdon/google_workspace_mcp)

### Inferences
- For "check my last email from X and draft a reply", a minimal tool set covers it: `search_threads(query)` (with a deterministic NL→Gmail-query builder, or a structured `from:`/`newer_than` filter), `get_thread(id)` (cleaned plain text), `summarize_thread`, and `create_draft_reply(thread_id, body)`. Sending should happen only on Approve. This matches the low-level subset of Google's own MCP tool list.
- taylorwilsdon's tiering supports the same idea: small models do better with fewer tools. Expose 3–5 tools, not 30.

### Gaps
- I did not check whether any project offers a single high-level "triage inbox" tool for a chat agent. EAIA's triage runs as a pipeline step, not as a tool the model calls.

## How is human-in-the-loop approval implemented?

### Takeaway
The Agent Inbox `HumanInterrupt` schema maps almost one-to-one onto the target Approve / Edit / Decline UX. Each interrupt carries an `action_request` with the proposed tool name and args, a `config` of allowed responses, and a markdown `description`. The user answers with `accept`, `edit`, `ignore` or `response`. Zero and inbox-zero get a similar effect differently: Zero puts confirmation rules in the prompt, and inbox-zero saves drafts into Gmail so the user sends them from there.

### Cited Findings
- EAIA/Agent Inbox schema: `HumanInterruptConfig{allow_ignore, allow_respond, allow_edit, allow_accept}`, `ActionRequest{action, args}`, `HumanInterrupt{action_request, config, description}`, `HumanResponse{type: "accept"|"ignore"|"response"|"edit", args}` — [eaia/main/human_inbox.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/main/human_inbox.py); [agent-inbox README](https://github.com/langchain-ai/agent-inbox)
- Agent Inbox semantics: "`edit`: Edit the interrupt's arguments. Sends an instance of `ActionRequest` ... will contain any edits the user has made". "`ignore` ... Returns `null`". "`accept`: Accept the interrupt's arguments, or action" — [agent-inbox README](https://github.com/langchain-ai/agent-inbox)
- For an email draft, EAIA enables all four responses. For `Question` and `Notify` it allows only ignore and respond. A free-text `response` on a draft goes back to the model as a tool error: "Error, {user} interrupted and gave this feedback: ..." The model then redrafts — [human_inbox.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/main/human_inbox.py)
- Zero's chat prompt puts safety in the prompt: "Confirm before deleting any emails", "Confirm before affecting more than 5 threads", "Never delete or modify without user permission", and "Either make a tool call OR provide a plain-text reply (never both)" — [apps/mail/lib/prompts.ts](https://github.com/Mail-0/Zero/blob/main/apps/mail/lib/prompts.ts)
- inbox-zero's drafting prompt assumes review happens outside the agent: "The user reviews and edits every draft before it is sent." The repo also has draft confidence scoring and cleanup of unused drafts — [apps/web/utils/ai/reply/draft-reply.ts](https://github.com/elie222/inbox-zero/blob/main/apps/web/utils/ai/reply/draft-reply.ts)
- Envelope (tiny Rust project) builds the approval gate into the data model: the agent can create drafts but cannot send until a human approves — [search result summary of github.com/tymrtn/U1F4E7](https://dev.to/skippy_the_magnificent/i-built-an-email-api-for-ai-agents-heres-why-approval-gates-matter-1ofm) (not verified in source)

### Inferences
- For OpenListen, the gate belongs in code, not in the prompt. The send tool should never be callable by the model; it should run only from the Approve button. Prompt-only rules like Zero's are unreliable with a small on-device model.
- Swift mapping: `enum DraftDecision { case approve, edit(String), decline, feedback(String) }`. On `feedback`, add it to the conversation as a tool result and redraft, as EAIA does.

### Gaps
- I did not check how Google's MCP "form elicitation" approval looks to the end user.

## Memory of user writing style and preferences

### Takeaway
EAIA stores plain-text preference blobs (tone, response, schedule, background) in a key-value store and rewrites them through a "reflection" graph whenever the user edits or gives feedback. inbox-zero is more elaborate: it keeps a `writingStyle`, a `learnedWritingStyle`, reply memories (extracted, selected and summarized), and per-sender reply examples. Both approaches fit in on-device storage.

### Cited Findings
- EAIA keeps `schedule_preferences`, `random_preferences` (background), `response_preferences` and `rewrite_instructions` in a LangGraph store, seeded from config.yaml — [draft_response.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/main/draft_response.py), [rewrite.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/main/rewrite.py)
- When the user edits a draft, EAIA starts a `multi_reflection_graph` run with "A better response would have been: {corrected}" and `prompt_types` ["tone","email","background","calendar"]. Triage decisions are saved as few-shot examples (`triage_examples` namespace) — [human_inbox.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/main/human_inbox.py)
- EAIA config keys: `background`, `response_preferences`, `rewrite_preferences`, `triage_no`, `triage_notify`, `triage_email`, among others — [EAIA README](https://github.com/langchain-ai/executive-ai-assistant)
- inbox-zero's draft input includes `writingStyle`, `learnedWritingStyle`, `replyMemoryContent`, `senderReplyExamples`, `knowledgeBaseContent` and `emailHistorySummary`. Supporting modules include `extract-reply-memories.ts`, `select-reply-memories.ts` and `summarize-learned-writing-style.ts` — [apps/web/utils/ai/reply/](https://github.com/elie222/inbox-zero/tree/main/apps/web/utils/ai/reply)
- inbox-zero default style: "Keep it concise, direct, and friendly. Keep the reply short. Aim for 2 sentences at most unless a brief answer to multiple questions needs more." — [draft-reply.ts](https://github.com/elie222/inbox-zero/blob/main/apps/web/utils/ai/reply/draft-reply.ts)

### Inferences
- A cheap first version: keep one `style.md` string. On each Edit, save the (draft, final) pair. Use the last few pairs as few-shot examples and summarize them into the style string from time to time. This is EAIA's reflection pattern without LangGraph.

### Gaps
- I did not read EAIA's `reflection_graphs.py` prompt text.

## Prompts for triage and drafting (key excerpts)

### Takeaway
The EAIA prompts (MIT) are short, persona-based and parameterized, so they port directly. inbox-zero's drafting prompt (AGPL plus restriction) has the best-tested rules: no placeholders, don't mirror the sender, answer each question, plain text. Re-implement those ideas in your own words rather than copying the text.

### Cited Findings
- EAIA triage (MIT): "Your job is to categorize the below email to see whether is it worth responding to. ... For emails not worth responding to, respond `no`. For something where {name} should respond over email, respond `email`. If it's important to notify {name}, but no email is required, respond `notify`. If unsure, opt to `notify` {name} - you will learn from this in the future." — [eaia/main/triage.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/main/triage.py)
- EAIA drafting (MIT): "do not, under any circumstances, draft an email with placeholders ... call the `Question` tool until you have that information". "ALWAYS draft emails as if they are coming from {name}". "If people ask {name} if he can attend some event or meet with them, do not agree to do so unless he has explicitly okayed it!" "Pay special attention to the most recent email." — [draft_response.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/main/draft_response.py)
- EAIA rewrite (MIT): "rewrite the email keeping the information the same (do not add anything that is made up!) but adjusting the tone" — [rewrite.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/main/rewrite.py)
- inbox-zero drafting (AGPL+restriction; for reference only): "You write email replies as the user, in their voice." "Do NOT simply repeat or mirror what the last email said." "Don't reply with a Subject. Only reply with the body of the email." "Return plain text only." "Match the language of the latest sender's own message." "Address each distinct question or requested action from the latest sender". "Never use placeholders for the user's name." — [draft-reply.ts](https://github.com/elie222/inbox-zero/blob/main/apps/web/utils/ai/reply/draft-reply.ts)
- inbox-zero handles uncertainty with a confidence field instead of hedging in the draft: "state their most likely answer plainly and put your uncertainty in the confidence field" — [draft-reply.ts](https://github.com/elie222/inbox-zero/blob/main/apps/web/utils/ai/reply/draft-reply.ts)
- Zero chat prompt (MIT): "Never expose tool responses or internal reasoning to users". It also includes a step-by-step internal-reasoning checklist — [apps/mail/lib/prompts.ts](https://github.com/Mail-0/Zero/blob/main/apps/mail/lib/prompts.ts)

### Inferences
- Several of these rules target the user's reported bug, where "last email" returned a summary of several emails as JSON-ish text. The fixes: "Pay special attention to the most recent email" (EAIA); "Never expose tool responses ... to users" and "tool call OR plain text, never both" (Zero); "Return plain text only" (inbox-zero). The structural fix is to resolve "last email from X" in code with Gmail search `from:X` and `maxResults=1`, then pass exactly one thread to the model. The model should not be choosing among several emails.

### Gaps
- I did not extract Zero's `GetThreadSummary` summarization prompt text.

## How do they handle long emails and threads?

### Takeaway
None of the projects does anything sophisticated. EAIA sends the full plain-text thread with a focus instruction. inbox-zero caps how many messages go to the model, has helpers for quoted and forwarded text, and tells the model to use quoted text only as context. Zero precomputes thread summaries (GetThreadSummary) and uses RAG over the inbox.

### Cited Findings
- EAIA extracts text/plain or text/html parts (`extract_message_part`) and sends the whole thread as `page_content` — [eaia/gmail.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/gmail.py), [draft_response.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/main/draft_response.py)
- inbox-zero `getEmailListPrompt` keeps only the most recent messages: `messages.slice(-maxMessages)` — [apps/web/utils/ai/helpers.ts](https://github.com/elie222/inbox-zero/blob/main/apps/web/utils/ai/helpers.ts). It also has `utils/parse/extract-reply.client.ts` and `utils/email/quoted-plain-text.ts` — [repo tree](https://github.com/elie222/inbox-zero)
- inbox-zero prompt: "Use quoted and forwarded text as context for the sender's own request. If the sender merely forwarded the message, just acknowledge it." — [draft-reply.ts](https://github.com/elie222/inbox-zero/blob/main/apps/web/utils/ai/reply/draft-reply.ts)
- Zero exposes `GetThreadSummary` ("Get the summary of a specific email thread") and `InboxRag` (semantic search) as tools — [tools.ts](https://github.com/Mail-0/Zero/blob/main/apps/server/src/routes/agent/tools.ts)

### Inferences
- With Apple's on-device model (about a 4K-token context) or a small open model, strip quoted history (lines starting with ">" and text after "On ... wrote:"), HTML, signatures and footers in Swift before prompting. Send the latest message in full and earlier ones as one-line summaries.

### Gaps
- I did not inspect the quoted-reply-stripping logic in inbox-zero's `extract-reply.client.ts`.

## Google OAuth approach and Google's requirements (scopes, verification, CASA, testing limits)

### Takeaway
Every project surveyed asks for **gmail.modify**, which is a restricted scope. inbox-zero adds gmail.settings.basic, and Google's own MCP asks for readonly, compose and modify. Restricted scopes require Google's restricted-scope verification for production. An annual third-party **CASA** security assessment is required if restricted data is stored on or transmitted through servers. In Testing mode you get at most 100 test users, and authorizations and refresh tokens expire 7 days after consent. Google's docs do not say whether a purely on-device app is exempt from CASA.

### Cited Findings
- EAIA scopes: `gmail.modify` and `calendar`. Its OAuth setup uses a desktop-app client, and the README tells personal accounts to "select 'External' ... add your email as a test user" — [eaia/gmail.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/gmail.py), [README](https://github.com/langchain-ai/executive-ai-assistant)
- inbox-zero REQUIRED_SCOPES: userinfo.profile, userinfo.email, `gmail.modify`, `gmail.settings.basic`. Contacts scopes are optional — [apps/web/utils/gmail/scopes.ts](https://github.com/elie222/inbox-zero/blob/main/apps/web/utils/gmail/scopes.ts)
- Google's Gmail MCP scopes: gmail.readonly, gmail.compose, gmail.modify, and gmail.settings.basic for filters — [Google docs](https://developers.google.com/workspace/gmail/api/guides/configure-mcp-server)
- taylorwilsdon uses OAuth 2.1 with PKCE and "Your OAuth client, your GCP project — credentials never leave your environment & you control scopes" — [README](https://github.com/taylorwilsdon/google_workspace_mcp)
- "If you store or transmit restricted scope data on servers, then you need to complete a security assessment". The requirement also covers access "from or through a third-party server". Apps "must be reverified ... and complete a security assessment at least every 12 months after your assessor's Letter of Assessment (LOA) approval date". The process "can potentially take several weeks" — [Google: Restricted scope verification](https://developers.google.com/identity/protocols/oauth2/production-readiness/restricted-scope-verification)
- Verification exceptions: personal use ("only user of your app or ... used by only a few users"), "development or testing phases", and internal Workspace-org apps — [Restricted scope verification](https://developers.google.com/identity/protocols/oauth2/production-readiness/restricted-scope-verification)
- CASA runs through the App Defense Alliance. Tier 2 assessments are done by authorized labs — [Google Cloud Help: Security Assessment](https://support.google.com/cloud/answer/13465431)
- "gmail.send is a sensitive scope ... no read or modify privileges", and sensitive scopes do not need a security assessment — [search snippet, Gmail API scopes page](https://developers.google.com/workspace/gmail/api/auth/scopes) (snippet only, page not fetched)
- Testing mode: up to 100 test users. A test user's authorization, including the refresh token, expires 7 days after consent. Internal and personal-mode projects are exempt from both limits — [Google Cloud Help: Manage App Audience](https://support.google.com/cloud/answer/15549945); [OAuth production readiness overview](https://developers.google.com/identity/protocols/oauth2/production-readiness/overview)
- A developer-forum question asks whether a **device-only** desktop Gmail app that never sends data to the developer's servers needs CASA. A second asks whether sending data to a **third-party AI service** in a personal-use app triggers CASA. Neither has an authoritative answer in the results — [discuss.google.dev thread 423253](https://discuss.google.dev/t/gmail-api-restricted-scope-verification-and-casa-applicability-for-a-device-only-desktop-application/423253), [thread 416817](https://discuss.google.dev/t/does-a-personal-use-gmail-api-application-require-casa-when-using-a-third-party-ai-service/416817)

### Inferences
- For OpenListen, with an iOS client, PKCE and no backend, the Gmail API is called straight from the phone and the LLM runs on-device. On a literal reading of Google's trigger ("store or transmit restricted scope data on servers"), that setup probably avoids CASA, but restricted-scope verification itself (privacy policy, demo video, justification) would still be needed to publish. Once email text goes to a cloud LLM, it is "transmitted ... through a third-party server", and CASA very likely applies. This is unconfirmed; check with Google.
- Practical path for an open-source app: ship it in Testing mode or let each user bring their own GCP OAuth client, as EAIA and taylorwilsdon do. The 7-day re-consent in Testing mode will affect users, and it could be one cause of the "connected last night, stopped today" symptom if the app's OAuth client is in Testing mode. That cause is unverified.
- Scope minimization: `gmail.readonly` plus `gmail.compose` covers read, draft and send-draft. gmail.compose is also restricted (my training knowledge, not verified here), so it does not avoid verification. A send-only design could use `gmail.send` (sensitive) but could not read mail.

### Gaps
- I did not fetch Google's scope table, so the full restricted vs sensitive classification of gmail.compose and gmail.metadata is unverified here.
- I found no official cost figure for CASA Tier 2.

## Reusability for an on-device Swift app (porting and license compatibility)

### Takeaway
EAIA's prompts and schemas, Agent Inbox's interrupt schema, Zero's tool list and prompts, and taylorwilsdon's tool definitions are all MIT and can be ported to Swift with attribution, by keeping the MIT notice. Google's Gmail MCP tool names are a good neutral reference for tool naming. inbox-zero (AGPL-3.0 plus a monetization restriction) and senani (AGPL-3.0) are not compatible with shipping inside an MIT app: study the ideas, don't copy the code or prompt text.

### Cited Findings
- EAIA, agent-inbox, Zero, GongRzhe Gmail MCP, taylorwilsdon's server and Composio are MIT. googleworkspace/cli is Apache-2.0 — [gh API license fields; repos linked above](https://github.com/langchain-ai/executive-ai-assistant)
- inbox-zero is AGPL-3.0 with an added commercial monetization restriction and enterprise limitation — [LICENSE](https://github.com/elie222/inbox-zero/blob/main/LICENSE)
- The EAIA schemas are simple Pydantic models (`ResponseEmailDraft{content: str, new_recipients: [str]}`, `Question{content}`, `RespondTo{logic, response}`) — [schemas.py](https://github.com/langchain-ai/executive-ai-assistant/blob/main/eaia/schemas.py)
- Swift building blocks: SwiftAI (MIT) offers one API across Apple on-device models, OpenAI and MLX; LLM.swift runs local LLMs on iOS — [SwiftAI](https://github.com/mi12labs/SwiftAI); [LLM.swift via search](https://docsearch.algolia.com/mcp/docs/repo/eastriverlee/llm.swift) (not verified in depth)

### Inferences
- EAIA's Pydantic schemas map directly to Swift `@Generable` structs for Apple's Foundation Models guided generation, which constrains output. That is the general fix for "returned JSON-ish text": the UI renders typed fields and never shows raw model output.
- Recommended architecture, based on what the references share: a deterministic pipeline in Swift (intent → Gmail search in code → fetch one thread → clean text → model call with structured output `DraftReply{body, confidence, questionForUser?}` → Approve/Edit/Decline card → on Approve, `drafts.create` or `send`). Do this instead of an open-ended multi-tool agent loop, which needs a stronger model than current on-device ones.
- Note that the AGPL "additional terms" in inbox-zero are legally unusual. AGPL section 7 lets recipients remove "further restrictions". Even so, the safe course for an MIT project is to avoid copying the code. This is a legal question, not a verified finding.

### Gaps
- I did not check MLX/Gemma tool-calling quality for this task; that belongs to the small-model research track.
