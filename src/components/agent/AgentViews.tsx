import { EmptyState, ErrorState } from '@/ds/feedback/States';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { Button } from '@/ds/primitives/Button';
import { Field } from '@/ds/primitives/Field';
import { Input, Select } from '@/ds/primitives/Input';
import { addUserAction, saveBranchAction, setUserAction, setUserBranchesAction } from '@/features/agents/portal/actions';
import type { Lang } from '@/ds/format';
import { AGENT_TEXT, type AgentText } from '@/features/agents/portal/text';
import { AGENT_ROLES, type AgentAgreement, type Branch, type TeamMember } from '@/features/agents/portal/schema';

const NOTICE_TONE: Record<string, 'success' | 'error'> = { saved: 'success', exists: 'error', missing: 'error', rule: 'error', error: 'error' };
const Notice = ({ n, t }: { n: string | null; t: AgentText }) => (n && NOTICE_TONE[n] ? <InlineAlert tone={NOTICE_TONE[n]}>{t.notice[n as keyof AgentText['notice']]}</InlineAlert> : null);
const roleOptions = (t: AgentText) => AGENT_ROLES.map((r) => <option key={r} value={r}>{t.roles[r] ?? r}</option>);

export function OverviewView({ agentName, role, permissions, lang = 'en' }: { agentName: string; role: string; permissions: ReadonlySet<string>; lang?: Lang }) {
  const t = AGENT_TEXT[lang];
  return (
    <div className="space-y-3">
      <h1 className="text-2xl font-medium text-ink-primary"><bdi>{agentName}</bdi></h1>
      <p className="text-sm text-ink-secondary">{t.overview.signedIn(t.roles[role] ?? role, permissions.has('agent.users.manage'))}</p>
      <EmptyState title={t.overview.soonTitle} description={t.overview.soonBody} />
    </div>
  );
}

function BranchForm({ b, t }: { b?: Branch; t: AgentText }) {
  const x = t.branches;
  return (
    <form action={saveBranchAction} className="grid gap-3 rounded-ds-md border border-line-default bg-surface-card p-4 sm:grid-cols-2">
      {b ? <input type="hidden" name="branchId" value={b.id} /> : null}
      <Field label={x.name} required><Input name="name" required maxLength={120} defaultValue={b?.name} /></Field>
      <Field label={x.phone}><Input name="phone" type="tel" dir="ltr" maxLength={30} defaultValue={b?.phone ?? ''} /></Field>
      <Field label={x.city}><Input name="city" maxLength={80} defaultValue={b?.city ?? ''} /></Field>
      <Field label={x.governorate}><Input name="governorate" maxLength={80} defaultValue={b?.governorate ?? ''} /></Field>
      <Field label={x.address} className="sm:col-span-2"><Input name="address" maxLength={300} defaultValue={b?.address ?? ''} /></Field>
      <Field label={x.status}><Select name="status" defaultValue={b?.status ?? 'active'}><option value="active">{t.common.active}</option><option value="inactive">{t.common.inactive}</option></Select></Field>
      <div className="flex items-end"><Button type="submit">{b ? x.saveBranch : x.addBranch}</Button></div>
    </form>
  );
}

export function BranchesView({ branches, canManage, notice, lang = 'en' }: { branches: Branch[] | { error: string }; canManage: boolean; notice: string | null; lang?: Lang }) {
  const t = AGENT_TEXT[lang];
  const x = t.branches;
  return (
    <div className="space-y-6">
      <h1 className="text-2xl font-medium text-ink-primary">{x.title}</h1>
      <Notice n={notice} t={t} />
      {'error' in branches ? <ErrorState title={x.loadFail} description={branches.error} /> : branches.length === 0 ? <EmptyState title={x.none} description={canManage ? x.noneManage : x.noneView} /> : (
        <ul className="space-y-3">
          {branches.map((b) => (
            <li key={b.id} className="space-y-2">
              {canManage ? <details className="rounded-ds-md border border-line-default bg-surface-card"><summary className="cursor-pointer p-4 text-base font-medium"><bdi>{b.name}</bdi> <span className="ms-2 text-sm font-normal text-ink-secondary">{b.city ?? ''} {b.status === 'inactive' ? x.inactiveTag : ''}</span></summary><div className="p-4 pt-0"><BranchForm b={b} t={t} /></div></details>
                : <p className="rounded-ds-md border border-line-default bg-surface-card p-4 text-base font-medium"><bdi>{b.name}</bdi> <span className="ms-2 text-sm font-normal text-ink-secondary">{b.city ?? ''}</span></p>}
            </li>
          ))}
        </ul>
      )}
      {canManage ? <section className="space-y-3"><h2 className="text-lg font-medium">{x.addTitle}</h2><BranchForm t={t} /></section> : null}
    </div>
  );
}

