# Aidoku live test

Branch: feature/kura-extensions at 0c69b13, Mon Dec 21 12:13:16 UTC 2026

```
2026-12-21 12:12:46.664733+0000 Nobuyomi[23833:70954] [ProcessSuspension] 0x117154600 - ProcessAssertion::acquireSync Failed to acquire RBS assertion 'WebProcess NearSuspended Assertion' for process with PID=24077, error: (null)
✔ Test integersAreZigzaggedVarints() passed after 0.002 seconds.
✔ Test stringsListsMapsAndOptionalsRoundTrip() passed after 0.001 seconds.
✔ Test aTruncatedValueIsAnErrorNotACrash() passed after 0.001 seconds.
✔ Test aTitleWithChaptersRoundTrips() passed after 0.002 seconds.
✔ Test pagesKeepImageAddressesAndSkipTheRest() passed after 0.002 seconds.
✔ Suite "Aidoku data format" passed after 0.013 seconds.
✔ Test statusesBecomeMihonsNumbers() passed after 0.001 seconds.
✔ Test chapterNamesReadLikeAidokus() passed after 0.001 seconds.
✔ Test aChapterComesBackWholeFromItsItem() passed after 0.007 seconds.
✔ Test aPageAddressCarriesItsContext() passed after 0.001 seconds.
✔ Test filtersBecomeTheAppsAndComeBackAsValues() passed after 0.005 seconds.
✔ Test settingsHaveDefaultsAndSaveWhatThePersonPicks() passed after 0.004 seconds.
✔ Test aidokuSourcesGoToTheirOwnRuntime() passed after 0.001 seconds.
✔ Test latestIsTheListingNamedSo() passed after 0.001 seconds.
✔ Suite "Aidoku sources in the app" passed after 0.020 seconds.
✔ Test aSourceRunsJavaScript() passed after 0.250 seconds.
✔ Test aSourcePutsACutUpPageBackTogether() passed after 0.026 seconds.
✔ Test aSourceSelectsAndReadsHTML() passed after 0.028 seconds.
✔ Test aSourceReadsWhatTheHostHandsIt() passed after 4.112 seconds.
✔ Test aSourceKeepsItsSettings() passed after 0.001 seconds.
✔ Test datesParseInTheFormatTheSourceGives() passed after 0.001 seconds.
✔ Suite "Aidoku host functions" passed after 4.423 seconds.
✔ Test aSearchRunsTheSourceAndReadsItsAnswer() passed after 0.065 seconds.
✔ Test aSourcesErrorsReachTheApp() passed after 0.001 seconds.
✔ Suite "Aidoku sources run in WebAssembly" passed after 0.067 seconds.
AIDOKU-LIVE: list: 214 sources
AIDOKU-LIVE: installed: Madara Scans 1
AIDOKU-LIVE: listings: latest true
AIDOKU-LIVE: popular: 20 titles, next page false, first My Disciples Are All Big Villains
AIDOKU-LIVE: search: 30 titles
AIDOKU-LIVE: filters: sort,select,select,group,text,text
AIDOKU-LIVE: details: My Disciples Are All Big Villains, 7 tags, status 1, cover true
AIDOKU-LIVE: chapters: 595, first Ch. 596
AIDOKU-LIVE: pages: 6
AIDOKU-LIVE: image: 987319 bytes, image/jpeg
AIDOKU-LIVE: web: true
✔ Test aSourceInstallsBrowsesAndReads() passed after 13.015 seconds.
✔ Suite "A real Aidoku source" passed after 13.016 seconds.
✔ Test run with 22 tests in 5 suites passed after 18.928 seconds.
** TEST EXECUTE SUCCEEDED **
```
