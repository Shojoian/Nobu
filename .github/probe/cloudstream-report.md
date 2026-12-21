# CloudStream live test

Branch: feature/cloudstream at 98a563d, Mon Dec 21 15:56:13 UTC 2026


## repo https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json

```
{
    "baseUrl": "https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json",
    "name": "Cloudstream providers repository",
    "extensions": [
        {
            "name": "DailymotionProvider",
            "packageName": "cloudstream.DailymotionProvider",
            "kind": "ANIME",
            "versionName": "4",
            "versionCode": 4,
            "libVersion": 0.0,
            "nsfw": false,
            "torrent": false,
            "apkUrl": "https://raw.githubusercontent.com/recloudstream/extensions/builds/DailymotionProvider.cs3",
            "jarUrl": "https://raw.githubusercontent.com/recloudstream/extensions/builds/DailymotionProvider.jar",
            "iconUrl": "https://www.google.com/s2/favicons?domain=www.dailymotion.com&sz=128",
            "sources": [
                {
                    "id": "7893000531319969336",
                    "name": "DailymotionProvider",
                    "lang": "all"
                }
            ]
        },
        {
            "name": "InternetArchiveProvider",
            "packageName": "cloudstream.InternetArchiveProvider",
            "kind": "ANIME",
            "versionName": "1",
            "versionCode": 1,
            "libVersion": 0.0,
            "nsfw": false,
            "torrent": false,
            "apkUrl": "https://raw.githubusercontent.com/recloudstream/extensions/builds/InternetArchiveProvider.cs3",
            "jarUrl": "https://raw.githubusercontent.com/recloudstream/exten
```
Packages: cloudstream.DailymotionProvider cloudstream.InternetArchiveProvider cloudstream.InvidiousProvider cloudstream.TwitchProvider cloudstream.YoutubeProvider

## cloudstream.DailymotionProvider (jar)

```
{
    "packageName": "cloudstream.DailymotionProvider",
    "name": "DailymotionProvider",
    "kind": "ANIME",
    "versionName": "4",
    "versionCode": 4,
    "libVersion": 0.0,
    "sourceClassNames": [
        "recloudstream.DailymotionPlugin"
    ],
    "repoBaseUrl": "https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json",
    "nsfw": false,
    "binary": "CLOUDSTREAM_JAR",
    "fromFile": false
}

```
```
[
    {
        "id": "131044380460768378",
        "name": "Dailymotion",
        "lang": "en",
        "kind": "ANIME",
        "packageName": "cloudstream.DailymotionProvider",
        "supportsLatest": false,
        "baseUrl": "https://api.dailymotion.com",
        "headers": {
            "Referer": "https://api.dailymotion.com/",
            "User-Agent": "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36"
        },
        "novel": false,
        "searchOnly": false
    }
]

```
### source 131044380460768378
popular: fail
```
{
    "entries": [
        {
            "url": "https://www.dailymotion.com/video/xc79gny",
            "title": "At His Wedding, My Ex Finally Saw How I Died #engsub #watchfull✅💎 | Cobalt Conflicts",
            "thumbnailUrl": "https://s2.dmcdn.net/v/h-TEU1hAKhU-NshwN/x360",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://www.dailymotion.com/video/xc79geq",
            "title": "Poor girl who roasted the billionaire family | Complete Short Drama",
            "thumbnailUrl": "https://s1.dmcdn.net/v/h-T9I1hAKjShH2Q6K/x360",
            "genres": [],
            "status
```
search: 26
```
{
    "entries": [
        {
            "url": "https://www.dailymotion.com/video/x51xwf",
            "title": "Nature, nature, nature!",
            "thumbnailUrl": "https://s1.dmcdn.net/v/WORV1gvKplwW70ie/x360",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://www.dailymotion.com/video/x55nrl",
            "title": "nature nature",
            "thumbnailUrl": "https://s2.dmcdn
```
```
{
    "url": "https://www.dailymotion.com/video/xc79gny",
    "title": "At His Wedding, My Ex Finally Saw How I Died #engsub #watchfull✅💎 | Cobalt Conflicts",
    "thumbnailUrl": "https://s1.dmcdn.net/v/h-TEU1hAKhUo4GF_l/x720",
    "description": "At His Wedding, My Ex Finally Saw How I Died #engsub #watchfull✅💎 | Cobalt Conflicts<br /><br />— Cobalt Conflicts",
    "genres": [],
    "status": 2,
    "initialized": true,
    "hasSeasons": false
}

```
episodes: 1
```
[
    {
        "url": "xc79gny",
        "name": "At His Wedding, My Ex Finally Saw How I Died #engsub #watchfull✅💎 | Cobalt Conflicts",
        "number": 1.0,
        "dateUpload": 0,
        "filler": false
    }
]

```
videos: fail
```
{
    "error": "Dailymotion found no videos for this episode.",
    "type": "IllegalStateException",
    "trace": "java.lang.IllegalStateException: Dailymotion found no videos for this episode.\n\tat nobuyomi.host.cloudstream.CloudStreamSource.getVideoList(CloudStreamSource.kt:220)\n\tat nobuyomi.host.cloudstream.CloudStreamSource$getVideoList$1.invokeSuspend(CloudStreamSource.kt)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:34)\n\tat kotlinx.coroutines.internal.ScopeCoroutine.afterResume(Scopes.kt:35)\n\tat kotlinx.coroutines.AbstractCoroutine.resumeWith(AbstractCoroutine.kt:101)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:47)\n\tat kotlinx.coroutines.DispatchedTask.run(DispatchedTask.kt:100)\n\tat kotlinx.coroutines.EventLoopImplBase.processNextEvent(EventLoop.common.kt:256)\n\tat kotlinx.coroutines.BlockingCoroutine.joinBlocking(Builders.kt:54)"
}

```

## cloudstream.DailymotionProvider (dex2jar)

