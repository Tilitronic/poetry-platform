# uk-vesum

Source: dict_uk (VESUM), brown-uk, release file dict_corp_vis.txt.bz2
Version: 6.8.6
File: dict_corp_vis.txt.bz2
Bytes: 18195377
SHA-256: e33803783ac138e6f3af2cf0e9428ba146c0ecfda7f5c41fe83ae00c7af24be9
Tools: Python 3.12.16, PyYAML 6.0.5; no random choices
Scope: the measured data description of the raw file (record layout, fields with meaning and share, tags with count, stress marks, known faults, licence and credit). Parser-slice requirements (parser, accounting, provenance, round-trip and sampling) are not addressed or verified by this study check; they belong to the parser slice.
Method: the bz2 file is streamed record by record and no lines are kept; totals are checked against count.py.

## Records

Record layout: one record per line, split on LF only. An unindented line is a lemma (headword) line; lines with two leading spaces are forms of the nearest lemma line above them. Each non-empty line has two whitespace-separated fields before an optional `#` comment: the form, then colon-separated tags. On commented lines four spaces and `# ` precede free comment text.

- Records (lines split on LF): 6970759
- Lemma lines (no leading spaces): 442458
- Form lines (indented under the lemma before them): 6528301
- Lemmas with no form lines: 60862
- Largest number of form lines under one lemma: 63 (line 184782: `арабізований adj:m:v_naz:adjp:pasv:perf:compb`)
- Empty lines: 0
- Whitespace-only lines: 0
- Lines ending with LF: 6970759
- Lines ending with CRLF: 0
- Lines ending with CR: 0
- Lines without a line ending: 0
- Carriage return characters (U+000D): 0
- Lone CR characters inside a line: 0
- Forms starting with an uppercase letter: 601025
- All-uppercase forms: 14548
- Forms with at least one lowercase letter: 6956211
- Longest line (code points): 228 (line 4170452: `Первомайське noun:inanim:n:v_naz:prop:geo    # >> Паланка|Гуляйстеп|Постолове|Водяна Балка|Святотроїцьке|Добричі|Коржове|Кам’янувате|Чорне|Домаха|Мирове|Авдіївське|Валуївка|Степкове|Болгарка|Янівка|Янохіне|Мирне|Незламне|Соснове`)
- Records excluded: 0; every line is kept as one record

| Form lines under the lemma | Lemmas |
| ---: | ---: |
| 0 | 60862 |
| 1 | 31927 |
| 2 | 7 |
| 3 | 89 |
| 4 | 49 |
| 5 | 3637 |
| 6 | 43130 |
| 7 | 33273 |
| 8 | 10429 |
| 9 | 14167 |
| 10 | 1348 |
| 11 | 915 |
| 12 | 1140 |
| 13 | 19897 |
| 14 | 22626 |
| 15 | 10774 |
| 16 | 33984 |
| 17 | 13183 |
| 18 | 470 |
| 19 | 567 |
| 20 | 1631 |
| 21 | 1077 |
| 22 | 7700 |
| 23 | 4950 |
| 24 | 623 |
| 25 | 1204 |
| 26 | 5912 |
| 27 | 255 |
| 28 | 60 |
| 29 | 42 |
| 30 | 255 |
| 31 | 106667 |
| 32 | 33 |
| 33 | 53 |
| 34 | 43 |
| 35 | 353 |
| 36 | 7441 |
| 37 | 4 |
| 38 | 20 |
| 39 | 2 |
| 40 | 1539 |
| 41 | 31 |
| 42 | 38 |
| 43 | 25 |
| 46 | 4 |
| 51 | 4 |
| 52 | 11 |
| 53 | 1 |
| 63 | 6 |

## Characters and fields

Record fields and the share of records that have them:

| Field | Meaning | Records with it | Share of records |
| --- | --- | ---: | ---: |
| form | first field before `#`: the word form as written | 6970759 | 100.00% |
| tags | second field before `#`: colon-separated grammatical tags | 6970759 | 100.00% |
| `#` comment | free text after `#`: glosses, stress variants and references | 71568 | 1.03% |
| leading two spaces | marks a form line; its lemma is the unindented line above | 6528301 | 93.65% |
| no leading spaces | marks a lemma (headword) line that form lines may follow | 442458 | 6.35% |

