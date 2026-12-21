# CloudStream live test

Branch: feature/cloudstream at f96bbde, Mon Dec 21 15:43:02 UTC 2026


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
            "url": "https://www.dailymotion.com/video/xc799aq",
            "title": "Queen of the North Strikes Back | Full Short Drama (Eng Sub)",
            "thumbnailUrl": "https://s1.dmcdn.net/v/h-QvI1hAKV5EYUL28/x360",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://www.dailymotion.com/video/xc79ayu",
            "title": "Famine To Feast Millie's Heavenly Market - Full Series",
            "thumbnailUrl": "https://s2.dmcdn.net/v/h-RR61hAKSrkKnmZv/x360",
            "genres": [],
            "status": 0,
            "initialized": false,
  
```
search: 26
```
{
    "entries": [
        {
            "url": "https://www.dailymotion.com/video/x51xwf",
            "title": "Nature, nature, nature!",
            "thumbnailUrl": "https://s2.dmcdn.net/v/WORV1gvKplwW70ie/x360",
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
    "url": "https://www.dailymotion.com/video/xc799aq",
    "title": "Queen of the North Strikes Back | Full Short Drama (Eng Sub)",
    "thumbnailUrl": "https://s1.dmcdn.net/v/h-QvI1hAKV5Oq8-jS/x720",
    "description": "Queen of the North Strikes Back<br /><br />Subscribe for a new short drama every day!",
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
        "url": "xc799aq",
        "name": "Queen of the North Strikes Back | Full Short Drama (Eng Sub)",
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
            "url": "https://www.dailymotion.com/video/xc799aq",
            "title": "Queen of the North Strikes Back | Full Short Drama (Eng Sub)",
            "thumbnailUrl": "https://s2.dmcdn.net/v/h-QvI1hAKV5EYUL28/x360",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://www.dailymotion.com/video/xc79ayu",
            "title": "Famine To Feast Millie's Heavenly Market - Full Series",
            "thumbnailUrl": "https://s2.dmcdn.net/v/h-RR61hAKSrkKnmZv/x360",
            "genres": [],
            "status": 0,
            "initialized": false,
  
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
    "url": "https://www.dailymotion.com/video/xc799aq",
    "title": "Queen of the North Strikes Back | Full Short Drama (Eng Sub)",
    "thumbnailUrl": "https://s1.dmcdn.net/v/h-QvI1hAKV5Oq8-jS/x720",
    "description": "Queen of the North Strikes Back<br /><br />Subscribe for a new short drama every day!",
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
        "url": "xc799aq",
        "name": "Queen of the North Strikes Back | Full Short Drama (Eng Sub)",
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
                "url": "https://euc11.playlist.ttvnw.net/v1/playlist/CrgFdYLCP-67xxUeJANJwSd7R84PyR6fgwJJpD9Zi-5IFMZ7ajTO9FD1x4Ggpuyo0jmV66bQY9Ve_EbKLMPJIv6ER8QNcLOp9lTZAwOpVKFvuP33sdJoGUdLvXVfGzNMaxldd8wuetjpLkENibK76lC1cyGJPdR044vcmxC9KdBAJoxd2kce7DQzcmXdqam5hwSq_OT4Wyh8QPBLVD24oNVVjhB0WW4qC4R_Q31V8NlfcuLoAGhSn-KRd--ZvfZPUHuNwiAR5iEPz_B7-lEk3Tp1VMTyFJH6_yXRNLJ_ZYt1jck_JkwbIajqYNPYwb9q-RHQwSgm6709IqqRi8HwSKgtqqN042MbubYLLquBWVhdbZdAjJfj35_NXoC5JzSnaMx_Mfi1EtmhO7IIBTyV3mTtrpMgwUpj8zwMwTtaGNMU9MCJnotQQLL7QLGxTtCDJCjMyke739G6w-45-oiyxis6pK1cWlwH-YsEesHSrTIVWAWTI7t2JaXMdGLBdBBOsMahul9GUma02xLW825XMEjH4AzKJ5Y8xFcLGfkm_axPw9fBVU9hbpFOk8sqX4KXhuyHyu5RTTdGV01vIYSJ87pREn2EyFOsRKQ2F3kq03SkroNHnQAlwxUOH1TuLV6OmQqNkVCHGtozSvWqamAfLVBk6MXuqgzoq3gPQYpgYkTxN7oRolPID7uiIkz0GGkz_SXvCHhsnWbV0pHBsrEbbGUnccB6lbQ1DkVLMv7WHb64QaxoxZvCJ9dVAA2qKH-7X3_kbrrhwGwPmLW9L7kn_DwzIVU8k6cSGSC3Fs1_IAF7j7R78fleUHFsGJsXPhHYfdEDqmlAHLUzWjPazxdWXp2__n94o3DpV6_1u2kCFOci4zGbUoznbmjqQvwf1hk5CfUGWCOZmrgOK9IzXRc12pa9j5Z-Vnc03NDiGgy34zBx_yOrY13M3MogASoJZXUtd2VzdC0yMO0Q.m3u8",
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
                "url": "https://euc11.playl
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
                "url": "https://euc12.playlist.ttvnw.net/v1/playlist/CrgFyWgl8IpnSSzARWAlR3AJ_zdiRAhoOBBbqJNBcDbqYDBOOyiMTO6Ap_RVycpDC_eQufQpHdt-NuMeXlyoDhi7E1-GwVjYNgrkqf7L6UMivRORiLwrcVNmK1dgd5slvCPxlyUOmYZAdCheN2T-YW1sqS3xlhcHHqexE36Vou0iA-pL5P0s79HX4_Saok-zkSlD5U6xxrQyaTyzMsZQ1NVE6bFqxRYxGaZWm9lXZUx71X2kHF4RqqIW2rjL7ObZpH-mOlU3qnVldyA5uCOUrMQfoFH1T8t4XDR94KNxcoqSI9frnIVrzKQegshGHxUPBFgc5weUW0YaM1Jstcd_5V5OmEgAyZH62-vIUiRsmXWNpTf0lK3jkzhyDLmb3R6F4PJr8MaDh6MaVzmF2aisNq0xXpEc6FKAXV_yoES-vOBLIO6l0tJ120rs6gspeoLkt00McCXhJhNzcGItLGvUnycBvagcMTDS5fXWOPEoquLg_llIMIbfb8WzVDSIjPsDmo0Q_N3hgTBsukZc95bVF39u7A-zgsQkBiButH4pd1CFZ51eBFKEnQ0iwPAakWE_D-cJGvzMGYnT2StM7F9evZq87OiSLLSEJPNASfc3fkbHoSycvyUramwfEo5hlsR4bLF6TcFT5QcYTPIQW5LhI6DL7AR3CIDhrI1dqlxp8uZx-y-T6nNhxMy4MIOvW2s30i9aN-r0kZ60_Pmppse7CezxiQdIsQ1d12YKrWd01cOYEAuHndlEpDT5i6_q4dw0oCCQYgGvaxNhpvaMRfuGzyBdOwN5K53nqR2bkKMFsA_oQv5zy-dFhzC8MkgsR3eVM-5HG0WToqaYCEkK_a4N3ufLtnjooXQIMQeM1KtPPK3ky0ZonR721NLyQy-TilxpOq51cPjXJYxadkYoslMhEi72O2NICtatZZ_8GgxfSqoh_WI4ONT70GAgASoJZXUtd2VzdC0yMO0Q.m3u8",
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
            "url": "https://www.youtube.com/watch?v=F-Xs9s-q358",
            "title": "Harmonious Birds Chirping, Beautiful Stream Sounds,  Lovely Nature Sounds, Cozy Paradise",
            "thumbnailUrl": "https://i.ytimg.com/vi/F-Xs9s-q358/hq720.jpg?sqp=-oaymwE2CNAFEJQDSFXyq4qpAygIARUAAIhCGAFwAcABBvABAfgB_gmAAtAFigIMCAAQARhRIGUoJDAP&rs=AOn4CLBkVGnqkhfkb7WVS0afRKQzCZdvUQ",
            "genres": [],
            "status": 0,
            "initialized": false,
        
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
            "url": "https://www.youtube.com/watch?v=SYyvx6GE2UI",
            "title": "Nature Europe 4K • Calm Horizon with Deep Relaxing Music | Relaxation Film",
            "thumbnailUrl": "https://i.ytimg.com/vi/SYyvx6GE2UI/hq720.jpg?sqp=-oaymwEcCNAFEJQDSFXyq4qpAw4IARUAAIhCGAFwAcABBg==&rs=AOn4CLCbS-ScoF36irQsQln5pU3Qcf90lg",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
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
{
    "error": "ExampleProvider needs a part of the CloudStream app that Kura doesn't have (androidx.appcompat.app.AppCompatActivity).",
    "type": "NoClassDefFoundError",
    "trace": "java.lang.NoClassDefFoundError: androidx/appcompat/app/AppCompatActivity\n\tat com.example.ExamplePlugin.load(Unknown Source)\n\tat nobuyomi.host.cloudstream.CloudStreamPlugins.load(CloudStreamPlugins.kt:157)\n\tat nobuyomi.host.ExtensionRegistry.sources(ExtensionRegistry.kt:374)\n\tat nobuyomi.host.api.HostApi.sources(HostApi.kt:260)\n\tat nobuyomi.host.api.HostApi.dispatch(HostApi.kt:182)\n\tat nobuyomi.host.api.HostApi.access$dispatch(HostApi.kt:86)\n\tat nobuyomi.host.api.HostApi$call$1.invokeSuspend(HostApi.kt:103)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.k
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
{
    "error": "ExampleProvider needs a part of the CloudStream app that Kura doesn't have (androidx.appcompat.app.AppCompatActivity).",
    "type": "NoClassDefFoundError",
    "trace": "java.lang.NoClassDefFoundError: androidx/appcompat/app/AppCompatActivity\n\tat com.example.ExamplePlugin.load(Unknown Source)\n\tat nobuyomi.host.cloudstream.CloudStreamPlugins.load(CloudStreamPlugins.kt:157)\n\tat nobuyomi.host.ExtensionRegistry.sources(ExtensionRegistry.kt:374)\n\tat nobuyomi.host.api.HostApi.sources(HostApi.kt:260)\n\tat nobuyomi.host.api.HostApi.dispatch(HostApi.kt:182)\n\tat nobuyomi.host.api.HostApi.access$dispatch(HostApi.kt:86)\n\tat nobuyomi.host.api.HostApi$call$1.invokeSuspend(HostApi.kt:103)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.k
```

## stderr (last lines)

```
JSON input: .....itles":{"enable":false,"data":[]},"info":{"enable":true},"co.....
kotlinx.serialization.json.JsonDecodingException: Unexpected JSON token at offset 8911: Expected start of the object '{', but had '[' instead at path: $.subtitles.data
JSON input: .....itles":{"enable":false,"data":[]},"info":{"enable":true},"co.....
com.fasterxml.jackson.databind.exc.MismatchedInputException: Cannot deserialize value of type `java.util.LinkedHashMap<java.lang.String,com.lagradost.cloudstream3.extractors.Dailymotion$SubtitleData>` from Array value (token `JsonToken.START_ARRAY`)
JSON input: .....itles":{"enable":false,"data":[]},"info":{"enable":true},"co.....
kotlinx.serialization.json.JsonDecodingException: Unexpected JSON token at offset 8911: Expected start of the object '{', but had '[' instead at path: $.subtitles.data
JSON input: .....itles":{"enable":false,"data":[]},"info":{"enable":true},"co.....
com.fasterxml.jackson.databind.exc.MismatchedInputException: Cannot deserialize value of type `java.util.LinkedHashMap<java.lang.String,com.lagradost.cloudstream3.extractors.Dailymotion$SubtitleData>` from Array value (token `JsonToken.START_ARRAY`)
```