```
{
    "packageName": "cloudstream.DailymotionProvider",
    "name": "DailymotionProvider",
    "kind": "ANIME",
    "versionName": "4",
    "versionCode": 4,
    "libVersion": 0.0,
    "sourceClassNames": [
        "recloudstream.DailymotionPlugin"
    ],
    "repoBaseUrl": "https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json",
    "nsfw": false,
    "binary": "CLOUDSTREAM_DEX2JAR",
    "fromFile": false
}

```
```
[
    {
        "id": "131044380460768378",
        "name": "Dailymotion",
        "lang": "en",
        "kind": "ANIME",
        "packageName": "cloudstream.DailymotionProvider",
        "supportsLatest": false,
        "baseUrl": "https://api.dailymotion.com",
        "headers": {
            "Referer": "https://api.dailymotion.com/",
            "User-Agent": "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36"
        },
        "novel": false,
        "searchOnly": false
    }
]

```
### source 131044380460768378
popular: fail
```
{
    "entries": [
        {
            "url": "https://www.dailymotion.com/video/xc79gny",
            "title": "At His Wedding, My Ex Finally Saw How I Died #engsub #watchfull✅💎 | Cobalt Conflicts",
            "thumbnailUrl": "https://s2.dmcdn.net/v/h-TEU1hAKhU-NshwN/x360",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://www.dailymotion.com/video/xc79geq",
            "title": "Poor girl who roasted the billionaire family | Complete Short Drama",
            "thumbnailUrl": "https://s2.dmcdn.net/v/h-T9I1hAKjShH2Q6K/x360",
            "genres": [],
            "status
```
search: 26
```
{
    "entries": [
        {
            "url": "https://www.dailymotion.com/video/x51xwf",
            "title": "Nature, nature, nature!",
            "thumbnailUrl": "https://s1.dmcdn.net/v/WORV1gvKplwW70ie/x360",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://www.dailymotion.com/video/x55nrl",
            "title": "nature nature",
            "thumbnailUrl": "https://s1.dmcdn
```
```
{
    "url": "https://www.dailymotion.com/video/xc79gny",
    "title": "At His Wedding, My Ex Finally Saw How I Died #engsub #watchfull✅💎 | Cobalt Conflicts",
    "thumbnailUrl": "https://s1.dmcdn.net/v/h-TEU1hAKhUo4GF_l/x720",
    "description": "At His Wedding, My Ex Finally Saw How I Died #engsub #watchfull✅💎 | Cobalt Conflicts<br /><br />— Cobalt Conflicts",
    "genres": [],
    "status": 2,
    "initialized": true,
    "hasSeasons": false
}

```
episodes: 1
```
[
    {
        "url": "xc79gny",
        "name": "At His Wedding, My Ex Finally Saw How I Died #engsub #watchfull✅💎 | Cobalt Conflicts",
        "number": 1.0,
        "dateUpload": 0,
        "filler": false
    }
]

```
videos: fail
```
{
    "error": "Dailymotion found no videos for this episode.",
    "type": "IllegalStateException",
    "trace": "java.lang.IllegalStateException: Dailymotion found no videos for this episode.\n\tat nobuyomi.host.cloudstream.CloudStreamSource.getVideoList(CloudStreamSource.kt:220)\n\tat nobuyomi.host.cloudstream.CloudStreamSource$getVideoList$1.invokeSuspend(CloudStreamSource.kt)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:34)\n\tat kotlinx.coroutines.internal.ScopeCoroutine.afterResume(Scopes.kt:35)\n\tat kotlinx.coroutines.AbstractCoroutine.resumeWith(AbstractCoroutine.kt:101)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:47)\n\tat kotlinx.coroutines.DispatchedTask.run(DispatchedTask.kt:100)\n\tat kotlinx.coroutines.EventLoopImplBase.processNextEvent(EventLoop.common.kt:256)\n\tat kotlinx.coroutines.BlockingCoroutine.joinBlocking(Builders.kt:54)"
}

```

## cloudstream.InternetArchiveProvider (jar)

```
{
    "packageName": "cloudstream.InternetArchiveProvider",
    "name": "InternetArchiveProvider",
    "kind": "ANIME",
    "versionName": "1",
    "versionCode": 1,
    "libVersion": 0.0,
    "sourceClassNames": [
        "recloudstream.InternetArchivePlugin"
    ],
    "repoBaseUrl": "https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json",
    "nsfw": false,
    "binary": "CLOUDSTREAM_JAR",
    "fromFile": false
}

```
```
[
    {
        "id": "3539988327497488441",
        "name": "Internet Archive",
        "lang": "en",
        "kind": "ANIME",
        "packageName": "cloudstream.InternetArchiveProvider",
        "supportsLatest": false,
        "baseUrl": "https://archive.org",
        "headers": {
            "Referer": "https://archive.org/",
            "User-Agent": "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36"
        },
        "novel": false,
        "searchOnly": false
    }
]

```
### source 3539988327497488441
popular: fail
```
{
    "entries": [
        {
            "url": "https://archive.org/details/full-juegos-random-juego-r-chamba-memes-y-reddit-info-ganadores",
            "title": "FULL JUEGOS RANDOM👉 Juego R👉 Chamba👉 Memes Y Reddit !info !ganadores",
            "thumbnailUrl": "https://archive.org/services/img/full-juegos-random-juego-r-chamba-memes-y-reddit-info-ganadores",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://archive.org/details/funny_or_die_video_013570863c",
            "title": "Funny or Die Video 013570863c: Black Christmas",
            "thumbnailUrl": "https://a
```
search: 26
```
{
    "entries": [
        {
            "url": "https://archive.org/details/jiclyhbtjkydiumoazd5cctqspyy9mhd2hjdmx9b",
            "title": "RageCast 174: STRENGTH AND COURAGE",
            "thumbnailUrl": "https://archive.org/services/img/jiclyhbtjkydiumoazd5cctqspyy9mhd2hjdmx9b",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://archive.org/details/9k1railambyzrldwqljr8e4dcbb8qm
```
```
{
    "url": "https://archive.org/details/full-juegos-random-juego-r-chamba-memes-y-reddit-info-ganadores",
    "title": "FULL JUEGOS RANDOM👉 Juego R👉 Chamba👉 Memes Y Reddit !info !ganadores",
    "thumbnailUrl": "https://archive.org/services/img/full-juegos-random-juego-r-chamba-memes-y-reddit-info-ganadores",
    "author": "C3JO",
    "description": "FULL JUEGOS RANDOM👉 Juego R👉 Chamba👉 Memes Y Reddit !info !ganadores (2026)",
    "genres": [
        "#WBNS #c3jo #cejo #clipsc3jones #kick"
    ],
    "status": 2,
    "initialized": true,
    "hasSeasons": false
}

```
episodes: 1
```
[
    {
        "url": "full-juegos-random-juego-r-chamba-memes-y-reddit-info-ganadores",
        "name": "FULL JUEGOS RANDOM👉 Juego R👉 Chamba👉 Memes Y Reddit !info !ganadores",
        "number": 1.0,
        "dateUpload": 0,
        "filler": false
    }
]

```
videos: 2
```
[
    {
        "name": "no_hoster_list",
        "url": "",
        "videos": [
            {
                "url": "https://archive.org/download/full-juegos-random-juego-r-chamba-memes-y-reddit-info-ganadores/FULL%20JUEGOS%20RANDOM%F0%9F%91%89Juego%20R%F0%9F%91%89Chamba%F0%9F%91%89Memes%20y%20Reddit%20%21info%20%21ganadores.ia.mp4",
                "quality": "FULL JUEGOS RANDOM👉Juego R👉Chamba👉Memes y Reddit !info !ganadores.ia (mp4)",
                "headers": {},
                "subtitles": [],
                "audio": [],
                "preferred": false,
                "timestamps": [],
                "playerOptions": {}
            },
            {
                "url": "https://archive.org/download/full-juegos-random-juego-r-chamba-memes-y-reddit-info-ganadores/FULL%20JUEGOS%20RANDOM%F0%9F%91%89Juego%20R%F0%9F%91%89Chamba%F0%9F%91%89Memes%20y%20Reddit%20%21info%20%21ganadores.mp4",
                "quality": "FULL JUEGOS RANDOM👉Juego R👉Chamba👉Memes y Reddit !info !ganadores (mp4)",
                "headers": {},
                "subtitles": [],
                "audio": [],
                "preferred": false,
                "timestamps": [],
                "playerOptions": {}
            }
        ]
    }
]

```

