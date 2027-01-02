# Ukrainian UD profile, version 1

Every Ukrainian `tag_map.tsv` and parser follows these choices, so that claims of two sources can be compared
(`design.md` of `lexicon-master-db`, decision 5). Parts of speech, feature names and values are those of
Universal Dependencies, checked against `feats.json` at the commit in `references.tsv`. Frozen on 2027-01-02
after `uk-vesum`; a change needs a new version and a rebuild.

The rules were taken from the UD Ukrainian guidelines and the training part of UD Ukrainian IU r2.19
(`uk-vesum/REVIEW.md` gives the agreement). The counts are VESUM 6.8.6 claims, 6,970,759 in all.

| Question                 | Rule                                                                                                                                                                           | In the data                                        |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------- |
| Gender in the plural     | A plural noun form keeps the gender of its singular lemma. A lemma that is itself plural gives none. Adjectives, determiners and verbs in the plural have no gender.           | 2,491 plural nouns and proper nouns have no gender |
| Nouns without a singular | `Number=Ptan`; `Gender` only when the source tags one beside it                                                                                                                | 42,435 claims, 64 of them with a gender            |
| Common gender            | `Gender=Fem,Masc`, only when one form is tagged both                                                                                                                           | 7 claims; VESUM mostly gives two lemmas instead    |
| Aspect                   | `Aspect=Imp` or `Perf` on every verb form and on participles (`ADJ` with `VerbForm=Part`). A verb of both aspects is two lemmas.                                               | 1,256,762 verb forms, 654,267 adjectives           |
| Proper nouns             | `prop` makes the part of speech `PROPN`. `NameType` is `Giv`, `Sur`, `Pat` or `Geo`, and is left out when the source names none.                                               | 537,771 claims, 17,891 without `NameType`          |
| Animacy                  | `anim` and `ranim` give `Animacy=Anim`; `inanim` and `rinanim` give `Inan`. `unanim` gives none. `ranim` and `rinanim` mark which animacy an accusative adjective agrees with. | 1,460 `unanim` tags                                |

Other choices:

- **Pronouns.** A noun tagged `pron` is `PRON`; an adjective or numeral tagged `pron` is `DET`.
- **Lemma.** The lemma is the source's own, as written. It is not changed to the treebank's habits.
- **No part of speech.** It stays empty when the source gives none (`noninfl`, `number`: 770 claims).
- **A value the source does not give** is added only where the guidelines fix it from the tags, the ending
  or the source's note: mood and verb form, tense of a converb, numeral type, cases a preposition governs
  (`Case=Acc,Loc`).
- **A tag with no UD value** stays in `source_tags` and is counted in `unmapped_tag`; nothing is guessed.
