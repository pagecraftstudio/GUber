export type Localized = { ar?: string; en?: string } | null;
export type SocialLinks = Partial<Record<'facebook' | 'instagram' | 'x' | 'tiktok' | 'youtube' | 'linkedin' | 'telegram', string>>;

export type WebsiteSettingsRow = {
  is_published: boolean;
  site_title: Localized;
  meta_description: Localized;
  logo_media_id: string | null;
  favicon_media_id: string | null;
  primary_color: string;
  secondary_color: string;
  font_heading: string;
  button_style: string;
  font_body: string;
  nav_bg: string | null;
  nav_text: string | null;
  logo_height: number | null;
  contact_email: string | null;
  contact_phone: string | null;
  contact_whatsapp: string | null;
  contact_address: Localized;
  social_links: SocialLinks;
  footer_text: Localized;
  updated_at: string;
};

export type WebsiteSettings = {
  /** False until the company publishes (Phase 7 snapshot RPC). Not writable here. */
  isPublished: boolean;
  siteTitle: Localized;
  metaDescription: Localized;
  logoMediaId: string | null;
  faviconMediaId: string | null;
  primaryColor: string;
  secondaryColor: string;
  fontHeading: string;
  buttonStyle: string;
  fontBody: string;
  /** Header look (0127). null = the platform look. */
  navBg: string | null;
  navText: string | null;
  logoHeight: number | null;
  contactEmail: string | null;
  contactPhone: string | null;
  contactWhatsapp: string | null;
  contactAddress: Localized;
  socialLinks: SocialLinks;
  footerText: Localized;
  /** null when the row has never been saved (the values above are then the database defaults). */
  updatedAt: string | null;
};

export const WEBSITE_SELECT =
  'is_published,site_title,meta_description,logo_media_id,favicon_media_id,primary_color,secondary_color,font_heading,font_body,button_style,nav_bg,nav_text,logo_height,contact_email,contact_phone,contact_whatsapp,contact_address,social_links,footer_text,updated_at';

/** Mirrors the column defaults in migration 0003 for a company that has not saved settings yet. */
export const DEFAULT_WEBSITE_SETTINGS: WebsiteSettings = {
  isPublished: false,
  siteTitle: null,
  metaDescription: null,
  logoMediaId: null,
  faviconMediaId: null,
  primaryColor: '#1d4ed8',
  secondaryColor: '#0f172a',
  fontHeading: 'plex',
  fontBody: 'plex',
  buttonStyle: 'soft',
  navBg: null,
  navText: null,
  logoHeight: null,
  contactEmail: null,
  contactPhone: null,
  contactWhatsapp: null,
  contactAddress: null,
  socialLinks: {},
  footerText: null,
  updatedAt: null,
};

export const toWebsiteSettings = (r: WebsiteSettingsRow): WebsiteSettings => ({
  isPublished: r.is_published,
  siteTitle: r.site_title,
  metaDescription: r.meta_description,
  logoMediaId: r.logo_media_id,
  faviconMediaId: r.favicon_media_id,
  primaryColor: r.primary_color,
  secondaryColor: r.secondary_color,
  fontHeading: r.font_heading,
  buttonStyle: r.button_style,
  navBg: r.nav_bg,
  navText: r.nav_text,
  logoHeight: r.logo_height,
  fontBody: r.font_body,
  contactEmail: r.contact_email,
  contactPhone: r.contact_phone,
  contactWhatsapp: r.contact_whatsapp,
  contactAddress: r.contact_address,
  socialLinks: r.social_links ?? {},
  footerText: r.footer_text,
  updatedAt: r.updated_at,
});