## cloudstream.InternetArchiveProvider (dex2jar)

```
{
    "packageName": "cloudstream.InternetArchiveProvider",
    "name": "InternetArchiveProvider",
    "kind": "ANIME",
    "versionName": "1",
    "versionCode": 1,
    "libVersion": 0.0,
    "sourceClassNames": [
        "recloudstream.InternetArchivePlugin"
    ],
    "repoBaseUrl": "https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json",
    "nsfw": false,
    "binary": "CLOUDSTREAM_DEX2JAR",
    "fromFile": false
}

```
```
[
    {
        "id": "3539988327497488441",
        "name": "Internet Archive",
        "lang": "en",
        "kind": "ANIME",
        "packageName": "cloudstream.InternetArchiveProvider",
        "supportsLatest": false,
        "baseUrl": "https://archive.org",
        "headers": {
            "Referer": "https://archive.org/",
            "User-Agent": "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36"
        },
        "novel": false,
        "searchOnly": false
    }
]

```
### source 3539988327497488441
popular: fail
```
{
    "entries": [
        {
            "url": "https://archive.org/details/full-juegos-random-juego-r-chamba-memes-y-reddit-info-ganadores",
            "title": "FULL JUEGOS RANDOM👉 Juego R👉 Chamba👉 Memes Y Reddit !info !ganadores",
            "thumbnailUrl": "https://archive.org/services/img/full-juegos-random-juego-r-chamba-memes-y-reddit-info-ganadores",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://archive.org/details/funny_or_die_video_013570863c",
            "title": "Funny or Die Video 013570863c: Black Christmas",
            "thumbnailUrl": "https://a
```
search: 26
```
{
    "entries": [
        {
            "url": "https://archive.org/details/jiclyhbtjkydiumoazd5cctqspyy9mhd2hjdmx9b",
            "title": "RageCast 174: STRENGTH AND COURAGE",
            "thumbnailUrl": "https://archive.org/services/img/jiclyhbtjkydiumoazd5cctqspyy9mhd2hjdmx9b",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://archive.org/details/9k1railambyzrldwqljr8e4dcbb8qm
```
```
{
    "url": "https://archive.org/details/full-juegos-random-juego-r-chamba-memes-y-reddit-info-ganadores",
    "title": "FULL JUEGOS RANDOM👉 Juego R👉 Chamba👉 Memes Y Reddit !info !ganadores",
    "thumbnailUrl": "https://archive.org/services/img/full-juegos-random-juego-r-chamba-memes-y-reddit-info-ganadores",
    "author": "C3JO",
    "description": "FULL JUEGOS RANDOM👉 Juego R👉 Chamba👉 Memes Y Reddit !info !ganadores (2026)",
    "genres": [
        "#WBNS #c3jo #cejo #clipsc3jones #kick"
    ],
    "status": 2,
    "initialized": true,
    "hasSeasons": false
}

```
episodes: 1
```
[
    {
        "url": "full-juegos-random-juego-r-chamba-memes-y-reddit-info-ganadores",
        "name": "FULL JUEGOS RANDOM👉 Juego R👉 Chamba👉 Memes Y Reddit !info !ganadores",
        "number": 1.0,
        "dateUpload": 0,
        "filler": false
    }
]

```
videos: 2
```
[
    {
        "name": "no_hoster_list",
        "url": "",
        "videos": [
            {
                "url": "https://archive.org/download/full-juegos-random-juego-r-chamba-memes-y-reddit-info-ganadores/FULL%20JUEGOS%20RANDOM%F0%9F%91%89Juego%20R%F0%9F%91%89Chamba%F0%9F%91%89Memes%20y%20Reddit%20%21info%20%21ganadores.ia.mp4",
                "quality": "FULL JUEGOS RANDOM👉Juego R👉Chamba👉Memes y Reddit !info !ganadores.ia (mp4)",
                "headers": {},
                "subtitles": [],
                "audio": [],
                "preferred": false,
                "timestamps": [],
                "playerOptions": {}
            },
            {
                "url": "https://archive.org/download/full-juegos-random-juego-r-chamba-memes-y-reddit-info-ganadores/FULL%20JUEGOS%20RANDOM%F0%9F%91%89Juego%20R%F0%9F%91%89Chamba%F0%9F%91%89Memes%20y%20Reddit%20%21info%20%21ganadores.mp4",
                "quality": "FULL JUEGOS RANDOM👉Juego R👉Chamba👉Memes y Reddit !info !ganadores (mp4)",
                "headers": {},
                "subtitles": [],
                "audio": [],
                "preferred": false,
                "timestamps": [],
                "playerOptions": {}
            }
        ]
    }
]

```