- Total code points (excluding line endings): 231090905
- Distinct characters: 152
- Total whitespace-separated fields before the comment: 13941518
- Lines with a `#` comment: 71568
- Comments on lemma lines: 47386
- Comments on indented form lines: 24182
- Comments starting with one space after `#`: 71568
- Lines with more than one `#`: 1317
- Comments holding U+0301: 1093
- Comments holding `:`: 24974
- Comments holding `;`: 324
- Lines whose form contains an apostrophe (U+0027): 98332
- Lines whose form contains a hyphen (U+002D): 205740
- Lines whose form contains a full stop (`.`): 5875

Tags and comments follow the form on the same line: one space between form and tags, then the tags, then only on commented lines four spaces and `# `. The comment text is free text (glosses, stress variants, references).

| Fields before the comment per line | Lines |
| ---: | ---: |
| 2 | 6970759 |

Tags (one part between colons, 30252232 occurrences in 91 distinct tags; the same inventory as count.py `tags()`):

| Tag | Count |
| --- | ---: |
| `1` | 334094 |
| `2` | 286699 |
| `3` | 144561 |
| `abbr` | 23667 |
| `actv` | 145710 |
| `adj` | 3485897 |
| `adjp` | 654267 |
| `adv` | 26357 |
| `advp` | 95885 |
| `alt` | 24291 |
| `anim` | 820447 |
| `arch` | 122645 |
| `bad` | 279483 |
| `compb` | 80023 |
| `compc` | 78896 |
| `comps` | 325172 |
| `conj` | 159 |
| `coord` | 37 |
| `def` | 500 |
| `dem` | 775 |
| `dimin` | 19 |
| `emph` | 17 |
| `f` | 1375235 |
| `fname` | 58090 |
| `foreign` | 172 |
| `futr` | 395071 |
| `gen` | 402 |
| `geo` | 161925 |
| `imperf` | 935910 |
| `impers` | 14236 |
| `impr` | 190094 |
| `inanim` | 1376516 |
| `ind` | 1870 |
| `inf` | 114126 |
| `insert` | 178 |
| `int` | 210 |
| `intj` | 495 |
| `latin` | 17 |
| `lname` | 291054 |
| `long` | 39571 |
| `m` | 1797978 |
| `n` | 1170790 |
| `neg` | 429 |
| `noninfl` | 1081 |
| `noun` | 2198425 |
| `ns` | 42608 |
| `number` | 17 |
| `numr` | 4701 |
| `nv` | 139992 |
| `obsc` | 9262 |
| `onomat` | 394 |
| `p` | 2073898 |
| `part` | 210 |
| `past` | 267235 |
| `pasv` | 508557 |
| `perf` | 975119 |
| `pers` | 87 |
| `pname` | 8902 |
| `pos` | 334 |
| `predic` | 1818 |
| `prep` | 232 |
| `pres` | 180115 |
| `pron` | 4549 |
| `prop` | 537771 |
| `ranim` | 216838 |
| `rare` | 24391 |
| `refl` | 5 |
| `rel` | 201 |
| `rev` | 579901 |
| `rinanim` | 218693 |
| `s` | 300087 |
| `short` | 55377 |
| `slang` | 52583 |
| `subord` | 122 |
| `subst` | 50503 |
| `unanim` | 1460 |
| `up19` | 44889 |
| `up92` | 27798 |
| `v_dav` | 780465 |
| `v_kly` | 706985 |
| `v_mis` | 1079905 |
| `v_naz` | 716732 |
| `v_oru` | 712060 |
| `v_rod` | 727997 |
| `v_zna` | 961301 |
| `var` | 407 |
| `verb` | 1160877 |
| `vulg` | 4710 |
| `xp1` | 9539 |
| `xp2` | 9006 |
| `xp3` | 123 |

