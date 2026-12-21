# Extension formats probe

## aidoku https://aidoku-community.github.io/sources/index.min.json

```
index type dict; top keys ['name', 'sources']
214 entries; first entry: {"id": "ar.aasq", "name": "3asq", "version": 3, "iconURL": "icons/ar.aasq-v3.png", "downloadURL": "sources/ar.aasq-v3.aix", "languages": ["ar"], "contentRating": 0, "baseURL": "https://3asq.online", "minAppVersion": "0.8.3"}
package sources/ar.aasq-v3.aix: ['Payload/source.json', 'Payload/filters.json', 'Payload/icon.png', 'Payload/main.wasm']
source.json: {
	"info": {
		"id": "ar.aasq",
		"name": "3asq",
		"version": 3,
		"url": "https://3asq.online",
		"contentRating": 0,
		"languages": [
			"ar"
		],
		"minAppVersion": "0.8.3"
	}
}

Payload/filters.json: [
	{
		"type": "text",
		"id": "author",
		"title": "Author",
		"placeholder": "Author"
	},
	{
		"type": "text",
		"id": "artist",
		"title": "Artist",
		"placeholder": "Artist"
	},
	{
		"type": "sort",
		"id": "m_orderby",
		"title": "Order by",
		"canAscend": false,
		"options": [
			"العلاقة",
			"الأحدث",
			"أبجدي",
			"التقييم",
			"الشائع",
			"الاكثر مشاهدة"
		]
	},
	{
		"type": "multi-select",
		"id": "status[]",
		"title": "Status",
		"canExclude": false,
		"options": ["مستمرة", "مكتملة", "مُلغَاة", "متوقفة", "لم تُنشَر بعد"],
		"ids": ["on-going", "end", "canceled", "on-hold", "upco
package sources/en.aquamanga-v2.aix: ['Payload/source.json', 'Payload/filters.json', 'Payload/icon.png', 'Payload/main.wasm']
source.json: {
	"info": {
		"id": "en.aquamanga",
		"name": "Aqua Manga",
		"version": 2,
		"url": "https://aquareader.org",
		"contentRating": 1,
		"languages": [
			"en"
		],
		"minAppVersion": "0.8.3"
	}
}

Payload/filters.json: [
	{
		"id": "m_orderby",
		"type": "sort",
		"title": "Sort",
		"canAscend": false,
		"options": [
			"Default",
			"Latest",
			"A-Z",
			"Rating",
			"Trending",
			"Views",
			"Newest"
		]
	},
	{
		"id": "status[]",
		"type": "select",
		"title": "Status",
		"options": [
			"All",
			"Ongoing",
			"Completed",
			"Cancelled"
		],
		"ids": ["", "on-going", "end", "canceled"]
	},
	{
		"id": "genre[]",
		"type": "multi-select",
		"title": "Genres",
		"isGenre": true,
		"canExclude": false,
		"options": [
			"Manga",
			"Manhwa",
			"Manhua",
			"Academy",
			"Action",
			"Adaptation",
			"Adv
package sources/en.armageddon-v6.aix: ['Payload/source.json', 'Payload/filters.json', 'Payload/icon.png', 'Payload/main.wasm']
source.json: {
	"info": {
		"id": "en.armageddon",
		"name": "Armageddon",
		"version": 6,
		"url": "https://www.silentquill.net",
		"contentRating": 2,
		"languages": ["en"],
		"minAppVersion": "0.8.3"
	}
}

Payload/filters.json: [
	{
		"type": "multi-select",
		"id": "genre[]",
		"title": "Genre",
		"isGenre": true,
		"canExclude": false,
		"options": [
			"Action",
			"Adaptation",
			"Adult",
			"Adventure",
			"Comedy",
			"Completed",
			"Delinquents",
			"Demons",
			"Drama",
			"Ecchi",
			"Echi",
			"Erotica",
			"Fantasy",
			"Gender Bender",
			"Ghosts",
			"Gyaru",
			"Harem",
			"Hentai",
			"Horror",
			"isekai",
			"Josei",
			"Magic",
			"Martial Arts",
			"Mature",
			"Mecha",
			"Monster Girls",
			"Monsters",
			"Mystery",
			"Psychological",
			"Reincarnation",
			"Romance",
			"School Lif",
			"Scho
package sources/en.artlapsa-v1.aix: ['Payload/source.json', 'Payload/filters.json', 'Payload/icon.png', 'Payload/main.wasm', 'Payload/settings.json']
source.json: {
	"info": {
		"id": "en.artlapsa",
		"name": "Art Lapsa",
		"version": 1,
		"url": "https://artlapsa.com",
		"contentRating": 2,
		"languages": [
			"en"
		],
		"minAppVersion": "0.8.3"
	}
}

Payload/filters.json: [
	{
		"type": "sort",
		"id": "sort",
		"title": "Sort by",
		"canAscend": false,
		"options": [
			"Default",
			"Latest",
			"Oldest",
			"Popular",
			"Most Viewed",
			"Most Rated"
		]
	},
	{
		"type": "select",
		"id": "status",
		"title": "Status",
		"options": [
			"All",
			"Ongoing",
			"Completed",
			"Dropped",
			"On Hold",
			"Soon"
		],
		"ids": [
			"",
			"ongoing",
			"completed",
			"droped",
			"onhold",
			"soon"
		]
	},
	{
		"type": "select",
		"id": "type",
		"title": "Type",
		"options": [
			"All",
			"Manhwa",
			"Manhua",
			"Manga",
			"Comic",
			"Anthology"
		],
	
Payload/settings.json: [
	{
		"type": "group",
		"title": "Chapters",
		"items": [
			{
				"type": "switch",
				"key": "showLocked",
				"title": "Show Locked Chapters",
				"default": false,
				"refreshes": [
					"content"
				]
			}
		]
	}
]

package sources/en.asmotoon-v1.aix: ['Payload/source.json', 'Payload/filters.json', 'Payload/icon.png', 'Payload/main.wasm']
source.json: {
	"info": {
		"id": "en.asmotoon",
		"name": "Asmodeus Scans",
		"version": 1,
		"url": "https://asmotoon.com",
		"contentRating": 0,
		"languages": [
			"en"
		],
		"minAppVersion": "0.8.3"
	},
	"config": {
		"supportsTagSearch": true
	}
}

Payload/filters.json: [
	{
		"type": "sort",
		"id": "sort",
		"title": "Sort",
		"canAscend": false,
		"options": [
			"Latest",
			"Trending",
			"Popular",
			"Most Viewed",
			"Top Rated",
			"A–Z",
			"Z–A"
		]
	},
	{
		"type": "select",
		"id": "type",
		"title": "Type",
		"options": [
			"All",
			"Manhwa",
			"Manhua",
			"Mangatoon",
			"Manga",
			"Novel"
		],
		"ids": [
			"",
			"manhwa",
			"manhua",
			"mangatoon",
			"manga",
			"novel"
		]
	},
	{
		"type": "select",
		"id": "status",
		"title": "Status",
		"options": [
			"All",
			"Ongoing",
			"Completed"
		],
		"ids": [
			"",
			"ongoing",
			"c
package sources/en.asurascans-v20.aix: ['Payload/source.json', 'Payload/filters.json', 'Payload/icon.png', 'Payload/main.wasm', 'Payload/settings.json']
source.json: {
	"info": {
		"id": "en.asurascans",
		"name": "Asura Scans",
		"version": 20,
		"url": "https://asurascans.com",
		"contentRating": 0,
		"languages": ["en"],
		"minAppVersion": "0.7.1"
	},
	"listings": [
		{
			"id": "Ranking",
			"kind": 1
		}
	],
	"config": {
		"breakingChangeVersion": 12
	}
}

Payload/filters.json: [
	{
		"type": "sort",
		"id": "sort",
		"canAscend": true,
		"options": ["Latest Update", "Popular", "Rating", "A-Z", "Newest"]
	},
	{
		"type": "select",
		"id": "status",
		"title": "Status",
		"options": ["All", "Ongoing", "Completed", "Hiatus", "Dropped"],
		"ids": ["", "ongoing", "completed", "hiatus", "dropped"]
	},
	{
		"type": "select",
		"id": "type",
		"title": "Type",
		"options": ["Any", "Manhwa", "Manhua", "Mangatoon"],
		"ids": ["", "manhwa", "manhua", "manga"]
	},
	{
		"type": "multi-select",
		"title": "Genre",
		"id": "genres",
		"isGenre": true,
		"canExclude": false,
		"opt
Payload/settings.json: [
	{
		"type": "group",
		"title": "SETTINGS",
		"items": [
			{
				"type": "switch",
				"key": "showLocked",
				"title": "Show Locked Chapters",
				"default": true
			}
		]
	},
	{
		"type": "group",
		"items": [
			{
				"type": "login",
				"key": "login",
				"notification": "login",
				"method": "web",
				"title": "LOGIN",
				"url": "https://asurascans.com/login",
				"refreshes": ["listings"]
			}
		]
	}
]

package sources/en.athreascans-v2.aix: ['Payload/source.json', 'Payload/filters.json', 'Payload/icon.png', 'Payload/main.wasm']
source.json: {
	"info": {
		"id": "en.athreascans",
		"name": "Athrea Scans",
		"version": 2,
		"url": "https://athreascans.com",
		"contentRating": 2,
		"languages": ["en"],
		"minAppVersion": "0.8.3"
	}
}

Payload/filters.json: [
	{
		"type": "multi-select",
		"id": "genre[]",
		"title": "Genre",
		"isGenre": true,
		"canExclude": false,
		"options": [
			"Action",
			"Adaptation",
			"Adult",
			"Adventure",
			"Age Gap",
			"Childhood Friends",
			"Comedy",
			"Crime",
			"Drama",
			"Ecchi",
			"Fantasy",
			"Free",
			"Harem",
			"Historical",
			"Horror",
			"Incest",
			"Isekai",
			"Josei",
			"Mature",
			"Mystery",
			"Office Workers",
			"One-shot",
			"Psychological",
			"Reverse Harem",
			"Romance",
			"School Life",
			"Sci-fi",
			"Seinen",
			"Shoujo Ai",
			"Slice of Life",
			"Smut",
			"Supernatura
package sources/en.atsumaru-v2.aix: ['Payload/source.json', 'Payload/filters.json', 'Payload/icon.png', 'Payload/main.wasm', 'Payload/settings.json']
source.json: {
	"info": {
		"id": "en.atsumaru",
		"name": "Atsumaru",
		"version": 2,
		"url": "https://atsu.moe",
		"contentRating": 1,
		"languages": [
			"en"
		],
		"minAppVersion": "0.7.1"
	},
	"config": {
		"supportsTagSearch": true
	},
	"listings": [
		{
			"id": "popular",
			"name": "Popular"
		},
		{
			"id": "hotUpdates",
			"name": "Hot Updates"
		},
		{
			"id": "rising",
			"name": "Rising"
		},
		{
			"id": "topRated",
			"name": "Top Rated"
		},
		{
			"id": "recentlyAdded",
			"name": "Recently Added"
		}
	]
}

Payload/filters.json: [
	{
		"type": "sort",
		"id": "sort",
		"title": "Sort",
		"options": [
			"Popularity",
			"Title",
			"Trending",
			"Recently Added",
			"Release Date",
			"Top Rated",
			"Hot Updates",
			"Recently Updated",
			"Rising",
			"Hot Arrivals",
			"Most Bookmarked",
			"Most Talked About",
			"Binge-Worthy",
			"Most Polarizing",
			"Hidden Gems",
			"Random"
		]
	},
	{
		"type": "multi-select",
		"id": "genre",
		"title": "Genres",
		"isGenre": true,
		"canExclude": true,
		"options": [
			"Action",
			"Adult",
			"Adventure",
			"Boys Love",
			"Comedy",
			"Drama",
			"Fantasy",
			"Girls 
Payload/settings.json: [
	{
		"type": "group",
		"title": "Content",
		"footer": "Applies to the home page, listings and search; the Content Type and Content Rating filters override them for one search. Titles the site leaves unrated are rated from their genres: Hentai as Pornographic, Adult and Smut as Erotica.",
		"items": [
			{
				"type": "multi-select",
				"key": "contentTypes",
				"title": "Content Types",
				"values": [
					"Manga",
					"Manwha",
					"Manhua",
					"OEL",
					"Other",
					"Novel"
				],
				"titles": [
					"Manga",
					"Manhwa",
					"Manhua",
					"OEL",
					"Other",
					"Novel"
package sources/en.batcave-v3.aix: ['Payload/source.json', 'Payload/filters.json', 'Payload/icon.png', 'Payload/main.wasm', 'Payload/settings.json']
source.json: {
	"info": {
		"id": "en.batcave",
		"name": "BatCave",
		"version": 3,
		"url": "https://batcave.biz",
		"contentRating": 0,
		"languages": ["en"],
		"minAppVersion": "0.7.1"
	},
	"config": {
		"hidesFiltersWhileSearching": true
	}
}

Payload/filters.json: [
	{
		"id": "year_of_issue",
		"title": "Year of Issue",
		"type": "range",
		"min": 0,
		"decimal": false
	},
	{
		"type": "multi-select",
		"id": "genre",
		"title": "Genres",
		"isGenre": true,
		"options": [
			"Action",
			"Adventure",
			"Anthology",
			"Anthropomorphic",
			"Biography",
			"Children",
			"Comedy",
			"Crime",
			"Drama",
			"Family",
			"Fantasy",
			"Fighting",
			"Graphic Novels",
			"Historical",
			"Horror",
			"Leading Ladies",
			"LGBTQ",
			"Literature",
			"Manga",
			"Martial Arts",
			"Mature",
			"Military",
			"Mini-Series",
			"Movies & TV",
			"Music",
		
Payload/settings.json: [
	{
		"type": "group",
		"title": "Verify Access",
		"items": [
			{
				"type": "login",
				"method": "web",
				"url": "https://batcave.biz/",
				"key": "verify",
				"title": "Verify BatCave Access",
				"logoutTitle": "Re-Verify BatCave Access",
				"notification": "verify",
				"refreshes": ["content"]
			}
		],
		"footer": "Open this if BatCave fails to load."
	}
]

package sources/en.bunmanga-v1.aix: ['Payload/source.json', 'Payload/filters.json', 'Payload/icon.png', 'Payload/main.wasm', 'Payload/settings.json']
source.json: {
	"info": {
		"id": "en.bunmanga",
		"name": "BunManga",
		"version": 1,
		"url": "https://bunmanga.com",
		"contentRating": 2,
		"languages": [
			"en"
		],
		"minAppVersion": "0.8.3"
	}
}

Payload/filters.json: [
	{
		"type": "sort",
		"id": "m_orderby",
		"title": "Order by",
		"canAscend": false,
		"options": [
			"Relevance",
			"Latest",
			"A-Z",
			"Rating",
			"Trending",
			"Most Views",
			"New"
		]
	},
	{
		"type": "multi-select",
		"id": "status[]",
		"title": "Status",
		"canExclude": false,
		"options": [
			"Ongoing",
			"Completed",
			"Canceled",
			"On Hold",
			"Upcoming"
		],
		"ids": [
			"on-going",
			"end",
			"canceled",
			"on-hold",
			"upcoming"
		]
	},
	{
		"type": "select",
		"id": "adult",
		"title": "Adult content",
		"hideFromHeader": true,
		"options": [
			"All",
			
Payload/settings.json: [
	{
		"type": "group",
		"items": [
			{
				"type": "switch",
				"key": "showLocked",
				"title": "Show Locked Chapters",
				"default": false,
				"refreshes": ["content"]
			}
		]
	}
]

package sources/en.chikari-v5.aix: ['Payload/source.json', 'Payload/filters.json', 'Payload/icon.png', 'Payload/main.wasm', 'Payload/settings.json']
source.json: {
	"info": {
		"id": "en.chikari",
		"name": "Chikari",
		"version": 5,
		"url": "https://chikari.moe",
		"contentRating": 1,
		"languages": ["en"],
		"minAppVersion": "0.8.3"
	},
	"listings": [
		{
			"id": "popular",
			"name": "Popularity"
		},
		{
			"id": "top_rated",
			"name": "Top Rated"
		},
		{
			"id": "bingeable",
			"name": "Complete & Bingeable"
		},
		{
			"id": "gems",
			"name": "Hidden Gems"
		},
		{
			"id": "trending",
			"name": "Trending"
		},
		{
			"id": "updated",
			"name": "Recently Updated"
		},
		{
			"id": "added",
			"name": "Recently Added"
		},
		{
			"id": "most_bookmarked",
			"name": "Most Bookmarked"
		},
		{
			"id": "random",
			"name": "Random"
		}
	]
}

Payload/filters.json: [
	{
		"type": "sort",
		"id": "sort",
		"title": "Sort",
		"canAscend": false,
		"options": [
			"Popularity",
			"Top Rated",
			"Complete & Bingeable",
			"Hidden Gems",
			"Trending",
			"Recently Updated",
			"Recently Added",
			"Most Bookmarked",
			"Random"
		],
		"ids": [
			"popular",
			"top_rated",
			"bingeable",
			"gems",
			"trending",
			"updated",
			"added",
			"most_bookmarked",
			"random"
		],
		"default": {
			"index": 0,
			"ascending": false
		}
	},
	{
		"type": "multi-select",
		"id": "types",
		"title": "Type",
		"canExclude": true,
		"options": [
			"Manga",
			"Man
Payload/settings.json: [
	{
		"type": "group",
		"title": "Content",
		"items": [
			{
				"type": "multi-select",
				"key": "types",
				"title": "Types",
				"titles": [
					"Manga",
					"Manhwa",
					"Manhua",
					"OEL",
					"Novel"
				],
				"values": [
					"manga",
					"manhwa",
					"manhua",
					"oel",
					"novel"
				],
				"default": [],
				"refreshes": [
					"content"
				]
			},
			{
				"type": "multi-select",
				"key": "status",
				"title": "Status",
				"titles": [
					"Releasing",
					"Completed",
					"Hiatus",
					"Cancelled"
				],
				"values": [
					"releasing",
					"completed
package sources/en.cocomic-v1.aix: ['Payload/source.json', 'Payload/filters.json', 'Payload/icon.png', 'Payload/main.wasm', 'Payload/settings.json']
source.json: {
	"info": {
		"id": "en.cocomic",
		"name": "Cocomic",
		"version": 1,
		"url": "https://cocomic.co",
		"contentRating": 2,
		"languages": [
			"en"
		],
		"minAppVersion": "0.8.3"
	}
}

Payload/filters.json: [
	{
		"type": "sort",
		"id": "m_orderby",
		"title": "Order by",
		"canAscend": false,
		"options": [
			"Relevance",
			"Latest",
			"A-Z",
			"Rating",
			"Trending",
			"Most Views",
			"New"
		]
	},
	{
		"type": "text",
		"id": "artist",
		"title": "Artist",
		"placeholder": "Artist",
		"hideFromHeader": true
	},
	{
		"type": "text",
		"id": "release",
		"title": "Release Year",
		"placeholder": "Year",
		"hideFromHeader": true
	},
	{
		"type": "select",
		"id": "adult",
		"title": "Adult content",
		"options": [
			"All",
			"None adult content",
			"Only adult content"
		],
		"ids": [

Payload/settings.json: [
	{
		"type": "group",
		"title": "Chapters",
		"items": [
			{
				"type": "switch",
				"key": "showLocked",
				"title": "Show Locked Chapters",
				"default": false,
				"refreshes": [
					"content"
				]
			}
		]
	}
]

imports: defaults.get:f, defaults.set:f, env.abort:f, env.print:f, env.send_partial_result:f, html.attr:f, html.base_uri:f, html.child_nodes:f, html.children:f, html.data:f, html.get:f, html.has_class:f, html.html:f, html.id:f, html.kind:f, html.own_text:f, html.parent:f, html.parse_fragment:f, html.select:f, html.select_first:f, html.size:f, html.tag_name:f, html.text:f, net.data_len:f, net.get_header:f, net.get_status_code:f, net.html:f, net.init:f, net.read_data:f, net.send:f, net.send_all:f, net.set_body:f, net.set_header:f, net.set_rate_limit:f, net.set_url:f, std.buffer_len:f, std.current_date:f, std.destroy:f, std.parse_date:f, std.read_buffer:f
exports: free_result:0, get_filters:0, get_home:0, get_image_request:0, get_listings:0, get_manga_list:0, get_manga_update:0, get_page_list:0, get_search_manga_list:0, get_settings:0, handle_deep_link:0, handle_key_migration:0, handle_notification:0, handle_web_login:0, memory:2, start:0
```

