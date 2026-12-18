# Changelog

User-visible changes per production release. Add entries under **Unreleased** as you go;
`make release` moves them under the new version.

## [Unreleased]

- **Every tab's title at the same height.** Trips, Saved, Closet and Settings put their title on the row of their
  buttons, as Today does, instead of a row lower.
- **Sport asks Run or Gym or yoga.** A run is dressed for 6° warmer than it is, as before; the gym or yoga for 2°
  warmer, since you're out only on the way there; a hike for 3° warmer. A calendar event about the gym or yoga picks
  Gym. A hike keeps its boots on a mild day and wants waterproof shoes in cold rain. The demo closet has a black
  running half-zip, so its cold run day has a warm enough outfit.
- **Olive reads as olive.** A new piece named olive or khaki whose photo measures just grey is saved as olive or
  khaki. Pieces already in the closet keep their colors.

- **A warm coat gets weight under it.** A "Warm" coat needs a "Light" or heavier piece next to it, a "Very warm" one
  "Medium" or heavier (a dress directly under it may be "Light"), in suggestions, swaps, extras, packing and the
  stylist's check. A swap that would break it is listed under "Not for today" ("Too light under a very warm coat")
  and can still be tapped. When nothing in the closet pairs well, the closest outfits are shown, in a fixed order.
- **Small fixes.** The demo closet's grey hoodie, green fleece and navy rain shell are no longer Workout pieces. The
  closet filter's Style ⓘ opens the guide at Styles. A piece's name inside a sentence is lowercased word by word
  ("the black leather jacket"), keeping proper words ("Breton", "Levi's", "T-shirt"). App tests have a 2-minute
  allowance each, so a stuck test fails instead of holding the run.
- **No short sleeve over a short sleeve.** A short-sleeve shirt is never worn open over a short-sleeve tee, in
  suggestions, swaps, packing and the stylist's check; a swap that would make one is listed under "Not for today"
  ("A short sleeve over a short sleeve") and can't be tapped. A henley counts as long-sleeved however a shop filed it.
- **Your AI this month (Settings, AI and privacy).** Each monthly AI allowance on this device, used and left, with
  the reset date. With AI off it asks nothing. The proxy has a signed `/v1/usage` read, and a refund at the turn of
  the month no longer comes off the new month.
- **"See it on me" moved beside the occasion tag (FitMe β only).** A smaller button on the tag's row, no longer pulled
  into the bottom of the collage. With large text it goes under the tag.
- **"Not for today" for extras too.** Swapping or adding a bag, belt, watch or jewelry lists the ones left out, with
  why: in the laundry, too dressy or too casual, not the dress code or the occasion, not for rain, too warm or too cold,
  or what's off with these clothes (bottoms that take no belt, a second bold pattern or statement piece, the shoes'
  leather, the style, the colors). Wear one anyway and every card of those clothes says why.
- **A failed Try again keeps the old picture (FitMe β only).** If a Try again over a picture fails, the picture you
  had comes back, with the reason in a line under it and Try again in its corner when another try is allowed. When none
  are left this month the line says when they come back. Not when the failure is about your photo or permission, or the
  outfit changed: then the usual card shows.
- **"Not for today" in a swap (clothes and shoes).** Under the options, the pieces left out, dimmed, each with why:
  in the laundry, too dressy or too casual, not the dress code, too warm or too cold for the day's temperature, you
  turned that outfit down, or what's wrong with the outfit it makes. Tap one to wear it anyway: the card and the outfit
  say why it wasn't suggested. One that would repeat a card on screen can't be tapped.
- **A swap shows every option that works, not just 8.** Best first, with the same Great/Good/Fair labels; the same
  for adding a bag, belt, watch or jewelry.
- **A smoother Try again (FitMe β only).** The picture stays where it is, dimmed, with "Dressing you…" over it, and
  the new picture fades in in its place; nothing under it jumps.
- **Try-on pictures made before fit stay (FitMe β only).** An outfit's picture from before FitMe sent each piece's
  fit still shows when a piece is slim, relaxed or oversized, until a new try-on replaces it.
- **Try-on draws each piece's fit (FitMe β only).** A piece set to slim, relaxed or oversized is drawn that way, not as
  it lies flat in its photo; a regular fit is drawn as before. Change a piece's fit and the outfit's old picture gives
  way to "See it on me" again; set it back and the old picture returns.
- **An outfit shows a piece's edit at once.** An outfit opened from Saved, Worn or the stylist chat now shows a
  piece's new fit or tags while it's open, not only after it's opened again.
- **Try-on advice fits the photo (FitMe β only).** When a piece already shows its studio photo, the note no longer
  asks for one: it suggests trying again, or showing the studio photo the piece has but isn't showing.