## cloudstream.InvidiousProvider (jar)

```
{
    "packageName": "cloudstream.InvidiousProvider",
    "name": "InvidiousProvider",
    "kind": "ANIME",
    "versionName": "9",
    "versionCode": 9,
    "libVersion": 0.0,
    "sourceClassNames": [
        "recloudstream.InvidiousPlugin"
    ],
    "repoBaseUrl": "https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json",
    "nsfw": false,
    "binary": "CLOUDSTREAM_JAR",
    "fromFile": false
}

```
```
[
    {
        "id": "2430556843812364620",
        "name": "Invidious",
        "lang": "en",
        "kind": "ANIME",
        "packageName": "cloudstream.InvidiousProvider",
        "supportsLatest": false,
        "baseUrl": "https://inv.nadeko.net",
        "headers": {
            "Referer": "https://inv.nadeko.net/",
            "User-Agent": "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36"
        },
        "novel": false,
        "searchOnly": false
    }
]

```
### source 2430556843812364620
popular: fail
```
{
    "entries": [
        {
            "url": "https://inv.nadeko.net/watch?v=aKznO1RwMVE",
            "title": "Cold War Ghosts in Earth Orbit",
            "thumbnailUrl": "https://inv.nadeko.net/vi/aKznO1RwMVE/mqdefault.jpg",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://inv.nadeko.net/watch?v=oMfoQCzA0Zw",
            "title": "The Amazing Bike Network that Nobody Uses",
            "thumbnailUrl": "https://inv.nadeko.net/vi/oMfoQCzA0Zw/mqdefault.jpg",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
```
search: 0
```
{
    "entries": [],
    "hasNextPage": false
}

```
```
{
    "error": "Invidious didn't find this title.",
    "type": "IllegalStateException",
    "trace": "java.lang.IllegalStateException: Invidious didn't find this title.\n\tat nobuyomi.host.cloudstream.CloudStreamSource.load(CloudStreamSource.kt:116)\n\tat nobuyomi.host.cloudstream.CloudStreamSource.access$load(CloudStreamSource.kt:48)\n\tat nobuyomi.host.cloudstream.CloudStreamSource$load$1.invokeSuspend(CloudStreamSource.kt)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:34)\n\tat kotlinx.coroutines.internal.ScopeCoroutine.afterResume(Scopes.kt:35)\n\tat kotlinx.coroutines.AbstractCoroutine.resumeWith(AbstractCoroutine.kt:101)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:47)\n\tat kotlinx.coroutines.Dis
```
episodes: 3
```
{
    "error": "Invidious didn't find this title.",
    "type": "IllegalStateException",
    "trace": "java.lang.IllegalStateException: Invidious didn't find this title.\n\tat nobuyomi.host.cloudstream.CloudStreamSource.load(CloudStreamSource.kt:116)\n\tat nobuyomi.host.cloudstream.CloudStreamSource.access$load(CloudStreamSource.kt:48)\n\tat nobuyomi.host.cloudstream.CloudStreamSource$load$1.invokeSuspend(CloudStreamSource.kt)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:34)\n\tat kotlinx.coroutines.internal.ScopeCoroutine.afterResume(Scopes.kt:35)\n\tat kotlinx.coroutines.AbstractCoroutine.resumeWith(AbstractCoroutine.kt:101)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:47)\n\tat kotlinx.coroutines.Dis
```

## cloudstream.InvidiousProvider (dex2jar)

```
{
    "packageName": "cloudstream.InvidiousProvider",
    "name": "InvidiousProvider",
    "kind": "ANIME",
    "versionName": "9",
    "versionCode": 9,
    "libVersion": 0.0,
    "sourceClassNames": [
        "recloudstream.InvidiousPlugin"
    ],
    "repoBaseUrl": "https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json",
    "nsfw": false,
    "binary": "CLOUDSTREAM_DEX2JAR",
    "fromFile": false
}

```
```
[
    {
        "id": "2430556843812364620",
        "name": "Invidious",
        "lang": "en",
        "kind": "ANIME",
        "packageName": "cloudstream.InvidiousProvider",
        "supportsLatest": false,
        "baseUrl": "https://inv.nadeko.net",
        "headers": {
            "Referer": "https://inv.nadeko.net/",
            "User-Agent": "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36"
        },
        "novel": false,
        "searchOnly": false
    }
]

```
### source 2430556843812364620
popular: fail
```
{
    "entries": [
        {
            "url": "https://inv.nadeko.net/watch?v=aKznO1RwMVE",
            "title": "Cold War Ghosts in Earth Orbit",
            "thumbnailUrl": "https://inv.nadeko.net/vi/aKznO1RwMVE/mqdefault.jpg",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://inv.nadeko.net/watch?v=oMfoQCzA0Zw",
            "title": "The Amazing Bike Network that Nobody Uses",
            "thumbnailUrl": "https://inv.nadeko.net/vi/oMfoQCzA0Zw/mqdefault.jpg",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
```
search: 0
```
{
    "entries": [],
    "hasNextPage": false
}

```
```
{
    "error": "Invidious didn't find this title.",
    "type": "IllegalStateException",
    "trace": "java.lang.IllegalStateException: Invidious didn't find this title.\n\tat nobuyomi.host.cloudstream.CloudStreamSource.load(CloudStreamSource.kt:116)\n\tat nobuyomi.host.cloudstream.CloudStreamSource.access$load(CloudStreamSource.kt:48)\n\tat nobuyomi.host.cloudstream.CloudStreamSource$load$1.invokeSuspend(CloudStreamSource.kt)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:34)\n\tat kotlinx.coroutines.internal.ScopeCoroutine.afterResume(Scopes.kt:35)\n\tat kotlinx.coroutines.AbstractCoroutine.resumeWith(AbstractCoroutine.kt:101)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:47)\n\tat kotlinx.coroutines.Dis
```
episodes: 3
```
{
    "error": "Invidious didn't find this title.",
    "type": "IllegalStateException",
    "trace": "java.lang.IllegalStateException: Invidious didn't find this title.\n\tat nobuyomi.host.cloudstream.CloudStreamSource.load(CloudStreamSource.kt:116)\n\tat nobuyomi.host.cloudstream.CloudStreamSource.access$load(CloudStreamSource.kt:48)\n\tat nobuyomi.host.cloudstream.CloudStreamSource$load$1.invokeSuspend(CloudStreamSource.kt)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:34)\n\tat kotlinx.coroutines.internal.ScopeCoroutine.afterResume(Scopes.kt:35)\n\tat kotlinx.coroutines.AbstractCoroutine.resumeWith(AbstractCoroutine.kt:101)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:47)\n\tat kotlinx.coroutines.Dis
```

