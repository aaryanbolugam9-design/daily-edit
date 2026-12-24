# The Daily Edit - gathers news (with pictures) and YouTube videos into data\edition.json
param([string]$Root = $PSScriptRoot, [switch]$NoFileBuild)
$ErrorActionPreference = 'Continue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
[Net.ServicePointManager]::DefaultConnectionLimit = 24
Add-Type -AssemblyName System.Net.Http

$dataDir = Join-Path $Root 'data'
$archDir = Join-Path $dataDir 'archive'
New-Item -ItemType Directory -Force $archDir | Out-Null

function Write-Json($path, $obj) {
  $tmp = "$path.tmp"
  [IO.File]::WriteAllText($tmp, ($obj | ConvertTo-Json -Depth 8 -Compress), (New-Object Text.UTF8Encoding $false))
  Move-Item -Force $tmp $path
}
$statusPath = Join-Path $dataDir 'status.json'
$started = [DateTime]::UtcNow.ToString('o')
Write-Json $statusPath @{ running = $true; startedAt = $started }

# ---------------- sources ----------------
$F1WORDS = '\bF1\b|Formula 1|Formula One|Grand Prix|\bGP\b|Verstappen|Hamilton|Leclerc|Norris|Piastri|Russell|Alonso|Ferrari|McLaren|Red Bull|Mercedes|Aston Martin|Williams|Alpine|Haas|Sauber|Audi|Cadillac|Racing Bulls|FIA'
$FRAG = 'fragrances?|perfumes?|parfums?|colognes?|eau de|scents?|perfumer|\bnotes? of\b'
$ANIME = '\b(anime|manga|crunchyroll|studio ghibli|ghibli|one piece|demon slayer|jujutsu kaisen|naruto|dragon ball|attack on titan|chainsaw man|solo leveling|my hero academia|spy x family|bleach|frieren|dandadan|isekai|shonen|shōnen)\b'
$JUNK = '(?i)\b(horoscopes?|zodiac|astrology|tarot|crossword|wordle|connections hint|sex positions?|recipe)\b|daily horoscope'
$AIT = '\bA\.?I\b|artificial intelligence|OpenAI|ChatGPT|\bGPT|Gemini|Claude|Anthropic|Copilot|\bLLMs?\b|chatbot|DeepMind|machine learning|Nvidia|Mistral|\bSiri\b|humanoid'
$F1T = '\bF1\b|Formula (1|One)\b'
$SNKT = 'sneaker|Air Jordan|Air Max|Air Force 1|\bDunks?\b|Yeezy|New Balance|running shoes?|\bkicks\b|Nike|adidas|ASICS|\bHoka\b|Saucony|\bPuma\b|Converse|Salomon'
$WATT = '\bwatches\b|wristwatch|chronograph|timepiece|Rolex|\bOmega\b|Patek|Audemars|\bTudor\b|Seiko|\bCasio\b|G-Shock|Breitling|TAG Heuer|\bIWC\b|Longines|Tissot|Hublot|Swatch'
$FASHT = 'fashion|style|outfit|dress|designer|runway|couture|wear\b|\bbags?\b|shoes?|\btrends?\b|collection|jacket|\bcoats?\b|jeans|Chanel|Dior|Gucci|Prada|Vuitton'
$FILMT = 'film|movie|series|season|episode|trailer|teaser|box office|Netflix|Disney|Marvel|\bHBO\b|Prime Video|Apple TV|\bOTT\b|premiere|director|sequel|review|\bcast\b|Oscar'
$NEWS = @(
  @{ d='ai'; n='The Verge'; u='https://www.theverge.com/rss/ai-artificial-intelligence/index.xml' }
  @{ d='ai'; n='TechCrunch'; u='https://techcrunch.com/category/artificial-intelligence/feed/' }
  @{ d='ai'; n='WIRED'; u='https://www.wired.com/feed/tag/ai/latest/rss' }
  @{ d='ai'; n='OpenAI'; u='https://openai.com/news/rss.xml'; o=1 }
  @{ d='ai'; n='Google'; u='https://blog.google/technology/ai/rss/'; o=1 }
  @{ d='fashion'; n='WWD'; u='https://wwd.com/feed/' }
  @{ d='fashion'; n='Vogue'; u='https://www.vogue.com/feed/rss' }
  @{ d='fashion'; n='Hypebeast'; u='https://hypebeast.com/fashion/feed' }
  @{ d='fashion'; n='GQ'; u='https://www.gq.com/feed/rss' }
  @{ d='sneakers'; n='Sneaker News'; u='https://sneakernews.com/feed/' }
  @{ d='sneakers'; n='Hypebeast'; u='https://hypebeast.com/footwear/feed' }
  @{ d='sneakers'; n='Nice Kicks'; u='https://www.nicekicks.com/feed/' }
  @{ d='sneakers'; n='Just Fresh Kicks'; u='https://www.justfreshkicks.com/feed/' }
  @{ d='fragrance'; n='Now Smell This'; u='https://www.nstperfume.com/feed/' }
  @{ d='fragrance'; n='Allure'; u='https://www.allure.com/feed/rss'; f='fragrance|perfume|parfum|cologne|scent|eau de' }
  @{ d='fragrance'; n='WWD Beauty'; u='https://wwd.com/beauty-industry-news/feed/'; f='fragrance|perfume|parfum|cologne|scent' }
  @{ d='fragrance'; n='Glossy'; u='https://www.glossy.co/feed/'; f='fragrance|perfume|parfum|cologne|scent' }
  @{ d='watches'; n='Hodinkee'; u='https://www.hodinkee.com/articles/rss.xml' }
  @{ d='watches'; n='Monochrome'; u='https://monochrome-watches.com/feed/' }
  @{ d='watches'; n='Fratello'; u='https://www.fratellowatches.com/feed/' }
  @{ d='watches'; n='aBlogtoWatch'; u='https://www.ablogtowatch.com/feed/' }
  @{ d='watches'; n='Worn & Wound'; u='https://wornandwound.com/feed/' }
  # movies & web series (Hollywood, streaming and Indian cinema)
  @{ d='screen'; n='Variety'; u='https://variety.com/v/film/feed/' }
  @{ d='screen'; n='Variety'; u='https://variety.com/v/tv/feed/' }
  @{ d='screen'; n='Deadline'; u='https://deadline.com/feed/' }
  @{ d='screen'; n='Collider'; u='https://collider.com/feed/' }
  @{ d='screen'; n='IndieWire'; u='https://www.indiewire.com/feed/' }
  @{ d='screen'; n="What's on Netflix"; u='https://www.whats-on-netflix.com/feed/' }
  @{ d='screen'; n='Koimoi'; u='https://www.koimoi.com/feed/' }
  # anime
  @{ d='anime'; n='Crunchyroll News'; u='https://cr-news-api-service.prd.crunchyrollsvc.com/v1/en-US/rss' }
  @{ d='anime'; n='Anime News Network'; u='https://www.animenewsnetwork.com/all/rss.xml?ann-edition=w' }
  @{ d='anime'; n='Anime Corner'; u='https://animecorner.me/feed/' }
  @{ d='anime'; n='MyAnimeList'; u='https://myanimelist.net/rss/news.xml' }
  @{ d='anime'; n='CBR'; u='https://www.cbr.com/feed/category/anime/' }
  # Formula 1 only
  @{ d='f1'; n='Formula 1'; u='https://www.formula1.com/en/latest/all.xml'; o=1 }
  @{ d='f1'; n='BBC Sport'; u='https://feeds.bbci.co.uk/sport/formula1/rss.xml' }
  @{ d='f1'; n='Autosport'; u='https://www.autosport.com/rss/f1/news/' }
  @{ d='f1'; n='Motorsport.com'; u='https://www.motorsport.com/rss/f1/news/' }
  @{ d='f1'; n='PlanetF1'; u='https://www.planetf1.com/feed' }
  @{ d='f1'; n='RaceFans'; u='https://www.racefans.net/feed/'; ft=$F1WORDS }
  # ---- more outlets for every section ----
  @{ d='ai'; n='MIT Technology Review'; u='https://www.technologyreview.com/topic/artificial-intelligence/feed' }
  @{ d='ai'; n='Ars Technica'; u='https://arstechnica.com/ai/feed/' }
  @{ d='ai'; n='The Decoder'; u='https://the-decoder.com/feed/' }
  @{ d='ai'; n='Hugging Face'; u='https://huggingface.co/blog/feed.xml'; o=1 }
  @{ d='ai'; n='NVIDIA'; u='https://blogs.nvidia.com/feed/'; f='\bAI\b|artificial intelligence|model|LLM|agent|robot|generative'; o=1 }
  @{ d='ai'; n='Google DeepMind'; u='https://deepmind.google/blog/rss.xml'; o=1 }
  @{ d='ai'; n='ZDNET'; u='https://www.zdnet.com/topic/artificial-intelligence/rss.xml' }
  @{ d='ai'; n='Engadget'; u='https://www.engadget.com/rss.xml'; f='\bAI\b|artificial intelligence|OpenAI|ChatGPT|Gemini|Claude|Anthropic|Copilot|LLM|chatbot' }
  @{ d='ai'; n='Analytics India Magazine'; u='https://analyticsindiamag.com/feed/' }
  @{ d='ai'; n='The Register'; u='https://www.theregister.com/software/ai_ml/headlines.atom' }
  @{ d='fashion'; n="Harper's Bazaar"; u='https://www.harpersbazaar.com/rss/all.xml/' }
  @{ d='fashion'; n='ELLE'; u='https://www.elle.com/rss/all.xml/' }
  @{ d='fashion'; n='Highsnobiety'; u='https://www.highsnobiety.com/feed/' }
  @{ d='fashion'; n='Hypebae'; u='https://hypebae.com/feed' }
  @{ d='fashion'; n='Dazed'; u='https://www.dazeddigital.com/rss' }
  @{ d='fashion'; n='W Magazine'; u='https://www.wmagazine.com/rss' }
  @{ d='fashion'; n='Vogue India'; u='https://www.vogue.in/feed/rss' }
  @{ d='fashion'; n='Esquire'; u='https://www.esquire.com/rss/all.xml/'; f='style|fashion|wear|watch|suit|shoe|sneaker|designer|outfit|brand' }
  @{ d='fashion'; n='Who What Wear'; u='https://www.whowhatwear.com/rss' }
  @{ d='fashion'; n='i-D'; u='https://i-d.co/feed/' }
  @{ d='sneakers'; n='Sneaker Bar Detroit'; u='https://sneakerbardetroit.com/feed/' }
  @{ d='sneakers'; n='WearTesters'; u='https://weartesters.com/feed/' }
  @{ d='sneakers'; n='Footwear News'; u='https://footwearnews.com/feed/' }
  @{ d='sneakers'; n='Hypebae'; u='https://hypebae.com/footwear/feed' }
  @{ d='fragrance'; n='Bois de Jasmin'; u='https://boisdejasmin.com/feed' }
  @{ d='fragrance'; n='The Candy Perfume Boy'; u='https://thecandyperfumeboy.com/feed/' }
  @{ d='fragrance'; n='Kafkaesque'; u='https://kafkaesqueblog.com/feed/' }
  @{ d='fragrance'; n='Cosmetics Business'; u='https://www.cosmeticsbusiness.com/rss'; f=$FRAG }
  @{ d='fragrance'; n="Harper's Bazaar"; u='https://www.harpersbazaar.com/rss/all.xml/'; f=$FRAG }
  @{ d='fragrance'; n='ELLE'; u='https://www.elle.com/rss/all.xml/'; f=$FRAG }
  @{ d='fragrance'; n='Vogue'; u='https://www.vogue.com/feed/rss'; f=$FRAG }
  @{ d='fragrance'; n='GQ'; u='https://www.gq.com/feed/rss'; f=$FRAG }
  @{ d='fragrance'; n='Esquire'; u='https://www.esquire.com/rss/all.xml/'; f=$FRAG }
  @{ d='fragrance'; n='Hypebeast'; u='https://hypebeast.com/feed'; f=$FRAG }
  @{ d='fragrance'; n='Highsnobiety'; u='https://www.highsnobiety.com/feed/'; f=$FRAG }
  @{ d='watches'; n='Time+Tide'; u='https://timeandtidewatches.com/feed/' }
  @{ d='watches'; n='Revolution'; u='https://revolutionwatch.com/feed/' }
  @{ d='watches'; n='SJX Watches'; u='https://watchesbysjx.com/feed' }
  @{ d='watches'; n='Robb Report'; u='https://robbreport.com/style/watch-collector/feed/' }
  @{ d='watches'; n='Gear Patrol'; u='https://www.gearpatrol.com/feed/'; f='watch|rolex|omega|seiko|tudor|chronograph|dive' }
  @{ d='screen'; n='Screen Rant'; u='https://screenrant.com/feed/' }
  @{ d='screen'; n='/Film'; u='https://www.slashfilm.com/feed/' }
  @{ d='screen'; n='Den of Geek'; u='https://www.denofgeek.com/feed/' }
  @{ d='screen'; n='TVLine'; u='https://tvline.com/feed/' }
  @{ d='screen'; n='Pinkvilla'; u='https://www.pinkvilla.com/rss.xml' }
  @{ d='screen'; n='Hindustan Times'; u='https://www.hindustantimes.com/feeds/rss/entertainment/rssfeed.xml' }
  @{ d='screen'; n='Times of India'; u='https://timesofindia.indiatimes.com/rssfeeds/1081479906.cms' }
  @{ d='screen'; n='NDTV'; u='https://feeds.feedburner.com/ndtvmovies-latest' }
  @{ d='anime'; n='Screen Rant'; u='https://screenrant.com/feed/'; f=$ANIME }
  @{ d='anime'; n='Siliconera'; u='https://www.siliconera.com/feed/'; f=$ANIME }
  @{ d='anime'; n='Polygon'; u='https://www.polygon.com/rss/index.xml'; f=$ANIME }
  @{ d='anime'; n='OtakuKart'; u='https://otakukart.com/feed/' }
  @{ d='f1'; n='Crash.net'; u='https://www.crash.net/rss/f1' }
  @{ d='f1'; n='Sky Sports'; u='https://www.skysports.com/rss/12433' }
  @{ d='f1'; n='GPFans'; u='https://www.gpfans.com/en/rss.xml' }
  @{ d='f1'; n='Motorsport Week'; u='https://www.motorsportweek.com/feed/'; ft=$F1WORDS }
  @{ d='f1'; n='F1i'; u='https://f1i.com/feed' }
  @{ d='f1'; n='F1 Oversteer'; u='https://f1oversteer.com/feed/' }
  # ---- round 4: tested on GitHub before adding ----
  @{ d='ai'; n='MIT News'; u='https://news.mit.edu/topic/mitartificial-intelligence2-rss.xml' }
  @{ d='ai'; n='ScienceDaily'; u='https://www.sciencedaily.com/rss/computers_math/artificial_intelligence.xml' }
  @{ d='ai'; n='Berkeley AI Research'; u='https://bair.berkeley.edu/blog/feed.xml' }
  @{ d='ai'; n='CNBC'; u='https://www.cnbc.com/id/19854910/device/rss/rss.html'; ft=$AIT }
  @{ d='ai'; n='The Guardian'; u='https://www.theguardian.com/technology/artificialintelligenceai/rss' }
  @{ d='ai'; n='BBC News'; u='https://feeds.bbci.co.uk/news/technology/rss.xml'; ft=$AIT }
  @{ d='ai'; n='IEEE Spectrum'; u='https://spectrum.ieee.org/feeds/topic/artificial-intelligence.rss' }
  @{ d='ai'; n='Techmeme'; u='https://www.techmeme.com/feed.xml'; ft=$AIT }
  @{ d='ai'; n='9to5Google'; u='https://9to5google.com/feed/'; ft=$AIT }
  @{ d='ai'; n='9to5Mac'; u='https://9to5mac.com/feed/'; ft=$AIT }
  @{ d='ai'; n='MacRumors'; u='https://www.macrumors.com/macrumors.xml'; ft=$AIT }
  @{ d='ai'; n='Tom''s Hardware'; u='https://www.tomshardware.com/feeds/all'; ft=$AIT }
  @{ d='ai'; n='Tom''s Guide'; u='https://www.tomsguide.com/feeds/all'; ft=$AIT }
  @{ d='ai'; n='Digital Trends'; u='https://www.digitaltrends.com/feed/'; ft=$AIT }
  @{ d='ai'; n='Mashable'; u='https://mashable.com/feeds/rss/all'; ft=$AIT }
  @{ d='ai'; n='CNET'; u='https://www.cnet.com/rss/news/'; ft=$AIT }
  @{ d='ai'; n='Fast Company'; u='https://www.fastcompany.com/technology/rss'; ft=$AIT }
  @{ d='ai'; n='TLDR AI'; u='https://tldr.tech/api/rss/ai' }
  @{ d='ai'; n='KDnuggets'; u='https://www.kdnuggets.com/feed' }
  @{ d='ai'; n='Towards Data Science'; u='https://towardsdatascience.com/feed/' }
  @{ d='ai'; n='Mint'; u='https://www.livemint.com/rss/AI' }
  @{ d='ai'; n='Gadgets 360'; u='https://feeds.feedburner.com/gadgets360-latest'; ft=$AIT }
  @{ d='ai'; n='Inc42'; u='https://inc42.com/feed/'; ft=$AIT }
  @{ d='ai'; n='YourStory'; u='https://yourstory.com/feed'; ft=$AIT }
  @{ d='ai'; n='Interconnects'; u='https://www.interconnects.ai/feed' }
  @{ d='ai'; n='Latent Space'; u='https://www.latent.space/feed' }
  @{ d='ai'; n='One Useful Thing'; u='https://www.oneusefulthing.org/feed' }
  @{ d='ai'; n='Google Research'; u='https://research.google/blog/rss/'; o=1 }
  @{ d='ai'; n='Microsoft Research'; u='https://www.microsoft.com/en-us/research/feed/'; o=1 }
  @{ d='ai'; n='GitHub'; u='https://github.blog/ai-and-ml/feed/'; o=1 }
  @{ d='ai'; n='BleepingComputer'; u='https://www.bleepingcomputer.com/feed/'; ft=$AIT }
  @{ d='ai'; n='Android Authority'; u='https://www.androidauthority.com/feed/'; ft=$AIT }
  @{ d='ai'; n='404 Media'; u='https://www.404media.co/rss/'; ft=$AIT }
  @{ d='ai'; n='Rest of World'; u='https://restofworld.org/feed/latest/'; ft=$AIT }
  @{ d='fashion'; n='The Guardian'; u='https://www.theguardian.com/fashion/rss' }
  @{ d='fashion'; n='The New York Times'; u='https://rss.nytimes.com/services/xml/rss/nyt/FashionandStyle.xml'; ft=$FASHT }
  @{ d='fashion'; n='Harper''s Bazaar UK'; u='https://www.harpersbazaar.com/uk/rss/all.xml/'; ft=$FASHT }
  @{ d='fashion'; n='ELLE UK'; u='https://www.elle.com/uk/rss/all.xml/'; ft=$FASHT }
  @{ d='fashion'; n='Town & Country'; u='https://www.townandcountrymag.com/rss/all.xml/'; ft=$FASHT }
  @{ d='fashion'; n='AnOther'; u='https://www.anothermag.com/rss'; ft=$FASHT }
  @{ d='fashion'; n='PurseBlog'; u='https://www.purseblog.com/feed/' }
  @{ d='fashion'; n='The Modest Man'; u='https://www.themodestman.com/feed/' }
  @{ d='fashion'; n='Gentleman''s Gazette'; u='https://www.gentlemansgazette.com/feed/' }
  @{ d='fashion'; n='Put This On'; u='https://putthison.com/feed/' }
  @{ d='fashion'; n='Heddels'; u='https://www.heddels.com/feed/' }
  @{ d='fashion'; n='Fashion Gone Rogue'; u='https://www.fashiongonerogue.com/feed/' }
  @{ d='fashion'; n='Vogue Hong Kong'; u='https://www.voguehk.com/en/feed/'; ft=$FASHT }
  @{ d='fashion'; n='NYLON'; u='https://www.nylon.com/rss'; ft=$FASHT }
  @{ d='fashion'; n='The Zoe Report'; u='https://www.thezoereport.com/rss'; ft=$FASHT }
  @{ d='fashion'; n='Bustle'; u='https://www.bustle.com/rss'; ft=$FASHT }
  @{ d='fashion'; n='Grazia'; u='https://graziamagazine.com/us/feed/'; ft=$FASHT }
  @{ d='fashion'; n='Times of India'; u='https://timesofindia.indiatimes.com/rssfeeds/2886704.cms'; ft=$FASHT }
  @{ d='sneakers'; n='Sole Retriever'; u='https://www.soleretriever.com/rss.xml' }
  @{ d='sneakers'; n='Sneaker History'; u='https://sneakerhistory.com/feed/' }
  @{ d='sneakers'; n='Sports Illustrated Kicks'; u='https://www.si.com/fannation/sneakers/feed' }
  @{ d='sneakers'; n='Sneaker Fortress'; u='https://sneakerfortress.com/feed' }
  @{ d='sneakers'; n='Road Trail Run'; u='https://www.roadtrailrun.com/feeds/posts/default' }
  @{ d='sneakers'; n='WWD'; u='https://wwd.com/footwear-news/feed/' }
  @{ d='sneakers'; n='iRunFar'; u='https://www.irunfar.com/feed'; ft=$SNKT }
  @{ d='sneakers'; n='InsideHook'; u='https://www.insidehook.com/feed'; ft=$SNKT }
  @{ d='sneakers'; n='HiConsumption'; u='https://hiconsumption.com/feed/'; ft=$SNKT }
  @{ d='sneakers'; n='Gear Patrol'; u='https://www.gearpatrol.com/feed/'; ft=$SNKT }
  @{ d='sneakers'; n='Outside'; u='https://www.outsideonline.com/feed/'; ft=$SNKT }
  @{ d='sneakers'; n='Men''s Health'; u='https://www.menshealth.com/rss/all.xml/'; ft=$SNKT }
  @{ d='sneakers'; n='Maxim'; u='https://www.maxim.com/feed/'; ft=$SNKT }
  @{ d='sneakers'; n='Boardroom'; u='https://boardroom.tv/feed/'; ft=$SNKT }
  @{ d='sneakers'; n='GQ'; u='https://www.gq.com/feed/rss'; ft=$SNKT }
  @{ d='sneakers'; n='GQ UK'; u='https://www.gq-magazine.co.uk/feed/rss'; ft=$SNKT }
  @{ d='sneakers'; n='Highsnobiety'; u='https://www.highsnobiety.com/feed/'; ft=$SNKT }
  @{ d='fragrance'; n='Persolaise'; u='https://persolaise.com/feed' }
  @{ d='fragrance'; n='Perfume Shrine'; u='https://perfumeshrine.blogspot.com/feeds/posts/default' }
  @{ d='fragrance'; n='The Black Narcissus'; u='https://theblacknarcissus.com/feed/' }
  @{ d='fragrance'; n='I Scent You A Day'; u='https://iscentyouaday.com/feed/' }
  @{ d='fragrance'; n='Perfumer & Flavorist'; u='https://www.perfumerflavorist.com/rss' }
  @{ d='fragrance'; n='Global Cosmetic Industry'; u='https://www.gcimagazine.com/rss'; ft=$FRAG }
  @{ d='fragrance'; n='Moodie Davitt Report'; u='https://www.moodiedavittreport.com/feed/'; ft=$FRAG }
  @{ d='fragrance'; n='NewBeauty'; u='https://www.newbeauty.com/feed/'; ft=$FRAG }
  @{ d='fragrance'; n='Hypebae'; u='https://hypebae.com/beauty/feed'; ft=$FRAG }
  @{ d='fragrance'; n='Who What Wear'; u='https://www.whowhatwear.com/rss'; ft=$FRAG }
  @{ d='fragrance'; n='GQ UK'; u='https://www.gq-magazine.co.uk/feed/rss'; ft=$FRAG }
  @{ d='fragrance'; n='Vogue India'; u='https://www.vogue.in/feed/rss'; ft=$FRAG }
  @{ d='fragrance'; n='Town & Country'; u='https://www.townandcountrymag.com/rss/all.xml/'; ft=$FRAG }
  @{ d='fragrance'; n='Cosmopolitan'; u='https://www.cosmopolitan.com/rss/all.xml/'; ft=$FRAG }
  @{ d='fragrance'; n='Women''s Health'; u='https://www.womenshealthmag.com/rss/all.xml/'; ft=$FRAG }
  @{ d='fragrance'; n='FashionBeans'; u='https://www.fashionbeans.com/feed/'; ft=$FRAG }
  @{ d='fragrance'; n='Refinery29'; u='https://www.refinery29.com/rss.xml'; ft=$FRAG }
  @{ d='fragrance'; n='Teen Vogue'; u='https://www.teenvogue.com/feed/rss'; ft=$FRAG }
  @{ d='fragrance'; n='ELLE UK'; u='https://www.elle.com/uk/rss/all.xml/'; ft=$FRAG }
  @{ d='fragrance'; n='Harper''s Bazaar UK'; u='https://www.harpersbazaar.com/uk/rss/all.xml/'; ft=$FRAG }
  @{ d='fragrance'; n='Bustle'; u='https://www.bustle.com/rss'; ft=$FRAG }
  @{ d='fragrance'; n='The Zoe Report'; u='https://www.thezoereport.com/rss'; ft=$FRAG }
  @{ d='watches'; n='Deployant'; u='https://deployant.com/feed/' }
  @{ d='watches'; n='Two Broke Watch Snobs'; u='https://twobrokewatchsnobs.com/feed/' }
  @{ d='watches'; n='Watch Collecting Lifestyle'; u='https://www.watchcollectinglifestyle.com/home?format=rss' }
  @{ d='watches'; n='Swisswatches Magazine'; u='https://swisswatches-magazine.com/feed/' }
  @{ d='watches'; n='G-Central'; u='https://www.g-central.com/feed/' }
  @{ d='watches'; n='WristReview'; u='https://wristreview.com/feed/' }
  @{ d='watches'; n='12&60'; u='https://12and60.com/feed/' }
  @{ d='watches'; n='WatchGecko'; u='https://www.watchgecko.com/blogs/magazine.atom' }
  @{ d='watches'; n='Teddy Baldassarre'; u='https://teddybaldassarre.com/blogs/watches.atom' }
  @{ d='watches'; n='Hypebeast'; u='https://hypebeast.com/feed'; ft=$WATT }
  @{ d='watches'; n='Highsnobiety'; u='https://www.highsnobiety.com/feed/'; ft=$WATT }
  @{ d='watches'; n='HiConsumption'; u='https://hiconsumption.com/feed/'; ft=$WATT }
  @{ d='watches'; n='InsideHook'; u='https://www.insidehook.com/feed'; ft=$WATT }
  @{ d='watches'; n='Cool Material'; u='https://coolmaterial.com/feed/'; ft=$WATT }
  @{ d='watches'; n='Men''s Health'; u='https://www.menshealth.com/rss/all.xml/'; ft=$WATT }
  @{ d='watches'; n='Town & Country'; u='https://www.townandcountrymag.com/rss/all.xml/'; ft=$WATT }
  @{ d='watches'; n='Maxim'; u='https://www.maxim.com/feed/'; ft=$WATT }
  @{ d='watches'; n='GQ UK'; u='https://www.gq-magazine.co.uk/feed/rss'; ft=$WATT }
  @{ d='screen'; n='The Hollywood Reporter'; u='https://www.hollywoodreporter.com/feed/' }
  @{ d='screen'; n='FirstShowing'; u='https://www.firstshowing.net/feed/' }
  @{ d='screen'; n='Dark Horizons'; u='https://www.darkhorizons.com/feed/' }
  @{ d='screen'; n='SuperHeroHype'; u='https://www.superherohype.com/feed' }
  @{ d='screen'; n='ComicBookMovie'; u='https://comicbookmovie.com/rss/' }
  @{ d='screen'; n='Bleeding Cool'; u='https://bleedingcool.com/feed/'; ft=$FILMT }
  @{ d='screen'; n='RogerEbert.com'; u='https://www.rogerebert.com/feed' }
  @{ d='screen'; n='The Guardian Film'; u='https://www.theguardian.com/film/rss' }
  @{ d='screen'; n='The Guardian TV'; u='https://www.theguardian.com/tv-and-radio/rss' }
  @{ d='screen'; n='BBC News'; u='https://feeds.bbci.co.uk/news/entertainment_and_arts/rss.xml'; ft=$FILMT }
  @{ d='screen'; n='Cinema Express'; u='https://www.cinemaexpress.com/feed' }
  @{ d='screen'; n='123telugu'; u='https://www.123telugu.com/feed'; ft=$FILMT }
  @{ d='screen'; n='Telugu360'; u='https://www.telugu360.com/feed/'; ft=$FILMT }
  @{ d='screen'; n='Bollywood Hungama'; u='https://www.bollywoodhungama.com/rss/news.xml' }
  @{ d='screen'; n='The Hindu'; u='https://www.thehindu.com/entertainment/movies/feeder/default.rss' }
  @{ d='screen'; n='Soompi'; u='https://www.soompi.com/feed'; ft='drama|film|movie|series|episode|premiere' }
  @{ d='screen'; n='Decider'; u='https://decider.com/feed/' }
  @{ d='screen'; n='TV Insider'; u='https://www.tvinsider.com/feed/' }
  @{ d='screen'; n='Dread Central'; u='https://www.dreadcentral.com/feed/' }
  @{ d='screen'; n='Awards Daily'; u='https://www.awardsdaily.com/feed/' }
  @{ d='screen'; n='Gold Derby'; u='https://www.goldderby.com/feed/' }
  @{ d='screen'; n='World of Reel'; u='https://www.worldofreel.com/blog?format=rss' }
  @{ d='screen'; n='The Film Stage'; u='https://thefilmstage.com/feed/' }
  @{ d='screen'; n='io9'; u='https://gizmodo.com/io9/feed' }
  @{ d='anime'; n='Anime Hunch'; u='https://animehunch.com/feed/' }
  @{ d='anime'; n='AnimeTV'; u='https://animetv-jp.net/feed/' }
  @{ d='anime'; n='Game Rant'; u='https://gamerant.com/feed/anime/' }
  @{ d='anime'; n='MangaThrill'; u='https://mangathrill.com/feed/' }
  @{ d='anime'; n='TheOASG'; u='https://www.theoasg.com/feed' }
  @{ d='anime'; n='SoraNews24'; u='https://soranews24.com/feed/'; ft=$ANIME }
  @{ d='anime'; n='Tokyo Weekender'; u='https://www.tokyoweekender.com/feed/'; ft=$ANIME }
  @{ d='anime'; n='But Why Tho?'; u='https://butwhytho.net/feed/'; ft=$ANIME }
  @{ d='anime'; n='Gematsu'; u='https://www.gematsu.com/feed'; ft=$ANIME }
  @{ d='anime'; n='FandomWire'; u='https://fandomwire.com/feed/'; ft=$ANIME }
  @{ d='anime'; n='AIPT'; u='https://aiptcomics.com/feed/'; ft=$ANIME }
  @{ d='anime'; n='ComicBook.com'; u='https://comicbook.com/feed/'; ft=$ANIME }
  @{ d='anime'; n='Bleeding Cool'; u='https://bleedingcool.com/feed/'; ft=$ANIME }
  @{ d='anime'; n='Cartoon Brew'; u='https://www.cartoonbrew.com/feed'; ft=$ANIME }
  @{ d='anime'; n='Animation World Network'; u='https://www.awn.com/news/rss.xml'; ft=$ANIME }
  @{ d='f1'; n='The Race'; u='https://www.the-race.com/rss/'; ft=$F1WORDS }
  @{ d='f1'; n='GrandPrix.com'; u='https://www.grandprix.com/rss.xml'; ft=$F1WORDS }
  @{ d='f1'; n='The Independent'; u='https://www.independent.co.uk/f1/rss' }
  @{ d='f1'; n='Daily Mail'; u='https://www.dailymail.co.uk/sport/formulaone/index.rss' }
  @{ d='f1'; n='FormulaRapida'; u='https://www.formularapida.net/en/feed/'; ft='\bF1\b|Formula (1|One)\b|Verstappen|Hamilton|Leclerc|Norris|Piastri|Russell|Alonso|Antonelli|Sainz|Albon' }
  @{ d='f1'; n='F1-Fansite'; u='https://www.f1-fansite.com/feed/' }
  @{ d='f1'; n='TheJudge13'; u='https://thejudge13.com/feed/'; ft=$F1WORDS }
  @{ d='f1'; n='Joe Saward'; u='https://joesaward.wordpress.com/feed/' }
  @{ d='f1'; n='Pit Debrief'; u='https://www.pitdebrief.com/feed/'; ft=$F1T }
  @{ d='f1'; n='Beyond the Flag'; u='https://beyondtheflag.com/feed/'; ft=$F1T }
  @{ d='f1'; n='Road & Track'; u='https://www.roadandtrack.com/rss/all.xml/'; ft=$F1T }
  @{ d='f1'; n='Car and Driver'; u='https://www.caranddriver.com/rss/all.xml/'; ft=$F1T }
  @{ d='f1'; n='Jalopnik'; u='https://jalopnik.com/rss'; ft=$F1T }
  # ---- official newsrooms (feeds) ----
  @{ d='ai'; n='NVIDIA Newsroom'; u='https://nvidianews.nvidia.com/releases.xml'; o=1; f='\bAI\b|artificial intelligence|model|LLM|agent|robot|generative|GPU|supercomput' }
  @{ d='ai'; n='Apple Newsroom'; u='https://www.apple.com/newsroom/rss-feed.rss'; o=1; f='\bAI\b|Apple Intelligence|Siri|machine learning|ChatGPT|Gemini' }
  @{ d='screen'; n='Apple Newsroom'; u='https://www.apple.com/newsroom/rss-feed.rss'; o=1; f='Apple TV|Apple Original|film|series|season|premiere|trailer' }
  @{ d='screen'; n='The Walt Disney Company'; u='https://thewaltdisneycompany.com/feed/'; o=1; f='film|movie|series|season|trailer|teaser|box office|premiere|Marvel|Pixar|Star Wars|Disney\+|Hulu|Avengers|animation' }
  # ---- round 3 news websites ----
  @{ d='ai'; n='SiliconANGLE'; u='https://siliconangle.com/category/ai/feed/' }
  @{ d='ai'; n='Unite.AI'; u='https://www.unite.ai/feed/' }
  @{ d='ai'; n='MarkTechPost'; u='https://www.marktechpost.com/feed/' }
  @{ d='ai'; n='AWS'; u='https://aws.amazon.com/blogs/machine-learning/feed/' }
  @{ d='ai'; n='Simon Willison'; u='https://simonwillison.net/atom/everything/' }
  @{ d='ai'; n='Gizmodo'; u='https://gizmodo.com/rss'; f='\bAI\b|artificial intelligence|OpenAI|ChatGPT|Gemini|Claude|Anthropic|LLM|chatbot' }
  @{ d='ai'; n='TechRadar'; u='https://www.techradar.com/feeds/articletype/news'; f='\bAI\b|artificial intelligence|OpenAI|ChatGPT|Gemini|Claude|Anthropic|Copilot|LLM|chatbot' }
  @{ d='fashion'; n='Vogue UK'; u='https://www.vogue.co.uk/feed/rss' }
  @{ d='fashion'; n='GQ UK'; u='https://www.gq-magazine.co.uk/feed/rss'; f='style|fashion|wear|watch|suit|shoe|sneaker|designer|outfit|brand|collection' }
  @{ d='fashion'; n='Glamour'; u='https://www.glamour.com/feed/rss'; f='fashion|style|outfit|dress|designer|runway|wear|bag|shoe|trend' }
  @{ d='fashion'; n='Refinery29'; u='https://www.refinery29.com/rss.xml'; f='fashion|style|outfit|dress|designer|runway|wear|bag|shoe|trend' }
  @{ d='fashion'; n='Teen Vogue'; u='https://www.teenvogue.com/feed/rss'; f='fashion|style|outfit|dress|designer|runway|wear|bag|shoe|trend' }
  @{ d='fashion'; n='FashionBeans'; u='https://www.fashionbeans.com/feed/' }
  @{ d='fashion'; n='Permanent Style'; u='https://www.permanentstyle.com/feed' }
  @{ d='fashion'; n='Hindustan Times'; u='https://www.hindustantimes.com/feeds/rss/lifestyle/fashion/rssfeed.xml' }
  @{ d='sneakers'; n='Sneaker Files'; u='https://www.sneakerfiles.com/feed/' }
  @{ d='sneakers'; n='Believe in the Run'; u='https://believeintherun.com/feed/' }
  @{ d='sneakers'; n="Runner's World"; u='https://www.runnersworld.com/rss/all.xml/'; f='shoe|sneaker|Nike|adidas|ASICS|Hoka|Brooks|Saucony|New Balance|\bOn\b' }
  @{ d='fragrance'; n='Perfume Posse'; u='https://perfumeposse.com/feed/' }
  @{ d='fragrance'; n='Australian Perfume Junkies'; u='https://australianperfumejunkies.com/feed/' }
  @{ d='fragrance'; n='Glamour'; u='https://www.glamour.com/feed/rss'; f=$FRAG }
  @{ d='fragrance'; n='Vogue UK'; u='https://www.vogue.co.uk/feed/rss'; f=$FRAG }
  @{ d='fragrance'; n="Men's Health"; u='https://www.menshealth.com/rss/all.xml/'; f=$FRAG }
  @{ d='watches'; n='Professional Watches'; u='https://professionalwatches.com/feed' }
  @{ d='watches'; n='GQ'; u='https://www.gq.com/feed/rss'; f='\bwatch(es)?\b|Rolex|Omega|Patek|Cartier|Tudor|Seiko|timepiece' }
  @{ d='watches'; n='Esquire'; u='https://www.esquire.com/rss/all.xml/'; f='\bwatch(es)?\b|Rolex|Omega|Patek|Cartier|Tudor|Seiko|timepiece' }
  @{ d='screen'; n='The Wrap'; u='https://www.thewrap.com/feed/' }
  @{ d='screen'; n='JoBlo'; u='https://www.joblo.com/feed/' }
  @{ d='screen'; n='ComingSoon'; u='https://www.comingsoon.net/feed' }
  @{ d='screen'; n='MovieWeb'; u='https://movieweb.com/feed/' }
  @{ d='screen'; n='CinemaBlend'; u='https://www.cinemablend.com/feeds/all' }
  @{ d='anime'; n='Animation Magazine'; u='https://www.animationmagazine.net/feed/'; f=$ANIME }
  @{ d='anime'; n='Sakuga Blog'; u='https://blog.sakugabooru.com/feed/' }
  @{ d='anime'; n='Dexerto'; u='https://www.dexerto.com/anime/feed/' }
  @{ d='anime'; n='MovieWeb'; u='https://movieweb.com/feed/'; f=$ANIME }
  @{ d='anime'; n='CinemaBlend'; u='https://www.cinemablend.com/feeds/all'; f=$ANIME }
  @{ d='f1'; n='The Guardian'; u='https://www.theguardian.com/sport/formulaone/rss' }
  @{ d='f1'; n='RacingNews365'; u='https://racingnews365.com/feed/news.xml' }
  @{ d='f1'; n='Speedcafe'; u='https://www.speedcafe.com/category/f1/feed/' }
  @{ d='f1'; n='EssentiallySports'; u='https://www.essentiallysports.com/category/f1/feed/' }
)
# stories from general feeds that belong to another desk too
$ROUTE = [ordered]@{
  fragrance = '\b(fragrances?|perfumes?|parfums?|colognes?|eau de)\b'
  watches   = '\b(rolex|omega|patek|audemars|tag heuer|cartier tank|grand seiko|wristwatch|timepiece|chronograph)\b'
  sneakers  = '\b(sneakers?|air jordan|jordan \d|dunk|yeezy|air max|new balance \d|samba|asics gel)\b'
  anime     = '\b(anime|manga|crunchyroll|studio ghibli|ghibli|one piece|demon slayer|jujutsu kaisen|naruto|dragon ball|attack on titan|chainsaw man|solo leveling)\b'
}
$YT = @(
  @{ d='ai'; n='OpenAI'; id='UCXZCJLdBC09xxGZ6gcdrc6A' }
  @{ d='ai'; n='Google DeepMind'; id='UCP7jMXSY2xbc3KCAE0MHQ-A' }
  @{ d='ai'; n='Anthropic'; id='UCrDwWp7EBBv4NwvScIpBDOA' }
  @{ d='ai'; n='The Verge'; id='UCddiUEpeqJcYeBxX1IVBKvQ'; f='\bAI\b|GPT|Gemini|Claude|model|robot|chip|OpenAI|agent' }
  @{ d='ai'; n='Matt Wolfe'; id='UChpleBmo18P08aKCIgti38g' }
  @{ d='ai'; n='Two Minute Papers'; id='UCbfYPyITQ-7l4upoX8nvctg' }
  @{ d='ai'; n='AI Explained'; id='UCNJ1Ymd5yFuUPtn21xtRbbw' }
  @{ d='ai'; n='MattVidPro'; id='UC5Wz4fFacYuON6IKbhSa7Zw' }
  @{ d='fashion'; n='Dior'; id='UC6xD-jKli-_qIYXDTsNv4dw' }
  @{ d='fashion'; n='CHANEL'; id='UCclHSnngVTZK7LEOQAzcg1w' }
  @{ d='fashion'; n='Louis Vuitton'; id='UC5q0PIKGr2lGOsiT14AlEYg' }
  @{ d='fashion'; n='Gucci'; id='UCo6fjlKg6GuCmEMeqYbGJng' }
  @{ d='fashion'; n='Prada'; id='UCyKqxNOVX6e1kBKB23g8r6g' }
  @{ d='fashion'; n='Balenciaga'; id='UC08-C3TjnbKb6MPnfJd3IVQ' }
  @{ d='fashion'; n='Burberry'; id='UCw7aeTxfJ4aP8REx8SMZQxQ' }
  @{ d='fashion'; n='Versace'; id='UCrx5pVziMo1qzF8isicR5SQ' }
  @{ d='fashion'; n='Vogue'; id='UCRXiA3h1no_PFkb1JCP0yMA' }
  @{ d='sneakers'; n='Nike'; id='UCUFgkRb0ZHc4Rpq15VRCICA' }
  @{ d='sneakers'; n='adidas'; id='UCuLUOxd7ezJ8c6NSLBNRRfg' }
  @{ d='sneakers'; n='New Balance'; id='UC1CzgJDVIX-vk2hQzeubT7A' }
  @{ d='sneakers'; n='Hypebeast'; id='UCmd52DyhaO4E1Cvy4RrHuew' }
  @{ d='sneakers'; n='Highsnobiety'; id='UCNe161YMUykW264kFe5PWxA' }
  @{ d='fragrance'; n='Jeremy Fragrance'; id='UCzKrJ5NSA9o7RHYRG12kHZw' }
  @{ d='fragrance'; n='Demi Rawling'; id='UC88iYYngvMLb_3obJKMCI3w' }
  @{ d='fragrance'; n='The Perfume Guy'; id='UCFarEEFsV90-pvUU0XdUdgQ' }
  @{ d='fragrance'; n='Redolessence'; id='UCuSy0Z5UwvkMQ7lXRbUdOnQ' }
  @{ d='fragrance'; n='Gents Scents'; id='UC9IImcLkUdmURWtQhxu8VwQ' }
  @{ d='fragrance'; n='Parfums de Marly'; id='UCGw60v_-iDp8gK6FNrP66uQ' }
  @{ d='fragrance'; n='Maison Francis Kurkdjian'; id='UCTj44UFzFZXrvFhY_N84xRA' }
  @{ d='fragrance'; n='Jo Malone London'; id='UCWMSJ5L5Zvkr9JfflU4JMUA' }
  @{ d='fragrance'; n='Guerlain'; id='UCeHcEArSCMt-0vB47KaahQQ' }
  @{ d='fragrance'; n='Tom Ford Beauty'; id='UCi7nMpXuCXT_SUOOE6Yy2ag' }
  @{ d='fragrance'; n='Lattafa'; id='UC04itXm1W5_mV0wammtZ3ww' }
  @{ d='watches'; n='Hodinkee'; id='UCZnVGL3UzxeC1LMrJGcI0Cg' }
  @{ d='watches'; n='Teddy Baldassarre'; id='UCLGp7H4XuzA9TLJ0L4PUx8w' }
  @{ d='watches'; n='Watchfinder'; id='UCLaoR2K7Dsa_KUK-DVpdZZA' }
  @{ d='watches'; n='Rolex'; id='UClJXNsEKylFoB4ae6tZ9z5Q' }
  @{ d='watches'; n='OMEGA'; id='UCF0mZ8eOx3ie5yCErYRoT5A' }
  @{ d='watches'; n='Cartier'; id='UCu16y62LPCwTknfV5_7Zalg' }
  @{ d='watches'; n='TUDOR'; id='UCKbir32FH17L-yPJro_UmxQ' }
  @{ d='screen'; n='Netflix'; id='UCWOA1ZGywLbqmigxE4Qlvuw' }
  @{ d='screen'; n='Netflix India'; id='UCZSNzBgFub_WWil6TOTYwAg' }
  @{ d='screen'; n='Prime Video'; id='UCQJWtTnAHhEG5w4uN0udnUQ' }
  @{ d='screen'; n='Prime Video India'; id='UC4zWG9LccdWGUlF77LZ8toA' }
  @{ d='screen'; n='HBO Max'; id='UCx-KWLTKlB83hDI6UKECtJQ' }
  @{ d='screen'; n='Disney+'; id='UCIrgJInjLS2BhlHOMDW7v0g' }
  @{ d='screen'; n='Apple TV'; id='UC1Myj674wRVXB9I4c6Hm5zA' }
  @{ d='screen'; n='Marvel'; id='UCvC4D8onUfXzvjTOM-dBfEA' }
  @{ d='screen'; n='Warner Bros.'; id='UCjmJDM5pRKbUlVIzDYYWb6g' }
  @{ d='screen'; n='Universal Pictures'; id='UCq0OueAsdxH6b8nyAspwViw' }
  @{ d='screen'; n='Sony Pictures'; id='UCz97F7dMxBNOfGYu3rx8aCw' }
  @{ d='screen'; n='A24'; id='UCuPivVjnfNo4mb3Oog_frZg' }
  @{ d='screen'; n='Rotten Tomatoes Trailers'; id='UCi8e0iOVk1fEOogdfu4YgfA' }
  @{ d='anime'; n='Crunchyroll'; id='UC6pGDc4bFGD1_36IKv3FnYg' }
  @{ d='anime'; n='Netflix Anime'; id='UCBSs9x2KzSLhyyA9IKyt4YA' }
  @{ d='anime'; n='TOHO animation'; id='UC14Yc2Qv92DMuyNRlHvpo2Q' }
  @{ d='anime'; n='Aniplex USA'; id='UCDb0peSmF5rLX7BvuTcJfCw' }
  @{ d='anime'; n='Muse Asia'; id='UCGbshtvS9t-8CW11W7TooQg' }
  @{ d='f1'; n='FORMULA 1'; id='UCB_qr75-ydFVKSF9Dmo6izg' }
  @{ d='f1'; n='Sky Sports F1'; id='UC3kxJQ9RfaS5CKeYbbFMi4Q' }
  @{ d='f1'; n='Oracle Red Bull Racing'; id='UCQIyqMWCdx1GBvbw_Yi6lEA' }
  @{ d='f1'; n='Chain Bear'; id='UC7u-Dg0jb7g9s7XjmtJrtpg' }
  @{ d='f1'; n='Driver61'; id='UCtbLA0YM6EpwUQhFUyPQU9Q'; f='\bF1\b|Formula 1|Formula One|Grand Prix' }
  # ---- more channels for every section ----
  @{ d='ai'; n='NVIDIA'; id='UCHuiy8bXnmK5nisYHUd1J5g' }
  @{ d='ai'; n='Google'; id='UCK8sQmJBp8GCxrOtXWBpyEA'; f='\bAI\b|GPT|Gemini|Claude|Copilot|LLM|agent|model|robot|DeepMind|neural|machine learning' }
  @{ d='ai'; n='Microsoft'; id='UCFtEEv80fQVKkD4h1PF-Xqw'; f='\bAI\b|GPT|Gemini|Claude|Copilot|LLM|agent|model|robot|DeepMind|neural|machine learning' }
  @{ d='ai'; n='Meta AI'; id='UCh6InhosKmD_Fofs9XJdz6Q' }
  @{ d='ai'; n='Hugging Face'; id='UCHlNU7kIZhRgSbhHvFoy72w' }
  @{ d='ai'; n='Fireship'; id='UCsBjURrPoezykLs9EqgamOA'; f='\bAI\b|GPT|Gemini|Claude|Copilot|LLM|agent|model|robot|DeepMind|neural|machine learning' }
  @{ d='ai'; n='ColdFusion'; id='UC4QZ_LsYcvcq7qOsOhpAX4A'; f='\bAI\b|GPT|Gemini|Claude|Copilot|LLM|agent|model|robot|DeepMind|neural|machine learning' }
  @{ d='ai'; n='TheAIGRID'; id='UCbY9xX3_jW5c2fjlZVBI4cg' }
  @{ d='ai'; n='Matthew Berman'; id='UCawZsQWqfGSbCI5yjkdVkTA' }
  @{ d='ai'; n='Wes Roth'; id='UCqcbQf6yw5KzRoDDcZ_wBSw' }
  @{ d='ai'; n='bycloud'; id='UCgfe2ooZD3VJPB6aJAnuQng' }
  @{ d='ai'; n='sentdex'; id='UCfzlCWGWYyIQ0aLC5w48gBQ' }
  @{ d='ai'; n='All About AI'; id='UCR9j1jqqB5Rse69wjUnbYwA' }
  @{ d='ai'; n='David Ondrej'; id='UCPGrgwfbkjTIgPoOh2q1BAg' }
  @{ d='ai'; n='Y Combinator'; id='UCcefcZRL2oaA_uBNeo5UOWg'; f='\bAI\b|GPT|Gemini|Claude|Copilot|LLM|agent|model|robot|DeepMind|neural|machine learning' }
  @{ d='fashion'; n='Hermès'; id='UCmFOnqrNg-YHLXfdB3GexBg' }
  @{ d='fashion'; n='Fendi'; id='UC7UUIS022jLrmdj3ktB0zpA' }
  @{ d='fashion'; n='Valentino'; id='UCEVPnj90D28Z4KDYQ2tLzqw' }
  @{ d='fashion'; n='LOEWE'; id='UCIkFEXV_zvjOlmOcKEHW_hg' }
  @{ d='fashion'; n='Miu Miu'; id='UCm1E_-vk6Y0e_frZZRIavtw' }
  @{ d='fashion'; n='Bottega Veneta'; id='UCxBbMh9D8lGSfF8tIY2J-SQ' }
  @{ d='fashion'; n='Moncler'; id='UCDxC3docO5KxmmTG5txBDbA' }
  @{ d='fashion'; n='Ralph Lauren'; id='UCWpf8dFplG_k7HTTQBVllsA' }
  @{ d='fashion'; n='ZARA'; id='UCa8RD6FJLllG4nBskvhOGZw' }
  @{ d='fashion'; n='WWD'; id='UCZyQcFvEE8VWNheDYyAHUzg' }
  @{ d='fashion'; n='Vogue India'; id='UCh29s-RNWI6z63670hUv71Q' }
  @{ d='fashion'; n="Harper's Bazaar"; id='UCzsF1ghKHeif7AmTNlRYAzQ' }
  @{ d='fashion'; n='ELLE'; id='UCV8Do0nwSrYP7lwPBS4LWpw' }
  @{ d='sneakers'; n='Jordan'; id='UCqnGgTN0ajGp0LaoKkyxAxA' }
  @{ d='sneakers'; n='PUMA'; id='UCZq427EjGqUbV6pZIjEKkgg' }
  @{ d='sneakers'; n='Converse'; id='UCfigptVgX1LGgUKZkQ2BZMQ' }
  @{ d='sneakers'; n='Vans'; id='UCnJ0mt5Cgx4ER_LhTijG_4A' }
  @{ d='sneakers'; n='Reebok'; id='UCLhK4_HF-LEtBC71LYL2Z4g' }
  @{ d='sneakers'; n='StockX'; id='UC8i2VloWFKMugidh9rCUAoA' }
  @{ d='sneakers'; n='WearTesters'; id='UCUAzh982ZbDziKIL8MxGmVA' }
  @{ d='sneakers'; n='Complex'; id='UCE_--R1P5-kfBzHTca0dsnw'; f='sneaker|kicks|shoe|Jordan|Nike|adidas|Yeezy|New Balance|Sneaker Shopping' }
  @{ d='fragrance'; n='Creed'; id='UCP-tFf_VMQzhyeKMONL1KvQ' }
  @{ d='fragrance'; n='Xerjoff'; id='UCDH1QBrumMg8FCgBOIo0SIA' }
  @{ d='fragrance'; n='Initio'; id='UCDDYNMcESBLw0bi8b8gw3Zw' }
  @{ d='fragrance'; n='Armani beauty'; id='UCvhFrIsIyxsEqJY62y3DTKA'; f='fragrance|perfume|parfum|cologne|scent|Acqua di Gi|Code|Stronger With You|My Way|\bSi\b|eau de' }
  @{ d='fragrance'; n='FragranceKnowledge'; id='UCzH0Tal9pApj-F6KSGZHo4Q' }
  @{ d='watches'; n='Audemars Piguet'; id='UCuCNy9Ct3IINVi3LNMpMPYg' }
  @{ d='watches'; n='TAG Heuer'; id='UC-Qw-apJGylZ6g3BWn0GyWQ' }
  @{ d='watches'; n='Breitling'; id='UCfcsSUASXXTmMeKvUjrDGGg' }
  @{ d='watches'; n='IWC'; id='UCBVDEFcFdEGmad3oOIaKFGA' }
  @{ d='watches'; n='Jaeger-LeCoultre'; id='UCWURhzKt-_FjZ9XSMPWJrhA' }
  @{ d='watches'; n='Vacheron Constantin'; id='UCBmS9CL1sxoPcxKJ-2HL_lg' }
  @{ d='watches'; n='Hublot'; id='UCFnJCBumZ6y7lVOFTh8QpIw' }
  @{ d='watches'; n='Nico Leonard'; id='UCXPXfAAo-yV6Y-0PZecwBLw' }
  @{ d='watches'; n='Bark and Jack'; id='UCvIIb5YF8sUnm1D62jCvVVw' }
  @{ d='watches'; n='Time+Tide'; id='UCiFuEiM9ykfiJpzd6mW6ZlA' }
  @{ d='watches'; n='Just One More Watch'; id='UCzllztCuniR_83Fwuz70xcg' }
  @{ d='screen'; n='Paramount Pictures'; id='UCF9imwPMSGz4Vq1NiTWCC7g' }
  @{ d='screen'; n='20th Century Studios'; id='UC2-BeLxzUBSs0uSrmzWhJuQ' }
  @{ d='screen'; n='Disney'; id='UC_5niPa-d35gg88HaS7RrIw' }
  @{ d='screen'; n='Pixar'; id='UC_IRYSp4auq7hKLvziWVH6w' }
  @{ d='screen'; n='Lionsgate'; id='UCJ6nMHaJPZvsJ-HmUmj1SeA' }
  @{ d='screen'; n='DC'; id='UCiifkYAs_bq1pt_zbNAzYGg' }
  @{ d='screen'; n='Star Wars'; id='UCZGYJFUizSax-yElQaFDp5Q' }
  @{ d='screen'; n='Hulu'; id='UCE5mQnNl8Q4H2qcv4ikaXeA' }
  @{ d='screen'; n='IGN'; id='UCKy1dAqELo0zrOtPkf0eTMw'; f='trailer|teaser|movie|film|series|season|episode|Netflix|Marvel|review' }
  @{ d='screen'; n='JioHotstar'; id='UC0PTktRYpZXb6On0_zFKWIg' }
  @{ d='screen'; n='Sony LIV'; id='UCOQNJjhXwvAScuELTT_i7cQ' }
  @{ d='screen'; n='ZEE5'; id='UCXOgAl4w-FQero1ERbGHpXQ' }
  @{ d='screen'; n='YRF'; id='UCbTLwN10NoCU4WDzLf1JMOA' }
  @{ d='screen'; n='Dharma Productions'; id='UCKQKIY2YlI4L5QVg7hhfjrQ' }
  @{ d='screen'; n='Red Chillies Entertainment'; id='UCjJKg01HAP01xCLVhDmnLhw' }
  @{ d='anime'; n='Ani-One Asia'; id='UC0wNSTMWIL3qaorLx0jie6A' }
  @{ d='anime'; n='SHONEN JUMP'; id='UC47AYUs8AVU1QsT5LhpXjaw' }
  @{ d='anime'; n='Anime News Network'; id='UCZYShIzcvrEBXqqjqYfMAsA' }
  @{ d='anime'; n='KADOKAWAanime'; id='UCY5fcqgSrQItPAX_Z5Frmwg' }
  @{ d='anime'; n='VIZ Media'; id='UCV1da9peoqEwqr45bpTJsbQ' }
  @{ d='anime'; n='GUNDAM CHANNEL'; id='UCejtUitnpnf8Be-v5NuDSLw' }
  @{ d='anime'; n='Toei Animation'; id='UCQYYekTKCb1y12sas08T6gQ' }
  @{ d='anime'; n="Mother's Basement"; id='UCBs2Y3i14e1NWQxOGliatmg' }
  @{ d='f1'; n='Mercedes-AMG F1'; id='UC7_VGkwCoKfqh1eZEkzey3A' }
  @{ d='f1'; n='Aston Martin F1'; id='UC8pLH6_Dz4QwKYE-dtcaxeg' }
  @{ d='f1'; n='Haas F1 Team'; id='UCaGImPpcZdJ_8Iu20lCbHHw' }
  @{ d='f1'; n='Racing Bulls'; id='UCU56G7ZKkB7xkua6EhMz5dg' }
  @{ d='f1'; n='BWT Alpine F1'; id='UC-GGj2kuWcNg5tYIpSs3Cxg' }
  @{ d='f1'; n='Peter Windsor'; id='UCPwy2q7BNjdLYu1kM_OEJVw' }
  # ---- round 3 channels ----
  @{ d='ai'; n='AI Jason'; id='UCrXSVX9a1mj8l0CMLwKgMVw' }
  @{ d='ai'; n='IBM Technology'; id='UCKWaEZ-_VweaEx1j62do_vQ'; f='\bAI\b|GPT|Gemini|Claude|Copilot|LLM|agent|model|robot|DeepMind|neural|machine learning' }
  @{ d='ai'; n='IndyDevDan'; id='UC_x36zCEGilGpB1m-V4gmjg' }
  @{ d='ai'; n='WorldofAI'; id='UC2WmuBuFq6gL08QYG-JjXKw' }
  @{ d='ai'; n='Krish Naik'; id='UCNU_lfiiWBdtULKOw6X0Dig' }
  @{ d='ai'; n='Machine Learning Street Talk'; id='UCMLtBahI5DMrt0NPvDSoIRQ' }
  @{ d='ai'; n='Marques Brownlee'; id='UCBJycsmduvYEL83R_U4JriQ'; f='\bAI\b|GPT|Gemini|Claude|Copilot|LLM|agent|model|robot|DeepMind|neural|machine learning' }
  @{ d='ai'; n='AI Search'; id='UCIgnGlGkVRhd4qNFcEwLL4A' }
  @{ d='ai'; n='Dwarkesh Patel'; id='UCXl4i9dYBrFOabk0xGmbkRA' }
  @{ d='fashion'; n='alpha m.'; id='UC1KbedtKa3d5dleFR6OjQMg' }
  @{ d='fashion'; n='Balmain'; id='UCB9eJ05Qv9wbwCDeUg6yBEQ' }
  @{ d='fashion'; n='Calvin Klein'; id='UCuf6cvFcYdpHZ_EjSIcBZlg' }
  @{ d='fashion'; n='Celine'; id='UCp28L5GnKYqJVqKFvZZX_Bg' }
  @{ d='fashion'; n='Coach'; id='UC0Ecp-GtoM5xxRC4hvSLirg' }
  @{ d='fashion'; n='Givenchy'; id='UCDar1-tn9nINSONi2P1MlBw' }
  @{ d='fashion'; n="Harper's Bazaar India"; id='UCeUSGX1vk7epdNZWDaXcqsQ' }
  @{ d='fashion'; n='KENZO'; id='UC4-47F1ofGOcSDUJhO71MYg' }
  @{ d='fashion'; n='Maison Margiela'; id='UCOKkerman2d_SmGj8P4_JEw' }
  @{ d='fashion'; n='Manish Malhotra'; id='UCiisF6eyXRtf6cmENCokijQ' }
  @{ d='fashion'; n='Michael Kors'; id='UCWZTQLvNSm92fZPnjVGFRIA' }
  @{ d='fashion'; n='Real Men Real Style'; id='UCmRfQHc3U4fV1-i8Ry1HmtA' }
  @{ d='fashion'; n='Stone Island'; id='UCJF7HLq9VuhWroH4qJUZuQQ' }
  @{ d='fashion'; n='Sabyasachi'; id='UCk_vQ510vdXqlccfgYG90uA' }
  @{ d='sneakers'; n='Kith'; id='UCKXG0Dsmc-iKH22wXfObffg' }
  @{ d='fragrance'; n='Carolina Herrera'; id='UCIROa9suLJkWQLGxFvrYR7w'; f='fragrance|perfume|parfum|scent|Good Girl|212|Bad Boy|eau de' }
  @{ d='fragrance'; n='Diptyque'; id='UC1c5lF_ci_vnvaBkrqwntwQ' }
  @{ d='fragrance'; n='Le Labo'; id='UCmBXTu2AYYkXB-GjCz0jX_w' }
  @{ d='fragrance'; n='Montblanc'; id='UC9us3wuXgv27kz4XtHkhnog'; f='fragrance|perfume|parfum|scent|Explorer|Legend|eau de' }
  @{ d='fragrance'; n='YSL Beauty'; id='UC2MhJT_Xogab9QMFNs2i99g'; f='fragrance|perfume|parfum|scent|Libre|MYSLF|\bY\b|Black Opium|eau de' }
  @{ d='fragrance'; n='TLTG Reviews'; id='UCmYZrY_MVZy5Iiwlua029kg' }
  @{ d='fragrance'; n='The Fragrance King'; id='UCHJiw4leDdypiVw2DSIQjfA' }
  @{ d='watches'; n='A. Lange & Söhne'; id='UCb7_Wbz0x2Di-F72S9dAmEg' }
  @{ d='watches'; n='Blancpain'; id='UCswgLHNFyYQlYLfkU_wyqog' }
  @{ d='watches'; n='Chopard'; id='UCYhPvP05AnOEPcsjIVqle0A'; f='watch|Alpine Eagle|L\.U\.C|Mille Miglia|Happy Sport|chronograph|timepiece' }
  @{ d='watches'; n='Hamilton'; id='UCNBC0extnKPDn7goMgbosng' }
  @{ d='watches'; n='Oris'; id='UCA5F7tnpT49TznKAuxEAbmA' }
  @{ d='watches'; n='Patek Philippe'; id='UCtfqExJe0dAgco3r6uX522w' }
  @{ d='watches'; n='The Time Teller'; id='UCugWBGRcE8hx8ve527uHcfw' }
  @{ d='watches'; n='TISSOT'; id='UCpoQfIV1VK8GhAg_6QFr0xg' }
  @{ d='watches'; n='Wristwatch Revival'; id='UCD80T1s2Za4K682CQDGwEKQ' }
  @{ d='watches'; n='Zenith'; id='UChLXASBBKrwWY90QeaIBFew' }
  @{ d='screen'; n='Bollywood Hungama'; id='UCzR7770PbrKcG9OYGzBep9w' }
  @{ d='screen'; n='Focus Features'; id='UCU4SM3j_9TNWaSu8KdGV50g' }
  @{ d='screen'; n='Hombale Films'; id='UCarJoVXH0T2pdtcHBu9J8Bw' }
  @{ d='screen'; n='KinoCheck'; id='UCOL10n-as9dXO2qtjjFUQbQ' }
  @{ d='screen'; n='NEON'; id='UCpy5dRhZd-JbZP4NsrnLt1w' }
  @{ d='screen'; n='Paramount+'; id='UCrRttZIypNTA1Mrfwo745Sg' }
  @{ d='screen'; n='Peacock'; id='UCPgMAS8woHJ_o_OZdTR7kcQ' }
  @{ d='screen'; n='PINKVILLA'; id='UCkJZQddO3XTCdcLjN019FjA' }
  @{ d='screen'; n='T-Series'; id='UCq-Fj5jknLsUf-MWSy4_brA'; f='trailer|teaser' }
  @{ d='screen'; n='Warner Bros. Entertainment'; id='UCgKkNPU2Ib7_TcyAl8M2S-w' }
  @{ d='anime'; n='AnimeUproar'; id='UCOsAfA06zghgALnXPp4VbGA' }
  @{ d='anime'; n='Aniplex (Japan)'; id='UC14QT5j2nQI8lKBCGtrrBQA' }
  @{ d='anime'; n='Trash Taste'; id='UCcmxOGYGF51T1XsqQLewGtQ' }
  @{ d='f1'; n='McLaren'; id='UC8dxVgZl9u5HeCOXnosCtuQ' }
  @{ d='f1'; n='Ferrari'; id='UCd8iY-kEHtaB8qt8MH--zGw'; f=$F1WORDS }
  @{ d='f1'; n='F1 Academy'; id='UCNtiHO5dvgowvZScesaKUqA' }
  # ---- world news, and mysteries, history and science ----
  @{ d='world'; n='ABC News'; id='UCBi2mrWuNuyYy4gbM6fU18Q' }
  @{ d='world'; n='ABC News Australia'; id='UCVgO39Bk5sMo66-6o6Spn6Q' }
  @{ d='world'; n='Al Jazeera English'; id='UCNye-wNBqNL5ZzHSJj3l8Bg' }
  @{ d='world'; n='Associated Press'; id='UC52X5wxOL_s5yw0dQk7NtgA' }
  @{ d='world'; n='BBC News'; id='UC16niRr50-MSBwiO3YDb3RA' }
  @{ d='world'; n='CBS News'; id='UC8p1vwvWtl6T73JiExfWs1g' }
  @{ d='world'; n='Channel 4 News'; id='UCTrQ7HXWRRxr7OsOtodr2_w' }
  @{ d='world'; n='CNA Insider'; id='UC_Lnb8ZHqqgLbp-7hltuT9w' }
  @{ d='world'; n='CNN'; id='UCupvZG-5ko_eiXAupbDfxWw' }
  @{ d='world'; n='DW News'; id='UCknLrEdhRCp1aegoMqRaCZg' }
  @{ d='world'; n='euronews'; id='UCSrZ3UV4jOidv8ppoVuvW9Q' }
  @{ d='world'; n='Guardian News'; id='UCIRYBXDze5krPDzAEOxFGVA' }
  @{ d='world'; n='The Indian Express'; id='UCJEDFSxHHOW1PpBccdSxOTA' }
  @{ d='world'; n='India Today'; id='UCYPvAwZP8pZhSMW8qs7cVCw' }
  @{ d='world'; n='NBC News'; id='UCeY0bbntWzzVIaj2z3QigXg' }
  @{ d='world'; n='NDTV'; id='UCZFMm1mMw0F81Z37aaEzTUA' }
  @{ d='world'; n='PBS NewsHour'; id='UC6ZFN9Tx6xh-skXCuRHCDpQ' }
  @{ d='world'; n='Reuters'; id='UChqUTb7kYRX8-EiaN3XFrSQ' }
  @{ d='world'; n='Sky News'; id='UCoMdktPbSTixAyNGwb-UYkQ' }
  @{ d='world'; n='ThePrint'; id='UCuyRsHZILrU7ZDIAbGASHdA' }
  @{ d='world'; n='VICE News'; id='UCZaT_X_mc0BI-djXOlfhqWQ' }
  @{ d='world'; n='WION'; id='UC_gUM8rL-Lrg6O3adPW9K1g' }
  @{ d='unknown'; n='Astrum'; id='UC-9b7aDP6ZN0coj9-xFnrtw' }
  @{ d='unknown'; n='EVNautilus'; id='UC1KOOWHthbQVXH2kZue3_xA' }
  @{ d='unknown'; n='Fascinating Horror'; id='UCFXad0mx4WxY1fXdbvtg0CQ' }
  @{ d='unknown'; n='HISTORY'; id='UC9MAhZQQd9egwWCxrwSIsJQ' }
  @{ d='unknown'; n='History Hit'; id='UCZwU2G-KVl-P-O-B35chZOQ' }
  @{ d='unknown'; n='Kurzgesagt'; id='UCsXVk37bltHxD1rDPwtNM8Q' }
  @{ d='unknown'; n='LEMMiNO'; id='UCRcgy6GzDeccI7dkbbBna3Q' }
  @{ d='unknown'; n='MBARI'; id='UCFXww6CrLAHhyZQCDnJ2g2A' }
  @{ d='unknown'; n='NASA'; id='UCLA_DiR1FfKNvjuUpBHmylQ' }
  @{ d='unknown'; n='National Geographic'; id='UCpVm7bg6pXKo1Pr6k5kxG9A' }
  @{ d='unknown'; n='New Scientist'; id='UCt5OA3LingpZBeEyPYmputQ' }
  @{ d='unknown'; n='OceanX'; id='UC3_H98ZINzMGlNOT_jg1HDw' }
  @{ d='unknown'; n='PBS Space Time'; id='UC7_gcs09iThXybpVgjHZ_7g' }
  @{ d='unknown'; n='SciShow'; id='UCZYTClx2T1of7BRZ86-8fow' }
  @{ d='unknown'; n='The Why Files'; id='UCIFk2uvCNcEmZ77g0ESKLcQ' }
  @{ d='unknown'; n='Thoughty2'; id='UCRlICXvO4XR4HMeEB9JjDlA' }
  @{ d='unknown'; n='Timeline'; id='UC88lvyJe7aHZmcvzvubDFRg' }
  @{ d='unknown'; n='Veritasium'; id='UCHnyfMqiRRG1u-2MsSQLbXA' }
  # ---- round 4: tested on GitHub before adding ----
  @{ d='ai'; n='Lex Clips'; id='UCJIfeSCssxSC_Dhc5s7woww'; f=$AIT }
  @{ d='ai'; n='No Priors'; id='UCSI7h9hydQ40K5MJHnCrQvw' }
  @{ d='ai'; n='Latent Space'; id='UCxBcwypKK-W3GHd_RZ9FZrQ' }
  @{ d='ai'; n='DeepLearningAI'; id='UCcIXc5mJsHVYTZR1maL5l9w' }
  @{ d='ai'; n='Stanford Online'; id='UCBa5G_ESCn8Yd4vw5U-gIcg'; f=$AIT }
  @{ d='ai'; n='Tina Huang'; id='UC2UXDak6o7rBm23k3Vv5dww' }
  @{ d='ai'; n='NetworkChuck'; id='UC9x0AN7BWHpCDHSm9NiJFJQ'; f=$AIT }
  @{ d='ai'; n='AssemblyAI'; id='UCtatfZMf-8EkIwASXM4ts0A' }
  @{ d='ai'; n='Cognitive Revolution'; id='UCjNRVMBVI30Sak_p6HRWhIA' }
  @{ d='ai'; n='CNET'; id='UCOmcA3f_RrH6b9NmcNa4tdg'; f=$AIT }
  @{ d='ai'; n='Engadget'; id='UC-6OW5aJYBFM33zXQlBKPNA'; f=$AIT }
  @{ d='ai'; n='TechLinked'; id='UCeeFfhMcJa1kjtfZAGskOCA' }
  @{ d='ai'; n='Runway'; id='UCUBqu_z5uP0AZhYtuyFZB3g' }
  @{ d='ai'; n='LangChain'; id='UCC-lyoTfSrcJzA1ab3APAgw' }
  @{ d='ai'; n='1littlecoder'; id='UCpV_X0VrL8-jg3t6wYGS-1g' }
  @{ d='ai'; n='Sam Witteveen'; id='UC55ODQSvARtgSyc8ThfiepQ' }
  @{ d='ai'; n='Cole Medin'; id='UCMwVTLZIRRUyyVrkjDpn4pA' }
  @{ d='ai'; n='Nate B Jones'; id='UC0C-17n9iuUQPylguM1d-lQ' }
  @{ d='ai'; n='StatQuest'; id='UCtYLUTtgS3k1Fg4y5tAhLbw' }
  @{ d='fashion'; n='GQ India'; id='UCkxP6nWL35Yq6QEjiwWBITw' }
  @{ d='fashion'; n='Vogue Japan'; id='UCn1qbwd476aiRH9d8RT5D0Q' }
  @{ d='fashion'; n='The Business of Fashion'; id='UCe1qICvWRDbdH7-Fixvj7Bg' }
  @{ d='fashion'; n='Fashion Channel'; id='UCepVy23t8l-CEaASZzfo9Jg' }
  @{ d='fashion'; n='HauteLeMode'; id='UCoEj4uRzynPXEEegNqMnJVw' }
  @{ d='fashion'; n='Bliss Foster'; id='UC1OR9yjgsvoFK3xxhCs-19Q' }
  @{ d='fashion'; n='Tim Dessaint'; id='UCfJrdVVcWZMHLC--a4ovLLQ' }
  @{ d='fashion'; n='Fashion Roadman'; id='UCVmPyrwjL0wepDhmvgzlOcA' }
  @{ d='fashion'; n='Armani'; id='UCkU7qfV3iD-oxB7CGVWUsdg' }
  @{ d='fashion'; n='Dolce&Gabbana'; id='UCnsNsFAFPvFwpbaHJf2JtCQ' }
  @{ d='fashion'; n='Zegna'; id='UCj-b8RXOIM978XQaP35XQEQ' }
  @{ d='fashion'; n='Ferragamo'; id='UCVDltIrs1_uH1RCDLckmJog' }
  @{ d='fashion'; n='McQueen'; id='UCw5QfJ2YiUmCUM9lZPlXxhw' }
  @{ d='fashion'; n='Lacoste'; id='UC7GZQ5TXd2OtOe4CWdJ2F-w' }
  @{ d='fashion'; n='UNIQLO'; id='UCvm-1tfv4nk4dz_EHeRGbXw' }
  @{ d='fashion'; n='MANGO'; id='UCXAYDnIfvOZKDAEOUTVQThg' }
  @{ d='fashion'; n='Levi''s'; id='UCNFVl0Sp2AN0d2uALmaOarg' }
  @{ d='sneakers'; n='ASICS'; id='UCcmYRPv2dNVkSWgCp_5M7yA' }
  @{ d='sneakers'; n='Brooks Running'; id='UCron52kXo7EQyV2Zcx-sb4A' }
  @{ d='sneakers'; n='Saucony'; id='UCjOb4igA7lDMD5nduq_mrkA' }
  @{ d='sneakers'; n='JD Sports'; id='UCLo2AKP2axbd8Ij8dJCY2WQ'; f=$SNKT }
  @{ d='sneakers'; n='Mr Foamer Simpson'; id='UC4gPKdabQVW2YyhCtO7JErw' }
  @{ d='sneakers'; n='Seth Fowler'; id='UCgtHJiyE6ZwaJO65tdudDfw' }
  @{ d='sneakers'; n='The Sole Supplier'; id='UCKyA-0bvYZLrnJuO7MLee0w' }
  @{ d='sneakers'; n='Believe in the Run'; id='UC2-2J_y_jpOYz8Rld5C6C5w' }
  @{ d='sneakers'; n='The Run Testers'; id='UCOBM9FasII4dKbyE_HKkbjw' }
  @{ d='sneakers'; n='EDDBUD'; id='UC8Pnc_D6UQfr1hvPtLZLvjw' }
  @{ d='sneakers'; n='Hes Kicks'; id='UC4Rr0bNviQhqG41aIG_HJJw' }
  @{ d='fragrance'; n='Givenchy Beauty'; id='UCKls9SbX37kXKfZIPCmcIAg'; f=$FRAG }
  @{ d='fragrance'; n='Prada Beauty'; id='UCc5VQ25KHdVFQ1yxLUPh9Wg' }
  @{ d='fragrance'; n='Bvlgari'; id='UCkBSNLyWZMZcawIHHSDhk0w'; f=$FRAG }
  @{ d='fragrance'; n='Amouage'; id='UCDIy4HugYvcn4bcwqQYezkw' }
  @{ d='fragrance'; n='Ajmal Perfume'; id='UCCI1f7LB5IAgNd3L7IvQoPw' }
  @{ d='fragrance'; n='Cubaknow'; id='UCzhBUw8MLmUl8cPMx63sFuw' }
  @{ d='fragrance'; n='FragranceView'; id='UC_Zj9atmpE2MQBtzTfqDFfw' }
  @{ d='fragrance'; n='Max Forti'; id='UCTwVlKdoBdE5hL7puoNvktA' }
  @{ d='watches'; n='Citizen'; id='UCGcetO1r8KsAVA8erL3FNqA' }
  @{ d='watches'; n='Longines'; id='UCtEHSLKBi3z4XO3C-_VnrGg' }
  @{ d='watches'; n='Bell & Ross'; id='UCjgDlCgnhP-dNCp4DOJFAIw' }
  @{ d='watches'; n='MB&F'; id='UCFbHZ399tTqxl_YHwOKSPnQ' }
  @{ d='watches'; n='Swatch'; id='UCyIdwfzxXSx3zrm0clnYd2g' }
  @{ d='watches'; n='Frederique Constant'; id='UCDSTKlu64LkhCG69sWR-QEA' }
  @{ d='watches'; n='Phillips Watches'; id='UC1rfjl5iFe0_LehYGtfH0vQ' }
  @{ d='watches'; n='Sotheby''s'; id='UCelkSnSbxvIfjjD01uPHHbg'; f=$WATT }
  @{ d='watches'; n='aBlogtoWatch'; id='UCfaFafye0-ftr3roPVRU-Fg' }
  @{ d='watches'; n='Worn & Wound'; id='UCYmdliVZaaxsqE6jiCzVnhA' }
  @{ d='watches'; n='Revolution'; id='UCQM6HXCgJmhjeXjV_uqOZUg' }
  @{ d='watches'; n='SwissWatchExpo'; id='UCeKX4jTaBVXU9l7Ai8l-uyw' }
  @{ d='watches'; n='Bob''s Watches'; id='UClaDscm5Bz-bQEQavSvhttA' }
  @{ d='watches'; n='CRM Jewelers'; id='UChpFWeF84jA5JeV3YyIo3pQ' }
  @{ d='watches'; n='The Urban Gentry'; id='UC0ulDfOIUVoZAhHPuCTiawg' }
  @{ d='watches'; n='Andrew Morgan Watches'; id='UCOu5VKZIHDXS-cHn9TOC0Qg' }
  @{ d='watches'; n='The 1916 Company'; id='UCpn6IctAyZPk1QoHUAAJUnQ' }
  @{ d='watches'; n='WatchAdvisor'; id='UCFh-oKEXamVSLQRzG2_23wQ' }
  @{ d='screen'; n='Amazon MGM Studios'; id='UCf5CjDJvsFvtVIhkfmKAwAA' }
  @{ d='screen'; n='Searchlight Pictures'; id='UCor9rW6PgxSQ9vUPWQdnaYQ' }
  @{ d='screen'; n='StudiocanalUK'; id='UCFSILgKCKo35QYGz8Kob51g' }
  @{ d='screen'; n='Sky TV'; id='UCxw5iQs7tt4qbcLa31shZ7Q' }
  @{ d='screen'; n='BBC'; id='UCCj956IF62FbT7Gouszaj9w'; f=$FILMT }
  @{ d='screen'; n='AMC+'; id='UCmxURUIJXKnoC7_i1fPhs7Q' }
  @{ d='screen'; n='STARZ'; id='UCXVxMuWK6l_pCyxEk07EIRw' }
  @{ d='screen'; n='SHOWTIME'; id='UCtwMWJr2BFPkuJTnSvCESSQ' }
  @{ d='screen'; n='Still Watching Netflix'; id='UCGie8GMlUo3kBKIopdvumVQ' }
  @{ d='screen'; n='Vanity Fair'; id='UCIsbLox_y9dCIMLd8tdC6qg'; f=$FILMT }
  @{ d='screen'; n='Variety'; id='UCgRQHK8Ttr1j9xCEpCAlgbQ' }
  @{ d='screen'; n='The Hollywood Reporter'; id='UCZ8Sxmkweh65HetaZfR8YuA' }
  @{ d='screen'; n='Deadline'; id='UC0fTbhgouDMneMzSluKaXAA' }
  @{ d='screen'; n='ScreenRant'; id='UC2iUwfYi_1FCGGqhOUNx-iA' }
  @{ d='screen'; n='Entertainment Tonight'; id='UCdtXPiqI2cLorKaPrfpKc4g'; f=$FILMT }
  @{ d='screen'; n='Mythri Movie Makers'; id='UCKZSn5C-RzrLjuWJF8wWiDw' }
  @{ d='screen'; n='Geetha Arts'; id='UCiJfiEg1FImWsVuEu0L8X6Q' }
  @{ d='screen'; n='SVF'; id='UC2GXNqco-k7fwg2SMM6SAzQ' }
  @{ d='screen'; n='Lyca Productions'; id='UCA7gwgLgmCZ8DSmdf2bhb8g' }
  @{ d='screen'; n='Excel Movies'; id='UCn9BuiRZGR_tPM2GGT4jN-w' }
  @{ d='screen'; n='CJ ENM Movie'; id='UCRV0Gb4i99Aj9UiqCE8xlvw' }
  @{ d='screen'; n='MUBI'; id='UCb6-VM5UQ4Czj_d3m9EPGfg' }
  @{ d='screen'; n='Criterion'; id='UCAP57cF-FSjJKzzXg7ntPlQ' }
  @{ d='screen'; n='ScreenCrush'; id='UCgMJGv4cQl8-q71AyFeFmtg' }
  @{ d='screen'; n='Heavy Spoilers'; id='UCq3hT5JPPKy87JGbDls_5BQ' }
  @{ d='screen'; n='New Rockstars'; id='UC7yRILFFJ2QZCykymr8LPwA' }
  @{ d='screen'; n='Corridor Crew'; id='UCSpFnDQr88xCZ80N-X7t0nQ' }
  @{ d='anime'; n='MAPPA'; id='UCjfAEJZdfbIjVHdo5yODfyQ' }
  @{ d='anime'; n='Bandai Namco Filmworks'; id='UCQ5URCSs1f5Cz9rh-cDGxNQ' }
  @{ d='anime'; n='Gigguk'; id='UC7dF9qfBMXrSlaaFFDvV_Yg' }
  @{ d='anime'; n='The Anime Man'; id='UC3ETCazlHenpXEsrEJH-k5A' }
  @{ d='anime'; n='Glass Reflection'; id='UCmEbe0XH51CI09gm_9Fcn8Q' }
  @{ d='anime'; n='ONE PIECE Official'; id='UCdAHaWcKdpbT5XkN2Er6BUQ' }
  @{ d='anime'; n='Pokémon'; id='UCFctpiB_Hnlk3ejWfHqSm6Q' }
  @{ d='f1'; n='Aidan Millward'; id='UC6RKpfiMMylubgI6cAj2kNg' }
  @{ d='f1'; n='Kym Illman'; id='UCZqNme_MY-jl_1ziSr2VMjA' }
)

