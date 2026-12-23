import type { Metadata } from 'next';
import { Agents } from '@/features/agents-page/Agents';
import { agentsMetadata } from '@/features/agents-page/metadata';

/** "/agents" - for sales agents and ticket offices, in Arabic. English is "/en/agents". The portal itself lives at "/agent". */
export const dynamic = 'force-dynamic'; // the contact email and phone come from the environment
export const generateMetadata = (): Metadata => agentsMetadata('ar');
export default function AgentsPage() { return <Agents locale="ar" />; }