## cloudstream.TwitchProvider (jar)

```
{
    "packageName": "cloudstream.TwitchProvider",
    "name": "TwitchProvider",
    "kind": "ANIME",
    "versionName": "2",
    "versionCode": 2,
    "libVersion": 0.0,
    "sourceClassNames": [
        "recloudstream.TwitchPlugin"
    ],
    "repoBaseUrl": "https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json",
    "nsfw": false,
    "binary": "CLOUDSTREAM_JAR",
    "fromFile": false
}

```
```
[
    {
        "id": "4818699633487140362",
        "name": "Twitch",
        "lang": "uni",
        "kind": "ANIME",
        "packageName": "cloudstream.TwitchProvider",
        "supportsLatest": true,
        "baseUrl": "https://twitchtracker.com",
        "headers": {
            "Referer": "https://twitchtracker.com/",
            "User-Agent": "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36"
        },
        "novel": false,
        "searchOnly": false
    }
]

```
### source 4818699633487140362
popular: fail
```
{
    "entries": [
        {
            "url": "canerkrd",
            "title": "canerkrd",
            "thumbnailUrl": "https://static-cdn.jtvnw.net/jtv_user_pictures/dec0d91b-b94a-4963-a0a3-adfa57be52c9-profile_image-300x300.png",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "kato_junichi0817",
            "title": "加藤純一うん〇ちゃん",
            "thumbnailUrl": "https://static-cdn.jtvnw.net/jtv_user_pictures/a4977cfd-1962-41ec-9355-ab2611b97552-profile_image-300x300.png",
            "genres": [],
            "status": 0,
            "initialized": false,
        
```
search: 37
```
{
    "entries": [
        {
            "url": "",
            "title": "",
            "thumbnailUrl": "",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "nature",
            "title": "NaturE",
            "thumbnailUrl": "https://static-cdn.jtvnw.net/jtv_user_pictures/1a176870-0457-46b4-847d-0a3741b7311d-profile_image-300x300.png",
            "genres": [],
            "status": 0,
 
```
```
{
    "url": "canerkrd",
    "title": "canerkrd",
    "thumbnailUrl": "https://static-cdn.jtvnw.net/jtv_user_pictures/dec0d91b-b94a-4963-a0a3-adfa57be52c9-profile_image-300x300.png",
    "description": "Business-Anfragen: [email protected]",
    "genres": [
        "Live",
        "German",
        "Rank: 8014"
    ],
    "status": 0,
    "initialized": true,
    "hasSeasons": false
}

```
episodes: 1
```
[
    {
        "url": "https://twitch.tv/canerkrd",
        "name": "canerkrd",
        "number": 1.0,
        "dateUpload": 0,
        "filler": false
    }
]

```
videos: 6
```
[
    {
        "name": "no_hoster_list",
        "url": "",
        "videos": [
            {
                "url": "https://euc12.playlist.ttvnw.net/v1/playlist/CrcFuRqjFqnIid4JnhQ9DL8bHu8vlrPHUYJ85KSEA1kOf-Txp6bOMdDtop_XA1E6rZJ8_iA7SjGlCqiyX3BB0vFsacZ_4TcPGk7wAYbKoUPTPloeC2ek6OBac_eMHWs78GW8b9Y4SYd_Hihy5ZaPTIM_erqNymDedJ6Ufojjmbq4-E_5fpYBlaRAzTRoicaOM9gsIoihje3qmYYtl72A70Jhhw29wRqyGe7ldvM0jd97JIweyQGjvUZC2fwGZDn-ZJuC67hMTkmF1xsH5zpvA0Rig61YTF_fqlGnqvVQNTfXyh7STJJ-fjqJ8cS6zq-P2g8oYMhBqC4XMmHoeZwgnWSpS60-kECepC4Ci7wvPwSODXb2rr8eUI7vIzoq2aSmV3l7RVIjmGdKb8ICrIKYcV89mSJcBT6ovmyDQhZgdGUbZTlXrnSC5uc_tCzQjKAx_YBII0oNpiN3ybg536SYf_be7fWL-GJh0m3F7LVZ3rj-iWY7TmNzuj5zlOw0gKj7jamKg25yxtD_sIftIlkLf1VP7KoVppvVD2XR6L14wBkKgqejf5roFakcU8Xu9Hp_6cCE6fF-zSqYMhZdjfyPjLsdDLULZ7og-OwREVQttGnSHL7EZdIZHdR1n0oQBoBPaBmKdgifhLs_xlyqJeisjt9knX26qIyrGKsyPQ9ZZTIcRHv8pGbUBWtGrJQy3t7UywzhmlTMPXvHcFY5-yAAxufidO_OZqtbJa3BKv31CKnMTQTEicF5Ng121FF0-OR7bwyPyUSPXqYWP7nBEPbNK4BJ0SWfqrXF7dE1j_3YPI-QgOftY57V_XB8H0Bgh6o9zSnAbywl1JWe1iFLZGbv50aL5hh-cEid7gNOoyXKJYoLcAcdWfqHnOFwCYhbjb-ARekXeoxo4m6nQUZBdqnpsLeCJzGiEJpkK10aDLvGiAHjtsvM9LNkfyABKglldS13ZXN0LTIw7RA.m3u8",
                "quality": "Twitch 60 · 1080p",
                "resolution": 1080,
                "headers": {},
                "subtitles": [],
                "audio": [],
                "preferred": false,
                "timestamps": [],
                "playerOptions": {}
            },
            {
                "url": "https://euc12.playli
```

