import { expect, type APIRequestContext } from '@playwright/test';

// The candy canes' shortage, as the shortages route names it now. A reset starts a new generation, whose shortages carry
// its number in their ids (se-N-PART001-1), and a start may have been reset by an earlier spec, so the specs that open
// this shortage read its id from the route rather than write it.
const CANDY_CANES = 'PART001';

export async function candyCanesEpisode(request: APIRequestContext): Promise<string> {
  let id = '';
  await expect
    .poll(
      async () => {
        const answer = await request.get('api/v1/shortages').catch(() => null);
        if (!answer || answer.status() !== 200) return `the shortages route answers ${answer?.status() ?? 'nothing'}`;
        const items: { episodeId: string; partId: string }[] = (await answer.json()).items;
        id = items.find((s) => s.partId === CANDY_CANES)?.episodeId ?? '';
        return id ? 'found' : 'no candy canes shortage listed yet';
      },
      { message: "the candy canes' shortage in the shortages route", timeout: 200_000, intervals: [1_000] },
    )
    .toBe('found');
  return id;
}
