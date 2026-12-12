import type { PublicSite, SitePage } from './schema';
import { parseSection } from './sections';
import { mediaUrl, parseRichText, pick, safeHref, type SiteLocale } from './text';

/** Plain text of a restricted-markdown answer (what a reader sees, no markup), for FAQPage. */
export function plainText(source: string): string {
  return parseRichText(source).map((b) => (b.t === 'p' ? b.inline.map((i) => i.v).join('') : b.items.map((it) => it.map((i) => i.v).join('')).join('; '))).join('\n').trim();
}

/** Meta description when the company set none: the page's hero subtitle, else the start of its first about/text section, cut at 160 characters. Only text the page shows. */
export function fallbackDescription(page: SitePage | undefined, locale: SiteLocale): string | undefined {
  for (const raw of page?.sections ?? []) {
    const s = parseSection(raw);
    const text = s?.type === 'hero' ? pick(s.content.subtitle, locale) : s?.type === 'about' || s?.type === 'rich_text' ? plainText(pick(s.content.body, locale)) : '';
    const flat = text.replace(/\s+/g, ' ').trim();
    if (flat) return flat.length > 160 ? `${flat.slice(0, 157).trimEnd()}...` : flat;
  }
  return undefined;
}

/** Image for link previews: the page's hero picture, else the logo. SVG is refused by mediaUrl (previews do not render it). */
export function shareImage(data: PublicSite, page: SitePage | undefined, supabaseUrl: string): { url: string; width?: number; height?: number } | null {
  const ids: (string | null | undefined)[] = [];
  for (const raw of page?.sections ?? []) {
    const s = parseSection(raw);
    if (s?.type === 'hero') ids.push(s.content.image_media_id);
  }
  ids.push(data.site.settings.logo_media_id);
  for (const id of ids) {
    const m = id ? data.site.media[id] : undefined;
    const url = mediaUrl(supabaseUrl, m);
    if (url) return { url, ...(m?.width && m?.height ? { width: m.width, height: m.height } : {}) };
  }
  return null;
}

export interface SiteLdInput { data: PublicSite; page: SitePage | undefined; pageSlug: string | null; locale: SiteLocale; supabaseUrl: string; homeUrl: string; pageUrl: string }

/**
 * Structured data for one company page. Only what the page shows or the company published:
 *  - Organization (name, logo, contact details, https social profiles) on every page,
 *  - BreadcrumbList on inner pages,
 *  - FAQPage built from the FAQ section's own visible questions and answers.
 * No ratings, prices or opening hours: those are not marked up because they are not stable published facts here.
 */
export function siteJsonLd({ data, page, pageSlug, locale, supabaseUrl, homeUrl, pageUrl }: SiteLdInput): object {
  const st = data.site.settings;
  const name = pick(st.site_title, locale) || data.company.name;
  const logo = mediaUrl(supabaseUrl, st.logo_media_id ? data.site.media[st.logo_media_id] : undefined);
  const phone = st.contact_phone?.trim(), email = st.contact_email?.trim();
  const sameAs = Object.values(st.social_links ?? {}).flatMap((v) => { const h = safeHref(v); return h?.startsWith('https://') ? [h] : []; });
  const org: Record<string, unknown> = {
    '@type': 'Organization', '@id': `${homeUrl}#organization`, name, url: homeUrl,
    ...(logo ? { logo } : {}),
    ...(phone || email ? { contactPoint: { '@type': 'ContactPoint', contactType: 'customer service', ...(phone ? { telephone: phone } : {}), ...(email ? { email } : {}) } } : {}),
    ...(sameAs.length ? { sameAs } : {}),
  };
  const graph: Record<string, unknown>[] = [org];
  if (pageSlug !== null && page) {
    graph.push({
      '@type': 'BreadcrumbList',
      itemListElement: [
        { '@type': 'ListItem', position: 1, name, item: homeUrl },
        { '@type': 'ListItem', position: 2, name: pick(page.title, locale) || pageSlug, item: pageUrl },
      ],
    });
  }
  const faq = (page?.sections ?? []).flatMap((raw) => {
    const s = parseSection(raw);
    return s?.type === 'faq' ? (s.content.items ?? []) : [];
  }).flatMap((it) => {
    const q = pick(it.question, locale).trim(), a = plainText(pick(it.answer, locale));
    return q && a ? [{ '@type': 'Question', name: q, acceptedAnswer: { '@type': 'Answer', text: a } }] : [];
  });
  if (faq.length) graph.push({ '@type': 'FAQPage', mainEntity: faq });
  return { '@context': 'https://schema.org', '@graph': graph };
}