## cloudstream.TwitchProvider (dex2jar)

```
{
    "packageName": "cloudstream.TwitchProvider",
    "name": "TwitchProvider",
    "kind": "ANIME",
    "versionName": "2",
    "versionCode": 2,
    "libVersion": 0.0,
    "sourceClassNames": [
        "recloudstream.TwitchPlugin"
    ],
    "repoBaseUrl": "https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json",
    "nsfw": false,
    "binary": "CLOUDSTREAM_DEX2JAR",
    "fromFile": false
}

```
```
[
    {
        "id": "4818699633487140362",
        "name": "Twitch",
        "lang": "uni",
        "kind": "ANIME",
        "packageName": "cloudstream.TwitchProvider",
        "supportsLatest": true,
        "baseUrl": "https://twitchtracker.com",
        "headers": {
            "Referer": "https://twitchtracker.com/",
            "User-Agent": "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36"
        },
        "novel": false,
        "searchOnly": false
    }
]

```
### source 4818699633487140362
popular: fail
```
{
    "entries": [
        {
            "url": "canerkrd",
            "title": "canerkrd",
            "thumbnailUrl": "https://static-cdn.jtvnw.net/jtv_user_pictures/dec0d91b-b94a-4963-a0a3-adfa57be52c9-profile_image-300x300.png",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "kato_junichi0817",
            "title": "加藤純一うん〇ちゃん",
            "thumbnailUrl": "https://static-cdn.jtvnw.net/jtv_user_pictures/a4977cfd-1962-41ec-9355-ab2611b97552-profile_image-300x300.png",
            "genres": [],
            "status": 0,
            "initialized": false,
        
```
search: 37
```
{
    "entries": [
        {
            "url": "",
            "title": "",
            "thumbnailUrl": "",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "nature",
            "title": "NaturE",
            "thumbnailUrl": "https://static-cdn.jtvnw.net/jtv_user_pictures/1a176870-0457-46b4-847d-0a3741b7311d-profile_image-300x300.png",
            "genres": [],
            "status": 0,
 
```
```
{
    "url": "canerkrd",
    "title": "canerkrd",
    "thumbnailUrl": "https://static-cdn.jtvnw.net/jtv_user_pictures/dec0d91b-b94a-4963-a0a3-adfa57be52c9-profile_image-300x300.png",
    "description": "Business-Anfragen: [email protected]",
    "genres": [
        "Live",
        "German",
        "Rank: 8014"
    ],
    "status": 0,
    "initialized": true,
    "hasSeasons": false
}

```
episodes: 1
```
[
    {
        "url": "https://twitch.tv/canerkrd",
        "name": "canerkrd",
        "number": 1.0,
        "dateUpload": 0,
        "filler": false
    }
]

```
videos: 6
```
[
    {
        "name": "no_hoster_list",
        "url": "",
        "videos": [
            {
                "url": "https://euc12.playlist.ttvnw.net/v1/playlist/CrgF5zW7_bCtvADUzWnCmytbMi73DIYiYyY55I_stDs--IQIJmfU-DqKunjLb04aqu_ExdLrgWP4qhoXBzP5J2-5mfJKC45uNDEP9fuPb4EQCw89HtWURhcwE30wLQGm6NapEtVYcGI5HInaFifGGJ7NEJTjwXXpzgpJ9ALYrtUragcI48NP_hmXY_WUrIlRIRyVMWwQO9v9PwFknDJxFwr--MvY_ZIl1_9szUDMuQHLP1YWy4aBmlcgwnHsk7ipI1CMLJ5mfykd5Ou_7i-a5GzqWnJ9rmJEIRHx5HHLIaw2cEwv7SFRf1FBc6fmqR-eSxK7gToQF-iWD7pdytWcGlJ_zK_pUrjElo2D6taXbH9B7ZiI8HYHDtTScukFpF3xHJ2Yhwh1U4Al4TXsjNqc3WQM1jsKqsKKjt7rhcNyAUc4oys_oBXAe_cjBzIeimPqQlbvKMxAyPXUcSoXEQ65azKBFbWTSTKiha5mmNZSg9c0h7LO-pxZCFZ0lRhd5W9vPFx3i_YwtxI7hnGgrRLVIw6Qx7fepMD-P_v274lS_zM38uIfusVtDuIxSpOhlFXMkLuYmzY-XVbmiDcu_JDAvcqnpfW4yLeezoB9wGfnaVfaDBfeYDYi-njOMhS9tqx7pMIXw8pJ8FOWQmUwEYByllAaJoxxOKbWZNkDN6MgIgbI0i7QcdNiXyngA8Io9JM6u-l2Hlk6QBro5UhhmKQ4WZY15VBuJ9BUwCrp0r2rOCtOFIxKEkmlwknrjhu4FYVQKfV_EV8iGEHmTtjtFjfbBPWEg1KFZj9IvoQgmV73pghBDjgh5oigPOVx8qXckF8aI8CI7HYRaTYEeJkqlUidd4jv-u20LWkqiRe-ZqbHGjMtO04iTeeDBzGv1Shn9-KlishRSAlOeod9E901VtUZMhRa7-0Z9t-eC9i3Ggzkmp4uO23wi_8idAogASoJZXUtd2VzdC0yMO0Q.m3u8",
                "quality": "Twitch 60 · 1080p",
                "resolution": 1080,
                "headers": {},
                "subtitles": [],
                "audio": [],
                "preferred": false,
                "timestamps": [],
                "playerOptions": {}
            },
            {
                "url": "https://euc12.playl
```

