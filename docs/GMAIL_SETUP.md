# Connecting Gmail

The assistant ("OK Vision") reads and drafts mail through the Gmail API with **your own** Google OAuth
client. An open-source app can't ship a shared client: Google requires a security review for apps that
read mail, and the client would be tied to whoever registered it. Your own client keeps the whole thing
between your iPhone and your Google account. Takes about 5 minutes.

## 1. Create the client

In [Google Cloud Console](https://console.cloud.google.com/):

1. **Create a project** (top bar → project picker → New Project), e.g. `OpenListen`.
2. **Enable the Gmail API**: APIs & Services → Library → search "Gmail API" → Enable.
3. **Google Auth Platform** (formerly "OAuth consent screen") → Get started:
   - App name `OpenListen`, your email as support and developer contact.
   - Audience: **External**. Leave it in **Testing**.
   - **Audience → Test users → Add users**: add the Gmail address you'll connect.
4. **Data access → Add or remove scopes**: add
   - `https://www.googleapis.com/auth/gmail.readonly`
   - `https://www.googleapis.com/auth/gmail.compose`
5. **Clients → Create client**:
   - Application type: **iOS**
   - Bundle ID: the one shown in OpenListen under Settings → Assistant (with a free Personal Team
     it's `dev.openlisten.app.<TEAM ID>`).
   - Create, then copy the **Client ID** (`…apps.googleusercontent.com`). No secret is needed.

## 2. Sign in

OpenListen → Settings → Assistant → Connectors: paste the client ID → **Sign in with Google**.

Google warns that the app "hasn't been verified". That's expected for your own Testing-mode client:
Continue → tick both Gmail permissions → Continue.

## What it can do

| Tool | What | Asks you first |
|---|---|---|
| `gmail_search` | Search with Gmail syntax (`from:priya newer_than:7d`) | no (read) |
| `gmail_read` | Read one email, quoted thread removed | no (read) |
| `gmail_draft_reply` | Save a reply as a draft in the same thread | **yes**: card with Approve / Edit / Decline |
| `gmail_send_draft` | Send a draft | **yes** |

Drafts land in Gmail's Drafts folder, so you can also finish them in Gmail.

## Privacy

- Tokens are in the iPhone's Keychain (this device only, never synced).
- With **Apple Intelligence** as the model, the emails are read on the iPhone and go nowhere else. With
  **Ollama/LM Studio**, they go to your own server. With **Claude**, the command and the emails it reads
  go to Anthropic.

## Limits

- **Testing mode re-sign-in every 7 days**: Google expires refresh tokens for Testing-mode apps after
  7 days. OpenListen says so in the thread; sign in again in Settings. Publishing the app (In
  production) removes the limit but, for Gmail scopes, needs Google's verification.
- Apple's on-device model has a small context (about 4,000 tokens): emails are cut to 1,200 characters
  for it. For long threads, use Claude or a bigger local model.