| Code point | Category | Name | Count |
| --- | --- | --- | ---: |
| U+0020 | Zs | SPACE | 20431370 |
| U+0021 | Po | EXCLAMATION MARK | 3 |
| U+0022 | Po | QUOTATION MARK | 53 |
| U+0023 | Po | NUMBER SIGN | 72885 |
| U+0027 | Po | APOSTROPHE | 98672 |
| U+0028 | Ps | LEFT PARENTHESIS | 260 |
| U+0029 | Pe | RIGHT PARENTHESIS | 261 |
| U+002A | Po | ASTERISK | 3 |
| U+002B | Sm | PLUS SIGN | 89 |
| U+002C | Po | COMMA | 351 |
| U+002D | Pd | HYPHEN-MINUS | 209478 |
| U+002E | Po | FULL STOP | 6547 |
| U+002F | Po | SOLIDUS | 24383 |
| U+0030 | Nd | DIGIT ZERO | 50 |
| U+0031 | Nd | DIGIT ONE | 389796 |
| U+0032 | Nd | DIGIT TWO | 325942 |
| U+0033 | Nd | DIGIT THREE | 144749 |
| U+0034 | Nd | DIGIT FOUR | 12 |
| U+0035 | Nd | DIGIT FIVE | 4 |
| U+0036 | Nd | DIGIT SIX | 2 |
| U+0037 | Nd | DIGIT SEVEN | 6 |
| U+0038 | Nd | DIGIT EIGHT | 2 |
| U+0039 | Nd | DIGIT NINE | 72704 |
| U+003A | Po | COLON | 23325999 |
| U+003B | Po | SEMICOLON | 364 |
| U+003D | Sm | EQUALS SIGN | 7 |
| U+003E | Sm | GREATER-THAN SIGN | 149 |
| U+003F | Po | QUESTION MARK | 133 |
| U+0041 | Lu | LATIN CAPITAL LETTER A | 11 |
| U+0042 | Lu | LATIN CAPITAL LETTER B | 8 |
| U+0043 | Lu | LATIN CAPITAL LETTER C | 5 |
| U+0044 | Lu | LATIN CAPITAL LETTER D | 4 |
| U+0045 | Lu | LATIN CAPITAL LETTER E | 3 |
| U+0046 | Lu | LATIN CAPITAL LETTER F | 4 |
| U+0047 | Lu | LATIN CAPITAL LETTER G | 1 |
| U+0048 | Lu | LATIN CAPITAL LETTER H | 1 |
| U+0049 | Lu | LATIN CAPITAL LETTER I | 5 |
| U+004B | Lu | LATIN CAPITAL LETTER K | 2 |
| U+004C | Lu | LATIN CAPITAL LETTER L | 1 |
| U+004D | Lu | LATIN CAPITAL LETTER M | 5 |
| U+004E | Lu | LATIN CAPITAL LETTER N | 1 |
| U+004F | Lu | LATIN CAPITAL LETTER O | 2 |
| U+0050 | Lu | LATIN CAPITAL LETTER P | 1 |
| U+0052 | Lu | LATIN CAPITAL LETTER R | 3 |
| U+0053 | Lu | LATIN CAPITAL LETTER S | 7 |
| U+0054 | Lu | LATIN CAPITAL LETTER T | 4 |
| U+0057 | Lu | LATIN CAPITAL LETTER W | 3 |
| U+005A | Lu | LATIN CAPITAL LETTER Z | 1 |
| U+005F | Pc | LOW LINE | 5766315 |
| U+0061 | Ll | LATIN SMALL LETTER A | 11205686 |
| U+0062 | Ll | LATIN SMALL LETTER B | 1627648 |
| U+0063 | Ll | LATIN SMALL LETTER C | 842695 |
| U+0064 | Ll | LATIN SMALL LETTER D | 6077554 |
| U+0065 | Ll | LATIN SMALL LETTER E | 4395490 |
| U+0066 | Ll | LATIN SMALL LETTER F | 3856158 |
| U+0067 | Ll | LATIN SMALL LETTER G | 259814 |
| U+0068 | Ll | LATIN SMALL LETTER H | 178047 |
| U+0069 | Ll | LATIN SMALL LETTER I | 6570325 |
| U+006A | Ll | LATIN SMALL LETTER J | 4140843 |
| U+006B | Ll | LATIN SMALL LETTER K | 706990 |
| U+006C | Ll | LATIN SMALL LETTER L | 1120774 |
| U+006D | Ll | LATIN SMALL LETTER M | 7500350 |
| U+006E | Ll | LATIN SMALL LETTER N | 12263081 |
| U+006F | Ll | LATIN SMALL LETTER O | 4970775 |
| U+0070 | Ll | LATIN SMALL LETTER P | 7565374 |
| U+0071 | Ll | LATIN SMALL LETTER Q | 1 |
| U+0072 | Ll | LATIN SMALL LETTER R | 7225815 |
| U+0073 | Ll | LATIN SMALL LETTER S | 2937100 |
| U+0074 | Ll | LATIN SMALL LETTER T | 939834 |
| U+0075 | Ll | LATIN SMALL LETTER U | 3475631 |
| U+0076 | Ll | LATIN SMALL LETTER V | 9231261 |
| U+0077 | Ll | LATIN SMALL LETTER W | 1 |
| U+0078 | Ll | LATIN SMALL LETTER X | 22418 |
| U+0079 | Ll | LATIN SMALL LETTER Y | 706986 |
| U+007A | Ll | LATIN SMALL LETTER Z | 1700203 |
| U+007C | Sm | VERTICAL LINE | 97 |
| U+00A0 | Zs | NO-BREAK SPACE | 2 |
| U+00AB | Pi | LEFT-POINTING DOUBLE ANGLE QUOTATION MARK | 20 |
| U+00BB | Pf | RIGHT-POINTING DOUBLE ANGLE QUOTATION MARK | 19 |
| U+00E3 | Ll | LATIN SMALL LETTER A WITH TILDE | 1 |
| U+00E7 | Ll | LATIN SMALL LETTER C WITH CEDILLA | 2 |
| U+0301 | Mn | COMBINING ACUTE ACCENT | 1205 |
| U+0404 | Lu | CYRILLIC CAPITAL LETTER UKRAINIAN IE | 6586 |
| U+0406 | Lu | CYRILLIC CAPITAL LETTER BYELORUSSIAN-UKRAINIAN I | 12803 |
| U+0407 | Lu | CYRILLIC CAPITAL LETTER YI | 175 |
| U+0410 | Lu | CYRILLIC CAPITAL LETTER A | 28194 |
| U+0411 | Lu | CYRILLIC CAPITAL LETTER BE | 44357 |
| U+0412 | Lu | CYRILLIC CAPITAL LETTER VE | 32224 |
| U+0413 | Lu | CYRILLIC CAPITAL LETTER GHE | 41316 |
| U+0414 | Lu | CYRILLIC CAPITAL LETTER DE | 34236 |
| U+0415 | Lu | CYRILLIC CAPITAL LETTER IE | 7472 |
| U+0416 | Lu | CYRILLIC CAPITAL LETTER ZHE | 6912 |
| U+0417 | Lu | CYRILLIC CAPITAL LETTER ZE | 17223 |
| U+0418 | Lu | CYRILLIC CAPITAL LETTER I | 35 |
| U+0419 | Lu | CYRILLIC CAPITAL LETTER SHORT I | 1650 |
| U+041A | Lu | CYRILLIC CAPITAL LETTER KA | 66424 |
| U+041B | Lu | CYRILLIC CAPITAL LETTER EL | 30490 |
| U+041C | Lu | CYRILLIC CAPITAL LETTER EM | 47269 |
| U+041D | Lu | CYRILLIC CAPITAL LETTER EN | 21185 |
| U+041E | Lu | CYRILLIC CAPITAL LETTER O | 19607 |
| U+041F | Lu | CYRILLIC CAPITAL LETTER PE | 44717 |
| U+0420 | Lu | CYRILLIC CAPITAL LETTER ER | 25997 |
| U+0421 | Lu | CYRILLIC CAPITAL LETTER ES | 56253 |
| U+0422 | Lu | CYRILLIC CAPITAL LETTER TE | 25316 |
| U+0423 | Lu | CYRILLIC CAPITAL LETTER U | 10080 |
| U+0424 | Lu | CYRILLIC CAPITAL LETTER EF | 15561 |
| U+0425 | Lu | CYRILLIC CAPITAL LETTER HA | 12268 |
| U+0426 | Lu | CYRILLIC CAPITAL LETTER TSE | 5521 |
| U+0427 | Lu | CYRILLIC CAPITAL LETTER CHE | 11507 |
| U+0428 | Lu | CYRILLIC CAPITAL LETTER SHA | 15678 |
| U+0429 | Lu | CYRILLIC CAPITAL LETTER SHCHA | 1515 |
| U+042E | Lu | CYRILLIC CAPITAL LETTER YU | 4426 |
| U+042F | Lu | CYRILLIC CAPITAL LETTER YA | 8354 |
| U+0430 | Ll | CYRILLIC SMALL LETTER A | 6181451 |
| U+0431 | Ll | CYRILLIC SMALL LETTER BE | 1105289 |
| U+0432 | Ll | CYRILLIC SMALL LETTER VE | 4217420 |
| U+0433 | Ll | CYRILLIC SMALL LETTER GHE | 1354751 |
| U+0434 | Ll | CYRILLIC SMALL LETTER DE | 1874827 |
| U+0435 | Ll | CYRILLIC SMALL LETTER IE | 4169544 |
| U+0436 | Ll | CYRILLIC SMALL LETTER ZHE | 453752 |
| U+0437 | Ll | CYRILLIC SMALL LETTER ZE | 1549364 |
| U+0438 | Ll | CYRILLIC SMALL LETTER I | 4631770 |
| U+0439 | Ll | CYRILLIC SMALL LETTER SHORT I | 1342834 |
| U+043A | Ll | CYRILLIC SMALL LETTER KA | 3215155 |
| U+043B | Ll | CYRILLIC SMALL LETTER EL | 2889511 |
| U+043C | Ll | CYRILLIC SMALL LETTER EM | 3278548 |
| U+043D | Ll | CYRILLIC SMALL LETTER EN | 6109092 |
| U+043E | Ll | CYRILLIC SMALL LETTER O | 8040729 |
| U+043F | Ll | CYRILLIC SMALL LETTER PE | 2262937 |
| U+0440 | Ll | CYRILLIC SMALL LETTER ER | 4059900 |
| U+0441 | Ll | CYRILLIC SMALL LETTER ES | 3378312 |
| U+0442 | Ll | CYRILLIC SMALL LETTER TE | 3651447 |
| U+0443 | Ll | CYRILLIC SMALL LETTER U | 3016446 |
| U+0444 | Ll | CYRILLIC SMALL LETTER EF | 382066 |
| U+0445 | Ll | CYRILLIC SMALL LETTER HA | 849417 |
| U+0446 | Ll | CYRILLIC SMALL LETTER TSE | 605316 |
| U+0447 | Ll | CYRILLIC SMALL LETTER CHE | 1028494 |
| U+0448 | Ll | CYRILLIC SMALL LETTER SHA | 954187 |
| U+0449 | Ll | CYRILLIC SMALL LETTER SHCHA | 293328 |
| U+044B | Ll | CYRILLIC SMALL LETTER YERU | 34 |
| U+044C | Ll | CYRILLIC SMALL LETTER SOFT SIGN | 1728385 |
| U+044D | Ll | CYRILLIC SMALL LETTER E | 1 |
| U+044E | Ll | CYRILLIC SMALL LETTER YU | 883327 |
| U+044F | Ll | CYRILLIC SMALL LETTER YA | 1276776 |
| U+0454 | Ll | CYRILLIC SMALL LETTER UKRAINIAN IE | 351672 |
| U+0456 | Ll | CYRILLIC SMALL LETTER BYELORUSSIAN-UKRAINIAN I | 4634489 |
| U+0457 | Ll | CYRILLIC SMALL LETTER YI | 248693 |
| U+0490 | Lu | CYRILLIC CAPITAL LETTER GHE WITH UPTURN | 2547 |
| U+0491 | Ll | CYRILLIC SMALL LETTER GHE WITH UPTURN | 20855 |
| U+2013 | Pd | EN DASH | 3 |
| U+2014 | Pd | EM DASH | 11 |
| U+2019 | Pf | RIGHT SINGLE QUOTATION MARK | 13 |

