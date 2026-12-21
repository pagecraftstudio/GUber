'use client';
import { useActionState } from 'react';
import { EmptyState, ErrorState } from '@/ds/feedback/States';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { formatDate } from '@/ds/format';
import { Button } from '@/ds/primitives/Button';
import { IDLE } from '@/features/admin/action-state';
import { createAgentAction, setAgentStatusAction } from '@/features/agents/actions';
import type { AgentRow, AgentStatus } from '@/features/agents/schema';
import { AdminField, useFormDraft } from './fields';

const NEXT: Record<AgentStatus, { status: 'active' | 'suspended' | 'terminated'; label: string }[]> = {
  pending: [{ status: 'active', label: 'Approve' }, { status: 'terminated', label: 'Reject' }],
  active: [{ status: 'suspended', label: 'Suspend' }, { status: 'terminated', label: 'Terminate' }],
  suspended: [{ status: 'active', label: 'Reactivate' }, { status: 'terminated', label: 'Terminate' }],
  terminated: [],
};
const NOTICE = { saved: { tone: 'success', text: 'Agent updated.' }, error: { tone: 'error', text: 'That change could not be made. Reload and try again.' } } as const;

function CreateAgentForm() {
  const [state, action, pending] = useActionState(createAgentAction, IDLE);
  const d = useFormDraft();
  const e = state.fields ?? {};
  return (
    <form action={action} onSubmit={d.onSubmit} className="space-y-3 rounded-ds-md border border-line-default bg-surface-card p-4">
      <h2 className="text-base font-medium text-ink-primary">New sales agent</h2>
      {state.status === 'ok' ? <InlineAlert tone="success">{state.message}</InlineAlert> : null}
      {state.status === 'error' && Object.keys(e).length === 0 ? <InlineAlert tone="error">{state.message}</InlineAlert> : null}
      <div className="grid gap-3 sm:grid-cols-2">
        <AdminField label="Agent name" name="name" required maxLength={120} defaultValue={d.value('name')} error={e.name} />
        <AdminField label="Owner account email" name="ownerEmail" type="email" required maxLength={200} defaultValue={d.value('ownerEmail')} error={e.ownerEmail}
          hint="The owner must already have an account." />
        <AdminField label="Legal name" name="legalName" maxLength={200} defaultValue={d.value('legalName')} error={e.legalName} />
        <AdminField label="Phone" name="phone" type="tel" maxLength={30} defaultValue={d.value('phone')} error={e.phone} />
        <AdminField label="Contact email" name="email" type="email" maxLength={200} defaultValue={d.value('email')} error={e.email} />
        <AdminField label="Business type" name="businessType" maxLength={60} defaultValue={d.value('businessType')} error={e.businessType} />
        <AdminField label="Tax number" name="taxNumber" maxLength={40} defaultValue={d.value('taxNumber')} error={e.taxNumber} />
      </div>
      <Button type="submit" disabled={pending}>{pending ? 'Creating…' : 'Create agent'}</Button>
    </form>
  );
}

export function AgentsAdminView({ result, isSuper, notice }: { result: { data: AgentRow[] } | { error: string }; isSuper: boolean; notice: 'saved' | 'error' | null }) {
  return (
    <div className="space-y-6">
      <h1 className="text-2xl font-medium text-ink-primary">Sales agents</h1>
      {notice ? <InlineAlert tone={NOTICE[notice].tone}>{NOTICE[notice].text}</InlineAlert> : null}
      {isSuper ? <CreateAgentForm /> : null}
      {'error' in result ? <ErrorState title="Agents could not be loaded" description={result.error} /> : result.data.length === 0 ? (
        <EmptyState title="No sales agents yet" description="Agents you create appear here. A new agent stays pending until you approve it." />
      ) : (
        <ul className="space-y-3">
          {result.data.map((a) => (
            <li key={a.id} className="flex flex-wrap items-center justify-between gap-3 rounded-ds-md border border-line-default bg-surface-card p-4">
              <div className="min-w-0 space-y-0.5">
                <p className="text-base font-medium text-ink-primary"><bdi>{a.name}</bdi> <span className="ms-2 rounded-ds-sm border border-line-default px-1.5 py-0.5 text-[12px] font-normal text-ink-secondary">{a.status}</span></p>
                <p className="text-sm text-ink-secondary">Owner <bdi>{a.ownerEmail ?? 'none'}</bdi> · {a.staffCount} staff</p>
                <p className="text-[13px] text-ink-muted tabular-nums">Created {formatDate(a.createdAt, 'en', { style: 'long' })}</p>
              </div>
              {isSuper ? (
                <div className="flex flex-wrap gap-2">
                  {NEXT[a.status].map((n) => (
                    <form key={n.status} action={setAgentStatusAction}>
                      <input type="hidden" name="agentId" value={a.id} /><input type="hidden" name="status" value={n.status} />
                      <Button type="submit" variant="secondary">{n.label}</Button>
                    </form>
                  ))}
                </div>
              ) : null}
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
