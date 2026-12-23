import { describe, expect, it } from 'vitest';
import { tokenize } from './tokenizer';

describe('tokenize', () => {
  it.each([
    ['U+0027', "п'ять"],
    ['U+2019', 'п’ять'],
    ['U+02BC', 'пʼять'],
  ])('keeps the Ukrainian apostrophe %s inside a word', (_codePoint, text) => {
    expect(tokenize(text)).toEqual([{ type: 'word', value: text }]);
  });

  it('keeps a hyphenated Ukrainian word in one token', () => {
    expect(tokenize('пів-Європи')).toEqual([{ type: 'word', value: 'пів-Європи' }]);
  });

  it('returns a combining acute stress mark as punctuation', () => {
    expect(tokenize('ма\u0301ма')).toEqual([
      { type: 'word', value: 'ма' },
      { type: 'punctuation', value: '\u0301' },
      { type: 'word', value: 'ма' },
    ]);
  });

  it('keeps the modifier-letter stress mark inside a word', () => {
    expect(tokenize('\u02C8весна')).toEqual([{ type: 'word', value: '\u02C8весна' }]);
  });

  it('returns punctuation as individual tokens and skips spaces', () => {
    expect(tokenize('Привіт, світе!')).toEqual([
      { type: 'word', value: 'Привіт' },
      { type: 'punctuation', value: ',' },
      { type: 'word', value: 'світе' },
      { type: 'punctuation', value: '!' },
    ]);
  });

  it('returns LF and CRLF as newline tokens', () => {
    expect(tokenize('перша\nдруга')).toEqual([
      { type: 'word', value: 'перша' },
      { type: 'newline', value: '\n' },
      { type: 'word', value: 'друга' },
    ]);
    expect(tokenize('перша\r\nдруга')).toEqual([
      { type: 'word', value: 'перша' },
      { type: 'newline', value: '\r\n' },
      { type: 'word', value: 'друга' },
    ]);
  });

  it('returns no tokens for empty text', () => {
    expect(tokenize('')).toEqual([]);
  });
});
