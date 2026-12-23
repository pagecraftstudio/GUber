import type { Lang } from '@/ds/format';
import { cx, FOCUS } from '@/ds/primitives/cx';
import { setAgentLanguageAction } from '@/features/agents/portal/language-action';
import { AGENT_TEXT } from '@/features/agents/portal/text';

/** A plain form (works without JavaScript), labelled in the language you would switch TO. */
export function AgentLangToggle({ lang }: { lang: Lang }) {
  const other: Lang = lang === 'ar' ? 'en' : 'ar';
  return (
    <form action={setAgentLanguageAction}>
      <input type="hidden" name="lang" value={other} />
      <button type="submit" lang={other} aria-label={`${AGENT_TEXT[lang].nav.language}: ${AGENT_TEXT[lang].nav.switchTo}`}
        className={cx('inline-flex min-h-9 items-center rounded-ds-md border border-line-default bg-surface-card px-3 text-sm text-ink-primary hover:bg-surface-sunken', FOCUS)}>
        {AGENT_TEXT[lang].nav.switchTo}
      </button>
    </form>
  );
}
