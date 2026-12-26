# Goat Races: Manager's Guide

How to set up Goat Races on the bar's Apple TV, try it out, run it on a busy night, and change
how it works. No technical background needed.

**What it is.** The TV shows a goat race. Guests scan a code on the TV with their phone, sign up,
and pick a goat. When a goat wins, everyone who picked it gets a coupon for tonight's prize on
their phone. Staff redeem the coupon at the bar.

---

## 1. What you need

- An Apple TV (HD or 4K) that can run **tvOS 18.5 or later**, plugged into the bar TV.
- The bar's **Wi-Fi**. The Apple TV and every phone that plays must be on the **same** network,
  unless the Apple TV has been given a **public address** (see "Guests on another network" in
  section 5).
- Your own phone, to act as the staff remote.
- The Apple TV remote.

> **Guest Wi-Fi warning.** Some guest networks stop devices from talking to each other. If phones
> can join the Wi-Fi but the page never loads, that is usually why. Ask whoever runs the network
> to turn off "client isolation" (sometimes called "AP isolation"), or put the Apple TV and the
> guests on a network without it. If neither is possible, or the Apple TV is on a separate
> network altogether, use a public address instead.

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

Otherwise the screen saver covers the screen between races.

### First launch

1. Open **Goat Races**. If the Apple TV asks to let the app use the local network, choose
   **Allow**. Phones cannot connect without it.
2. You should see the **logo screen**: your logo and "Goat Races". It stays up until you call a
   race.
3. Click the remote (or press **Call to the post** on the staff page, below). The bugle plays
   and the **start screen** comes up: a QR code, tonight's prize, the goats, a clock counting
   down to the race, and a **Start the Race** button. The headline reads **Scan QR code now
   to pick your goat in the next race**. Scanning is step 1. A local-only code also shows a
   Wi-Fi note below the steps.

### Connect your phone as the staff remote

1. On the logo screen or the start screen, press **Play/Pause** on the Apple TV remote. This opens the **Back Office**.
2. Choose **Change settings from a phone**. The TV shows a web address ending in `/office` and
   two ways in, each with its own QR code and six-digit code:

   | Code | For | What it opens |
   |---|---|---|
   | **Bartender** | Whoever runs the night | Two tabs. **Winners**: the coupons waiting to be redeemed and the **Scan a winner's code** button. **Settings**: the **Next race** card (goats, length, time to pick, prize, jokes, dice, tight race, winner by the picks, fix, and the Call/Start button). Nothing else. |
   | **Admin** | Owner or manager | Everything: the above plus the venue, the cast, rigging, house rules, the guest list, the caller, profiles and reset. |

3. Scan the QR code you want with your phone's camera (your phone must be on the bar's Wi-Fi,
   unless the address shown is the public one), or open the address and type the code. Your
   phone stays signed in.
4. To switch a phone from one to the other, scroll to the bottom of the staff page and choose
   **Forget the code on this phone**, then sign in with the other code.

Give bartenders the bartender code only. With it a phone cannot see the guest list, change who
is rigged from race to race, type a new prize (it picks from your saved prizes) or change any
other setting. To sign phones out, choose **New bartender code** or **New admin code** on that
same TV screen.

Whoever holds the Apple TV remote can open the Back Office on the TV, which has every setting
and shows both codes. Keep the remote with a manager; bartenders do not need it to run races.

---

## 3. Try it before a real night

Use two phones: one as staff (set up above) and one as a guest. About ten minutes.

1. **TV:** click the remote on the logo screen to call a race. The start screen comes up with
   the QR code. **Guest phone:** join the bar's Wi-Fi and scan it. A web page opens; there is
   nothing to install.
2. Fill in the sign-up form with an email or mobile number and tick the box under it. Choose
   **Sign up and pick a goat**.
3. Pick a goat. The TV's start screen should change from "Nobody's in yet" to "1 phone in for
   this race".
4. **TV:** wait for the clock to run out, or choose **Start the Race** with the remote to go now. Note which goat you picked and watch it run.
5. If your goat loses, run another race until the guest phone wins. A winning phone shows a
   coupon with a six-character code.
6. **Staff phone:** under **Coupons to redeem**, find the same code, tap **Redeem**, then tap
   again to confirm. The guest phone flips to **Redeemed**.
7. **Staff phone:** under **Guest sign-ups**, check your test guest is on the list, then remove
   them with **Remove**.
8. On the TV's winner screen, choose **Back to Ready** (it also goes back by itself). The logo screen returns.

If every step worked, you are ready. If not, see **Troubleshooting** at the end.

---

## 4. Running a race night

### Before you open

