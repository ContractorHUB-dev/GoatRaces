# Making changes with Codex

For whoever looks after the product and is not a developer. You ask ChatGPT Codex for a change
in plain words; it writes the change and offers it as a *pull request*; automatic checks and a
developer look at it; then it is merged and goes into the next build.

You cannot break the live app from your phone. Nothing reaches the Apple TV at the venue until a
developer has approved your pull request **and** uploaded a new build.

## One-time set-up

1. In ChatGPT, open **Codex** and connect it to GitHub.
2. Choose the repository **ContractorHUB-dev/GoatRaces**.

Codex reads the repository's rules (`AGENTS.md`) by itself each time.

## Asking for a change

Start a task and describe what you want, one thing at a time. Say what people should see, not how
to code it:

> On the guest page, change "Next race soon" to "Next race coming up". Follow AGENTS.md and open
> a pull request.

> Add "Free Coffee" to the starter prizes.

> In the bar manager's guide, add a troubleshooting row for when the TV has no sound.

Good requests are small and about one thing. If you want three things, make three tasks: each
becomes its own pull request, and one can be held back without holding up the others.

When Codex finishes, read its summary, then tap **Create pull request**.

## What happens next

On the pull request's page in GitHub you will see two checks:

| Check | What it tests | Takes |
| --- | --- | --- |
| **quick** | The web pages still work, nothing secret or personal was added, the relay still passes | about a minute |
| **app** | The app builds on a Mac and every test passes | several minutes |

- **Both green:** it is ready for a developer to review. You cannot merge it yourself; that is
  deliberate.
- **Red:** nothing is broken, because nothing was merged. Go back to the same Codex task and say
  "the app check failed on the pull request, fix it". If it is still red after two tries, leave
  it and tell a developer.

Codex writes the code without being able to run the app (that needs a Mac). So a change can look
finished in Codex and still fail the **app** check. That is normal, and it is what the check is for.

## What is fine to ask for

- Wording anywhere: TV screens, the guest's phone page, the staff page.
- Goat names and personalities, starter prizes, the race caller's lines.
- Colours and layout of a screen or page.
- The bar manager's guide and other documents.
- A new option in the Back Office, if you can describe exactly what it should do.

## What to leave to a developer

Codex is told to stop and say so if a request touches these. If it says a developer is needed,
believe it and pass the request on:

- Anything about **staff codes** or who is allowed to do what.
- **Guests' contact details** and the consent wording they agree to (there are legal reasons the
  wording and its record must stay as they are).
- **How a race is decided**, who wins, and how coupons are handed out or redeemed.
- The **public address** and the relay that guests' phones go through.
- The **voice service**, which costs money each time it speaks.
- **Version numbers**, the App Store set-up, and uploading builds.

## Three things never to do

1. **Never paste a password, a key or a staff code** into Codex or a file. The Apple TV's Back
   Office is the only place those go.
2. **Never paste guests' names, emails or phone numbers**, or upload the sign-up export. The
   repository is not the place for them.
3. **Never ask Codex to "make the check pass"** by removing a test or a rule. Ask it to fix the
   change instead, or ask a developer.

## If something looks wrong

Close the pull request without merging (the **Close pull request** button). Nothing else needs
undoing. Then tell a developer what you were trying to do.