- **Try-on is easier to find, zoom and keep (FitMe β only).** "See it on me" is now a small button right under the
  outfit's collage, where the picture then appears. Leave the outfit while you're being dressed and come back: it shows the
  wait, not the button, and the picture arrives by itself. Tap the picture to pinch or double-tap in, and "Save to
  Photos" puts it in your photo library (FitMe asks only to add photos, never to see yours).
- **Try-on says why (FitMe β only).** A picture with a piece drawn wrong or left out is shown, with a short line
  under it naming the piece, e.g. "The graphic tee didn't come out quite right." A picture that doesn't look like
  you, or isn't a try-on, isn't shown: FitMe says why and what helps, and it doesn't count against your 30 a month
  (up to 10 a month). Either stays with the outfit when you leave it and come back. "Your photo" shows real examples
  of a good photo and five common mistakes, and keeps the photo check's warnings under your photo.
- **See an outfit on you (FitMe β only).** Add a photo of yourself in Settings, under AI and privacy, then tap
  "See it on me" on an outfit: about 15 seconds later FitMe shows you wearing it, drawn by Google from your photo
  and your pieces' pictures and checked by Claude first. Try-on has its own permission, is off until you allow it,
  and gives 30 pictures a month. The last picture of each outfit stays on your phone, and deleting your photo
  deletes them. A piece is sent only as its cutout or studio photo, never a photo that shows someone.
- **A piece's back photo counts in outfits.** Claude reads the back's pattern, and whether it draws the eye, from a
  photo of the piece alone: a plain tee with a big print across the back is no longer counted as plain. FitMe
  counts the print against the outfit's other loud ones, doesn't suggest it for a date or work where the back
  shows, and on trips wears it once between washes. A back under a jacket still counts, since the jacket comes
  off. Set the back yourself on the item's screen if the reading is wrong. A photo that shows a person isn't sent;
  set the back yourself for those. Colors still go by the front.
- **A trip's repeat note names what repeats**, for example "repeats trousers before they're washed", not always "a
  top".
- **The privacy policy and support links point to their new address**
  (https://nadav-krashin-org.github.io/fitme/); the old one no longer works.
- **When your closet can't dress the occasion, Today says what it takes** instead of "Nothing suits", for example
  "Nothing in your closet is dressy enough for Formal yet: it takes dress trousers, dress shoes, and a blazer or
  suit jacket", or "Your dress shoes are in the laundry." Under it are the closest outfits your closet makes,
  marked "Closest you have", never called Formal and never graded. Formal stays strict: sneakers don't count.
  The closest outfits come closest to the occasion first: on a hot Formal day a shirt with trousers leads, not a
  tee with shorts.
- **"Outfits with this" no longer offers to swap the piece the outfits are built around.**
- **A shirt worn open over a tee.** On casual, smart casual, date, beach and travel days FitMe can suggest an open
  shirt (an oxford, a linen or camp shirt) over a plain tee or tank, when the two together suit the day's warmth.
  Swap either one, or go without it, from the outfit screen.
- **A tee under a henley or long-sleeve tee** on cool casual, travel and date days, when the extra layer is
  needed, and when the tee is a different enough shade to show.
- **A tee over a long sleeve, sometimes.** On casual and travel days below 18° FitMe can suggest a short-sleeve
  tee, graphic ones included, over a thin long sleeve (a long-sleeve tee, henley, waffle or thermal top), at most
  one in a list and never ahead of an outfit that scores the same.
- **The outfit screen says which top is worn over the other**, where it said "Top" twice.
- **The Closet groups tops by sleeve:** short sleeves, long sleeves, sleeveless, and other tops.
- **Sleeves on an item's screen.** FitMe reads a top's sleeve length from its name; when the name doesn't say, or
  says it wrong, set it there.
- **A sweater is no longer suggested with shorts.**
- **Long-press a piece in Insights** for a bigger look.
- **"Use today's weather"** on Today puts the temperature and rain back after you've changed them.
- **Add a photo of a piece's back** on its screen.
- **Filter the closet by style,** next to color, dress code and brand.
- **"Sporty" is now called "Workout",** and the dress code guide explains how a style differs from a dress code. Your pieces' tags are unchanged.
- **Fix a piece's colors by hand.** On an item's screen, tap Colors to pick its main color and a second one. FitMe keeps your choice over what the photo measured, and "Use the photo's colors" goes back.
- **A puffer or heavy wool coat is no longer suggested over a tee on a mild day.** It's kept for cooler days, or a rainy one.
- **Insights suggests a white tee as Casual,** not as gym wear.
- **New pieces are tagged sporty only when they're made for exercise.** Retro trainers worn every day, like
  Onitsuka Tiger Mexico 66 or Adidas Samba, count as casual, and running tops, joggers and hoodies as Gym & lounge.
  Pieces already in your closet keep their tags.
- **The outfit screen says why an outfit works,** in a sentence or two: its colors, whether it's warm or light
  enough and what comes off later, the dress code, shoes that go with the trousers, and what you chose in Your
  style. Each part shows only when the outfit's scoring backs it up.
- **"Lounge" is now "Gym & lounge",** and a short guide explains the dress codes, the occasions and the styles. It
  opens from the ⓘ next to Today's occasions and next to the Closet filter's dress codes.
- **"Outfits with this" for a fleece or half-zip on a cold morning puts a jacket over it,** instead of saying
  nothing in your closet is warm enough. When only that piece can't make a warm enough outfit, FitMe now says so.
- **Long trousers on a very hot casual day no longer rate Great,** and shorts come first. Work days are unchanged.
- **Outfits whose pieces don't belong together no longer rate Great.** Running shoes with a wool shirt jacket, or
  a linen shirt under a varsity jacket, now rate lower and come further down. Running kit is still fine for a run,
  a hike, the beach and a trip, and a rain jacket over linen is fine on a rainy day.
- **Fewer "Apple couldn't verify this iPhone" rows when you add many photos at once.** FitMe now asks Apple to
  confirm one request at a time and quietly tries again when that fails, before showing anything.
- **After deleting and reinstalling FitMe, AI features work again by themselves.** A reinstalled copy could fail
  every request with "Apple couldn't verify this iPhone (code 3)".

## [1.0.2] - 2026-12-10

- **A studio photo isn't lost when you leave FitMe, and isn't counted twice.** One being made keeps going for a
  short while after you switch apps. If the app is closed or the connection drops before it arrives, FitMe asks for
  the same one again and gets the photo that was already made, instead of using up another of the month's photos.
- **More automatic tagging:** 500 pieces a month per iPhone instead of 200.
- **Privacy policy:** FitMe's server keeps daily totals of AI use across all iPhones together (nothing that
  identifies one), and the last day each copy of the app used the AI.
