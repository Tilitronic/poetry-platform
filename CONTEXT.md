# Domain Glossary

Canonical domain vocabulary for the Poetry Platform — a glossary and nothing else (no specs, no implementation details).

<!-- Maintained by the domain-grilling skill: terms are captured inline as they
     crystallise during design sessions. Lazily filled — only add terms that are
     specific to this project's context. -->

| Term            | Definition                                                              | Avoid using       |
| --------------- | ----------------------------------------------------------------------- | ----------------- |
| Stanza          | A grouped set of lines within a poem                                    | verse paragraph   |
| Claim           | One statement of one source about one written word form                 | entry, record     |
| Source family   | Sources copied from one original work; together they count once         | source group      |
| Form            | A normalised written word, without stress marks                         | token, word       |
| Lexeme          | A dictionary word: its lemma, part of speech and homonym number         | lemma (alone)     |
| Analysis        | A form read as one lexeme with its grammatical features                 | word form, tag    |
| Stress pattern  | The stressed syllables of a form, counted from its start                | accent            |
| Heteronym       | One written form that is different words or forms with different stress | homograph (alone) |
| Syllabification | Dividing a spoken word into syllables; not the line-break rules         | hyphenation       |