## Stress marks

Meaning: README.md names U+0301 COMBINING ACUTE ACCENT as the stress mark and says it is removed after its position is recorded, never `й` or `ї`. In this file U+0301 occurs only in `#` comments and never in a form or tag; the marks not after a vowel letter are known faults of the raw comments (table below).

- Combining marks in the file (Unicode category M*): U+0301 COMBINING ACUTE ACCENT (1205)
- Distinct combining-mark characters other than U+0301: 0
- Lines holding U+0301: 1093
- U+0301 stress marks: 1205
- Marks in the form and tags fields: 0
- Marks in comments: 1205
- Marks after a vowel letter (аеєиіїоуюя, upper or lower case): 1203
- Marks not after a vowel letter: 2

| Stress marks on a line | Lines | Example |
| ---: | ---: | --- |
| 0 | 6969666 | line 1: `а conj:coord` |
| 1 | 985 | line 33473: `автомаляр noun:anim:m:v_naz:xp1    # автома́ляр` |
| 2 | 104 | line 43360: `автотиповий adj:m:v_naz    # автотипо́вий; автотипови́й` |
| 3 | 4 | line 2097136: `заставка noun:inanim:f:v_naz    # xv2 за́ста́вка (в книзі)/за́ставка (загородка)` |

| Preceding character of a mark not after a vowel | Code point | Marks | Example |
| --- | --- | ---: | --- |
| `ж` | U+0436 CYRILLIC SMALL LETTER ZHE | 1 | line 1811457: `жалоба noun:inanim:f:v_naz    # xv2 жало́ба + ж́лоба :arch` |
| `л` | U+043B CYRILLIC SMALL LETTER EL | 1 | line 2084868: `заскалити verb:perf:inf:xp2    # заскал́ити        # rv_zna:rv_oru:rv_dav` |

