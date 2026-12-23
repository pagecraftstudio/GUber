import type { MetadataRoute } from 'next';
import { readTenantConfig } from '@/lib/tenant/config';

/** AI search/citation crawlers, named so the intent is explicit (they already fall under '*'). Same rules as everyone else. */
const AI_BOTS = ['OAI-SearchBot', 'GPTBot', 'PerplexityBot', 'Google-Extended', 'ClaudeBot'];

/**
 * Platform host robots.txt (marketplace). Tenant hosts never reach this file: the proxy rewrites their /robots.txt to /s/<slug>/robots.txt.
 * Path mode (preview/staging domains) disallows everything; subdomain mode lets the public marketplace pages be crawled and keeps the
 * signed-in areas out.
 */
export function platformRobots(env: Record<string, string | undefined>): MetadataRoute.Robots {
  const cfg = readTenantConfig(env);
  if (cfg.mode === 'path') return { rules: { userAgent: '*', disallow: '/' } };
  return {
    rules: { userAgent: ['*', ...AI_BOTS], allow: '/', disallow: ['/api/', '/dashboard', '/agent/', '/agent$', '/driver', '/admin', '/my-bookings', '/my-subscriptions', '/auth/', '/company/', '/s/'] },
    sitemap: `${cfg.siteUrl}/sitemap.xml`,
  };
}

export default function robots(): MetadataRoute.Robots { return platformRobots(process.env); }