## cloudstream.YoutubeProvider (jar)

```
{
    "packageName": "cloudstream.YoutubeProvider",
    "name": "YoutubeProvider",
    "kind": "ANIME",
    "versionName": "1",
    "versionCode": 1,
    "libVersion": 0.0,
    "sourceClassNames": [
        "recloudstream.YoutubePlugin"
    ],
    "repoBaseUrl": "https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json",
    "nsfw": false,
    "binary": "CLOUDSTREAM_JAR",
    "fromFile": false
}

```
```
[
    {
        "id": "7873691284529067015",
        "name": "YouTube",
        "lang": "en",
        "kind": "ANIME",
        "packageName": "cloudstream.YoutubeProvider",
        "supportsLatest": true,
        "baseUrl": "https://www.youtube.com",
        "headers": {
            "Referer": "https://www.youtube.com/",
            "User-Agent": "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36"
        },
        "novel": false,
        "searchOnly": false
    }
]

```
### source 7873691284529067015
popular: fail
```
{
    "entries": [],
    "hasNextPage": false
}

```
search: 20
```
{
    "entries": [
        {
            "url": "https://www.youtube.com/watch?v=NBOJt72M-Gg",
            "title": "Breathtaking 4K Nature Scenes | BBC Earth",
            "thumbnailUrl": "https://i.ytimg.com/vi/NBOJt72M-Gg/hq720_custom_2.jpg?sqp=CNSXpdkG-oaymwEcCNAFEJQDSFXyq4qpAw4IARUAAIhCGAFwAcABBg==&rs=AOn4CLAyOF2enTQc42xE_SfVLzzjPNbtzQ",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url"
```
```
{
    "error": "YouTube probably temporarily blocked anonymous watch access with this IP , got error LOGIN_REQUIRED: \"Sign in to confirm that you're not a bot\"",
    "type": "SignInConfirmNotBotException",
    "trace": "org.schabi.newpipe.extractor.exceptions.SignInConfirmNotBotException: YouTube probably temporarily blocked anonymous watch access with this IP , got error LOGIN_REQUIRED: \"Sign in to confirm that you're not a bot\"\n\tat org.schabi.newpipe.extractor.services.youtube.extractors.YoutubeStreamExtractor.checkPlayabilityStatus(YoutubeStreamExtractor.java:894)\n\tat org.schabi.newpipe.extractor.services.youtube.extractors.YoutubeStreamExtractor.fetchAndroidClient(YoutubeStreamExtractor.java:944)\n\tat org.schabi.newpipe.extractor.services.youtube.extractors.YoutubeStreamExtrac
```
episodes: 3
```
{
    "error": "YouTube probably temporarily blocked anonymous watch access with this IP , got error LOGIN_REQUIRED: \"Sign in to confirm that you're not a bot\"",
    "type": "SignInConfirmNotBotException",
    "trace": "org.schabi.newpipe.extractor.exceptions.SignInConfirmNotBotException: YouTube probably temporarily blocked anonymous watch access with this IP , got error LOGIN_REQUIRED: \"Sign in to confirm that you're not a bot\"\n\tat org.schabi.newpipe.extractor.services.youtube.extractors.YoutubeStreamExtractor.checkPlayabilityStatus(YoutubeStreamExtractor.java:894)\n\tat org.schabi.newpipe.extractor.services.youtube.extractors.YoutubeStreamExtractor.fetchAndroidClient(YoutubeStreamExtractor.java:944)\n\tat org.schabi.newpipe.extractor.services.youtube.extractors.YoutubeStreamExtrac
```

## cloudstream.YoutubeProvider (dex2jar)

```
{
    "packageName": "cloudstream.YoutubeProvider",
    "name": "YoutubeProvider",
    "kind": "ANIME",
    "versionName": "1",
    "versionCode": 1,
    "libVersion": 0.0,
    "sourceClassNames": [
        "recloudstream.YoutubePlugin"
    ],
    "repoBaseUrl": "https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json",
    "nsfw": false,
    "binary": "CLOUDSTREAM_DEX2JAR",
    "fromFile": false
}

```
```
[
    {
        "id": "7873691284529067015",
        "name": "YouTube",
        "lang": "en",
        "kind": "ANIME",
        "packageName": "cloudstream.YoutubeProvider",
        "supportsLatest": true,
        "baseUrl": "https://www.youtube.com",
        "headers": {
            "Referer": "https://www.youtube.com/",
            "User-Agent": "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36"
        },
        "novel": false,
        "searchOnly": false
    }
]

```
### source 7873691284529067015
popular: fail
```
{
    "entries": [],
    "hasNextPage": false
}

```
search: 20
```
{
    "entries": [
        {
            "url": "https://www.youtube.com/watch?v=bObwpL68f-M",
            "title": "2 Hours of Nature's Most Spectacular Moments in 4K | BBC Earth",
            "thumbnailUrl": "https://i.ytimg.com/vi/bObwpL68f-M/hq720.jpg?sqp=-oaymwEcCNAFEJQDSFXyq4qpAw4IARUAAIhCGAFwAcABBg==&rs=AOn4CLA4dsAy2D5tl4ogTCDzdhDAWO5wPQ",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "
```
```
{
    "error": "YouTube probably temporarily blocked anonymous watch access with this IP , got error LOGIN_REQUIRED: \"Sign in to confirm that you're not a bot\"",
    "type": "SignInConfirmNotBotException",
    "trace": "org.schabi.newpipe.extractor.exceptions.SignInConfirmNotBotException: YouTube probably temporarily blocked anonymous watch access with this IP , got error LOGIN_REQUIRED: \"Sign in to confirm that you're not a bot\"\n\tat org.schabi.newpipe.extractor.services.youtube.extractors.YoutubeStreamExtractor.checkPlayabilityStatus(YoutubeStreamExtractor.java:894)\n\tat org.schabi.newpipe.extractor.services.youtube.extractors.YoutubeStreamExtractor.fetchAndroidClient(YoutubeStreamExtractor.java:944)\n\tat org.schabi.newpipe.extractor.services.youtube.extractors.YoutubeStreamExtrac
```
episodes: 3
```
{
    "error": "YouTube probably temporarily blocked anonymous watch access with this IP , got error LOGIN_REQUIRED: \"Sign in to confirm that you're not a bot\"",
    "type": "SignInConfirmNotBotException",
    "trace": "org.schabi.newpipe.extractor.exceptions.SignInConfirmNotBotException: YouTube probably temporarily blocked anonymous watch access with this IP , got error LOGIN_REQUIRED: \"Sign in to confirm that you're not a bot\"\n\tat org.schabi.newpipe.extractor.services.youtube.extractors.YoutubeStreamExtractor.checkPlayabilityStatus(YoutubeStreamExtractor.java:894)\n\tat org.schabi.newpipe.extractor.services.youtube.extractors.YoutubeStreamExtractor.fetchAndroidClient(YoutubeStreamExtractor.java:944)\n\tat org.schabi.newpipe.extractor.services.youtube.extractors.YoutubeStreamExtrac
```