## Odd cases

Known faults and unusual layouts of the raw file. A line may belong to more than one kind. Examples are the first matching line in file order; kinds with no matching line are omitted.

| Kind | Lines | Example |
| --- | ---: | --- |
| Form containing a full stop (`.`) | 5875 | line 2565: `абз. noun:inanim:m:v_naz:nv:abbr    # абзац` |
| Form containing Cyrillic `ы` or `Ы` | 32 | line 1106657: `вышестоящий adj:m:v_naz:bad` |
| Comment containing a second `#` | 1317 | line 131396: `Андріївка noun:inanim:f:v_naz:prop:geo    # xv2 нас. пункт і річка  # >> (Краматорського району) Суханівка|декомунізовано` |
| Comment holding U+0301 | 1093 | line 33473: `автомаляр noun:anim:m:v_naz:xp1    # автома́ляр` |
| Comment containing NO-BREAK SPACE (U+00A0) | 2 | line 2375274: `  інвентаря noun:inanim:m:v_rod:subst    # р.в. архаїчного значення — список` |
| Comment containing U+2019 RIGHT SINGLE QUOTATION MARK | 13 | line 661634: `ВЗГ noun:inanim:m:v_naz:nv:abbr    # відділ зв’язків з громадськістю` |
| Comment containing an en dash (U+2013) or em dash (U+2014) | 14 | line 492427: `БРЕМ noun:inanim:f:v_naz:nv:abbr    # бойова ремонтно–експлуатаційна машина` |
| Comment containing `«` or `»` | 20 | line 368370: `бенеря noun:anim:f:v_naz    # дух, демон (хоча перен. може бути «чума»)` |
| Comment containing `|` | 49 | line 131396: `Андріївка noun:inanim:f:v_naz:prop:geo    # xv2 нас. пункт і річка  # >> (Краматорського району) Суханівка|декомунізовано` |
| Comment containing `>` | 80 | line 131396: `Андріївка noun:inanim:f:v_naz:prop:geo    # xv2 нас. пункт і річка  # >> (Краматорського району) Суханівка|декомунізовано` |
| Comment containing `;` | 324 | line 4: `АА noninfl:abbr    # тип батарейок; кредитний рейтинг` |

## Licence

- Licence: `CC-BY-NC-SA-4.0`
- Licence words: Dictionary data are distributed under "Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International License" (README of brown-uk/dict_uk, read 2027-01-02).
- Release allowed: no
- Credit: brown-uk/dict_uk (ВЕСУМ, the large electronic dictionary of Ukrainian)

