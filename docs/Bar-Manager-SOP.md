# Goat Races: Manager's Guide

How to set up Goat Races on the bar's Apple TV, try it out, run it on a busy night, and change
how it works. No technical background needed.

**What it is.** The TV shows a goat race. Guests scan a code on the TV with their phone, sign up,
and pick a goat. When a goat wins, everyone who picked it gets a coupon for tonight's prize on
their phone. Staff redeem the coupon at the bar.

---

## 1. What you need

- An Apple TV (HD or 4K) that can run **tvOS 18.5 or later**, plugged into the bar TV.
- The bar's **Wi-Fi**. The Apple TV and every phone that plays must be on the **same** network.
- Your own phone, to act as the staff remote.
- The Apple TV remote.

> **Guest Wi-Fi warning.** Some guest networks stop devices from talking to each other. If phones
> can join the Wi-Fi but the page never loads, that is usually why. Ask whoever runs the network
> to turn off "client isolation" (sometimes called "AP isolation"), or put the Apple TV and the
> guests on a network without it.

---

## 2. One-time set-up

### Install the app (TestFlight)

1. You will get an email invitation to test Goat Races. The Apple Account on the bar's Apple TV
   must be the one that was invited.
2. On the Apple TV, open the **App Store**, find **TestFlight**, and install it.
3. Open the invitation email on your phone or computer and choose **View in TestFlight**. It shows
   a code.
4. On the Apple TV, open **TestFlight**, choose **Redeem**, and enter the code.
5. Choose **Install** next to Goat Races.

Test builds stop working **90 days** after they are uploaded. When a new build is ready,
TestFlight on the Apple TV shows **Update**.

### Stop the TV going to sleep

On the Apple TV, open **Settings** and set:

- **Screen Saver > Start After: Never** (on some versions it is under **General > Screen Saver**)
- **General > Sleep After: Never**

Otherwise the screen saver covers the start screen between races.

### First launch

1. Open **Goat Races**. If the Apple TV asks to let the app use the local network, choose
   **Allow**. Phones cannot connect without it.
2. You should see the start screen: a QR code, tonight's prize, the eight goats and a
   **Start the Race** button.

### Connect your phone as the staff remote

1. On the start screen, press **Play/Pause** on the Apple TV remote. This opens the **Back Office**.
2. Choose **Change settings from a phone**. The TV shows a QR code, a web address ending in
   `/office`, and a six-digit **access code**.
3. Scan that QR code with your phone's camera (your phone must be on the bar's Wi-Fi).
4. Type the access code. Your phone now shows the staff page and stays signed in.

Keep the access code to staff. Anyone with it can change settings, see the guest list and redeem
coupons. To sign every staff phone out, choose **New access code** on that same TV screen.

---

## 3. Try it before a real night

Use two phones: one as staff (set up above) and one as a guest. About ten minutes.

1. **Guest phone:** join the bar's Wi-Fi and scan the QR code on the TV's start screen. A web page
   opens; there is nothing to install.
2. Fill in the sign-up form with an email or mobile number and tick the box under it. Choose
   **Sign up and pick a goat**.
3. Pick a goat. The TV's start screen should change from "Nobody's in yet" to "1 phone in for
   this race".
4. **TV:** choose **Start the Race** with the remote. Note which goat you picked and watch it run.
5. If your goat loses, run another race until the guest phone wins. A winning phone shows a
   coupon with a six-character code.
6. **Staff phone:** under **Coupons to redeem**, find the same code, tap **Redeem**, then tap
   again to confirm. The guest phone flips to **Redeemed**.
7. **Staff phone:** under **Guest sign-ups**, check your test guest is on the list, then remove
   them with **Remove**.
8. On the TV's winner screen, choose **Back to Ready**.

If every step worked, you are ready. If not, see **Troubleshooting** at the end.

---

## 4. Running a race night

### Before you open

- [ ] Apple TV on, Goat Races open on the start screen.
- [ ] Your phone opens the staff page (it remembers the code).
- [ ] **Prize** is right for tonight (staff page, **Prize**: tap one to switch, or type a new one).
- [ ] Old test coupons redeemed, so the list is clean.
- [ ] Scan the TV's QR code once with any phone to check the page loads.

