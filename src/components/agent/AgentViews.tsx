import { EmptyState, ErrorState } from '@/ds/feedback/States';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { Button } from '@/ds/primitives/Button';
import { Field } from '@/ds/primitives/Field';
import { Input, Select } from '@/ds/primitives/Input';
import { addUserAction, saveBranchAction, setUserAction, setUserBranchesAction } from '@/features/agents/portal/actions';
import { AGENT_ROLES, type AgentAgreement, type Branch, type TeamMember } from '@/features/agents/portal/schema';

const NOTICE: Record<string, { tone: 'success' | 'error'; text: string }> = {
  saved: { tone: 'success', text: 'Saved.' },
  exists: { tone: 'error', text: 'That person is already on the team.' },
  missing: { tone: 'error', text: 'No account found with that email. Ask them to register first.' },
  rule: { tone: 'error', text: 'That change is not allowed. An agent needs at least one active owner, and only an owner can change owners.' },
  error: { tone: 'error', text: 'That could not be saved. Check the details and try again.' },
};
const Notice = ({ n }: { n: string | null }) => (n && NOTICE[n] ? <InlineAlert tone={NOTICE[n].tone}>{NOTICE[n].text}</InlineAlert> : null);
const roleLabel = (r: string) => r.replace('_', ' ');
const roleOptions = AGENT_ROLES.map((r) => <option key={r} value={r}>{roleLabel(r)}</option>);

export function OverviewView({ agentName, role, permissions }: { agentName: string; role: string; permissions: ReadonlySet<string> }) {
  return (
    <div className="space-y-3">
      <h1 className="text-2xl font-medium text-ink-primary"><bdi>{agentName}</bdi></h1>
      <p className="text-sm text-ink-secondary">You are signed in as {roleLabel(role)}. You can {permissions.has('agent.users.manage') ? 'manage branches and your team' : 'view branches'}.</p>
      <EmptyState title="Selling trips comes next" description="Trip search, bookings and tickets will appear here once your company agreements are set up." />
    </div>
  );
}

function BranchForm({ b }: { b?: Branch }) {
  return (
    <form action={saveBranchAction} className="grid gap-3 rounded-ds-md border border-line-default bg-surface-card p-4 sm:grid-cols-2">
      {b ? <input type="hidden" name="branchId" value={b.id} /> : null}
      <Field label="Branch name" required><Input name="name" required maxLength={120} defaultValue={b?.name} /></Field>
      <Field label="Phone"><Input name="phone" type="tel" dir="ltr" maxLength={30} defaultValue={b?.phone ?? ''} /></Field>
      <Field label="City"><Input name="city" maxLength={80} defaultValue={b?.city ?? ''} /></Field>
      <Field label="Governorate"><Input name="governorate" maxLength={80} defaultValue={b?.governorate ?? ''} /></Field>
      <Field label="Address" className="sm:col-span-2"><Input name="address" maxLength={300} defaultValue={b?.address ?? ''} /></Field>
      <Field label="Status"><Select name="status" defaultValue={b?.status ?? 'active'}><option value="active">Active</option><option value="inactive">Inactive</option></Select></Field>
      <div className="flex items-end"><Button type="submit">{b ? 'Save branch' : 'Add branch'}</Button></div>
    </form>
  );
}

export function BranchesView({ branches, canManage, notice }: { branches: Branch[] | { error: string }; canManage: boolean; notice: string | null }) {
  return (
    <div className="space-y-6">
      <h1 className="text-2xl font-medium text-ink-primary">Branches</h1>
      <Notice n={notice} />
      {'error' in branches ? <ErrorState title="Branches could not be loaded" description={branches.error} /> : branches.length === 0 ? <EmptyState title="No branches yet" description={canManage ? 'Add your first branch below.' : 'No branch is assigned to you yet. Ask your manager.'} /> : (
        <ul className="space-y-3">
          {branches.map((b) => (
            <li key={b.id} className="space-y-2">
              {canManage ? <details className="rounded-ds-md border border-line-default bg-surface-card"><summary className="cursor-pointer p-4 text-base font-medium"><bdi>{b.name}</bdi> <span className="ms-2 text-sm font-normal text-ink-secondary">{b.city ?? ''} {b.status === 'inactive' ? '· inactive' : ''}</span></summary><div className="p-4 pt-0"><BranchForm b={b} /></div></details>
                : <p className="rounded-ds-md border border-line-default bg-surface-card p-4 text-base font-medium"><bdi>{b.name}</bdi> <span className="ms-2 text-sm font-normal text-ink-secondary">{b.city ?? ''}</span></p>}
            </li>
          ))}
        </ul>
      )}
      {canManage ? <section className="space-y-3"><h2 className="text-lg font-medium">Add a branch</h2><BranchForm /></section> : null}
    </div>
  );
}