- [ ] Apple TV on, Goat Races open on the logo screen.
- [ ] Your phone opens the staff page (it remembers the code).
- [ ] **Prize** is right for tonight (staff page, **Prize**: tap one to switch, or type a new one).
- [ ] Old test coupons redeemed, so the list is clean.
- [ ] Call one test race and scan the TV's QR code with any phone to check the page loads.

### Each race

Between races the TV shows the logo screen, with nothing to pick.

1. **Call the race to the post:** press **Call to the post** on your phone (staff page, **Next
   race**, the first card) or click the Apple TV remote. The bugle plays, the start screen comes
   up with the QR code, and the caller welcomes the room and says how long there is to pick.
2. **Guests pick.** A clock on the TV and on their phones counts down (two minutes unless you
   change **Time to pick**). To go sooner, press **Start the race now** on your phone or choose
   **Start the Race** on the TV. Picks close at the start.
3. **The race:** the goats are in the gate, the caller picks one out, the bell rings and they are
   off. It runs for about 60 to 90 seconds and ends on the winner screen.
4. Winners' phones show a coupon. Losers are told to pick again next race.
5. The winner screen goes back to the logo by itself. To go straight on, press **Call the next
   race to the post** on your phone.

**Setting up a race in ten seconds.** The **Next race** card at the top of the staff page has
the things that change from race to race: how many goats, how long it runs, how long guests get to pick, the prize, whether
the caller tells jokes (switch **Jokes and roasts in the call** off for a straight race call),
whether the dice rolls are shown, **Tight race**, and **Fix this race for**, which makes one goat win this race only.

**Tight race: down to the wire** makes every race a close one. The app runs a batch of real dice
races and shows the one with the closest finish, so the winner gets there by a nose instead of
by daylight. It does not change who wins: with nothing rigged, every goat is still as likely as
any other. It stays on until you turn it off.

**Comeback finish** is under **The show** on the phone or tablet Back Office page with the
admin code. Turn it on before the race starts to see the winner charge from behind in the
final stretch. The switch starts off and stays as you set it. It works with Tight race and
the existing odds settings. It changes only the animation and the call. All placings and
prizes stay the same.

**Who can play** sets how guests get into the race:

| Setting | What a guest does |
| --- | --- |
| Free with sign-up | Scans, signs up, picks. (What "free" asks for follows the sign-up rule in the Back Office.) |
| Code from the bar | Scans, types tonight's code, picks. Staff hand the code out, for example with a purchase. |
| Free with sign-up, or a code from the bar | Either one: sign up and play free, or type the code and skip the sign-up. |
| Paper tickets only | Phones are not used. |

When a code is in use the card shows **Tonight's code to hand out**. **New** makes a fresh one
and stops the old one working. Before you make a purchase the only way in, check your local
rules on prize promotions: giving guests a free way to play as well is the usual safe set-up.

**Guests pick** sets what a guest has to call:

| Setting | A guest picks | To win the prize |
| --- | --- | --- |
| Single pick | One goat | It wins |
| Exacta | First and second, in order | Both right |
| Trifecta | First, second and third, in order | All three right |
| Superfecta | The first four, in order | All four right |

Past a single pick, extra rows appear for the lesser prizes: **Only the winner right**, **Only
the first two right**, **Only the first three right**. Each is a prize from your list, or *No
prize*. A phone wins one prize a race, for the best it did. The start screen lists the prizes,
and the winner screen shows second, third and fourth and says how many phones hit each level.
Second place and back are whoever is closest when the winner crosses the line. With six goats
about one phone in 30 hits an exacta, one in 120 a trifecta and one in 360 a superfecta, so set
the lesser prizes if you want winners most races.
It also shows how many picks are in. You never need the Apple TV remote between races.

**Winner by the picks** decides the race by how many phones picked each goat, counted at the
moment the race goes off:

| Setting | Who wins |
|---|---|
| Off | The dice (or your odds under Rig the goats) |
| Fewest picks wins | The goat the fewest phones picked: the fewest prizes to hand out |
| Most picks wins | The crowd favourite: the most winners in the room |
| Middle of the pack wins | The goat in the middle on picks |

Only goats somebody picked are counted, so somebody always wins. A tie is split by chance, and
if nobody picked, the dice decide. While it is on, guests' phones stop showing how many picks
each goat has, so nobody can play to it; the staff page shows you "Picks so far". It stays on
until you turn it off, it outranks the odds under Rig the goats, and a goat chosen under
**Fix this race for** still comes first for that one race.

- A fixed race covers the numbers on the TV and on phones until the start, so nobody (staff
  included) can pick the fixed goat on purpose. The next race is straight again.
