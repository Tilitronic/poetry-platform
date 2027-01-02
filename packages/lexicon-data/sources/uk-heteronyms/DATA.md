# uk-heteronyms

Source: lang-uk/ukrainian-heteronyms-dictionary
Version: 88f6a917a989b140332b8a573443de1918499acd
File: heteronyms.tsv
Bytes: 2263489
SHA-256: 1466bfc026a814f836ea46bd23c9b251a4eb0da76e04bc9eac77eebac36c5da0
Tools: Python 3.12.16, PyYAML 6.0.5; no random choices
Scope: the measured description of the raw file (record layout, readings, characters, stress marks, odd cases, licence and credit). Parser-slice requirements (parsing, accounting, tag mapping) are not addressed here; they belong to the parser slice.
Method: the file is streamed line by line and no lines are kept; totals are checked against the LF byte count.

## Records

Record layout: one line is one headword, a tab, then its stressed readings separated by commas; U+0301 follows the stressed vowel of each reading (source.yaml line 7).

- Records (lines): 37354
- Unique lines: 37354
- Duplicate lines: 0
- Empty lines: 0
- Whitespace-only lines: 0
- Lines with leading or trailing whitespace: 0
- Lines ending with LF: 37354
- Lines ending with CRLF: 0
- Lines ending with CR: 0
- Lines without a line ending: 0
- Carriage return characters (U+000D): 0
- Lone CR characters inside a line: 0
- Lines with one tab (two columns): 37354
- Lines with another number of tabs: 0
- Lines starting with an uppercase letter: 4364
- All-uppercase lines: 0
- Lines with at least one lowercase letter: 37354
- Longest line (code points): 86 (line 22356: `Північному морському шляху	Півні́чному морсько́му шляху́,Півні́чному морсько́му шля́ху`)
- Records excluded: 0; every line is kept as one record

| Readings per record | Records | Example |
| ---: | ---: | --- |
| 2 | 36500 | line 1: `абаза	абаза́,аба́за` |
| 3 | 832 | line 948: `березинська	березинська́,берези́нська,бере́зинська` |
| 4 | 22 | line 6649: `грабарю	грабарю́,граба́рю,гра́барю́,гра́ба́рю` |

## Characters and fields

- Total code points (excluding line endings): 1152142
- Distinct characters: 69
- Whitespace-separated fields (a phrase headword or reading has several): 74879
- Lines whose headword has a space (a phrase): 56
- Lines whose headword has a hyphen: 228
- Lines containing an apostrophe (U+0027): 558
- Grammatical tags: none; the format is a headword and its readings (source.yaml line 7)