## repo https://raw.githubusercontent.com/recloudstream/TestPlugins/builds/plugins.json

```
{
    "baseUrl": "https://raw.githubusercontent.com/recloudstream/TestPlugins/builds/plugins.json",
    "name": "raw.githubusercontent.com",
    "extensions": [
        {
            "name": "ExampleProvider",
            "packageName": "cloudstream.ExampleProvider",
            "kind": "ANIME",
            "versionName": "1",
            "versionCode": 1,
            "libVersion": 0.0,
            "nsfw": false,
            "torrent": false,
            "apkUrl": "https://raw.githubusercontent.com/recloudstream/TestPlugins/builds/ExampleProvider.cs3",
            "iconUrl": "https://upload.wikimedia.org/wikipedia/commons/2/2f/Korduene_Logo.png",
            "sources": [
                {
                    "id": "8564461207834568039",
                    "name": "ExampleProvider",
                    "lang": "en"
                }
            ]
        }
    ]
}

```
Packages: cloudstream.ExampleProvider

## cloudstream.ExampleProvider (jar)

```
{
    "packageName": "cloudstream.ExampleProvider",
    "name": "ExampleProvider",
    "kind": "ANIME",
    "versionName": "1",
    "versionCode": 1,
    "libVersion": 0.0,
    "sourceClassNames": [
        "com.example.ExamplePlugin"
    ],
    "repoBaseUrl": "https://raw.githubusercontent.com/recloudstream/TestPlugins/builds/plugins.json",
    "nsfw": false,
    "binary": "CLOUDSTREAM_DEX2JAR",
    "fromFile": false
}

```
```
[
    {
        "id": "4515835798035909232",
        "name": "Example provider",
        "lang": "en",
        "kind": "ANIME",
        "packageName": "cloudstream.ExampleProvider",
        "supportsLatest": false,
        "baseUrl": "https://example.com/",
        "headers": {
            "Referer": "https://example.com/",
            "User-Agent": "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36"
        },
        "novel": false,
        "searchOnly": false
    }
]

```
### source 4515835798035909232
popular: fail
```
{
    "entries": [],
    "hasNextPage": false
}

```
search: 0
```
{
    "entries": [],
    "hasNextPage": false
}

```

## cloudstream.ExampleProvider (dex2jar)

```
{
    "packageName": "cloudstream.ExampleProvider",
    "name": "ExampleProvider",
    "kind": "ANIME",
    "versionName": "1",
    "versionCode": 1,
    "libVersion": 0.0,
    "sourceClassNames": [
        "com.example.ExamplePlugin"
    ],
    "repoBaseUrl": "https://raw.githubusercontent.com/recloudstream/TestPlugins/builds/plugins.json",
    "nsfw": false,
    "binary": "CLOUDSTREAM_DEX2JAR",
    "fromFile": false
}

```
```
[
    {
        "id": "4515835798035909232",
        "name": "Example provider",
        "lang": "en",
        "kind": "ANIME",
        "packageName": "cloudstream.ExampleProvider",
        "supportsLatest": false,
        "baseUrl": "https://example.com/",
        "headers": {
            "Referer": "https://example.com/",
            "User-Agent": "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36"
        },
        "novel": false,
        "searchOnly": false
    }
]

```
### source 4515835798035909232
popular: fail
```
{
    "entries": [],
    "hasNextPage": false
}

```
search: 0
```
{
    "entries": [],
    "hasNextPage": false
}

```

## stderr (last lines)

```
JSON input: .....itles":{"enable":false,"data":[]},"info":{"enable":true},"co.....
kotlinx.serialization.json.JsonDecodingException: Unexpected JSON token at offset 9242: Expected start of the object '{', but had '[' instead at path: $.subtitles.data
JSON input: .....itles":{"enable":false,"data":[]},"info":{"enable":true},"co.....
com.fasterxml.jackson.databind.exc.MismatchedInputException: Cannot deserialize value of type `java.util.LinkedHashMap<java.lang.String,com.lagradost.cloudstream3.extractors.Dailymotion$SubtitleData>` from Array value (token `JsonToken.START_ARRAY`)
JSON input: .....itles":{"enable":false,"data":[]},"info":{"enable":true},"co.....
kotlinx.serialization.json.JsonDecodingException: Unexpected JSON token at offset 9242: Expected start of the object '{', but had '[' instead at path: $.subtitles.data
JSON input: .....itles":{"enable":false,"data":[]},"info":{"enable":true},"co.....
com.fasterxml.jackson.databind.exc.MismatchedInputException: Cannot deserialize value of type `java.util.LinkedHashMap<java.lang.String,com.lagradost.cloudstream3.extractors.Dailymotion$SubtitleData>` from Array value (token `JsonToken.START_ARRAY`)
```
