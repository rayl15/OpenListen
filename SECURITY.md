# Security

OpenListen handles a Bee's audio key, recordings, and access to your email. If you find a way to read
any of them that you shouldn't be able to, please report it privately through GitHub:
**Security → Report a vulnerability** on this repository. Don't open a public issue.

Please include what's affected, how to reproduce it, and the app or `beekit` version. Never send real
keys, recordings, traces or emails; a description or a synthetic example is enough.

## How secrets are kept

- The Bee's audio key: in the iPhone Keychain (this device only); on the Mac in
  `~/.config/beekit/secrets.json`, which is git-ignored.
- Google sign-in: OAuth with PKCE, tokens in the Keychain. API keys you enter (Anthropic, etc.): Keychain.
- Recordings, transcripts and memory stay in the app's container. Nothing is sent anywhere unless you
  choose a network or cloud model, and then only for the task you routed there.
