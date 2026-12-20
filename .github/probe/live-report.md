# Aidoku live test

Branch: feature/kura-extensions at aa3f921, Sun Dec 20 08:59:05 UTC 2026

```
✔ Test integersAreZigzaggedVarints() passed after 0.001 seconds.
✔ Test stringsListsMapsAndOptionalsRoundTrip() passed after 0.001 seconds.
✔ Test aTruncatedValueIsAnErrorNotACrash() passed after 0.177 seconds.
✔ Test aTitleWithChaptersRoundTrips() passed after 0.001 seconds.
✔ Test pagesKeepImageAddressesAndSkipTheRest() passed after 0.005 seconds.
✔ Suite "Aidoku data format" passed after 0.190 seconds.
✔ Test statusesBecomeMihonsNumbers() passed after 0.001 seconds.
✔ Test chapterNamesReadLikeAidokus() passed after 0.001 seconds.
✔ Test aChapterComesBackWholeFromItsItem() p2026-12-20 08:58:01.562381+0000 Nobuyomi[21671:65937] [Process] Networking process (0x11b150190) took 1.456406 seconds to launch
✔ Test aPageAddressCarriesItsContext() passed after 0.001 seconds.
✔ Test filtersBecomeTheAppsAndComeBackAsValues() passed after 0.005 seconds.
✔ Test settingsHaveDefaultsAndSaveWhatThePersonPicks() passed after 0.003 seconds.
✔ Test aidokuSourcesGoToTheirOwnRuntime() passed after 0.001 seconds.
✔ Test latestIsTheListingNamedSo() passed after 0.001 seconds.
✔ Suite "Aid2026-12-20 08:58:02.349311+0000 Nobuyomi[21671:67047] [ProcessSuspension] WebContent[21947] 0x10d060100 - [sessionID=1] WebProcess::updateFreezerStatus: isFreezable=1, error=-1
✘ Test aSourceSelectsAndReadsHTML() recorded an issue at AidokuTests.swift:289:9: Expectation failed: (id(host.call("html", "select", [document] + memory.put("a[[["))) → 9.0) == (-4 → -4.0)
✘ Test aSourceSelectsAndReadsHTML() failed after 0.027 seconds with 1 issue.
✔ Test aSourceReadsWhatTheHostHandsIt() passed after 0.001 seconds.
✔ Test aSourceKeepsItsSettings() passed after 0.001 seconds.
✔ Test datesParseInTheFormatTheSourceGives() passed after 4.940 seconds.
✘ Suite "Aidoku host functions" failed after 4.971 seconds with 1 issue.
✔ Test aSearchRunsTheSourceAndReadsItsAnswer() passed after 0.026 seconds.
✔ Test aSourcesErrorsReachTheApp() passed after 0.002 seconds.
✔ Suite "Aidoku sources run in WebAssembly" passed after 0.028 seconds.
AIDOKU-LIVE: list: 213 sources
AIDOKU-LIVE: installed: Weeb Central 8
AIDOKU-LIVE: listings: latest true
AIDOKU-LIVE: popular: 32 titles, next page true, first Kobato.
AIDOKU-LIVE: search: 32 titles
AIDOKU-LIVE: filters: text,sort,group,group,group,tristate
AIDOKU-LIVE: details: Kobato., 6 tags, status 2, cover true
AIDOKU-LIVE: chapters: 6, first Vol. 6
AIDOKU-LIVE: pages: 168
AIDOKU-LIVE: image: 280305 bytes, image/jpeg
AIDOKU-LIVE: web: true
✔ Test aSourceInstallsBrowsesAndReads() passed after 4.885 seconds.
✔ Suite "A real Aidoku source" passed after 4.886 seconds.
✘ Test run with 20 tests in 5 suites failed after 12.225 seconds with 1 issue.
** TEST EXECUTE FAILED **
```