export function TeamView({ team, branches, notice }: { team: TeamMember[] | { error: string }; branches: Branch[]; notice: string | null }) {
  return (
    <div className="space-y-6">
      <h1 className="text-2xl font-medium text-ink-primary">Team</h1>
      <Notice n={notice} />
      <form action={addUserAction} className="grid gap-3 rounded-ds-md border border-line-default bg-surface-card p-4 sm:grid-cols-3">
        <Field label="Account email" required hint="They must already have an account."><Input name="email" type="email" dir="ltr" required maxLength={200} /></Field>
        <Field label="Role"><Select name="role" defaultValue="sales_agent">{roleOptions}</Select></Field>
        <div className="flex items-end"><Button type="submit">Add to team</Button></div>
      </form>
      {'error' in team ? <ErrorState title="The team could not be loaded" description={team.error} /> : (
        <ul className="space-y-3">
          {team.map((m) => (
            <li key={m.id} className="space-y-3 rounded-ds-md border border-line-default bg-surface-card p-4">
              <p className="text-base font-medium"><bdi>{m.fullName || m.email}</bdi> <span className="ms-2 text-sm font-normal text-ink-secondary" dir="ltr">{m.email}</span></p>
              <form action={setUserAction} className="flex flex-wrap items-end gap-3">
                <input type="hidden" name="agentUserId" value={m.id} />
                <Field label="Role"><Select name="role" defaultValue={m.role}>{roleOptions}</Select></Field>
                <Field label="Status"><Select name="status" defaultValue={m.status}><option value="active">Active</option><option value="disabled">Disabled</option></Select></Field>
                <Button type="submit" variant="secondary">Save</Button>
              </form>
              {m.role === 'sales_agent' || m.role === 'accountant' ? (
                <form action={setUserBranchesAction} className="space-y-2">
                  <input type="hidden" name="agentUserId" value={m.id} />
                  <fieldset className="flex flex-wrap gap-3"><legend className="mb-1 text-sm text-ink-secondary">Works in these branches</legend>
                    {branches.map((b) => <label key={b.id} className="flex items-center gap-2 text-sm"><input type="checkbox" name="branchIds" value={b.id} defaultChecked={m.branchIds.includes(b.id)} /><bdi>{b.name}</bdi></label>)}
                    {branches.length === 0 ? <span className="text-sm text-ink-muted">Add a branch first.</span> : null}
                  </fieldset>
                  <Button type="submit" variant="secondary">Save branches</Button>
                </form>
              ) : <p className="text-sm text-ink-secondary">Works in every branch.</p>}
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}

const pct = (n: number) => `${+(n * 100).toFixed(2)}%`;
const STATE: Record<string, string> = { proposed: 'Waiting for the company', active: 'Active', suspended: 'Suspended', terminated: 'Ended', declined: 'Declined' };

export function AgreementsView({ agreements }: { agreements: AgentAgreement[] | { error: string } }) {
  return (
    <div className="space-y-4">
      <h1 className="text-2xl font-medium text-ink-primary">Agreements</h1>
      {'error' in agreements ? <ErrorState title="Agreements could not be loaded" description={agreements.error} /> : agreements.length === 0 ? (
        <EmptyState title="No agreements yet" description="MALAKY proposes an agreement with each company. It appears here and becomes active when the company accepts." />
      ) : (
        <ul className="space-y-3">
          {agreements.map((a) => (
            <li key={a.id} className="rounded-ds-md border border-line-default bg-surface-card p-4">
              <p className="text-base font-medium text-ink-primary"><bdi>{a.companyName}</bdi> <span className="ms-2 rounded-ds-sm border border-line-default px-1.5 py-0.5 text-[12px] font-normal text-ink-secondary">{STATE[a.status] ?? a.status}</span></p>
              <p className="text-sm text-ink-secondary tabular-nums">Commission {pct(a.rate)} · {a.modes.join(', ')} · settled {a.cycle} · {a.routeCount} {a.routeCount === 1 ? 'route' : 'routes'}</p>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