- **Privacy policy:** a finished studio photo is held on FitMe's server for up to 24 hours only when your iPhone
  didn't confirm it arrived, and FitMe may send a piece's photo again by itself to ask for one that didn't arrive.
- **A piece's colors come from its studio photo.** A jacket photographed while worn could take the colors of the
  clothes under it and show up under the wrong color. Pieces that already have a studio photo are corrected the
  first time you open FitMe.
- **A failed studio photo says why.** Under the piece, instead of one sentence for everything: it didn't match
  your piece, FitMe couldn't tell, the month's or the day's studio photos were used up, studio photos were paused,
  the studio wasn't available, or the photo wasn't finished.
- **Privacy policy:** FitMe's server keeps a short technical record of each studio photo request for up to 7
  days (never the photo or the piece's name), so failures can be found and fixed.

## [1.0.1] - 2026-12-10

- **One screen about AI, not three questions.** A first run now explains on one screen what FitMe sends to
  Claude and to Google, and Continue turns it all on: details filled in, studio photos and the stylist chat.
  "Continue without AI" is under it. The separate questions before the first chat and the first photos are gone.
  If you updated from 1.0 and were never asked about one of them, FitMe shows the screen once.
- **Settings is shorter.** The AI switches moved behind one row, "AI and privacy".
- **An example before your first photos.** "Add your first clothes" shows a photo of a jacket on a bed and the
  clean studio photo FitMe makes of it, with three tips.
- **A piece can be added before its studio photo is ready.** The review screen now says so: the photo follows
  the piece into your closet.

## [1.0.0] - 2026-12-09

- **Women's staples have photos.** In Insights, the ballet flats, pumps, sandals, tailored trousers, midi skirt,
  blouse, dresses, cardigan and trench a women's closet is offered now show as the piece, not a color tile. With
  Women's chosen, the white oxford shirt, dark jeans, chelsea boots, navy blazer and camel overcoat show in a
  women's cut.

## [0.9.6] - 2026-12-09

- **Women's closets.** FitMe now asks whose clothes it styles: Men's, Women's or Both. It's the first question
  under "What do you like to wear?" on a first run, and in Settings → Your style for everyone else. Until you
  choose, everything works as before.
  - With Women's or Both, a formal outfit no longer needs a tailored jacket: a dress with heels, or a silk blouse
    with tailored trousers, is dressed for it. A skirt is fine for work, and isn't taken for a pair of trousers
    you already own.
  - Insights suggests women's staples (ballet flats, pumps, a midi skirt, a blouse, dresses, a cardigan, a
    trench), and Check before you buy judges a piece by the same rules.
  - The stylist and the stylist chat answer as a womenswear stylist, new photos of dresses, skirts, flats and
    heels are tagged with the right warmth and dress code, and Find online searches the women's department.
  - The new women's staples show a plain color tile instead of a photo for now.

