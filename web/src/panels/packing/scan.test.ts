import { describe, expect, it } from 'vitest';
import { readCode, scanQueue } from './scan';

describe('a code scanned or typed', () => {
  it('reads the lot as the sheet prints it, the whole lot id and a printed code of three words', () => {
    expect(readCode('7c6c1fec')).toEqual({ kind: 'lot', lot: '7c6c1fec', text: '7c6c1fec' });
    expect(readCode('7c6c1fec-05e8-4c04-864c-c1be8d6d942e')).toEqual({
      kind: 'lot',
      lot: '7c6c1fec-05e8-4c04-864c-c1be8d6d942e',
      text: '7c6c1fec-05e8-4c04-864c-c1be8d6d942e',
    });
    expect(readCode('rel-1-1 PART004 7c6c1fec-05e8-4c04-864c-c1be8d6d942e')).toEqual({
      kind: 'printed',
      releaseId: 'rel-1-1',
      partId: 'PART004',
      lot: '7c6c1fec-05e8-4c04-864c-c1be8d6d942e',
      text: 'rel-1-1 PART004 7c6c1fec-05e8-4c04-864c-c1be8d6d942e',
    });
  });

  it('trims spaces and puts the case straight, and reads nothing from an empty field', () => {
    expect(readCode('  7C6C1FEC \n')?.text).toBe('7c6c1fec');
    expect(readCode('REL-1-1   part004\t7C6C1FEC')?.text).toBe('rel-1-1 PART004 7c6c1fec');
    expect(readCode('')).toBeNull();
    expect(readCode('   ')).toBeNull();
  });
});

describe('the scans sent one after another', () => {
  it('sends a burst of two codes as two scans, in order, the second once the first has answered', async () => {
    const queue = scanQueue();
    const events: string[] = [];
    let answerFirst!: () => void;
    const first = queue(
      () =>
        new Promise<string>((done) => {
          events.push('sent a');
          answerFirst = () => {
            events.push('answered a');
            done('a');
          };
        }),
    );
    const second = queue(async () => {
      events.push('sent b');
      return 'b';
    });
    await Promise.resolve();
    expect(events).toEqual(['sent a']);
    answerFirst();
    expect(await first).toBe('a');
    expect(await second).toBe('b');
    expect(events).toEqual(['sent a', 'answered a', 'sent b']);
  });

  it('keeps sending after a scan that failed', async () => {
    const queue = scanQueue();
    const failed = queue(() => Promise.reject(new Error('no answer')));
    const next = queue(async () => 'next');
    await expect(failed).rejects.toThrow('no answer');
    expect(await next).toBe('next');
  });
});