### Each race

1. Tell the room a race is coming: "Scan the code on the TV and pick your goat."
2. When enough people are in, choose **Start the Race** on the TV. Picks close at the start.
3. The race runs for about 60 to 90 seconds and ends on the winner screen.
4. Winners' phones show a coupon. Losers are told to pick again next race.
5. Choose **Back to Ready** for the next race.

A change you make during a race (prize, rules, names) takes effect from the **next** race.

### Redeeming a coupon

1. The guest shows the coupon on their phone. It must be the live page, not a screenshot.
2. On the staff page, under **Coupons to redeem**, find the matching six-character code.
3. Tap **Redeem**, then tap again. The guest's phone changes to **Redeemed**.
4. Hand over the prize.

A coupon can be redeemed once. Unredeemed coupons expire after the time set in **House rules**
(30 days unless you change it). You can also redeem from the TV: Back Office > **Coupons to redeem**.

### Closing

Nothing to shut down. Leave the app open or close it; settings, coupons and the guest list are
kept either way.

---

## 5. Changing how it works

Everything below is on the staff page on your phone, and also in the TV's Back Office
(Play/Pause on the start screen). Typing is much easier on the phone.

| Section | What you can change |
|---|---|
| **Prize** | What the next race is for. Keep a list of prizes and tap to switch. |
| **Guest sign-ups** | Whether guests must sign up, the list itself, your privacy policy link. See section 6. |
| **Venue** | The bar's name, logo, colours, and how rough the jokes are (**Anything goes** or **Keep it clean**). |
| **House rules** | Who can play, who gets the prize, how long coupons last, how many goats run (4 to 12), how long a race lasts, how races start. |
| **Rig the goats** | Make a character more or less likely to win. See the note below. |
| **The cast** | The characters the goats are named after, and their one-liners. Add, edit or delete. |
| **Scenery** | The eight buildings the goats run past. Change the kind of building and what its sign says. |
| **The show** | Heckling during the race, on or off. Whether the dice rolls are shown on the race screen. Who calls the race, the sound effects, and the volume. |
| **Picking goats** | **One pick per phone**, on or off. |
| **This venue's profile** | Save all settings as a file, or load a saved one. |

### House rules worth understanding

- **Who can pick a goat**
  - *Anyone who scans the code*: open to the room.
  - *Scan, then a code from their server*: guests type a code that staff give out, for example
    with a purchase. The code is shown in the Back Office; **Make a new code** changes it.
  - *Paper tickets only*: phones are not used. Staff hand out numbered tickets, and the winning
    number claims the prize at the bar.
- **Who gets the prize**: everyone who picked the winner, or a set number of phones drawn from
  them. If ten phones pick the winner and everyone wins, that is ten prizes. Choose the prize
  with that in mind.
- **Races start**: when staff press Start, or on their own every few minutes with a countdown on
  the start screen.

### The race caller and sound

Each race has a bugle call, a starting bell, hooves and a crowd, and a caller who describes the
race: who breaks first, who takes the lead, the stretch and the winner. Every line is also shown
on screen as a caption.

- Make sure the TV's sound is on and loud enough for the room before the first race.
- **Who calls the race** has three settings: nobody (captions only), the Apple TV's own voice,
  or a race caller voiced by ElevenLabs.
- The ElevenLabs caller needs an API key from the owner's ElevenLabs account. It is typed once
  on the TV: Back Office > **The show** > **Race caller and sound**. Choose **Hear a sample** to
  check it. Without a key the race still has captions and sound effects.
- **The voice** starts as "David - Sports Arena Announcer", which needs a paid ElevenLabs plan. On a free account another voice calls instead and this page says why. If the key or the credit runs out, the Apple TV's own voice takes over so a race is never silent.
- **Before each race**, after the bugle, the caller welcomes the room, names the prize and picks out one goat to watch.
- **Energy** sets how fast and excited the call is: Lively, Hyped or Flat out. Whatever you pick, the call builds like a big race: it starts measured and gets quicker and louder with every line, shouting down the stretch, with one big call on the line that says how it was won. If the early part is too quiet for your room, turn the TV up rather than the Energy.
- If the caller sounds slow, it is the voice. On the same page choose **Find an announcer
  voice**: press a voice once to hear it, press it again to use it. It is added to the
  ElevenLabs account.