| Code point | Category | Name | Count |
| --- | --- | --- | ---: |
| U+0009 | Cc | UNNAMED | 37354 |
| U+0020 | Zs | SPACE | 171 |
| U+0027 | Po | APOSTROPHE | 1706 |
| U+002C | Po | COMMA | 38230 |
| U+002D | Pd | HYPHEN-MINUS | 688 |
| U+0301 | Mn | COMBINING ACUTE ACCENT | 78950 |
| U+0404 | Lu | CYRILLIC CAPITAL LETTER UKRAINIAN IE | 132 |
| U+0406 | Lu | CYRILLIC CAPITAL LETTER BYELORUSSIAN-UKRAINIAN I | 157 |
| U+0410 | Lu | CYRILLIC CAPITAL LETTER A | 405 |
| U+0411 | Lu | CYRILLIC CAPITAL LETTER BE | 1092 |
| U+0412 | Lu | CYRILLIC CAPITAL LETTER VE | 567 |
| U+0413 | Lu | CYRILLIC CAPITAL LETTER GHE | 1030 |
| U+0414 | Lu | CYRILLIC CAPITAL LETTER DE | 560 |
| U+0415 | Lu | CYRILLIC CAPITAL LETTER IE | 3 |
| U+0416 | Lu | CYRILLIC CAPITAL LETTER ZHE | 137 |
| U+0417 | Lu | CYRILLIC CAPITAL LETTER ZE | 268 |
| U+0419 | Lu | CYRILLIC CAPITAL LETTER SHORT I | 30 |
| U+041A | Lu | CYRILLIC CAPITAL LETTER KA | 1626 |
| U+041B | Lu | CYRILLIC CAPITAL LETTER EL | 808 |
| U+041C | Lu | CYRILLIC CAPITAL LETTER EM | 1001 |
| U+041D | Lu | CYRILLIC CAPITAL LETTER EN | 253 |
| U+041E | Lu | CYRILLIC CAPITAL LETTER O | 355 |
| U+041F | Lu | CYRILLIC CAPITAL LETTER PE | 1145 |
| U+0420 | Lu | CYRILLIC CAPITAL LETTER ER | 453 |
| U+0421 | Lu | CYRILLIC CAPITAL LETTER ES | 1255 |
| U+0422 | Lu | CYRILLIC CAPITAL LETTER TE | 534 |
| U+0423 | Lu | CYRILLIC CAPITAL LETTER U | 90 |
| U+0424 | Lu | CYRILLIC CAPITAL LETTER EF | 218 |
| U+0425 | Lu | CYRILLIC CAPITAL LETTER HA | 292 |
| U+0426 | Lu | CYRILLIC CAPITAL LETTER TSE | 57 |
| U+0427 | Lu | CYRILLIC CAPITAL LETTER CHE | 285 |
| U+0428 | Lu | CYRILLIC CAPITAL LETTER SHA | 136 |
| U+0429 | Lu | CYRILLIC CAPITAL LETTER SHCHA | 39 |
| U+042E | Lu | CYRILLIC CAPITAL LETTER YU | 135 |
| U+042F | Lu | CYRILLIC CAPITAL LETTER YA | 304 |
| U+0430 | Ll | CYRILLIC SMALL LETTER A | 75471 |
| U+0431 | Ll | CYRILLIC SMALL LETTER BE | 15572 |
| U+0432 | Ll | CYRILLIC SMALL LETTER VE | 60767 |
| U+0433 | Ll | CYRILLIC SMALL LETTER GHE | 15099 |
| U+0434 | Ll | CYRILLIC SMALL LETTER DE | 25894 |
| U+0435 | Ll | CYRILLIC SMALL LETTER IE | 36136 |
| U+0436 | Ll | CYRILLIC SMALL LETTER ZHE | 4982 |
| U+0437 | Ll | CYRILLIC SMALL LETTER ZE | 19333 |
| U+0438 | Ll | CYRILLIC SMALL LETTER I | 71396 |
| U+0439 | Ll | CYRILLIC SMALL LETTER SHORT I | 10058 |
| U+043A | Ll | CYRILLIC SMALL LETTER KA | 60350 |
| U+043B | Ll | CYRILLIC SMALL LETTER EL | 34129 |
| U+043C | Ll | CYRILLIC SMALL LETTER EM | 37290 |
| U+043D | Ll | CYRILLIC SMALL LETTER EN | 46430 |
| U+043E | Ll | CYRILLIC SMALL LETTER O | 88431 |
| U+043F | Ll | CYRILLIC SMALL LETTER PE | 33152 |
| U+0440 | Ll | CYRILLIC SMALL LETTER ER | 50284 |
| U+0441 | Ll | CYRILLIC SMALL LETTER ES | 55672 |
| U+0442 | Ll | CYRILLIC SMALL LETTER TE | 35937 |
| U+0443 | Ll | CYRILLIC SMALL LETTER U | 35445 |
| U+0444 | Ll | CYRILLIC SMALL LETTER EF | 1302 |
| U+0445 | Ll | CYRILLIC SMALL LETTER HA | 12911 |
| U+0446 | Ll | CYRILLIC SMALL LETTER TSE | 5936 |
| U+0447 | Ll | CYRILLIC SMALL LETTER CHE | 12057 |
| U+0448 | Ll | CYRILLIC SMALL LETTER SHA | 9348 |
| U+0449 | Ll | CYRILLIC SMALL LETTER SHCHA | 1637 |
| U+044C | Ll | CYRILLIC SMALL LETTER SOFT SIGN | 31477 |
| U+044E | Ll | CYRILLIC SMALL LETTER YU | 11931 |
| U+044F | Ll | CYRILLIC SMALL LETTER YA | 16490 |
| U+0454 | Ll | CYRILLIC SMALL LETTER UKRAINIAN IE | 5313 |
| U+0456 | Ll | CYRILLIC SMALL LETTER BYELORUSSIAN-UKRAINIAN I | 56824 |
| U+0457 | Ll | CYRILLIC SMALL LETTER YI | 4586 |
| U+0490 | Lu | CYRILLIC CAPITAL LETTER GHE WITH UPTURN | 9 |
| U+0491 | Ll | CYRILLIC SMALL LETTER GHE WITH UPTURN | 27 |

