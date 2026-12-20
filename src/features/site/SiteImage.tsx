import Image from 'next/image';

/**
 * Company picture through the Next.js optimizer (resized, WebP/AVIF) instead of the multi-MB original. Width/height are the stored size when known,
 * else a 16:9 default that the CSS (object-cover) fits. `fill` is for banners that cover their parent. Raster only: SVG never reaches here (mediaUrl refuses it).
 */
export function SiteImage({ src, alt, width, height, fill, sizes, priority, className, style }: { src: string; alt: string; width?: number; height?: number; fill?: boolean; sizes: string; priority?: boolean; className?: string; style?: React.CSSProperties }) {
  return fill
    ? <Image src={src} alt={alt} fill sizes={sizes} priority={priority} className={className} {...(style ? { style } : {})} />
    : <Image src={src} alt={alt} width={width ?? 1200} height={height ?? 675} sizes={sizes} priority={priority} className={className} {...(style ? { style } : {})} />;
}