- If you press the button and nothing happens, the Back Office is open on the TV. Close it
  there and press again.
- **Time to pick** set to **No clock** means the start screen waits until you start the race.

A change you make during a race (prize, rules, names) takes effect from the **next** race.

### Redeeming a coupon

1. The guest shows the coupon on their phone. It must be the live page, not a screenshot.
2. On the staff page (the **Winners** tab with the bartender code), tap **Scan a winner's
   code**. Your phone's camera opens: take a photo of the square code on the guest's coupon,
   filling most of the picture with it, and tap **Use Photo**. The page reads the code and
   redeems the coupon, and says so in green. If it cannot read the photo, it says so: try
   again, or use step 3.
3. Or find the matching six-character code in the list under **Coupons to redeem**, tap
   **Redeem**, then tap again.
4. Either way the guest's phone changes to **Redeemed**.

**Or the guest redeems it themselves, while you watch.** Every live coupon has a **Redeem now**
button on the guest's own phone, with a warning beside it not to tap it until the bartender
asks. Use it when you have no phone to hand:

1. Ask the guest to tap **Redeem now** in front of you.
2. Their phone asks **Redeem this coupon now?** and warns that it can't be undone. They tap
   **Redeem now** again (the button wakes up after a second).
3. Watch the coupon turn grey and say **Redeemed** with the time. That is your proof: hand over
   the prize. It also drops off your **Coupons to redeem** list.

Only accept it if you saw it change, or if the time shown is right now. A coupon that already
says **Redeemed** has been used, whoever tapped it, and there is no undo: a guest who taps it at
their table has spent it.

You can also point your phone's ordinary Camera app at the guest's code and tap the link it
offers: the staff page opens on that coupon with a **Redeem** button. (A guest who scans a
coupon just gets the staff sign-in page, which wants your code.)

Why a photo and not a live scanner: the staff page is served by the Apple TV over the bar's
Wi-Fi without encryption, and phone browsers only allow a live camera view on encrypted pages.
5. Hand over the prize.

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
| **The show** | Jokes and roasts during the race, on or off. Whether the dice rolls are shown on the race screen. Who calls the race, the sound effects, and the volume. |
| **Picking goats** | **One pick per phone**, on or off. |
| **This venue's profile** | Save all settings as a file, or load a saved one. |

### Guests on another network (a public address)

Use this when guests' phones cannot join the network the Apple TV is on: the TVs are on their
own router, the guest Wi-Fi blocks devices from each other, or you want guests to play on mobile
data.

Whoever set up Goat Races for you gives you a **public address** (it looks like
`goats.yourplace.com`). Then:

1. On the Apple TV: Back Office > **Change settings from a phone** > **Guests on another
   network**. Type the address into **Public address**.
2. **Connection** should say **Connected** within a few seconds. The Apple TV needs internet
   access for this, on whatever network it is on.
3. From now on the QR code on the start screen leads to the public address and the Wi-Fi
   note disappears. Guests scan and play from any network.

What changes when a public address is in use:

| | On the Apple TV's own network | Through the public address |
|---|---|---|
| Guests | Join the Wi-Fi, scan, pick | Scan, pick |
| One pick per address | Applied, if it is on | **Not applied.** Every phone on the bar's Wi-Fi looks like one address from outside, so the rule would shut out everyone but the first guest. With sign-up required, each sign-up is still one player. |
| Staff page | Both codes work as always | Set by **Staff page from outside** (below) |
| If the internet goes down | Nothing changes | Guests see "The race screen isn't connected right now" until it is back. The TV, the remote and phones on the TV's own network carry on. |

**Staff page from outside** decides how much of the staff page works through the public
address, where anyone on the internet can try codes:

- **Races and coupons** (as it comes): the bartender's side works from anywhere. The admin code
  also works, but only as a bartender; every other setting and the sign-up list need a phone on
  the Apple TV's own network.
- **Every setting**: the admin code opens everything from anywhere, including downloading the
  sign-up list. Only choose this if you need it.
- **Nothing**: the staff page works on the Apple TV's own network only.

Wrong codes typed from outside are limited: ten in twenty minutes and no code is accepted from
outside for a while. Phones that were already signed in keep working. If that happens, wait, or
use a phone on the Apple TV's own network. If you think someone is guessing, make new codes
(**New bartender code**, **New admin code**).

To stop using the public address, clear the **Public address** field.

### House rules worth understanding

- **Who can pick a goat**
  - *Anyone who scans the code*: open to the room.
  - *Scan, then a code from their server*: guests type a code that staff give out, for example
    with a purchase. The code is shown in the Back Office; **Make a new code** changes it.
  - *Sign up free, or a code from their server*: either way in. A guest with the code skips the
    sign-up.
  - *Paper tickets only*: phones are not used. Staff hand out numbered tickets, and the winning
    number claims the prize at the bar.
