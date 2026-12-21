import { describe, expect, it } from 'vitest';
import { layoutWrite, type SectionLayout } from './section-layout';
import { addText, commit, moveBy, newId, place, redo, remove, resizeBy, setRows, start, undo } from './layout-edit';

const empty: SectionLayout = { rows: 8, elements: [] };
describe('layout edits', () => {
  it('add, move and resize stay inside the grid and pass the strict schema', () => {
    let l = addText(empty, newId(empty));
    l = moveBy(l, 'e1', -5, -5); expect(l.elements[0]).toMatchObject({ x: 0, y: 0 });
    l = moveBy(l, 'e1', 99, 99); expect(l.elements[0]).toMatchObject({ x: 6, y: 6 });
    l = resizeBy(l, 'e1', 99, 99); expect(l.elements[0]).toMatchObject({ x: 0, w: 12, h: 8 });
    l = place(l, 'e1', 11, 7, 12, 99);
    expect(layoutWrite.safeParse(l).success).toBe(true);
  });
  it('rows never go below the lowest element', () => {
    const l = place(addText(empty, 'e1'), 'e1', 0, 5, 6, 2);
    expect(setRows(l, 4).rows).toBe(7);
    expect(setRows(l, 500).rows).toBe(80);
  });
  it('ids are unique and the element cap holds', () => {
    let l = empty;
    for (let i = 0; i < 45; i++) l = addText(l, newId(l));
    expect(l.elements).toHaveLength(40);
    expect(new Set(l.elements.map((e) => e.id)).size).toBe(40);
    expect(layoutWrite.safeParse(l).success).toBe(true);
  });
  it('undo and redo walk the history; a new edit clears redo', () => {
    let h = start(empty);
    h = commit(h, addText(h.now, 'e1')); h = commit(h, remove(h.now, 'e1'));
    h = undo(h); expect(h.now.elements).toHaveLength(1);
    h = redo(h); expect(h.now.elements).toHaveLength(0);
    h = undo(h); h = commit(h, addText(h.now, 'e2')); expect(h.future).toHaveLength(0);
  });
});