## aidoku https://raw.githubusercontent.com/Skittyblock/aidoku-community-sources/gh-pages/index.min.json

```
index type list; top keys -
34 entries; first entry: {"id": "en.arcrelight", "name": "Arc-Relight", "file": "en.arcrelight-v3.aix", "icon": "en.arcrelight-v3.png", "lang": "en", "version": 3, "nsfw": 0}
https://raw.githubusercontent.com/Skittyblock/aidoku-community-sources/gh-pages/en.arcrelight-v3.aix: HTTP Error 404: Not Found
https://raw.githubusercontent.com/Skittyblock/aidoku-community-sources/gh-pages/en.assortedscans-v4.aix: HTTP Error 404: Not Found
https://raw.githubusercontent.com/Skittyblock/aidoku-community-sources/gh-pages/en.dynastyscans-v3.aix: HTTP Error 404: Not Found
https://raw.githubusercontent.com/Skittyblock/aidoku-community-sources/gh-pages/en.galaxydegenscans-v1.aix: HTTP Error 404: Not Found
https://raw.githubusercontent.com/Skittyblock/aidoku-community-sources/gh-pages/en.hentai2read-v2.aix: HTTP Error 404: Not Found
https://raw.githubusercontent.com/Skittyblock/aidoku-community-sources/gh-pages/en.lhtranslation-v4.aix: HTTP Error 404: Not Found
https://raw.githubusercontent.com/Skittyblock/aidoku-community-sources/gh-pages/en.mangademon-v5.aix: HTTP Error 404: Not Found
https://raw.githubusercontent.com/Skittyblock/aidoku-community-sources/gh-pages/en.mangafox-v4.aix: HTTP Error 404: Not Found
https://raw.githubusercontent.com/Skittyblock/aidoku-community-sources/gh-pages/en.mangakatana-v3.aix: HTTP Error 404: Not Found
https://raw.githubusercontent.com/Skittyblock/aidoku-community-sources/gh-pages/en.mangapill-v2.aix: HTTP Error 404: Not Found
https://raw.githubusercontent.com/Skittyblock/aidoku-community-sources/gh-pages/en.mangareadorg-v1.aix: HTTP Error 404: Not Found
https://raw.githubusercontent.com/Skittyblock/aidoku-community-sources/gh-pages/en.mangatx-v9.aix: HTTP Error 404: Not Found
imports: 
exports: 
```