- **Who gets the prize**: everyone who picked the winner, or a set number of phones drawn from
  them. If ten phones pick the winner and everyone wins, that is ten prizes. Choose the prize
  with that in mind.
- **Races start**: when staff call one (the logo screen waits in between), or on their own
  every few minutes with no logo screen: the next race is called as soon as the last one ends.
- **Once called, guests pick for**: how long the clock on the start screen runs before the race
  starts itself. **No clock** leaves it to staff.

### The race caller and sound

Each race has two bugle calls, a starting bell, hooves and a crowd, and a caller who describes the
race: who breaks first, who takes the lead, the stretch and the winner. Every line is also shown
on screen as a caption.

- Make sure the TV's sound is on and loud enough for the room before the first race.
- **Who calls the race** has three settings: nobody (captions only), the Apple TV's own voice,
  or a race caller voiced by ElevenLabs.
- The ElevenLabs caller needs an API key from the owner's ElevenLabs account. It is typed once
  on the TV: Back Office > **The show** > **Race caller and sound**. Choose **Hear a sample** to
  check it. Without a key the race still has captions and sound effects.
- **The voice** starts as "Racecaller" when the ElevenLabs account has a voice with that name; otherwise as "David - Sports Arena Announcer", which needs a paid ElevenLabs plan. On a free account another voice calls instead and this page says why. If the key or the credit runs out, the Apple TV's own voice takes over so a race is never silent.
- **When a race is called**, after the bugle, the caller welcomes the room, names the prize and says how long there is to pick. **When picking closes**, a second, different bugle call ("Assembly") says so and turns the room back to the TV. **In the gate**, just before the bell, the caller picks out one goat to watch.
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
| Guest page says "The race screen isn't connected right now" | Only with a public address: the Apple TV has lost its internet connection, or the app is closed. Check **Connection** in Back Office > **Change settings from a phone**. The page retries by itself. |
| **Connection** says "That address belongs to another Apple TV" | The public address was first used by a different Apple TV (or this one was erased). Ask whoever set it up to release the address. |
| Guest page says "Can't reach the race" | The phone left the Wi-Fi, or the app is closed on the TV. Reopen the app; the guest reloads the page. |
| TV says phones can't connect | Back Office > **Change settings from a phone** and switch **Phones can connect** on. If it says the Apple TV isn't on a network, fix the Wi-Fi in the Apple TV's Settings. |
| Staff page asks for the code again | Someone made a new access code. Read the current one off the TV (Back Office > **Change settings from a phone**). |
| "Too many wrong codes. Wait a minute." | Wait a minute and type the code carefully. |
| A guest can't pick: "Sign up first" | They skipped or cleared the form. They reload the page and sign up. |
| Two friends on one phone plan can't both pick | **One pick per phone** goes by network address. Turn it off under **Picking goats** if it gets in the way. |
| A guest tapped **Redeem now** by mistake | The coupon is used and cannot be brought back; the page warns twice before it happens. Whether to honour it anyway is the manager's call: the phone shows the time it was redeemed. |
| A winner has no coupon | They must have picked before the race started, on the goat that won. Their page has to be open; ask them to reload it. |
| Screen saver comes on | Set Screen Saver and Sleep to **Never** (section 2). |
| The app won't open and says the beta has expired | The 90 days are up. Install the newer build from TestFlight, or ask for one. |
| Everything is wrong and you want to start again | Staff page, bottom: **Reset to the original cast and settings**, then tap again. This puts back the original Boon Street Market set-up, so save the venue's profile first if you might want the current one back. Coupons and sign-ups are kept. |

---

## 8. Good to know

- **Wi-Fi only, unless there is a public address.** Without one, guests on mobile data cannot
  play: everything runs between the phones and the Apple TV inside the bar. With one, phones
  reach the Apple TV through a relay on the internet from any network. The relay passes
  requests along and stores nothing; the guest list and coupons still live on the Apple TV.
- **Encryption.** On the bar's Wi-Fi, what a guest types travels without encryption, so use a
  Wi-Fi network with a password. Through a public address it is encrypted between the phone
  and the relay, and between the relay and the Apple TV.
- **The list lives on the Apple TV.** If the Apple TV is erased or replaced, the guest list,
  coupons and settings go with it. Download the sign-up list regularly and save the venue's
  profile (**This venue's profile > Download the profile**).
- **Promotions have rules.** Prize giveaways and marketing texts are regulated. Check with the
  owner before changing who can play, what the prize is, or how the list is used.