export function TeamView({ team, branches, notice, lang = 'en' }: { team: TeamMember[] | { error: string }; branches: Branch[]; notice: string | null; lang?: Lang }) {
  const t = AGENT_TEXT[lang];
  const x = t.team;
  return (
    <div className="space-y-6">
      <h1 className="text-2xl font-medium text-ink-primary">{x.title}</h1>
      <Notice n={notice} t={t} />
      <form action={addUserAction} className="grid gap-3 rounded-ds-md border border-line-default bg-surface-card p-4 sm:grid-cols-3">
        <Field label={x.email} required hint={x.emailHint}><Input name="email" type="email" dir="ltr" required maxLength={200} /></Field>
        <Field label={x.role}><Select name="role" defaultValue="sales_agent">{roleOptions(t)}</Select></Field>
        <div className="flex items-end"><Button type="submit">{x.add}</Button></div>
      </form>
      {'error' in team ? <ErrorState title={x.loadFail} description={team.error} /> : (
        <ul className="space-y-3">
          {team.map((m) => (
            <li key={m.id} className="space-y-3 rounded-ds-md border border-line-default bg-surface-card p-4">
              <p className="text-base font-medium"><bdi>{m.fullName || m.email}</bdi> <span className="ms-2 text-sm font-normal text-ink-secondary" dir="ltr">{m.email}</span></p>
              <form action={setUserAction} className="flex flex-wrap items-end gap-3">
                <input type="hidden" name="agentUserId" value={m.id} />
                <Field label={x.role}><Select name="role" defaultValue={m.role}>{roleOptions(t)}</Select></Field>
                <Field label={x.status}><Select name="status" defaultValue={m.status}><option value="active">{t.common.active}</option><option value="disabled">{t.common.disabled}</option></Select></Field>
                <Button type="submit" variant="secondary">{t.common.save}</Button>
              </form>
              {m.role === 'sales_agent' || m.role === 'accountant' ? (
                <form action={setUserBranchesAction} className="space-y-2">
                  <input type="hidden" name="agentUserId" value={m.id} />
                  <fieldset className="flex flex-wrap gap-3"><legend className="mb-1 text-sm text-ink-secondary">{x.worksIn}</legend>
                    {branches.map((b) => <label key={b.id} className="flex items-center gap-2 text-sm"><input type="checkbox" name="branchIds" value={b.id} defaultChecked={m.branchIds.includes(b.id)} /><bdi>{b.name}</bdi></label>)}
                    {branches.length === 0 ? <span className="text-sm text-ink-muted">{x.addBranchFirst}</span> : null}
                  </fieldset>
                  <Button type="submit" variant="secondary">{x.saveBranches}</Button>
                </form>
              ) : <p className="text-sm text-ink-secondary">{x.everyBranch}</p>}
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}

const pct = (n: number) => `${+(n * 100).toFixed(2)}%`;

export function AgreementsView({ agreements, lang = 'en' }: { agreements: AgentAgreement[] | { error: string }; lang?: Lang }) {
  const t = AGENT_TEXT[lang].agreements;
  return (
    <div className="space-y-4">
      <h1 className="text-2xl font-medium text-ink-primary">{t.title}</h1>
      {'error' in agreements ? <ErrorState title={t.loadFail} description={agreements.error} /> : agreements.length === 0 ? (
        <EmptyState title={t.none} description={t.noneBody} />
      ) : (
        <ul className="space-y-3">
          {agreements.map((a) => (
            <li key={a.id} className="rounded-ds-md border border-line-default bg-surface-card p-4">
              <p className="text-base font-medium text-ink-primary"><bdi>{a.companyName}</bdi> <span className="ms-2 rounded-ds-sm border border-line-default px-1.5 py-0.5 text-[12px] font-normal text-ink-secondary">{t.state[a.status] ?? a.status}</span></p>
              <p className="text-sm text-ink-secondary tabular-nums">{t.summary(pct(a.rate), a.modes.join(', '), a.cycle, a.routeCount)}</p>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
