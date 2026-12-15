# App Store listing (FitForMe)

What to paste into App Store Connect → FitForMe → the version being submitted and App Information. Lengths are checked by
`scripts/check-listing.py` (Apple's limits in brackets). Privacy answers are in [../APP_PRIVACY.md](../APP_PRIVACY.md).

**This text is for 1.0.2, the version to submit.** 1.0.1 was built and never submitted (held on 2026-12-10 to ship
with the fixes after it), so against 1.0.0, the version in the store, three things changed: "What's New in This
Version" (below, 1.0.1's changes and 1.0.2's together), the last paragraph of the description (the AI features no
longer each ask; one screen explains them), and the App Review notes.

## App Information

- **Name** [30]: FitForMe
- **Subtitle** [30]: Outfits from clothes you own
- **Primary category:** Lifestyle
- **Secondary category:** Travel
- **Content rights:** no third-party content (the demo closet's product photos are generated and only in Staging).
- **Age rating:** answer "None" to every content question. Two things to answer with care:
  - **Unrestricted web access: Yes.** Find online opens a full web browser, and Apple rates that at its highest
    age tier. If that rating matters, Find online would need to be limited to shop sites first.
  - **The stylist chat.** It is one person talking to an AI about clothes: nobody talks to another user and
    nothing a user writes is published. By Apple's definitions that makes "Messaging and Chat" (users talking to
    one another) and "User-Generated Content" (content spread to other users) both **No**. Apple also says to
    count AI assistants and chatbots when answering how often sensitive content appears: the stylist is told to
    talk about clothes, so "None" stands. This is our reading of Apple's pages, which have no question on AI
    chat as such; if the questionnaire in App Store Connect asks one directly, answer that it has one.
    ([definitions](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/),
    [Apple's note on chatbots](https://developer.apple.com/news/?id=ks775ehf))

## The version page

**Promotional text** [170]:

Photograph your closet once. Get outfits for the weather and your plans, and a bag that packs the fewest pieces
for every day of a trip.

**Description** [4000]:

FitForMe turns the clothes you already own into outfits that work: for today's weather, for the day's plans, and
for every day of a trip.

PHOTOGRAPH YOUR CLOSET
Shoot one piece after another, wherever it lies, or pick photos you already have. Each one is cut out, cleaned up
and tagged with its colors, fabric, fit and dress code, ready for you to check. If you like, FitForMe redraws it
as a clean studio photo, so your closet looks like a shop's. Bags, belts, hats, scarves, watches and jewelry
count too. Already bought it online? Find the product page and use the shop's own photo.

DRESS FOR THE DAY
Today shows outfits for the weather where you are, from a cool morning to a warm afternoon, and for the occasion:
work, a date, a run, the beach. Colors are paired the way stylists pair them, shoes suit what they're worn with, and
yesterday's shirt steps back for a few days. Say whether your clothes are men's, women's or both, and the dress
codes follow. Want something calmer or bolder? Set the mood to Neutral or
Colorful. Tap any outfit to see every piece and swap one.

ASK THE STYLIST
Open the chat and ask in your own words: "something smart casual for dinner, around my olive jacket". The answer
comes with outfits from your own closet. Or send photos of what you're wearing and ask what to change.

CHECK BEFORE YOU BUY
In a shop, photograph a piece and see how it goes with what you own: how many new outfits it makes, and whether
you already have one like it.

PACK LESS
Tell FitForMe where you're going and what each day holds. It picks the fewest pieces that dress every day, plans
each day's outfit, and checks the forecast so rainy days get a jacket that keeps water out. One bag, nothing you
won't wear.

GET TO KNOW YOUR CLOSET
See the pieces you wear most, the ones resting at the back, and whether one more staple would open up new outfits.
Tell FitForMe the colors, styles and fit you like, and the more you react to suggestions, the better they fit
your taste.

PRIVATE BY DESIGN
Your closet is kept on your iPhone. No account, no ads, no tracking. Before anything is sent, one screen explains
the AI features: tagging, the stylist and the shop check use Claude, an AI by Anthropic, and studio photos are
drawn by an image model from Google. Photos and descriptions of your clothes go to them only after you continue
past that screen, and you can turn any part off in Settings. FitForMe works without any of it: you can tag
clothes yourself.

**Keywords** [100]: closet,wardrobe,outfit,packing,travel,stylist,clothes,capsule,weather,menswear,womenswear,ootd,style

**Support URL:** https://nadav-krashin-org.github.io/fitme/support.html
**Marketing URL:** https://nadav-krashin-org.github.io/fitme/
**Privacy policy URL:** https://nadav-krashin-org.github.io/fitme/privacy.html
**Copyright:** 2026 Nadav Krashin

**What's New in This Version** [4000] (1.0.2):

- An example before your first photos: a photo of a jacket on a bed and the clean studio photo made from it, with
  three tips.
- One screen now explains what the AI features do and what they send. Continue turns them on, and "Continue
  without AI" skips them. The separate questions are gone.
- Settings is shorter: the AI switches are behind one row, "AI and privacy".
- You can add a piece to your closet while its studio photo is still being made. The photo follows it.
- A studio photo isn't lost if you leave FitMe before it arrives. The app picks it up the next time you open it,
  and it counts once.
- When a studio photo can't be made, FitMe now says why.
- A piece's colors come from its studio photo. A jacket photographed while worn no longer takes the colors of the
  clothes under it, and pieces you already have are corrected by themselves.
- More automatic tagging: 500 pieces a month instead of 200.

## Screenshots

Two sets, regenerated with `make screenshots` (demo closet, a packed Lisbon trip, steady weather; see
`ScreenshotStage`). Upload the set whose size matches the slot App Store Connect shows; each slot rejects other
sizes with "File dimensions are invalid".

- **6.3-inch iPhone (1206 × 2622), required:** [screenshots/6.3-inch/](screenshots/6.3-inch/)
- **6.9-inch iPhone (1320 × 2868), optional:** [screenshots/6.9-inch/](screenshots/6.9-inch/)

Order:

1. `1-today.png`: an outfit for today's weather.
2. `2-outfit.png`: every piece, with Swap.
3. `3-trip.png`: 19 pieces → 114 outfits for five days in Lisbon.
4. `4-closet.png`: the closet.
5. `5-insights.png`: 63 pieces, 849 looks, and the workhorses.

## App Review notes [4000]

FitForMe needs no account and has no sign-in.

To try it: on first launch, tap Get started. The second screen, "FitMe uses AI", says what is sent to which AI
service: tap Continue to allow it, or Continue without AI. Then Use my location (or Not now). On "What do you
like to wear?" choose Men's, Women's or Both, which Continue waits for. Then Take photos or Choose from library
and add a few clothing photos (a shirt, trousers and shoes will do, or a dress and shoes). With AI on, each photo
is tagged automatically; with it off, you tag by hand. Suggestions appear on Today once the closet has a top, a
bottom and shoes. Trips → Plan a trip packs a bag for any city and dates.

The app uses two AI services and asks first, on that one screen. Nothing is sent before the user taps Continue
there. Settings → AI and privacy has a switch for all of it, and one each for the stylist chat and for studio
photos.

Claude (Anthropic): tags clothing photos, writes the stylist's picks on Today, checks a packed bag in Trips, and
reads a shop photo in Closet → + → Check before you buy.

The stylist chat (also Claude): the speech-bubble button at the top of Today. It sends what the user writes,
descriptions of their clothes and any photos they attach. It is a one-to-one conversation with the AI about
clothes. There is no messaging between users and nothing is published. The conversation is stored on the device,
and New chat deletes it.

Studio photos (an image model from Google): redraws the photo of each new piece as a product-style photo. Only
the area around the piece is sent. Claude then compares the result with the user's photo, and the user's own
photo is kept when they differ.

All of these go through our own server, which holds the API keys and limits how much each device can use in a
month. Location is asked for only when the user taps "Use my location", and the calendar only when they tap "Use
my calendar"; both are optional.

Builds installed from TestFlight show one extra row in Settings, "Export closet", which saves the user's own
closet to a file through the share sheet. It is for our testing and is hidden in App Store installs; nothing
else differs.
