# The Daily Edit: how it runs, and what you can add

## How it runs
- GitHub gathers the news and republishes the site about every 10 minutes, whether or not your phone or laptop is on. There is no server to rent.
- `fetch.ps1` collects the eight original sections and all YouTube channels. `engine/pulse.mjs` collects world news, mysteries and public posts, groups them into stories, and scores them. `build-site.ps1` makes the website.
- The app loads the saved news at once when opened, then checks for anything newer. It checks again every minute while open.
- Opening the app cannot start a new gathering on GitHub, because that would need a private key inside a public page. The news you see is therefore usually 1 to 12 minutes old.

## What it costs
Nothing at the moment. GitHub Actions and Pages are free for public projects, and every connected source is free. No paid service has been signed up for.

## Alerts while the app is closed
1. Install the free **ntfy** app on your phone.
2. In ntfy, subscribe to a topic with a long, hard-to-guess name. Anyone who knows the name can read it.
3. On GitHub, open the project, then Settings > Secrets and variables > Actions > New repository secret. Name it `NTFY_TOPIC` and paste the topic name.
4. Within about 10 minutes a test message, "Alerts are connected", arrives on your phone. Between 11 PM and 7 AM India time only urgent alerts are sent; the rest come as one summary after 7 AM.
5. Optional: add `NTFY_LEVEL` with `URGENT`, `HIGH PRIORITY` or `IMPORTANT`.

## Optional keys (add them the same way)
| Secret | What it adds | Notes |
|---|---|---|
| `REDDIT_CLIENT_ID`, `REDDIT_CLIENT_SECRET` | 23 Reddit communities | Create an app in your Reddit account's developer settings. Reddit decides whether to approve it. |
| `X_BEARER_TOKEN` | Posts from verified X accounts | X charges for this. Check its current price first: this app would ask about every 10 minutes. |
| `GUARDIAN_API_KEY` | More Guardian stories | Free for personal use, with a daily limit |
| `NEWSAPI_KEY`, `NEWSDATA_KEY`, `MEDIASTACK_KEY` | Extra headlines | Their free plans have small daily or monthly limits that a 10-minute schedule may use up |

Connecting a key makes its status change in Source Control after the next update.

## Limits kept on purpose
- GDELT: one question per update, because it allows one request every five seconds and shares that limit.
- MyMemory translation: about 4,200 characters a day.
- A source that keeps failing is asked less often, down to once every 6 hours.

## Viral score
`engine/lib.mjs`, `WEIGHTS`: engagement speed 30, new outlets 20, platforms 15, recency 15, above normal pace 10, countries 10. A part that cannot be measured is left out and shown as "not measured".

## Adding a feed
Add a line to `engine/my-feeds.txt`: `N | Name | country code | en | - | https://address`. The next update tests it.

## Working on the code
- Edit `app/pulse.js` and `app/pulse.css`, then run `app/inline.ps1` to put them into `index.html`.
- Run the rule tests with `node --test engine/test.mjs`.
- What the app remembers is in `data/`, kept between updates in GitHub's cache. If GitHub ever clears it, the app starts again with the current news and the daily archive.