# CloudStream live test

Branch: feature/cloudstream at 302a8ee, Mon Dec 21 15:34:37 UTC 2026


## repo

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
            "thumbnailUrl": "https://s2.dmcdn.net/v/h-QvI1hAKO-Nj8aCW/x360",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://www.dailymotion.com/video/xc79ayu",
            "title": "Famine To Feast Millie's Heavenly Market - Full Series",
            "thumbnailUrl": "https://s1.dmcdn.net/v/h-RR61hAKNnhjPFr4/x360",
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
    "thumbnailUrl": "https://s1.dmcdn.net/v/h-QvI1hAKO-wQkdta/x720",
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
            "thumbnailUrl": "https://s1.dmcdn.net/v/h-QvI1hAKO-Nj8aCW/x360",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://www.dailymotion.com/video/xc79ayu",
            "title": "Famine To Feast Millie's Heavenly Market - Full Series",
            "thumbnailUrl": "https://s2.dmcdn.net/v/h-RR61hAKNnhjPFr4/x360",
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
    "thumbnailUrl": "https://s2.dmcdn.net/v/h-QvI1hAKO-wQkdta/x720",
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
            "url": "https://archive.org/details/CTV_20261118_203000",
            "title": "CTV : November 19, 2026 4:30am-5:00am TST",
            "thumbnailUrl": "https://archive.org/services/img/CTV_20261118_203000",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://archive.org/details/ALARABIYA_20261119_080000",
            "title": "ALARABIYA : November 19, 2026 11:00am-11:31am AST",
            "thumbnailUrl": "https://archive.org/services/img/ALARABIYA_20261119_080000",
            "genres": [],
            "status": 0,
            "initializ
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
    "error": "Error loading: Invalid JSON response",
    "type": "ErrorLoadingException",
    "trace": "com.lagradost.cloudstream3.ErrorLoadingException: Error loading: Invalid JSON response\n\tat recloudstream.InternetArchiveProvider.load(InternetArchiveProvider.kt:95)\n\tat recloudstream.InternetArchiveProvider$load$1.invokeSuspend(InternetArchiveProvider.kt)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:34)\n\tat kotlinx.coroutines.DispatchedTask.run(DispatchedTask.kt:100)\n\tat kotlinx.coroutines.EventLoopImplBase.processNextEvent(EventLoop.common.kt:256)\n\tat kotlinx.coroutines.BlockingCoroutine.joinBlocking(Builders.kt:54)\n\tat kotlinx.coroutines.BuildersKt__BuildersKt.runBlockingImpl(Builders.kt:30)\n\tat kotlinx.coroutines.BuildersKt.r
