import { describe, expect, it } from 'vitest';
import { HOME_COPY, homeFaqJsonLd } from './home-content';

describe('home content', () => {
  it('has the same structure in Arabic and English, in the right script', () => {
    expect(HOME_COPY.ar.steps).toHaveLength(HOME_COPY.en.steps.length);
    expect(HOME_COPY.ar.faq).toHaveLength(HOME_COPY.en.faq.length);
    expect(HOME_COPY.ar.h1).toMatch(/[؀-ۿ]/);
    expect(HOME_COPY.en.h1).not.toMatch(/[؀-ۿ]/);
  });
  it('names the category and no single university or unshipped feature', () => {
    const all = JSON.stringify(HOME_COPY);
    expect(all).not.toMatch(/Galala|الجلالة|GPS|refund|استرداد/i);
  });
  it('FAQPage lists exactly the visible questions and answers', () => {
    const items = (homeFaqJsonLd() as { mainEntity: { name: string; acceptedAnswer: { text: string } }[] }).mainEntity;
    const shown = [...HOME_COPY.ar.faq, ...HOME_COPY.en.faq];
    expect(items.map((i) => [i.name, i.acceptedAnswer.text])).toEqual(shown.map((f) => [f.q, f.a]));
  });
});