# ---------------- http ----------------
$handler = New-Object System.Net.Http.HttpClientHandler
$handler.AutomaticDecompression = [Net.DecompressionMethods]::GZip -bor [Net.DecompressionMethods]::Deflate
$client = New-Object System.Net.Http.HttpClient($handler)
$client.Timeout = [TimeSpan]::FromSeconds(25)
$client.DefaultRequestHeaders.TryAddWithoutValidation('User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36') | Out-Null
$client.DefaultRequestHeaders.TryAddWithoutValidation('Accept-Language', 'en-US,en;q=0.9') | Out-Null

function Get-Many([string[]]$urls) {   # in groups of 60, so a long list never overloads the connection
  $all60 = @{}
  for ($g = 0; $g -lt $urls.Count; $g += 60) { $r60 = Get-Group @($urls[$g..([Math]::Min($g + 59, $urls.Count - 1))]); foreach ($k in $r60.Keys) { $all60[$k] = $r60[$k] } }
  $all60
}
function Get-Group([string[]]$urls) {
  $tasks = @(foreach ($u in $urls) { $client.GetStringAsync($u) })
  try { [Threading.Tasks.Task]::WaitAll($tasks, 60000) | Out-Null } catch {}
  $out = @{}
  for ($i = 0; $i -lt $urls.Count; $i++) {
    if ($tasks[$i].Status -eq 'RanToCompletion') { $out[$urls[$i]] = $tasks[$i].Result }
  }
  $out
}