- Each new line the caller says uses a little of that account's credit, once. If the caller
  goes quiet, open that page: it says whether the key was refused or the credit has run out.

### About "Rig the goats"

Rigging changes which **character** tends to win (for example, so the manager's goat always
loses). It does not change any guest's odds: goats are dealt to the numbers as the race starts,
so every pick still has the same one-in-eight chance.

---

## 6. The guest sign-up list

Guests give an email, a mobile number, or both, and tick a box under each one to agree to hear
from the bar. Only what they agreed to is kept, with the exact wording and the time.

- **See the list:** staff page > **Guest sign-ups**. It shows the count and the latest sign-ups.
- **Download it:** **Download the list (spreadsheet)**. It saves a file called `sign-ups.csv`
  that opens in Excel, Numbers or Google Sheets.
- **Remove one guest:** tap **Remove** next to their name, then tap again.
- **Delete everyone:** **Delete every sign-up**, then tap again. This cannot be undone, so
  download first if you need the list.
- **Change the rule:** *Must sign up first* (the default), *Are asked to sign up, and can skip*,
  or *Just pick (no sign-up)*.

Handle the list with care:

- It contains guests' personal details. Download it only to a device you trust, and send it only
  to whoever runs the bar's marketing.
- Only contact people by the route they agreed to. The file shows which box each guest ticked.
- If a guest asks to be taken off, remove them here **and** tell whoever sends the emails or
  texts. Guests can also remove themselves with **Remove my details** at the foot of their page.
- The app does not send any emails or texts. It only collects the list.

---

## 7. Troubleshooting

| What you see | What to do |
|---|---|
| Phone scans the code but the page never loads | Check the phone is on the bar's Wi-Fi, not mobile data. If it is, the network may be blocking devices from reaching each other (see the warning in section 1). |
| Guest page says "Can't reach the race" | The phone left the Wi-Fi, or the app is closed on the TV. Reopen the app; the guest reloads the page. |
| TV says phones can't connect | Back Office > **Change settings from a phone** and switch **Phones can connect** on. If it says the Apple TV isn't on a network, fix the Wi-Fi in the Apple TV's Settings. |
| Staff page asks for the code again | Someone made a new access code. Read the current one off the TV (Back Office > **Change settings from a phone**). |
| "Too many wrong codes. Wait a minute." | Wait a minute and type the code carefully. |
| A guest can't pick: "Sign up first" | They skipped or cleared the form. They reload the page and sign up. |
| Two friends on one phone plan can't both pick | **One pick per phone** goes by network address. Turn it off under **Picking goats** if it gets in the way. |
| A winner has no coupon | They must have picked before the race started, on the goat that won. Their page has to be open; ask them to reload it. |
| Screen saver comes on | Set Screen Saver and Sleep to **Never** (section 2). |
| The app won't open and says the beta has expired | The 90 days are up. Install the newer build from TestFlight, or ask for one. |
| Everything is wrong and you want to start again | Staff page, bottom: **Reset to the original cast and settings**, then tap again. This puts back the original Boon Street Market set-up, so save the venue's profile first if you might want the current one back. Coupons and sign-ups are kept. |

---

## 8. Good to know

- **Wi-Fi only.** Guests on mobile data cannot play. Everything runs between the phones and the
  Apple TV inside the bar; nothing is stored on the internet.
- **Not encrypted.** What a guest types travels over the bar's Wi-Fi without encryption. Use a
  Wi-Fi network with a password.
- **The list lives on the Apple TV.** If the Apple TV is erased or replaced, the guest list,
  coupons and settings go with it. Download the sign-up list regularly and save the venue's
  profile (**This venue's profile > Download the profile**).
- **Promotions have rules.** Prize giveaways and marketing texts are regulated. Check with the
  owner before changing who can play, what the prize is, or how the list is used.
