import type { Metadata } from 'next';
import { Agents } from '@/features/agents-page/Agents';
import { agentsMetadata } from '@/features/agents-page/metadata';

/** "/en/agents" - for sales agents and ticket offices, in English. Arabic is "/agents". */
export const dynamic = 'force-dynamic'; // the contact email and phone come from the environment
export const generateMetadata = (): Metadata => agentsMetadata('en');
export default function AgentsEnPage() { return <Agents locale="en" />; }