## [0.9.5] - 2026-12-08

- **A fleece that's looser than the jacket over it counts against an outfit.** A relaxed fleece, hoodie or sweater
  under a regular jacket bunches, so an outfit that layers them the other way round is suggested ahead of one that's
  otherwise as good. It's still suggested when it's the only combination warm enough for the day, and it doesn't
  change what a trip packs. A loose shirt or tee under a jacket isn't affected.
- **An outfit says when its layer is cut looser than the jacket over it.** One line under the outfit on Today and on
  a trip's days: "The hoodie is cut looser than the coat over it." On a day colder than anything in your closet it
  adds "It's here for its warmth."
- **Celsius or Fahrenheit.** Settings → Temperature has a new choice, "Show temperatures in". Until you pick, FitMe
  follows your iPhone. Every temperature you read follows it: Today, the slider, trips, Insights, and what the
  stylist writes.
- **Several photos in one chat message.** Attach up to four photos to a message to the stylist: the same outfit
  from the front and the side, or two outfits to choose between. Pick them together from your library, remove any
  one before sending, and tap a photo in the conversation to see it full screen and swipe to the others.
- **For testers: move a closet to FitMe β.** On a TestFlight install, Settings has "Export closet", which makes one
  file with the whole closet and its photos. FitMe β can import it (Settings → "Import a closet file"), replacing
  its own closet the next time it's opened. Installs from the App Store don't show either.

## [0.9.4] - 2026-12-08

