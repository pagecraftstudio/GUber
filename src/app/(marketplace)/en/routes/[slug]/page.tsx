import type { Metadata } from 'next';
import { RoutePageView, routeMetadata } from '@/features/route-pages/page';

type Props = { params: Promise<{ slug: string }> };
export async function generateMetadata({ params }: Props): Promise<Metadata> { return routeMetadata((await params).slug, 'en'); }
export default async function Page({ params }: Props) { return <RoutePageView slugParam={(await params).slug} locale="en" />; }