## paperback https://paperback-ios.github.io/extensions-default/0.8/

```
versioning keys ['buildTime', 'sources', 'builtWith']; builtWith {'toolchain': '0.8.0-alpha.47', 'types': '0.8.0-alpha.47'}
1 sources; first: {"id": "Paperback", "name": "Paperback", "author": "Lemon | Faizan Durrani", "desc": "Komga client extension for Paperback", "website": "https://github.com/FramboisePi", "contentRating": "EVERYONE", "version": "1.3.1", "icon": "icon.png", "tags": [{"text": "Self hosted", "type": "danger"}], "websiteBaseURL": "https://komga.org", "intents": 39}
Paperback/index.js: 118686 bytes; starts '(function(f){if(typeof exports==="object"&&typeof module!=="undefined"){module.exports=f()}else if(typeof define==="function"&&define.amd){define([],f)}else{var g;if(typeof window!=="undefined"){g=window}else if(typeof global!=="undefined"){g=global}else if(typeof self!=="undefined"){g=self}else{g=t'; ends '}),\n            ]\n        })\n    });\n};\nexports.testServerSettingsMenu = testServerSettingsMenu;\nconst resetSettingsButton = (stateManager) => {\n    return App.createDUIButton({\n        id: \'reset\',\n        label: \'Reset to Default\',\n        onTap: () => (0, Common_1.setStateData)(stateManager, {})\n    });\n};\nexports.resetSettingsButton = resetSettingsButton;\n\n},{"./Common":65}]},{},[67])(67)\n});\n'
  'exports.' x70
  'var Sources' x0
  'Sources =' x1
  'globalThis' x0
  'module.exports' x1
  'require(' x69
calls: createRequestx15, schedulex13, createBufferx9, createTagSectionx7, createDUISectionx6, createTagx6, createDUIBindingx6, createHomeSectionx5, createPartialSourceMangax4, createPagedResultsx4, createDUIFormx3, createDUILabelx3, createDUISwitchx3, createKomgaAPIx2, createAuthorizationStringx2, createDUINavigationButtonx2, createDUIInputFieldx2, createSourceStateManagerx1, createRequestManagerx1, createSourceMangax1, createMangaInfox1, createChapterx1, createChapterDetailsx1, createMangaUpdatesx1, createDUIMultilineLabelx1, createDUISecureInputFieldx1, createDUIButtonx1
methods: getx6, setx6, getTagsx2, interceptResponsex1, interceptRequestx1, getSourceMenux1, getMangaDetailsx1, getChaptersx1, getChapterDetailsx1, getSearchResultsx1, getHomePageSectionsx1, getViewMoreItemsx1, filterUpdatedMangax1, getMangaProgressManagementFormx1, processChapterReadActionQueuex1
```

## paperback https://thenetsky.github.io/extensions-generic-0.8/ failed

```
<HTTPError 404: 'Not Found'>
```

## paperback https://thenetsky.github.io/extensions-generic-0.8/0.8/ failed

```
<HTTPError 404: 'Not Found'>
```