- **Studio photos.** Take a photo of a piece wherever it lies, on the bed, in poor light, crumpled, and FitMe makes
  it look like a shop's product photo:
  - On your iPhone, every photo is cleaned first: the light and color are corrected, the piece you're adding is cut
    away from whatever else is in the shot, turned the right way up and straightened, and framed like the rest of
    your closet.
  - Then, if you allow it, an AI image model (Google's) redraws it as a studio photo: laid out flat, no wrinkles,
    hanger or background, with the same colors and details. If the colors come out different, FitMe keeps your
    cleaned-up photo.
  - Switch between **Studio** and **Your photo** on the piece in the inbox or in your closet. **Make a studio
    photo** tries again.
  - Studio photos ask for their own permission the first time, need Claude to be on, and can be turned off in
    Settings. Only the area around the piece is sent, never the whole photo. Pieces already in your closet aren't
    changed.
- **Studio photos come out far more often.** Claude now checks each studio photo against your photo and keeps it
  when it's the same piece, even when your photo also shows the bed, a chair or you wearing it. Sunny photos are no
  longer turned pale and blue. Studio photos ask for your permission again, since Claude now also sees the studio photo. A studio photo that
  changes the neckline is no longer kept, and logos and slogans printed on a piece are kept.
- **Close-up photos say why.** A piece that fills the whole photo isn't sent for a studio photo on its own; the review
  says so and, when the piece was cleanly cut out, offers Make a studio photo. Dark navy and dark green pieces are now
  called navy and green, not black and charcoal.
- **Studio photos keep the neckline and light colors.** A cream or white piece no longer comes out with holes where
  its highlights are, and a wide neck, V-neck or collar is drawn as it is on yours.
- **A crop with a face in it isn't sent for a studio photo.** When a piece is cropped from your photo, not cut out
  (you're wearing it, or it lies on something), your iPhone looks for a face in the crop first. A crop with a face,
  or one it couldn't check, stays on your iPhone and the piece keeps your own photo.
- **A day with no outfit during a trip can be dressed.** Take the only shoes out of the bag mid-trip and the days
  that wore them say "Nothing planned for this", with **Choose an outfit** to pick one from the bag. A change to the
  bag or an Undo that couldn't be saved now says so and leaves the trip as it was.
- **Check before you buy, two fixes.** A top with no trousers to wear it with (or trousers with no top) now says
  what's missing, even when you own a dress. Two watches or two pieces of jewelry are compared by their metal, not
  by the color measured in the photo.
- **Turning studio photos on in Settings** now makes them for the pieces waiting in your inbox, whichever switch
  was the one that was off.
- **Today shows the real temperature.** The weather card reads "1° now · feels -2°", as the Weather app does, instead
  of only the feels-like. Outfits are still chosen by how cold it feels.
- **Change your outfits during a trip.** Things you add to the bag once the trip has started don't change the
  outfits you've planned:
  - Each new piece shows under **New in your bag**, with the soonest outfit it works in ("Wear it tonight").
    **Use this outfit** changes that one outfit; **Another day** finds the next; **Not now** leaves it in the bag.
  - **Bought something**, on the trip, takes a photo of a piece you just bought and adds it to your closet and your
    bag. **Check before you buy** in the Closet offers to add a piece you bought to the trip too. Pieces bought on
    the trip have their own section in the packing list, and coming home unworn doesn't count against them.
  - Long-press a piece in the packing list and tap **Wear it soon** to find it a day: one you packed that FitMe
    didn't plan, or one you skipped.
  - **Take out of the bag** changes only the outfits still to come that wore it. Outfits you've worn don't change,
    and they can no longer be swapped.
  - The pieces → outfits count follows what's in the bag.
- **Check before you buy**, from the + in Closet. In a shop, take a photo of a piece and FitMe tells you how it
  goes with your closet: how many new outfits it makes, how many of your pieces it goes with, whether you already
  have one like it, and a few outfits it would make. **Bought it** adds it to your closet with its photo and
  details. If you don't buy it, nothing is kept. The photo goes to Claude to read what the piece is, as photos of
  clothes you add do; if Claude can't, you can fill in the details yourself.
- A stylist chat, from the bubble at the top of Today. Ask for an outfit ("something smart casual for dinner,
  around my olive jacket") and the answer comes with up to three outfits from your own closet, as cards you can
  wear, save or open. Or attach a photo of what you're wearing and ask what to change.
  - It asks for its own permission the first time: what you write and any photo you attach go to Claude. Settings
    has a switch for it.
  - The conversation is kept on your iPhone. **New chat** deletes it.
  - Write in Hebrew and it answers in Hebrew, with the text on the right where it belongs.
  - Ask what it thinks of an outfit in a photo and it answers in words; outfits from your closet come when you
    ask for them.
  - The keyboard goes down when you send, or when you drag or tap the conversation, and a new answer opens at its
    first line.
- Today starts higher: its title sits on the same row as the chat button, instead of under an empty band.
- A photo of you in what you wore. After **Wear this**, on Today, in a trip or in Saved → Worn, tap **Add a photo
  of you** and take one or choose one. The outfit then has two pages to swipe between, its flat-lay and your photo,
  wherever it shows and whenever it's suggested again. Tap the photo to see it full screen. FitMe keeps it with
  your closet and doesn't send it anywhere.
- A trip keeps its dates when you travel to another time zone. A trip planned at home for December 3 to 6 showed
  December 2 to 5 in Milan, and "Today in Milan" showed the next day's outfit. Trips you already planned are put
  right when they open.
- Coming back to Closet → Insights from a piece no longer blanks the page or jumps to another spot: you're where
  you left it. After you edit, delete or wear a piece, the page stays up while it updates.
- Your style, and the same question when you first open FitMe, is calmer to look at:
  - Colors are a palette of swatches instead of twenty labelled buttons, with no numbers on them. Colors that aren't
    in your closet wait behind one line.
  - Styles are one row; it opens a list that says what each style means ("Preppy: collars, chinos and neat knits").
  - Fit is one choice of three, **Fitted / No preference / Relaxed**, with no counts.
- Your style is reached from Settings only, where its row now says what you've told FitMe. The second link to it,
  under Closet → Insights, is gone.
- A new app icon: a bold hanger on warm orange, its hook a ring so it is also a head over shoulders. It replaces
  the thin hanger on a dark background, has its own look for dark and tinted home screens, and greets you on the
  welcome screen.
- A pass over the whole app for clarity, from a review of every screen:
  - FitMe no longer asks for your location right after you said "Not now". Today's weather card offers it, and
    takes you to Settings if you refused.
  - Today opens with an outfit on screen: the temperature, rain and color settings are one line with **Change**,
    and the calendar invitation moved below the suggestions.
  - The first run shows how far along you are and has a Back button. Colors are chosen with a visible switch,
    **Colors I love / Colors I avoid**, instead of tapping once or twice.
  - Adding clothes: the camera's button reads **Review 3 photos**, the list is **Photos to review**, and closing
    it early is **Finish later**. With one piece in the closet, Today says what to add for a first outfit.
  - Trips ask for clothes before you plan one, the wizard's Next button can be read, and the packing list says
    how its count relates to the trip's.
  - Plainer words throughout: Dress code (not "Formality 4"), Must-pack pieces, No wears logged, Easiest to style.
- New: **Your style** (Settings → Your style). Tell FitMe the colors you love and the ones you
  avoid, and up to three styles you lean to. Outfits in colors you love come first and ones you avoid come last, on
  Today, in swaps and in trips. A color you avoid can still appear when your closet has little else for the day.
- Your style also shows what FitMe learned from your ♥, ✕ and "Wear this": each color pairing it ranks higher or
  lower, with your own outfits in those colors and a Remove for the ones it got wrong.
- Outfits you hid with ✕ are listed under Your style, each with **Bring back**.
- "Forget what FitMe learned" moved to Your style and says what it keeps. After it, or after removing a pairing,
  un-saving an older outfit no longer teaches FitMe the opposite.
- A new step when you first open FitMe asks which colors you love and avoid and which styles you lean to. You can
  skip it, and change it later under Your style.
- Editing an item: Fit is four buttons in plain sight instead of a menu, with a line on what it's for. New photos
  are tagged with a closer look at the cut (slim, regular, relaxed, oversized), and shoes no longer say "Regular
  fit".
- Today: an outfit you hide while suggestions are loading stays hidden, and a stylist answer that arrives after the
  suggestions changed is no longer shown.
- Insights → Best next buy: each suggestion is now a photo of the piece instead of an icon, with photos of your own
  pieces it goes with. Tap it to see example outfits it would make with your closet.
- Confirmations ("Forget what FitMe learned?", "Delete item", "Accept all", closing the camera) open next to the
  button you tapped instead of in the middle of the screen.
- Color names read "Dark grey", not "Dark Grey", and a suggested pair of trousers under "Best next buy" shows a
  trousers icon instead of an empty box.
- Outfits now come with a bag, a hat, a scarf and a belt from your closet when they suit the clothes, the occasion
  and the weather: a belt that follows your shoes, a beanie and scarf when it's cold, a cap on a hot dry day. Open
  an outfit to swap one, take it off or add it back.
- Trips pack the few bags, belts, hats and scarves that finish the most days. You can bring your own, or leave one
  at home.
- A photo of a coiled belt, or of a bag with handles, on a plain background no longer keeps the background inside
  the loop, and its color is measured from the item alone.
- New closet categories: Hats, Scarves and Belts. New photos are filed there; move older ones with the item's
  Category.
- Watches and jewelry are part of outfits: a watch and one piece of jewelry finish an outfit when they suit the
  occasion. A sports watch goes on a run, an everyday watch goes with a suit, and jewelry is left off for sport,
  a hike and the beach. Each has a Metal (gold, silver, rose gold, two-tone or none), and jewelry follows the
  watch's metal when you own both. Trips pack them, and you can swap one, take it off or add it back.
- New closet categories: Watches and Jewelry. New photos are filed there; move older ones out of Other accessories
  with the item's Category. Sunglasses, gloves and ties stay there and aren't part of outfits yet.
- An outfit with more than three extras names three and counts the rest, and its picture fits all of them.
- Your style: say whether you like your clothes **fitted or relaxed**. Outfits cut that way come first, and a
  suggestion it counted for says so ("Favored for its relaxed fit"). The match shown doesn't change.
- Your style → "Set the fit of your pieces": every piece of clothing with four buttons, one tap each, for closets
  where most pieces still say Regular.
- Trips: on a day colder than anything in your closet, the colors and fit you like no longer decide which of the
  warmest outfits is packed.
- Today now makes its suggestions again when you edit a piece or send it to the laundry from an outfit's detail,
  not only when you add or remove one. "Outfits with this" does too.
- First run: closing FitMe part way through the welcome screens no longer skips the rest of them.
- Trips: a day the bag can't dress but your closet could now says "pieces left at home" instead of "something your
  closet doesn't have" or "colder than anything in your closet". And when nothing is warm enough, FitMe packs the
  warmest outfit that fits the bag instead of none.
- Trips: if you run warm or cold, days are grouped by how they feel to you, so a day that feels warm doesn't get the
  boots planned for a cooler one.
- Taking back a ♥ from before reactions faded now removes all of it, and removing a wear logged for an earlier day
  leaves no trace.
- Today: the "nothing warm enough" note uses your temperature setting, and an outfit hidden with ✕ also disappears
  from the stylist's picks (with all of them hidden, you can ask the stylist again).
- Shoes take turns as much on days the top repeats as on other days.

## [0.9.3] - 2026-12-03

- Settings → Temperature: tell FitMe how you feel the cold, from "Always cold" to "Always warm". Today, trips and swaps
  dress you for the day as you feel it, and Today shows what it dressed for ("Dressed for 14° · you feel the cold").
- Bringing more shoes or jackets than the bag allows no longer leaves the rest of the bag empty: the trip is still
  packed and dressed around them.
- Swapping a piece never brings back an outfit you rejected with ✕.
- Trip counts read "1 outfit" and "1 piece"; piece previews start with a capital; the pickers' button no longer
  shows names through it.
- Planning a trip, pick the pieces you'll bring for sure ("Bringing for sure", on the days step). FitMe packs them,
  plans days around them, and fills the bag with the rest.
- Pieces you add to the bag by hand stay in it when you edit the trip and repack.
- "Add from closet" on the packing list takes several pieces at once.
- In the packing list, press and hold a piece to see it up close, with the days it's planned for; swipe a piece left
  to leave it at home.
- ✕ on a suggestion now hides that outfit for good (it used to come back after restarting the app), and no longer
  buries every outfit that shares its jeans and shoes.
- One ♥ brings that look into your suggestions without filling them with near-copies of it.
- No more denim head to toe: never three denim pieces (chambray counts), and two only in clearly different washes.
- Shoes take turns: the pair you wore yesterday steps back for a day, and one screen of suggestions no longer shows
  the same pair on four or five outfits when other shoes suit the day as well. Runs keep their running shoes, and
  rain and freezing days keep the shoes made for them.
- What FitMe learned from your ♥, ✕ and "Wear this" fades over time: a reaction counts half after three months and
  very little after a year, so your suggestions follow your taste as it changes. Outfits you hid with ✕ stay hidden.
- Outfits say "Great match", "Good match" or "Fair match" instead of a percentage, which read as 90% or more for
  almost everything. "Good" or "Fair" on your best suggestion means the closet is thin for that day.

## [0.9.2] - 2026-12-01

- Layers the way people wear them: a thin top under a hoodie, fleece or jacket, never a sweatshirt under a hoodie.
- When it's colder than anything in your closet, Today and your trips show the warmest outfit you have and say a
  winter coat is missing, instead of piling up sweats.
- Editing an item shows each change right away (style tags used to update only after leaving the screen).
- No more jacket over a hoodie on a mild day: every layer has to be needed for warmth or rain.
- Yellow and green together count as a clash, like red and green.
- Style tags are tagged more consistently: "sporty" now means clothes made for exercise, not everyday sweatshirts
  and hoodies.
- A photo that fails to tag for a reason other than Claude now shows an error code you can send us.
- Cutouts of items on a plain background (shop photos, screenshots, a sheet) keep the whole item: no more sleeves
  with bites taken out of them.
- Quarter-zips, half-zips, hoodies and other zip-ups are now tagged as Layers, so they can go over a tee on a cool
  morning. Items you already added keep their category; change it in the item if you like.
- With no shoes (or no tops or bottoms) in your closet, Today says what to add instead of "Nothing suits this
  occasion".
- Adding many photos at once no longer fails some of them with "This copy of FitMe couldn't be verified".
- When tagging fails because you're offline or Apple can't verify the iPhone right away, the Inbox says so instead
  of a generic "Tagging failed".

## [0.9.0] - 2026-11-20

- First app build: Today (outfit suggestions by occasion and weather), Closet, and Settings (Claude API key).
- Staging builds can load a demo closet.
- Add clothes from your photo library. Each photo is cut out, color-matched and tagged by Claude, then waits in an
  Inbox for you to review.
- Edit or delete any closet item. Filter the closet by category, or search by name.
- Closet and outfit suggestions show your real item photos.
- Photos of clothes you're wearing are cropped to the item, so your face and legs no longer end up in the cutout.
- The Inbox shows photos while they import, and skips photos you already added.
- Today shows outfits as flat-lay collages and fills in the weather where you are.
- Like, dislike or "wear" any suggestion; FitMe learns your taste and rotates what you wore recently.
- "Ask the stylist" has Claude pick the best few outfits and explain why each works.
- Find outfits built around any item from its detail screen.
- New warm editorial look: cream paper, serif headlines, terracotta and sage, a color per occasion.
- ♥ saves an outfit to the new Saved tab; ✕ hides it with Undo; every reaction confirms with a toast.
- Liking an outfit no longer resets "Wear this".
- The demo closet is now menswear, with real product photos.
- New Trips tab: add cities and nights, laundry and luggage, then what each day holds. FitMe packs the fewest pieces
  that dress every plan, with a day-by-day outfit plan and the real forecast (or typical weather for later trips).
- Packing list with tick-off, counted essentials, "Leave at home", and "Add from closet". The plan updates after
  every change, with Undo.
- Swap any planned outfit for another from the bag, and see when a plan repeats a top before the next wash.
- "Check my bag": Claude reviews the whole bag against your days and suggests changes you apply with one tap.
- **Find online:** when reviewing a new item, tell FitMe the brand and what it is (or paste a product link), open the
  product page in the app, and pick the shop's photo. FitMe cuts it out and re-tags it from the shop's description,
  and remembers the brand and product page. Your own photo is kept.
- Matching a new item online can be undone, keeps your edits if Claude can't re-tag it, and skips photos the shop
  won't serve. Links that open in a new tab now work in the in-app browser.
- Buttons that can't be used yet now look dimmed.
- Find online works on items already in your closet too, with Undo. Each item says whether it's matched to a
  product page, with buttons to view the page or change the match.
- Trip mode: Today links to the trip in progress, and "Wear this" logs the outfit.
- After a trip, tell FitMe what you wore. Pieces that came home unworn are less likely to be packed next time.
- Reactions now visibly change suggestions: one ✕ keeps an outfit out of the next day's picks, one ♥ brings a look
  back, and liked color pairings carry over to other pieces.
- New Insights screen (Closet → Insights): how many looks your closet makes, the best next buy, hard-to-style
  pieces, workhorses, pieces resting in the closet, and the color pairings FitMe learned. You can make FitMe forget
  what it learned.
- Today can read your calendar (when you allow it) and offer to dress for today's events, like a dinner or the gym.
- "Dress for it" marks only the event you tapped, even when several call for the same occasion.
- Tapping a piece in Insights opens it straight away (it used to bounce back first).
- No more jacket over a cardigan over a shirt on a mild day: a second layer is only suggested below about 14°.
- "Wear this" now keeps a history. Today shows what you're wearing, tapping "Wearing today" again (or Undo) takes
  it back, and Saved → Worn lists what you wore, day by day.
- Tap any outfit (or "See every piece") to see each piece in the order you'd put it on, with its colors, dress code,
  warmth and fit.
- Filter the closet by color, dress code and brand, and search by brand.
- Swap one piece of a suggestion on Today (or leave off a layer) from the outfit's pieces.
- Planning a trip fills in occasions from your calendar, like a wedding on day 3, when you've allowed calendar access.
- Dark mode: dark clothes now stand out on lighter photo tiles.
- Photograph your closet in one go: Closet → + → Take photos, shoot item after item, then Done sends them all to the
  inbox.
- On a mild, dry day outfits no longer add a jacket or mid layer you don't need, like a rain shell over a hoodie.
- Shoes now suit the outfit: brown with navy and earth tones, black for charcoal and formal wear, sneakers kept
  casual. Outfits that tie take turns day to day instead of always picking the same pair.
- Colors are matched the way stylists pair them: navy with burgundy or rust, grey with pink, olive with burgundy,
  and no navy with black. A new Color choice on Today (Neutral, Mixed, Colorful) sets the mood for the day.
- Trip packing no longer plans the same trousers more than three times between washes.
- Outfits dress your whole body for the weather: shorts and sandals on hot days, no jeans or boots at 30°, boots and
  a proper base layer in the cold, and no sweater with shorts.
- Rain matters: suggestions bring a jacket that keeps water out, and boots in cold rain. Trips in the rain pack rain
  gear when you have it.
- A ♥ counts for more, so liked outfits come back sooner.
- Dress codes are respected: formal means a dress shirt, tailored trousers, a jacket and dress shoes (a suit jacket
  only with its own trousers); work stays business casual, with no shorts, light-wash jeans or gym gear.
- New Hike occasion with boots and outdoor gear; Sport is now running and gym kit, and the beach leads with shorts
  and sandals. Calendar events like "hike" or "trail" pick Hike.
- Pieces in an outfit share a style: no technical fleece over a floral shirt, no gym wear with tailoring.
- Today dresses for the rest of the day: a light base for the warm afternoon and a layer for the cool morning or
  evening. The weather card shows the range from now until 11 pm.
- New photos are tagged on the same warmth scale the outfit rules use, so a tee is light and a denim jacket a light
  layer.
- Items record their fabric (tagged from the photo or shop listing, editable): no linen in the cold, no corduroy in
  the heat, no suede in the rain, no denim at a formal event.
- Yesterday's shirt steps back for a few days; trousers, shoes and jackets can repeat.
- Runs dress for the effort (about 6° warmer), and Sport only reaches for hiking gear when there's no training kit
  for the weather.
- "Ask the stylist" now knows each piece's fabric, dress code, warmth and style, and how the day's temperature
  swings.
- FitMe asks before sending anything to Claude, explains what goes to Anthropic, and works without it. Settings → AI
  turns Claude on or off and links to the privacy policy and help.
- A short welcome on first launch explains FitMe, asks about Claude and your location one at a time, and takes you
  straight to photographing your closet. An empty Today or Closet offers the camera and your photo library.
- Titles grow with your text size setting, and VoiceOver skips decorative icons.
- Trip packing no longer repeats a top when the bag has no room for the rain jacket a rainy day would want.
- Claude is included: tagging and the stylist work without an API key of your own, within a monthly allowance.