```
episodes: 3
```
{
    "error": "Error loading: Invalid JSON response",
    "type": "ErrorLoadingException",
    "trace": "com.lagradost.cloudstream3.ErrorLoadingException: Error loading: Invalid JSON response\n\tat recloudstream.InternetArchiveProvider.load(InternetArchiveProvider.kt:95)\n\tat recloudstream.InternetArchiveProvider$load$1.invokeSuspend(InternetArchiveProvider.kt)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:34)\n\tat kotlinx.coroutines.DispatchedTask.run(DispatchedTask.kt:100)\n\tat kotlinx.coroutines.EventLoopImplBase.processNextEvent(EventLoop.common.kt:256)\n\tat kotlinx.coroutines.BlockingCoroutine.joinBlocking(Builders.kt:54)\n\tat kotlinx.coroutines.BuildersKt__BuildersKt.runBlockingImpl(Builders.kt:30)\n\tat kotlinx.coroutines.BuildersKt.r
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
            "url": "https://archive.org/details/CTV_20261118_203000",
            "title": "CTV : November 19, 2026 4:30am-5:00am TST",
            "thumbnailUrl": "https://archive.org/services/img/CTV_20261118_203000",
            "genres": [],
            "status": 0,
            "initialized": false,
            "hasSeasons": false
        },
        {
            "url": "https://archive.org/details/ALARABIYA_20261119_080000",
            "title": "ALARABIYA : November 19, 2026 11:00am-11:31am AST",
            "thumbnailUrl": "https://archive.org/services/img/ALARABIYA_20261119_080000",
            "genres": [],
            "status": 0,
            "initializ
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
    "error": "Error loading: Invalid JSON response",
    "type": "ErrorLoadingException",
    "trace": "com.lagradost.cloudstream3.ErrorLoadingException: Error loading: Invalid JSON response\n\tat recloudstream.InternetArchiveProvider.load(Unknown Source)\n\tat recloudstream.InternetArchiveProvider$load$1.invokeSuspend(Unknown Source)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:34)\n\tat kotlinx.coroutines.DispatchedTask.run(DispatchedTask.kt:100)\n\tat kotlinx.coroutines.EventLoopImplBase.processNextEvent(EventLoop.common.kt:256)\n\tat kotlinx.coroutines.BlockingCoroutine.joinBlocking(Builders.kt:54)\n\tat kotlinx.coroutines.BuildersKt__BuildersKt.runBlockingImpl(Builders.kt:30)\n\tat kotlinx.coroutines.BuildersKt.runBlockingImpl(Unknown Sour
```
episodes: 3
```
{
    "error": "Error loading: Invalid JSON response",
    "type": "ErrorLoadingException",
    "trace": "com.lagradost.cloudstream3.ErrorLoadingException: Error loading: Invalid JSON response\n\tat recloudstream.InternetArchiveProvider.load(Unknown Source)\n\tat recloudstream.InternetArchiveProvider$load$1.invokeSuspend(Unknown Source)\n\tat kotlin.coroutines.jvm.internal.BaseContinuationImpl.resumeWith(ContinuationImpl.kt:34)\n\tat kotlinx.coroutines.DispatchedTask.run(DispatchedTask.kt:100)\n\tat kotlinx.coroutines.EventLoopImplBase.processNextEvent(EventLoop.common.kt:256)\n\tat kotlinx.coroutines.BlockingCoroutine.joinBlocking(Builders.kt:54)\n\tat kotlinx.coroutines.BuildersKt__BuildersKt.runBlockingImpl(Builders.kt:30)\n\tat kotlinx.coroutines.BuildersKt.runBlockingImpl(Unknown Sour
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
                "url": "https://euc11.playlist.ttvnw.net/v1/playlist/CrcFPwwVvbAvGMSHaJ7n4X_W7eyzy1Cmt9rbt6I5rpziuJzKXBBh4yPwAn4WD4XYkPbfYOF9fN5CCvL7jQXHWsBYPDIZJ7YknANQkEScqPLBY12TEJwpNQCbkrynkr9Rp69e_yQhYXVgqDUkLnoV26GqcqiV9tJ5CqTgt8jzNEAaMji1Oz3gqGK3xwCPF1VGZkBC991Rjg2hLTU6KC23F0M6Q4mVj06CqoXMhvKzPIlFsfBVYgmdqq9DTGHtXZ4v2FgRssDIZJnSY6gC3IwBEo9ngNXbfiE0zLUzjE_PM-sB-qqiPyE8UFAlATlNA38M2TYuGrk_PJurl1GBLlLJEKNvQbkfAGS9I6PFfA8E1uPQ46KYm5BzHDGgcpVAT1KQjjCPx2GZfffuQNXg1tqLV6iMZHFS5w1G929LO3D1exuolYlUam0VlY_fSOIH_Mo1Es6sRUSIYVLcOLfcvs4QvM87gAINLAkTnc1d1wiAPI6-ZDRzlIDvd02nEXXZRKSU0Jt8e6Z0FBX3Cnjry6kfViGbtxGXv_B5iVZQRkqyCJzXsSG0uNaJRbriAGyqcYGVIM1L9joA3aDHEYVovjK_RrQ7sPOcxs00yIQV-V6neBoKF8PiJSVFZ2t4CwfXsnt7UjAGYP42fNHenVF2vfpsB91jLWgE-FUcdRPH81o3c-pQ-B0PRZlPRENILwKiPz_7WXS328fAeV4Hmc2DfjezZMK7N8oKkbTm7Cz99fqAhRrHfueRQvsmx4-xeG__sJf82xrKmhNw_xxnbkAHm6tQbV718obAxktthPNHD6gtIQ866xvqK_KQcMtYnbX0gvo89gGkNHZjsGLuGc9YTV-CrYLItberhmI0TrTICiuFWfYVRVNBVfyqt8XqA19YW_bR68x-waDJOb1lG6dWUx6aCb9eslLeGtV80MsaDKO5Fqr1qiasI-T_PyABKglldS13ZXN0LTIw7RA.m3u8",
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
                "url": "https://euc11.playli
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
                "url": "https://euc12.playlist.ttvnw.net/v1/playlist/CrgFnwFYyaPNxSZWCfsISbbRMHmE5cvFUazCmEzY5XAOUAYWIp2kz4F_Pzj4ynibqcwYZMix27lCncRh0otOsSk_UOeoaBuQ9CvSCkox-85PiPSNSgQclxhyn3oQ_Kw7e4Xr-Fe3ZvGbK63mqH301YjV9uhsa4u9hoDsZClgKwZBmC43sE2Xe_yGZj3NdB2UXLoW0kC4o9x-q2X3BdngKnP_Gpf28zkJiZHQQian5Yf7QprD8t5-b6rCIrfxuEVZ6lq4tdLM86U1a7ynZkkt64L25Pvog_kA7lobocqjdFGaYJvZqIy7irKvwIghcm5yYSPORcDrvjy0s6i6WhPj7oc5Q55rASJHudOzrbk4AughxtgjIXRCVRfgV78tsS9I0wXt2U7GLPuZoDc44nh0JR-P0jx5CN6PpOfpQLGRaaRhwdfduZaLoqcM1aRUizVVjH9zDPbLBX1QTLkSnLyGO8jtrrqfonK8tdi93m62-BfftEsa8hIugfypYhuBKiRyOe3Ej8K3UslkPeI4FJ8Rf68OQh7be9VdsrOi22BMhR20WMgrIIHThh93lvtExCFI4lkn98hF1KX91f9IgZUDT0FzPcASrV-OREzrjMi4iyrwoNv7LWwNYWv49WQunAXxXQaBAPqxdymi43Ub22mM-3ThBlElBaR6POCrhS8oMVLoGlntW4p47uaqdlLzX1zgV_4wa4hIFCQyWVrOMUyen3Tch616IItJhp900QlH8qTVLef0Nu54vMJ6i8v3pEpLsutoMiNQ64wS4ATZaf2XeVBOLuVO-VVe40tMCkJo-wrgUlr4HT2F9-rYoamMbeLbMH-KivnWJbL89FOdg6nnXR0k7RW_rXgdk6sz8GqD15NbUtjmzwD1XVmQrQL3aOzdmXGKgL9Y_TJZWrjxaKMkT1imLzMBVW4FSCZeGgwh8j9PDl0Wz2hjgoAgASoJZXUtd2VzdC0yMO0Q.m3u8",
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
popular: 0	
```
{
    "error": "downloader is null",
    "type": "NullPointerException",
    "trace": "java.lang.NullPointerException: downloader is null\n\tat java.base/java.util.Objects.requireNonNull(Objects.java:259)\n\tat org.schabi.newpipe.extractor.Extractor.<init>(Extractor.java:41)\n\tat org.schabi.newpipe.extractor.ListExtractor.<init>(ListExtractor.java:37)\n\tat org.schabi.newpipe.extractor.kiosk.KioskExtractor.<init>(KioskExtractor.java:37)\n\tat org.schabi.newpipe.extractor.services.youtube.extractors.kiosk.YoutubeTrendingExtractor.<init>(YoutubeTrendingExtractor.java:60)\n\tat org.schabi.newpipe.extractor.services.youtube.YoutubeService.lambda$getKioskList$5(YoutubeService.java:225)\n\tat org
```
search: 0
```
{
    "error": "downloader is null",
    "type": "NullPointerException",
    "trace": "java.lang.NullPointerException: downloader is null\n\tat java.base/java.util.Objects.requireNonNull(Objects.java:259)\n\tat org.schabi.newpipe.extractor.Extractor.<init>(Extractor.java:41)\n\tat org.schabi.newpipe.extractor.ListExtractor.<init>(ListExtractor.java:37)\n\tat org.schabi.newpipe.extractor.search.SearchExtractor.<init>(SearchExtractor.java:23)\n\tat org.schabi.newpipe.extractor.services.youtube.ext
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
popular: 0	
```
{
    "error": "downloader is null",
    "type": "NullPointerException",
    "trace": "java.lang.NullPointerException: downloader is null\n\tat java.base/java.util.Objects.requireNonNull(Objects.java:259)\n\tat org.schabi.newpipe.extractor.Extractor.<init>(Extractor.java:41)\n\tat org.schabi.newpipe.extractor.ListExtractor.<init>(ListExtractor.java:37)\n\tat org.schabi.newpipe.extractor.kiosk.KioskExtractor.<init>(KioskExtractor.java:37)\n\tat org.schabi.newpipe.extractor.services.youtube.extractors.kiosk.YoutubeTrendingExtractor.<init>(YoutubeTrendingExtractor.java:60)\n\tat org.schabi.newpipe.extractor.services.youtube.YoutubeService.lambda$getKioskList$5(YoutubeService.java:225)\n\tat org
```
search: 0
```
{
    "error": "downloader is null",
    "type": "NullPointerException",
    "trace": "java.lang.NullPointerException: downloader is null\n\tat java.base/java.util.Objects.requireNonNull(Objects.java:259)\n\tat org.schabi.newpipe.extractor.Extractor.<init>(Extractor.java:41)\n\tat org.schabi.newpipe.extractor.ListExtractor.<init>(ListExtractor.java:37)\n\tat org.schabi.newpipe.extractor.search.SearchExtractor.<init>(SearchExtractor.java:23)\n\tat org.schabi.newpipe.extractor.services.youtube.ext
```

## stderr (last lines)

```
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
JSON input: .....itles":{"enable":false,"data":[]},"info":{"enable":true},"co.....
kotlinx.serialization.json.JsonDecodingException: Unexpected JSON token at offset 8911: Expected start of the object '{', but had '[' instead at path: $.subtitles.data
JSON input: .....itles":{"enable":false,"data":[]},"info":{"enable":true},"co.....
com.fasterxml.jackson.databind.exc.MismatchedInputException: Cannot deserialize value of type `java.util.LinkedHashMap<java.lang.String,com.lagradost.cloudstream3.extractors.Dailymotion$SubtitleData>` from Array value (token `JsonToken.START_ARRAY`)
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
com.fasterxml.jackson.databind.exc.MismatchedInputException: Cannot deserialize value of type `java.lang.String` from Array value (token `JsonToken.START_ARRAY`)
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
com.fasterxml.jackson.databind.exc.MismatchedInputException: Cannot deserialize value of type `java.lang.String` from Array value (token `JsonToken.START_ARRAY`)
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
com.fasterxml.jackson.databind.exc.MismatchedInputException: Cannot deserialize value of type `java.lang.String` from Array value (token `JsonToken.START_ARRAY`)
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
com.fasterxml.jackson.databind.exc.MismatchedInputException: Cannot deserialize value of type `java.lang.String` from Array value (token `JsonToken.START_ARRAY`)
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
kotlin-logging: initializing... active logger factory: Slf4jLoggerFactory
```
