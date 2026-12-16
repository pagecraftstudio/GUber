/** Language of a public page, from its path alone. Only the server-rendered Arabic pages ("/", "/book", "/partners", "/routes") are Arabic; every other path keeps the layout default. */
export const PAGE_LANG_HEADER = 'x-masar-lang';
const AR = ['/', '/book', '/partners', '/routes'];

export function pageLang(pathname: string): 'ar' | 'en' | null {
  if (pathname === '/en' || pathname.startsWith('/en/')) return 'en';
  return AR.some((p) => pathname === p || (p !== '/' && pathname.startsWith(`${p}/`))) ? 'ar' : null;
}