# ---------------- parsing helpers ----------------
$MON = @{Jan=1;Feb=2;Mar=3;Apr=4;May=5;Jun=6;Jul=7;Aug=8;Sep=9;Oct=10;Nov=11;Dec=12}
function Parse-Date([string]$s) {
  if (-not $s) { return $null }
  $s = $s.Trim()
  $m = [regex]::Match($s, '(\d{1,2})\s+([A-Za-z]{3})[a-z]*\s+(\d{4})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([+-]\d{4}|[A-Z]{1,4})?')
  if ($m.Success -and $MON.ContainsKey($m.Groups[2].Value)) {
    try {
      $off = [TimeSpan]::Zero; $z = $m.Groups[7].Value
      if ($z -match '^[+-]\d{4}$') { $off = New-Object TimeSpan ([int]$z.Substring(0,3)), ([int]($z.Substring(0,1) + $z.Substring(3,2))), 0 }
      elseif ($z -eq 'EST') { $off = [TimeSpan]::FromHours(-5) } elseif ($z -eq 'EDT') { $off = [TimeSpan]::FromHours(-4) }
      elseif ($z -eq 'PST') { $off = [TimeSpan]::FromHours(-8) } elseif ($z -eq 'PDT') { $off = [TimeSpan]::FromHours(-7) }
      $sec = 0; if ($m.Groups[6].Success) { $sec = [int]$m.Groups[6].Value }
      $dto = New-Object DateTimeOffset ([int]$m.Groups[3].Value), $MON[$m.Groups[2].Value], ([int]$m.Groups[1].Value), ([int]$m.Groups[4].Value), ([int]$m.Groups[5].Value), $sec, $off
      return $dto.UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ')
    } catch {}
  }
  $d = [DateTimeOffset]::MinValue
  if ([DateTimeOffset]::TryParse($s, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$d)) {
    return $d.UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ')
  }
  $null
}
function Clean-Text([string]$s, [int]$max = 320) {
  if (-not $s) { return '' }
  $s = [regex]::Replace($s, '(?is)<(script|style|figure|figcaption)[^>]*>.*?</\1>', ' ')
  $s = [regex]::Replace($s, '<[^>]+>', ' ')
  $s = [Net.WebUtility]::HtmlDecode([Net.WebUtility]::HtmlDecode($s))
  $s = [regex]::Replace($s, '\s+', ' ').Trim()
  $s = [regex]::Replace($s, '(The post .{0,200} appeared first on .*$)|(\[(…|&#8230;|\.\.\.)\]\s*$)', '').Trim()
  $s = [regex]::Replace($s, '\s*(©\s*[A-Z][\w ]{1,30},?\s*\d{4}\.?\s*)?(\|\s*(Permalink|No comment|Add to del\.icio\.us|Comments?)\b.*)$', '').Trim()
  $s = [regex]::Replace($s, '\s*(Read more|Continue reading)\s*(»|›|\.\.\.|…)?\s*$', '', 'IgnoreCase').Trim()
  if ($s.Length -gt $max) { $cut = $s.Substring(0, $max); $sp = $cut.LastIndexOf(' '); if ($sp -gt 200) { $cut = $cut.Substring(0, $sp) }; $s = $cut.TrimEnd(',', ';', ':') + '…' }
  $s
}
function Good-Img([string]$u) {
  if (-not $u) { return $null }
  $u = [Net.WebUtility]::HtmlDecode($u.Trim())
  if ($u.StartsWith('//')) { $u = 'https:' + $u }
  if ($u -notmatch '^https?://') { return $null }
  if ($u -match 'feedburner|gravatar|pixel|1x1|spacer|/emoji/|share-button|\.svg(\?|$)|doubleclick|stats\.wp') { return $null }
  $u
}
function Child($n, [string[]]$names) {
  foreach ($nm in $names) { $e = $n.SelectSingleNode("*[local-name()='$nm']"); if ($e) { return $e } }
  $null
}
function Parse-News([string]$text, $src) {
  $out = New-Object System.Collections.ArrayList
  try { $x = New-Object Xml.XmlDocument; $x.XmlResolver = $null; $x.LoadXml($text.Trim()) } catch { return $out }
  $nodes = $x.SelectNodes("//*[local-name()='item' or local-name()='entry']")
  $i = 0
  foreach ($n in $nodes) {
    if ($i++ -ge 30) { break }
    $title = Clean-Text ((Child $n 'title').InnerText) 220
    if (-not $title) { continue }
    $link = $null
    foreach ($l in $n.SelectNodes("*[local-name()='link']")) {
      $h = $l.GetAttribute('href'); $rel = $l.GetAttribute('rel')
      if ($h -and (-not $rel -or $rel -eq 'alternate')) { $link = $h; break }
      if (-not $h -and $l.InnerText -match '^https?://') { $link = $l.InnerText.Trim(); break }
    }
    if (-not $link) { $g = Child $n 'guid'; if ($g -and $g.InnerText -match '^https?://') { $link = $g.InnerText.Trim() } }
    if (-not $link -or $link -notmatch '^https?://') { continue }
    $date = Parse-Date ((Child $n @('pubDate','published','updated','date')).InnerText)
    $descNode = Child $n @('description','summary')
    $bodyNode = Child $n @('encoded','content')
    $desc = if ($descNode) { $descNode.InnerText } else { '' }
    $body = if ($bodyNode) { $bodyNode.InnerText } else { '' }
    # picture
    $img = $null
    foreach ($mc in $n.SelectNodes(".//*[local-name()='content' and @url] | .//*[local-name()='thumbnail' and @url]")) {
      $u = $mc.GetAttribute('url'); $t = $mc.GetAttribute('type'); $med = $mc.GetAttribute('medium')
      if ($med -eq 'video' -or ($t -and $t -notmatch '^image')) { continue }
      $img = Good-Img $u; if ($img) { break }
    }
    if (-not $img) { foreach ($en in $n.SelectNodes("*[local-name()='enclosure']")) { if ($en.GetAttribute('type') -match '^image') { $img = Good-Img $en.GetAttribute('url'); if ($img) { break } } } }
    if (-not $img) {
      foreach ($m in [regex]::Matches("$desc $body", '<img[^>]+?src=["'']([^"'']+)["'']')) { $img = Good-Img $m.Groups[1].Value; if ($img) { break } }
    }
    $summary = Clean-Text $desc 320
    if ($summary.Length -lt 60) { $summary = Clean-Text $body 320 }
    if ($summary -eq $title) { $summary = '' }
    [void]$out.Add([ordered]@{ title = $title; url = $link; source = $src.n; desk = $src.d; published = $date; image = $img; summary = $summary })
  }
  $out
}
function Parse-Videos([string]$text, $ch) {
  $out = New-Object System.Collections.ArrayList
  try { $x = New-Object Xml.XmlDocument; $x.XmlResolver = $null; $x.LoadXml($text.Trim()) } catch { return $out }
  foreach ($e in $x.SelectNodes("//*[local-name()='entry']")) {
    $vid = (Child $e 'videoId').InnerText
    if ($vid -notmatch '^[\w-]{11}$') { continue }
    $title = Clean-Text ((Child $e 'title').InnerText) 200
    if ($ch.f -and $title -notmatch $ch.f) { continue }
    $href = ''; $l = Child $e 'link'; if ($l) { $href = $l.GetAttribute('href') }
    $grp = Child $e 'group'
    $desc = ''; $views = 0
    if ($grp) {
      $dn = Child $grp 'description'; if ($dn) { $desc = Clean-Text $dn.InnerText 240 }
      $cm = Child $grp 'community'; if ($cm) { $st = Child $cm 'statistics'; if ($st) { [int64]::TryParse($st.GetAttribute('views'), [ref]$views) | Out-Null } }
    }
    [void]$out.Add([ordered]@{ id = $vid; title = $title; channel = $ch.n; desk = $ch.d; published = (Parse-Date (Child $e 'published').InnerText); short = ($href -match '/shorts/'); views = $views; summary = $desc })
  }
  $out
}

