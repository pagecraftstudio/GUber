import type { Metadata } from 'next';
import { UniversityPageView, universityMetadata } from '@/features/university-pages/page';

type Props = { params: Promise<{ slug: string }> };
export async function generateMetadata({ params }: Props): Promise<Metadata> { return universityMetadata((await params).slug, 'ar'); }
export default async function Page({ params }: Props) { return <UniversityPageView slugParam={(await params).slug} locale="ar" />; }