## Stress marks

Meaning: U+0301 follows the stressed vowel of each reading. A record with several readings lists the accepted stress alternatives of one written word; a reading of several words (a phrase) or of hyphen parts can carry a mark in each part.

- U+0301 stress marks: 78950
- Readings (comma-separated after the tab): 75584
- Marks after a vowel letter (аеєиіїоуюя, upper or lower case): 78911
- Marks not after a vowel letter: 39
- Marks after a non-vowel letter: 22
- Marks after the comma that separates readings: 17
- Marks at the start of a line: 0
- Marks after another stress mark: 0
- Marks after a character that is none of the above: 0

| Stress marks on a reading | Readings | Example |
| ---: | ---: | --- |
| 0 | 110 | line 133: `Айгепар	Айгепар,Айгепа́р` |
| 1 | 72029 | line 1: `абаза	абаза́,аба́за` |
| 2 | 3414 | line 141: `альфа-радіоактивна	альфа-радіоакти́вна,а́льфа-радіоакти́вна` |
| 3 | 31 | line 17003: `Мошонмадьяровар	Мошо́нмадьяровар,Мо́шонма́дьярова́р` |

| Stress marks on a record | Records | Example |
| ---: | ---: | --- |
| 1 | 104 | line 133: `Айгепар	Айгепар,Айгепа́р` |
| 2 | 33351 | line 1: `абаза	абаза́,аба́за` |
| 3 | 3520 | line 141: `альфа-радіоактивна	альфа-радіоакти́вна,а́льфа-радіоакти́вна` |
| 4 | 314 | line 346: `баби-сповитухи	баби́-сповиту́хи,ба́би-сповиту́хи` |
| 5 | 62 | line 2361: `валькові	валько́ві,валько́ві́,ва́лько́ві` |
| 6 | 3 | line 6649: `грабарю	грабарю́,граба́рю,гра́барю́,гра́ба́рю` |

Preceding character of every mark not after a vowel (the known faults of the raw file):

| Preceding character | Code point | Marks |
| --- | --- | ---: |
| comma | U+002C COMMA | 17 |
| `л` | U+043B CYRILLIC SMALL LETTER EL | 6 |
| `м` | U+043C CYRILLIC SMALL LETTER EM | 3 |
| `с` | U+0441 CYRILLIC SMALL LETTER ES | 3 |
| `т` | U+0442 CYRILLIC SMALL LETTER TE | 3 |
| `ь` | U+044C CYRILLIC SMALL LETTER SOFT SIGN | 3 |
| `К` | U+041A CYRILLIC CAPITAL LETTER KA | 1 |
| `в` | U+0432 CYRILLIC SMALL LETTER VE | 1 |
| `ч` | U+0447 CYRILLIC SMALL LETTER CHE | 1 |
| `ш` | U+0448 CYRILLIC SMALL LETTER SHA | 1 |

## Odd cases

Known faults and unusual layouts of the raw file. A line may belong to more than one kind. Examples are the first matching line in file order; kinds with no matching line are omitted.

| Kind | Counted | Example |
| --- | --- | --- |
| A reading without a stress mark | 110 readings | line 133: `Айгепар	Айгепар,Айгепа́р` |
| A reading with more than one stress mark | 3445 readings | line 141: `альфа-радіоактивна	альфа-радіоакти́вна,а́льфа-радіоакти́вна` |
| A record with more than two readings | 854 records | line 948: `березинська	березинська́,берези́нська,бере́зинська` |
| A record with one stress mark in all its readings | 104 records | line 133: `Айгепар	Айгепар,Айгепа́р` |
| A stress mark after a non-vowel letter | 22 marks | line 1059: `Бистрець	Бистрець́,Бистре́ць` |
| A stress mark after the comma that separates readings | 17 marks | line 1932: `будущини	бу́дущини,́будущини` |
| A line changed by NFC | 1 line | line 14462: `Кркові	Крко́ві,Ќркові` |

## Licence

- Licence: `none-stated`
- Licence words: No licence file and no licence statement; the README says the list was built from the ULIF dictionaries (read 2027-01-02).
- Release allowed: no
- Credit: lang-uk/ukrainian-heteronyms-dictionary, compiled by Олексій Сивоконь