# ---------------- gather ----------------
$ok = 0; $failed = New-Object System.Collections.ArrayList
$newsText = Get-Many @($NEWS | ForEach-Object { $_.u } | Select-Object -Unique)
$again = @($NEWS | ForEach-Object { $_.u } | Select-Object -Unique | Where-Object { -not $newsText.ContainsKey($_) })
if ($again.Count) { $r2 = Get-Many $again; foreach ($k in $r2.Keys) { $newsText[$k] = $r2[$k] } }   # one more try
$ytUrls = $YT | ForEach-Object { "https://www.youtube.com/feeds/videos.xml?channel_id=$($_.id)" }
$ytText = Get-Many $ytUrls

$all = New-Object System.Collections.ArrayList
foreach ($s in $NEWS) {
  if (-not $newsText.ContainsKey($s.u)) { [void]$failed.Add($s.n); continue }
  $items = Parse-News $newsText[$s.u] $s
  if ($items.Count -eq 0) { [void]$failed.Add($s.n); continue }
  $ok++
  foreach ($it in $items) {
    if ($it.title -match $JUNK) { continue }   # horoscopes, puzzles, shopping round-ups
    if ($s.f -and ($it.title + ' ' + $it.summary) -notmatch $s.f) { continue }
    if ($s.ft -and ($it.title -replace '\s\|\s[^|]*$', '') -notmatch $s.ft) { continue }   # headline must match (keeps the F1 desk F1-only)
    if ($s.o) { $it.official = $true }
    [void]$all.Add($it)
    foreach ($k in $ROUTE.Keys) {
      if ($k -eq 'anime' -and $it.desk -ne 'screen') { continue }
      if ($it.desk -eq 'f1') { continue }   # F1 stories stay in F1   # anime only from film & TV outlets, not sneaker or fashion sites
      if ($k -ne $it.desk -and $it.title -match $ROUTE[$k]) { $c = [ordered]@{}; foreach ($p in $it.Keys) { $c[$p] = $it[$p] }; $c.desk = $k; [void]$all.Add($c) }
    }
  }
}
$vids = New-Object System.Collections.ArrayList
$pgDiag = New-Object System.Collections.ArrayList
try {
# ---------------- social posts (Bluesky) and official newsrooms: shown in full inside the app ----------------
# (X, Instagram and Threads only show posts to signed-in users, and Reddit blocks servers, so they can't be used)
$AIW = '\bAI\b|artificial intelligence|OpenAI|ChatGPT|\bGPT|Gemini|Claude|Anthropic|Copilot|LLM|chatbot|DeepMind|machine learning|Nvidia|robot'
$SCREENW = 'film|movie|series|season|episode|trailer|teaser|box office|Netflix|Disney|Marvel|HBO|Prime Video|Apple TV|premiere|director|Oscar|streaming'
$SOCIAL = @(
  @{ d='ai'; n='The Verge'; h='theverge.com'; f=$AIW }
  @{ d='ai'; n='TechCrunch'; h='techcrunch.com'; f=$AIW }
  @{ d='ai'; n='WIRED'; h='wired.com'; f=$AIW }
  @{ d='ai'; n='Ars Technica'; h='arstechnica.com'; f=$AIW }
  @{ d='ai'; n='Engadget'; h='engadget.com'; f=$AIW }
  @{ d='ai'; n='MIT Technology Review'; h='technologyreview.com'; f=$AIW }
  @{ d='ai'; n='404 Media'; h='404media.co'; f=$AIW }
  @{ d='ai'; n='Simon Willison'; h='simonwillison.net' }
  @{ d='ai'; n='Ethan Mollick'; h='emollick.bsky.social' }
  @{ d='fashion'; n='The Cut'; h='thecut.com'; f='fashion|style|designer|runway|outfit|dress|collection|Vogue|Met Gala|couture' }
  @{ d='fashion'; n='Fashionista'; h='fashionista.com' }
  @{ d='fashion'; n='Complex'; h='complex.com'; f='fashion|designer|collection|runway|streetwear|Supreme|Louis Vuitton|Gucci|Prada|Dior|collab' }
  @{ d='sneakers'; n='Complex'; h='complex.com'; f='sneaker|kicks|shoe|Jordan|Nike|adidas|Yeezy|New Balance|Dunk|Air Max' }
  @{ d='fragrance'; n='Basenotes'; h='basenotes.com' }
  @{ d='screen'; n='Deadline'; h='deadline.com' }
  @{ d='screen'; n='IndieWire'; h='indiewire.com' }
  @{ d='screen'; n='IGN'; h='ign.com'; f=$SCREENW }
  @{ d='screen'; n='Vulture'; h='vulture.com'; f=$SCREENW }
  @{ d='screen'; n='Rotten Tomatoes'; h='rottentomatoes.com' }
  @{ d='screen'; n='The A.V. Club'; h='avclub.com'; f=$SCREENW }
  @{ d='anime'; n='Crunchyroll'; h='crunchyroll.com' }
  @{ d='anime'; n='Anime News Network'; h='animenewsnetwork.com' }
  @{ d='f1'; n='RaceFans'; h='racefans.net'; f=$F1WORDS }
  @{ d='f1'; n='Chris Medland'; h='chrismedlandf1.bsky.social' }
)
function Set-Prop($x, [string]$k, $v) { if ($x -is [Collections.IDictionary]) { $x[$k] = $v } else { $x | Add-Member -Force -NotePropertyName $k -NotePropertyValue $v } }
function Bsky-Url($h) { "https://public.api.bsky.app/xrpc/app.bsky.feed.getAuthorFeed?actor=$h&limit=40&filter=posts_no_replies" }
$bsText = Get-Many @($SOCIAL | ForEach-Object { Bsky-Url $_.h } | Select-Object -Unique)
$weekAgo = [DateTime]::UtcNow.AddDays(-7).ToString('yyyy-MM-ddTHH:mm:ssZ')
foreach ($s in $SOCIAL) {
  $u = Bsky-Url $s.h; $feed = $null
  if ($bsText.ContainsKey($u)) { try { $feed = @(($bsText[$u] | ConvertFrom-Json).feed) } catch {} }
  if (-not $feed) { [void]$failed.Add("Bluesky: $($s.n)"); continue }
  $ok++; $n = 0
  foreach ($fi in $feed) {
    if ($fi.reason) { continue }   # reposts of other people's posts
    $p = $fi.post; $rec = $p.record
    if (-not $rec -or $rec.reply) { continue }
    $date = Parse-Date ([string]$rec.createdAt -replace '(\.\d{1,7})\d*', '$1'); if (-not $date -or $date -lt $weekAgo) { continue }
    $text = ([string]$rec.text).Trim()
    $ext = $null; $img = $null; $e = $p.embed
    if ($e) {
      if ($e.external) { $ext = $e.external } elseif ($e.media -and $e.media.external) { $ext = $e.media.external }
      $ims = $null; if ($e.images) { $ims = $e.images } elseif ($e.media -and $e.media.images) { $ims = $e.media.images }
      if ($ims) { $img = Good-Img ([string]@($ims)[0].fullsize) }
      if (-not $img -and $ext -and $ext.thumb) { $img = Good-Img ([string]$ext.thumb) }
      if (-not $img -and $e.thumbnail) { $img = Good-Img ([string]$e.thumbnail) }
    }
    $flat = [regex]::Replace($text, '\s+', ' ').Trim()
    if ($ext -and $ext.title) { $title = Clean-Text ([string]$ext.title) 200 }
    else { $m1 = [regex]::Match($flat, '^.{20,160}?[.!?](?=\s|$)'); $title = if ($m1.Success) { $m1.Value.Trim() } else { Clean-Text $flat 140 } }
    $title = ($title -replace '\s*(Read more|More|Full story|Link)\s*:?\s*(https?://)?\S+\.\S+\s*$', '' -replace '\s*https?://\S+\s*$', '').Trim()
    if (-not $title -or $title.Length -lt 15 -or $title -match $JUNK) { continue }
    $parts = New-Object System.Collections.ArrayList
    if ($text) { [void]$parts.Add($text) }
    if ($ext -and $ext.description -and ([string]$ext.description).Trim() -ne $text) { [void]$parts.Add(([string]$ext.description).Trim()) }
    $body = ($parts -join "`n`n")
    if ($s.f -and "$title $body" -notmatch $s.f) { continue }
    $rkey = ([string]$p.uri -split '/')[-1]
    $it = [ordered]@{ title = $title; url = "https://bsky.app/profile/$($s.h)/post/$rkey"; source = "$($s.n) on Bluesky"; desk = $s.d; published = $date; image = $img; summary = (Clean-Text $body 320); body = $body; via = 'Bluesky' }
    if ($ext -and $ext.uri) { $it.link = [string]$ext.uri }
    [void]$all.Add($it); $n++; if ($n -ge 10) { break }
  }
}

# official brand / team / studio websites: read their newsroom pages, then each new story page (saved, so each page is read once)
$PAGES = @(
  @{ d='ai'; n='Anthropic'; u='https://www.anthropic.com/news'; l='^/news/(?!announcements/?$)[a-z0-9-]+/?$' }
  @{ d='screen'; n='Netflix'; u='https://about.netflix.com/en/newsroom'; l='^/en/news/[a-z0-9-]+/?$' }
  @{ d='screen'; n='Marvel'; u='https://www.marvel.com/articles'; l='^/articles/(movies|tv-shows)/[a-z0-9-]+/?$' }
  @{ d='sneakers'; n='Nike'; u='https://about.nike.com/en/newsroom'; l='^/en/newsroom/releases/[a-z0-9-]+/?$' }
  @{ d='sneakers'; n='PUMA'; u='https://about.puma.com/en/newsroom'; l='^/en/newsroom/[a-z-]+/\d{4}/[a-z0-9-]+' }
  @{ d='fashion'; n='LVMH'; u='https://www.lvmh.com/en/news-lvmh'; l='^/en/news-lvmh/[a-z0-9-]+/?$' }
  @{ d='anime'; n='VIZ'; u='https://www.viz.com/blog'; l='^/blog/posts/[a-z0-9-]+/?$' }
  @{ d='f1'; n='Williams Racing'; u='https://www.williamsf1.com/news'; l='^/articles/[0-9a-f-]{36}/[a-z0-9-]+/?$' }
  @{ d='f1'; n='Mercedes-AMG F1'; u='https://www.mercedesamgf1.com/news'; l='^/news/[a-z0-9-]+/?$' }
  @{ d='f1'; n='Aston Martin F1'; u='https://www.astonmartinf1.com/en-GB/news'; l='^/en-GB/news/[a-z0-9-]+/[a-z0-9-]+/?$' }
  @{ d='f1'; n='Haas F1 Team'; u='https://www.haasf1team.com/news'; l='^/news/[a-z0-9-]+/?$' }
  @{ d='f1'; n='FIA'; u='https://www.fia.com/news'; l='^/news/[a-z0-9-]+/?$'; ft=$F1WORDS }
)
function Read-Article([string]$h) {
  function MetaOf([string[]]$names) {
    foreach ($nm in $names) {
      $m = [regex]::Match($h, '<meta[^>]+(?:property|name|itemprop)=["'']' + [regex]::Escape($nm) + '["''][^>]*?content=["'']([^"'']*)["'']', 'IgnoreCase')
      if (-not $m.Success) { $m = [regex]::Match($h, '<meta[^>]+content=["'']([^"'']*)["''][^>]*?(?:property|name|itemprop)=["'']' + [regex]::Escape($nm) + '["'']', 'IgnoreCase') }
      if ($m.Success -and $m.Groups[1].Value) { return [Net.WebUtility]::HtmlDecode($m.Groups[1].Value) }
    }
    $null
  }
  $title = MetaOf @('og:title','twitter:title')
  if (-not $title) { $m = [regex]::Match($h, '(?is)<title[^>]*>(.*?)</title>'); if ($m.Success) { $title = $m.Groups[1].Value } }
  $title = Clean-Text ([string]$title -replace '\s+[|–—-]\s+[^|–—-]{2,40}$', '') 200
  $desc = Clean-Text (MetaOf @('og:description','description','twitter:description')) 320
  $img = Good-Img (MetaOf @('og:image','twitter:image','twitter:image:src'))
  $date = $null
  foreach ($pat in @('<meta[^>]+(?:property|name|itemprop)=["''](?:article:published_time|og:published_time|datePublished|pubdate|publish-date|date)["''][^>]*?content=["'']([^"'']+)', '"datePublished"\s*:\s*"([^"]+)"', '"publishedAt"\s*:\s*"([^"]+)"', '"publishDate"\s*:\s*"([^"]+)"', '"publishedDate"\s*:\s*"([^"]+)"', '"firstPublishedAt"\s*:\s*"([^"]+)"', '<time[^>]+datetime=["'']([^"'']+)')) {
    $m = [regex]::Match($h, $pat, 'IgnoreCase'); if ($m.Success) { $date = Parse-Date ($m.Groups[1].Value -replace '(\.\d{1,7})\d*', '$1'); if ($date) { break } }
  }
  if (-not $date) {   # printed date in the story, e.g. "December 20, 2026" or "20 December 2026"
    $vis = [regex]::Replace([regex]::Replace($h, '(?is)<(script|style|noscript|svg)\b[^>]*>.*?</\1>', ' '), '<[^>]+>', ' ')
    $m = [regex]::Match($vis, '\b(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\.?\s+(\d{1,2}),?\s+(20\d\d)\b')
    if ($m.Success) { $date = Parse-Date ("{0} {1} {2} 12:00 +0000" -f $m.Groups[2].Value, $m.Groups[1].Value, $m.Groups[3].Value) }
    else { $m = [regex]::Match($vis, '\b(\d{1,2})\s+(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\.?\s+(20\d\d)\b'); if ($m.Success) { $date = Parse-Date ("{0} {1} {2} 12:00 +0000" -f $m.Groups[1].Value, $m.Groups[2].Value, $m.Groups[3].Value) } }
    if ($date -and $date -gt [DateTime]::UtcNow.AddDays(1).ToString('yyyy-MM-ddTHH:mm:ssZ')) { $date = $null }
  }  $x = [regex]::Replace($h, '(?is)<(script|style|noscript|svg|header|footer|nav|aside|form|button)\b[^>]*>.*?</\1>', ' ')
  $scope = [regex]::Match($x, '(?is)<article\b[^>]*>(.*)</article>'); if (-not $scope.Success) { $scope = [regex]::Match($x, '(?is)<main\b[^>]*>(.*)</main>') }
  if ($scope.Success) { $x = $scope.Groups[1].Value }
  $paras = New-Object System.Collections.ArrayList; $seenP = @{}; $len = 0
  foreach ($m in [regex]::Matches($x, '(?is)<p(?:\s[^>]*)?>(.*?)</p>')) {
    $t = Clean-Text $m.Groups[1].Value 3000
    if ($t.Length -lt 50 -or $seenP.ContainsKey($t)) { continue }
    if ($t -match '(?i)cookie|subscribe|newsletter|all rights reserved|privacy policy|terms of (use|service)|sign up|enable javascript') { continue }
    $seenP[$t] = 1; [void]$paras.Add($t); $len += $t.Length; if ($len -gt 6000) { break }
  }
  [ordered]@{ title = $title; summary = $desc; image = $img; published = $date; body = ($paras -join "`n`n"); v = 2; seen = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ') }
}
$pcPath = Join-Path $dataDir 'pages-cache.json'
$pc = @{}
if (Test-Path $pcPath) { try { (Get-Content -Raw -Encoding UTF8 $pcPath | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $pc[$_.Name] = $_.Value } } catch {} }
$listText = Get-Many @($PAGES | ForEach-Object { $_.u })
$want = New-Object System.Collections.ArrayList
foreach ($s in $PAGES) {
  if (-not $listText.ContainsKey($s.u)) { [void]$failed.Add("$($s.n) website"); continue }
  $base = ([Uri]$s.u).GetLeftPart('Authority')
  $links = @([regex]::Matches($listText[$s.u], 'href=["'']([^"''#?]+)') | ForEach-Object { $l = [Net.WebUtility]::HtmlDecode($_.Groups[1].Value); if ($l.StartsWith($base)) { $l = $l.Substring($base.Length) }; $l } | Where-Object { $_ -match $s.l } | Select-Object -Unique | Select-Object -First 8)
  if (-not $links.Count) { [void]$failed.Add("$($s.n) website"); continue }
  $ok++
  foreach ($l in $links) { [void]$want.Add(@{ url = $base + $l; src = $s }) }
}
$tenAgo = [DateTime]::UtcNow.AddDays(-10).ToString('yyyy-MM-ddTHH:mm:ssZ')
foreach ($it in @($all | Where-Object { $_.official -and $_.published -and $_.published -ge $tenAgo })) { [void]$want.Add(@{ url = $it.url; story = $it }) }
$toRead = @($want | ForEach-Object { $_.url } | Where-Object { -not $pc.ContainsKey($_) -or [string]$pc[$_].v -ne '2' } | Select-Object -Unique | Select-Object -First 80)
[void]$pgDiag.Add("want=$($want.Count) toRead=$($toRead.Count) cached=$($pc.Count)")
if ($toRead.Count) { $pgs = Get-Many $toRead; [void]$pgDiag.Add("fetched=$($pgs.Count)"); foreach ($u in $toRead) { if ($pgs.ContainsKey($u)) { try { $pc[$u] = Read-Article $pgs[$u] } catch { [void]$pgDiag.Add("readfail $u $($_.Exception.Message)") } } } }
foreach ($s in $PAGES) { $mine = @($want | Where-Object { $_.src -and $_.src.n -eq $s.n }); $rd = @($mine | Where-Object { $pc.ContainsKey($_.url) }); $dt = @($rd | Where-Object { $pc[$_.url].published }); $bd = @($rd | Where-Object { $pc[$_.url].body }); [void]$pgDiag.Add("$($s.n): links=$($mine.Count) read=$($rd.Count) dated=$($dt.Count) text=$($bd.Count) dates=$((@($rd | ForEach-Object { [string]$pc[$_.url].published }) | Select-Object -First 4) -join ",") title1=$(if($rd.Count){[string]$pc[$rd[0].url].title})") }
$threeWeeks = [DateTime]::UtcNow.AddDays(-21).ToString('yyyy-MM-ddTHH:mm:ssZ')
$addedPg = @{}
foreach ($w in $want) {
  $a = $pc[$w.url]; if (-not $a) { continue }
  if ($w.story) { if ($a.body) { Set-Prop $w.story 'body' ([string]$a.body) }; if (-not $w.story.image -and $a.image) { Set-Prop $w.story 'image' ([string]$a.image) }; continue }
  if ($addedPg.ContainsKey($w.url)) { continue }; $addedPg[$w.url] = 1
  $s = $w.src
  $pub = [string]$a.published
  $um = [regex]::Match($w.url, '/(20\d\d)[/-](\d{1,2})[/-](\d{1,2})(?:/|-|$)'); if ($um.Success) { try { $pub = (Get-Date -Year $um.Groups[1].Value -Month $um.Groups[2].Value -Day $um.Groups[3].Value -Hour 12 -Minute 0 -Second 0).ToString('yyyy-MM-ddT12:00:00Z') } catch {} }
  elseif (-not $pub) { $um = [regex]::Match($w.url, '/(\d{1,2})-(\d{1,2})-(20\d\d)-'); if ($um.Success) { try { $pub = (Get-Date -Year $um.Groups[3].Value -Month $um.Groups[2].Value -Day $um.Groups[1].Value).ToString('yyyy-MM-ddT12:00:00Z') } catch {} } }
  if (-not $a.title -or -not $pub -or $pub -lt $threeWeeks) { continue }   # no real date = not shown (keeps dates honest)
  if ($s.ft -and $a.title -notmatch $s.ft) { continue }
  if ($s.f -and "$($a.title) $($a.summary)" -notmatch $s.f) { continue }
  $sum = if ($a.summary) { [string]$a.summary } else { Clean-Text ([string]$a.body) 320 }
  [void]$all.Add([ordered]@{ title = [string]$a.title; url = $w.url; source = $s.n; desk = $s.d; published = $pub; image = $a.image; summary = $sum; body = [string]$a.body; official = $true })
}
$keepPg = [DateTime]::UtcNow.AddDays(-30).ToString('yyyy-MM-ddTHH:mm:ssZ'); $pcOut = @{}
foreach ($k in $pc.Keys) { if ([string]$pc[$k].seen -ge $keepPg) { $pcOut[$k] = $pc[$k] } }
Write-Json $pcPath $pcOut
} catch { [void]$failed.Add('Social/official step: ' + $_.Exception.Message) }
$ytMissing = New-Object System.Collections.ArrayList
for ($i = 0; $i -lt $YT.Count; $i++) {
  $u = $ytUrls[$i]
  $got = @(); if ($ytText.ContainsKey($u)) { $got = @(Parse-Videos $ytText[$u] $YT[$i]) }
  if ($got.Count -eq 0) { [void]$ytMissing.Add($YT[$i]); continue }
  $ok++
  foreach ($v in $got) { [void]$vids.Add($v) }
}

# YouTube's feeds are sometimes down for days: read the channel's own Videos and Shorts pages instead
function Age-ToDate([string]$t, [DateTime]$now) {
  $m = [regex]::Match($t, '(\d+)\s+(second|minute|hour|day|week|month|year)s?\s+ago')
  if (-not $m.Success) { return $null }
  $n = [int]$m.Groups[1].Value
  $d = switch ($m.Groups[2].Value) { 'second' { $now.AddSeconds(-$n) } 'minute' { $now.AddMinutes(-$n) } 'hour' { $now.AddHours(-$n) } 'day' { $now.AddDays(-$n) } 'week' { $now.AddDays(-7 * $n) } 'month' { $now.AddDays(-30 * $n) } default { $now.AddDays(-365 * $n) } }
  $d.ToString('yyyy-MM-ddTHH:mm:ssZ')
}
function Json-Text([string]$s) { try { ('"' + $s + '"' | ConvertFrom-Json) } catch { $s } }
function Parse-ChannelPage([string]$h, $ch, [bool]$shorts) {
  $out = New-Object System.Collections.ArrayList
  $now = [DateTime]::UtcNow
  if ($shorts) {
    $ms = [regex]::Matches($h, '"shortsLockupViewModel":\{"entityId":"shorts-shelf-item-([\w-]{11})","accessibilityText":"((?:[^"\\]|\\.)*)"')
    $i = 0
    foreach ($m in $ms) {
      $title = Json-Text $m.Groups[2].Value
      $title = Clean-Text ($title -replace ',\s*[\d.,]+\s*(thousand|million|billion)?\s*views?\s*-\s*play Short\s*$', '' -replace '\s*-\s*play Short\s*$', '') 200
      if (-not $title -or ($ch.f -and $title -notmatch $ch.f)) { $i++; continue }
      # the Shorts page shows no dates; it lists newest first, so estimate (the first date seen is kept in the saved shelf)
      [void]$out.Add([ordered]@{ id = $m.Groups[1].Value; title = $title; channel = $ch.n; desk = $ch.d; published = $now.AddHours(-12 * $i).ToString('yyyy-MM-ddTHH:mm:ssZ'); short = $true; views = 0; summary = ''; est = $true })
      $i++; if ($i -ge 20) { break }
    }
  } else {
    $starts = @([regex]::Matches($h, '"lockupViewModel":\{"contentImage"') | ForEach-Object { $_.Index })
    for ($k = 0; $k -lt $starts.Count -and $k -lt 20; $k++) {
      $end = if ($k + 1 -lt $starts.Count) { $starts[$k + 1] } else { [Math]::Min($h.Length, $starts[$k] + 20000) }
      $c = $h.Substring($starts[$k], $end - $starts[$k])
      $id = [regex]::Match($c, 'i\.ytimg\.com/vi/([\w-]{11})/').Groups[1].Value
      $tm = [regex]::Match($c, '"lockupMetadataViewModel":\{"title":\{"content":"((?:[^"\\]|\\.)*)"')
      if (-not $id -or -not $tm.Success) { continue }
      $title = Clean-Text (Json-Text $tm.Groups[1].Value) 200
      if ($ch.f -and $title -notmatch $ch.f) { continue }
      $age = [regex]::Match($c, '"(?:content|accessibilityLabel)":"(?:Streamed\s+)?(\d+\s+(?:second|minute|hour|day|week|month|year)s?\s+ago)"').Groups[1].Value
      $pub = Age-ToDate $age $now
      if (-not $pub) { continue }   # live or scheduled
      $views = 0; $vm = [regex]::Match($c, '"(?:content|accessibilityLabel)":"([\d.,]+)\s*([KMB]?)\s+views"'); $vw = [regex]::Match($c, '"accessibilityLabel":"([\d.,]+)\s+(thousand|million|billion)\s+views"')
      if ($vw.Success) { $views = [int64]([double]($vw.Groups[1].Value -replace ',','') * @{ thousand = 1e3; million = 1e6; billion = 1e9 }[$vw.Groups[2].Value]) }
      if (-not $views -and $vm.Success) { $num = 0.0; [double]::TryParse(($vm.Groups[1].Value -replace ',', ''), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$num) | Out-Null; $mul = @{ '' = 1; 'K' = 1e3; 'M' = 1e6; 'B' = 1e9 }[$vm.Groups[2].Value]; $views = [int64]($num * $mul) }
      [void]$out.Add([ordered]@{ id = $id; title = $title; channel = $ch.n; desk = $ch.d; published = $pub; short = $false; views = $views; summary = '' })
    }
  }
  $out
}
$turnPath = Join-Path $dataDir 'yt-turns.json'; $turn = @{}
if (Test-Path $turnPath) { try { (Get-Content -Raw -Encoding UTF8 $turnPath | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $turn[$_.Name] = [string]$_.Value } } catch {} }
if ($ytMissing.Count -gt 72) { $ytMissing = [Collections.ArrayList]@($ytMissing | Sort-Object { [string]$turn[$_.id] } | Select-Object -First 72) }
foreach ($ch in $ytMissing) { $turn[$ch.id] = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ') }
Write-Json $turnPath $turn   # keep each update quick; the saved shelf covers the rest
if ($ytMissing.Count) {
  $pageUrls = New-Object System.Collections.ArrayList
  foreach ($ch in $ytMissing) { [void]$pageUrls.Add("https://www.youtube.com/channel/$($ch.id)/videos"); [void]$pageUrls.Add("https://www.youtube.com/channel/$($ch.id)/shorts") }
  $pageText = @{}
  for ($b = 0; $b -lt $pageUrls.Count; $b += 24) {   # in small batches: each page is large
    $part = Get-Many @($pageUrls[$b..([Math]::Min($b + 23, $pageUrls.Count - 1))])
    foreach ($key in $part.Keys) { $pageText[$key] = $part[$key] }
  }
  foreach ($ch in $ytMissing) {
    $got = New-Object System.Collections.ArrayList
    $vu = "https://www.youtube.com/channel/$($ch.id)/videos"; $su = "https://www.youtube.com/channel/$($ch.id)/shorts"
    if ($pageText.ContainsKey($vu)) { foreach ($v in (Parse-ChannelPage $pageText[$vu] $ch $false)) { [void]$got.Add($v) } }
    if ($pageText.ContainsKey($su)) { foreach ($v in (Parse-ChannelPage $pageText[$su] $ch $true)) { [void]$got.Add($v) } }
    if ($got.Count -eq 0) { [void]$failed.Add('YouTube: ' + $ch.n); continue }
    $ok++
    foreach ($v in $got) { [void]$vids.Add($v) }
  }
}

# on this computer some sources can't be reached: also take what the website (gathered on GitHub) already has
if ($env:GITHUB_ACTIONS -ne 'true') {
  try {
    $siteTxt = $client.GetStringAsync('https://aaryanbolugam9-design.github.io/daily-edit/edition.json?t=' + [DateTime]::UtcNow.Ticks).Result
    $siteEd = $siteTxt | ConvertFrom-Json
    foreach ($d in $siteEd.news.PSObject.Properties) { foreach ($it in @($d.Value)) { $o = [ordered]@{}; foreach ($q in $it.PSObject.Properties) { $o[$q.Name] = $q.Value }; $o.desk = $d.Name; [void]$all.Add($o) } }
    foreach ($d in $siteEd.videos.PSObject.Properties) { foreach ($it in @($d.Value)) { $o = [ordered]@{}; foreach ($q in $it.PSObject.Properties) { $o[$q.Name] = $q.Value }; $o.desk = $d.Name; [void]$vids.Add($o) } }
  } catch {}
}

# saved video shelf: videos found earlier stay for 45 days, so a bad hour on YouTube never empties the shelves
$vcPath = Join-Path $dataDir 'videos-cache.json'
$vc = [ordered]@{}
if (Test-Path $vcPath) { try { foreach ($p in (Get-Content -Raw -Encoding UTF8 $vcPath | ConvertFrom-Json).PSObject.Properties) { $o = [ordered]@{}; foreach ($q in $p.Value.PSObject.Properties) { $o[$q.Name] = $q.Value }; $vc[$p.Name] = $o } } catch {} }
$keepFrom = [DateTime]::UtcNow.AddDays(-45).ToString('yyyy-MM-ddTHH:mm:ssZ')
$deskOf = @{}; foreach ($ch in $YT) { $deskOf[$ch.n] = $ch.d }
foreach ($v in $vids) {
  $key = $v.id + '|' + $v.desk
  if ($v.est -and $vc.Contains($key) -and $vc[$key].published) { $v.published = $vc[$key].published }   # estimated date: keep the first one seen
  $vc[$key] = $v
}
$have = @{}; foreach ($v in $vids) { $have[$v.id + '|' + $v.desk] = 1 }
$fresh = [ordered]@{}
foreach ($key in @($vc.Keys)) {
  $v = $vc[$key]
  if (-not $v.published -or $v.published -lt $keepFrom) { continue }
  if ($deskOf.ContainsKey($v.channel) -and $deskOf[$v.channel] -ne $v.desk) { continue }   # channel was moved or removed
  if (-not $deskOf.ContainsKey($v.channel)) { continue }
  $fresh[$key] = $v
  if (-not $have.ContainsKey($key)) { [void]$vids.Add($v) }
}
Write-Json $vcPath $fresh

# ---- honest dates: some feeds (e.g. Vogue runway pages) re-stamp old stories with the current time ----
$dcPath = Join-Path $dataDir 'dates-cache.json'
$dc = @{}
if (Test-Path $dcPath) { try { (Get-Content -Raw -Encoding UTF8 $dcPath | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $dc[$_.Name] = $_.Value } } catch {} }
$nowIso = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ'); $recent = [DateTime]::UtcNow.AddMinutes(-90).ToString('yyyy-MM-ddTHH:mm:ssZ')
$stamp = @{}; foreach ($it in $all) { if ($it.published) { $key = $it.source + '|' + $it.published; $stamp[$key] = 1 + [int]$stamp[$key] } }
$check = New-Object System.Collections.ArrayList
foreach ($it in $all) {
  if (-not $it.published -or $it.published -gt $nowIso) { $it.published = $nowIso }
  if ($dc.ContainsKey($it.url)) { if ($dc[$it.url] -lt $it.published) { $it.published = $dc[$it.url] }; continue }   # never let a story jump forward
  # brand-new to us, stamped "just now", and sharing that exact time with other stories from the same outlet: read the page's real date
  if ($it.published -ge $recent -and ($stamp[$it.source + '|' + $it.published] -ge 2 -or $it.url -match '/fashion-shows/')) { [void]$check.Add($it.url) }
}
$check = @($check | Select-Object -Unique | Select-Object -First 60)
if ($check.Count) {
  $pg = Get-Many $check
  foreach ($u in $check) {
    if (-not $pg.ContainsKey($u)) { continue }
    $m = [regex]::Match($pg[$u], '"datePublished"\s*:\s*"([^"]+)"')
    if (-not $m.Success) { $m = [regex]::Match($pg[$u], '<meta[^>]+(?:property|name)=["''](?:article:published_time|og:published_time|pubdate)["''][^>]*content=["'']([^"'']+)', 'IgnoreCase') }
    if ($m.Success) { $real = Parse-Date $m.Groups[1].Value; if ($real) { $dc[$u] = $real } }
  }
}
foreach ($it in $all) {
  if ($dc.ContainsKey($it.url)) { if ($dc[$it.url] -lt $it.published) { $it.published = $dc[$it.url] } } else { $dc[$it.url] = $it.published }
}
$keepDates = [DateTime]::UtcNow.AddDays(-30).ToString('yyyy-MM-ddTHH:mm:ssZ')
$dcOut = @{}; foreach ($k in $dc.Keys) { if ($dc[$k] -ge $keepDates) { $dcOut[$k] = $dc[$k] } }
Write-Json $dcPath $dcOut

# pictures for stories whose feed had none: read the article's share image (cached)
$ogPath = Join-Path $dataDir 'og-cache.json'
$og = @{}
if (Test-Path $ogPath) { try { (Get-Content -Raw -Encoding UTF8 $ogPath | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $og[$_.Name] = $_.Value } } catch {} }
$cutoff = [DateTime]::UtcNow.AddDays(-10).ToString('yyyy-MM-ddTHH:mm:ssZ')
$need = @($all | Where-Object { -not $_.image -and -not $og.ContainsKey($_.url) -and $_.published -and $_.published -ge $cutoff } | ForEach-Object { $_.url } | Select-Object -Unique | Select-Object -First 100)
if ($need.Count) {
  $pages = Get-Many $need
  foreach ($u in $need) {
    $img = ''
    if ($pages.ContainsKey($u)) {
      $h = $pages[$u]
      $m = [regex]::Match($h, '<meta[^>]+(?:property|name)=["''](?:og:image|twitter:image)(?::src)?["''][^>]*?content=["'']([^"'']+)["'']', 'IgnoreCase')
      if (-not $m.Success) { $m = [regex]::Match($h, '<meta[^>]+content=["'']([^"'']+)["''][^>]*?(?:property|name)=["''](?:og:image|twitter:image)["'']', 'IgnoreCase') }
      if ($m.Success) { $g = Good-Img $m.Groups[1].Value; if ($g) { $img = $g } }
    }
    if ($pages.ContainsKey($u)) { $og[$u] = $img }
  }
}
foreach ($it in $all) { if (-not $it.image -and $og[$it.url]) { $it.image = $og[$it.url] } }
# keep the cache small
if ($og.Count -gt 3000) { $keep = @{}; foreach ($it in $all) { if ($og.ContainsKey($it.url)) { $keep[$it.url] = $og[$it.url] } }; $og = $keep }
Write-Json $ogPath $og

# ---------------- build edition ----------------
$desks = 'ai','fashion','sneakers','fragrance','watches','screen','anime','f1','world','unknown'   # world and unknown: videos here, stories from engine\pulse.mjs
$now = [DateTime]::UtcNow
$news = [ordered]@{}; $videos = [ordered]@{}
# every outlet (or channel) gets its newest item in first, then its second newest, and so on; older items wait until last
function Pick-Turns($items, [string]$by, [int]$max, [int]$freshDays) {
  $freshFrom = [DateTime]::UtcNow.AddDays(-$freshDays).ToString('yyyy-MM-ddTHH:mm:ssZ'); $n = @{}
  $rows = @(foreach ($x in $items) { if (-not $x) { continue }; $who = [string]$x[$by]; $n[$who] = 1 + [int]$n[$who]; [pscustomobject]@{ r = $n[$who] + $(if ($x.published -lt $freshFrom) { 1000 } else { 0 }); p = [string]$x.published; x = $x } })
  foreach ($row in @($rows | Sort-Object @{ e = 'r' }, @{ e = 'p'; Descending = $true } | Select-Object -First $max)) { $row.x }
}
foreach ($d in $desks) {
  $seen = @{}
  $tooOld = [DateTime]::UtcNow.AddDays(-45).ToString('yyyy-MM-ddTHH:mm:ssZ')
  $list = @($all | Where-Object { $_.desk -eq $d -and $_.published -and $_.published -ge $tooOld } | Sort-Object { if ($_.published) { $_.published } else { '0' } } -Descending | Where-Object {
    $k = ($_.title.ToLower() -replace '[^a-z0-9]', ''); $u = $_.url
    if ($seen.ContainsKey($k) -or $seen.ContainsKey($u)) { $false } else { $seen[$k] = 1; $seen[$u] = 1; $true }
  })
  $pick = @(Pick-Turns $list 'source' 80 7)
  # official websites and social posts are kept in every section (up to 8 each), then the rest by the fair mix
  function Take-Varied($items, [int]$max, [int]$per) { $cnt = @{}; $out = New-Object System.Collections.ArrayList; foreach ($x in $items) { if ($out.Count -ge $max) { break }; if ([int]$cnt[$x.source] -lt $per) { $cnt[$x.source] = 1 + [int]$cnt[$x.source]; [void]$out.Add($x) } }; @($out) }
  $must = @(@(Take-Varied @($list | Where-Object { $_.official }) 10 2) + @(Take-Varied @($list | Where-Object { $_.via }) 10 2))
  $mustU = @{}; foreach ($it in $must) { $mustU[$it.url] = 1 }
  $final = @($must) + @($pick | Where-Object { -not $mustU.ContainsKey($_.url) } | Select-Object -First ([Math]::Max(0, 80 - $must.Count)))
  $news[$d] = @($final | Sort-Object { if ($_.published) { $_.published } else { '0' } } -Descending)
  $vs = @{}
  $pool = @($vids | Where-Object { $_.desk -eq $d -and $_.published -and $_.published -ge $now.AddDays(-45).ToString('yyyy-MM-ddTHH:mm:ssZ') } | Sort-Object { $_.published } -Descending | Where-Object { if ($vs.ContainsKey($_.id)) { $false } else { $vs[$_.id] = 1; $true } })
  # up to 60 regular videos, Shorts fill the rest of the 90
  $long = @(Pick-Turns @($pool | Where-Object { -not $_.short }) 'channel' 60 14)
  $sh = @(Pick-Turns @($pool | Where-Object { $_.short }) 'channel' (90 - $long.Count) 14)
  $videos[$d] = @(@($long) + @($sh) | Sort-Object { $_.published } -Descending)
}
$localDay = (Get-Date).ToString('yyyy-MM-dd')
$edition = [ordered]@{
  date = $localDay
  updated = $now.ToString('yyyy-MM-ddTHH:mm:ssZ')
  news = $news
  videos = $videos
  sourcesOk = $ok
  sourcesFailed = @($failed)
  pagesInfo = @($pgDiag)
}
$total = 0; foreach ($d in $desks) { $total += $news[$d].Count }
if ($total -gt 0) {
  Write-Json (Join-Path $dataDir 'edition.json') $edition
  Write-Json (Join-Path $archDir "$localDay.json") $edition
  # archive: keep 90 days
  Get-ChildItem $archDir -Filter '*.json' | Where-Object { $_.BaseName -lt (Get-Date).AddDays(-90).ToString('yyyy-MM-dd') } | Remove-Item -Force -ErrorAction SilentlyContinue
  # one-file edition: photos shrunk and saved inside "The Daily Edit.html" (not needed for the website)
  if (-not $NoFileBuild) { try {
    Add-Type -AssemblyName System.Drawing
    $thumbDir = Join-Path $dataDir 'thumbs'
    New-Item -ItemType Directory -Force $thumbDir | Out-Null
    $md5 = [Security.Cryptography.MD5]::Create()
    $nameOf = { param($u) ([BitConverter]::ToString($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes($u))) -replace '-', '').ToLower().Substring(0, 16) + '.jpg' }
    $jpeg = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
    $imgs = @(foreach ($d in $desks) { foreach ($it in $news[$d]) { if ($it.image -and $it.image -match '^https?://') { $it.image } } }) | Select-Object -Unique
    $missing = @($imgs | Where-Object { -not (Test-Path (Join-Path $thumbDir (& $nameOf $_))) })
    if ($missing.Count) {
      $ic = New-Object System.Net.Http.HttpClient($handler, $false)
      $ic.Timeout = [TimeSpan]::FromSeconds(50)
      $ic.DefaultRequestHeaders.TryAddWithoutValidation('User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36') | Out-Null
      $ic.DefaultRequestHeaders.TryAddWithoutValidation('Accept', 'image/jpeg,image/png,image/gif') | Out-Null
      $tasks = @(foreach ($u in $missing) { $ic.GetByteArrayAsync($u) })
      try { [Threading.Tasks.Task]::WaitAll($tasks, 120000) | Out-Null } catch {}
      for ($i = 0; $i -lt $missing.Count; $i++) {
        if ($tasks[$i].Status -ne 'RanToCompletion') { Add-Content (Join-Path $dataDir 'log.txt') ("photo dl $($tasks[$i].Status): $($missing[$i])"); continue }
        $ms = $null; $src = $null; $bmp = $null; $g = $null
        try {
          $ms = New-Object IO.MemoryStream (, $tasks[$i].Result)
          $src = [Drawing.Image]::FromStream($ms)
          $w = [Math]::Min(560, $src.Width); $h = [int][Math]::Round($src.Height * $w / $src.Width)
          if ($h -gt 520) { $h = 520; $w = [int][Math]::Round($src.Width * 520 / $src.Height) }
          $bmp = New-Object Drawing.Bitmap $w, $h
          $g = [Drawing.Graphics]::FromImage($bmp)
          $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
          $g.Clear([Drawing.Color]::White); $g.DrawImage($src, 0, 0, $w, $h)
          $ep = New-Object Drawing.Imaging.EncoderParameters 1
          $ep.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), ([long]68)
          $outMs = New-Object IO.MemoryStream; $bmp.Save($outMs, $jpeg, $ep); [IO.File]::WriteAllBytes((Join-Path $thumbDir (& $nameOf $missing[$i])), $outMs.ToArray()); $outMs.Dispose()
        } catch { Add-Content (Join-Path $dataDir 'log.txt') ("photo: $($missing[$i]) $_") } finally { if ($g) { $g.Dispose() }; if ($bmp) { $bmp.Dispose() }; if ($src) { $src.Dispose() }; if ($ms) { $ms.Dispose() } }
      }
      $ic.Dispose()
    }
    $embedded = 0
    foreach ($d in $desks) { foreach ($it in $news[$d]) {
      if (-not $it.image -or $it.image -notmatch '^https?://') { continue }
      $tf = Join-Path $thumbDir (& $nameOf $it.image)
      if (Test-Path $tf) { $it.image = 'data:image/jpeg;base64,' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($tf)); $embedded++ }
    } }
    Get-ChildItem $thumbDir -Filter '*.jpg' | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } | Remove-Item -Force -ErrorAction SilentlyContinue
    $tpl = [IO.File]::ReadAllText((Join-Path $Root 'index.html'))
    $json = ($edition | ConvertTo-Json -Depth 8 -Compress).Replace('</', '<\/')
    $page = $tpl.Replace('</head>', "<script id=""edition"" type=""application/json"">$json</script>`n</head>")
    $outFile = Join-Path $Root 'The Daily Edit.html'
    [IO.File]::WriteAllText("$outFile.tmp", $page, (New-Object Text.UTF8Encoding $false))
    Move-Item -Force "$outFile.tmp" $outFile
  } catch { Add-Content (Join-Path $dataDir 'log.txt') ("{0} one-file build: {1}" -f (Get-Date), $_) } }
}
Write-Json $statusPath @{ running = $false; startedAt = $started; finishedAt = [DateTime]::UtcNow.ToString('o'); ok = $ok; failed = @($failed); stories = $total }
$client.Dispose()
