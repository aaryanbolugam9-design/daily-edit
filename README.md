# The Daily Edit

A personal news app for AI and new models, fashion and luxury, sneakers, fragrances and watches.

**Read it:** https://aaryanbolugam9-design.github.io/daily-edit/

Every 30 minutes a GitHub Action (`.github/workflows/update.yml`) reads the news sites' feeds and the brands' YouTube channels with `fetch.ps1`, builds the page with `build-site.ps1` and publishes it to GitHub Pages. Stories link to their publishers; videos play through YouTube's own embedded player.