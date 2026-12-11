// @vitest-environment jsdom
import { afterEach, describe, expect, it } from 'vitest';
import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import { PlaceField } from './PlaceField';
import type { Place } from '@/features/places/types';

const places: Place[] = [
  { id: '11111111-1111-4111-8111-111111111111', kind: 'governorate', parentId: '00000000-0000-4000-8000-000000000000', slug: 'fayoum', nameAr: 'الفيوم', nameEn: 'Fayoum' },
  { id: '22222222-2222-4222-8222-222222222222', kind: 'city', parentId: '11111111-1111-4111-8111-111111111111', slug: 'fayoum', nameAr: 'الفيوم', nameEn: 'Fayoum City' },
];

afterEach(cleanup);
describe('PlaceField', () => {
  it('picking governorate then city fills the text, which stays editable', () => {
    render(<PlaceField name="originName" label="Origin" places={places} />);
    const city = screen.getByLabelText(/Origin: /, { selector: 'select:disabled' });
    expect((city as HTMLSelectElement).disabled).toBe(true);
    fireEvent.change(screen.getAllByRole('combobox')[0]!, { target: { value: places[0]!.id } });
    fireEvent.change(screen.getAllByRole('combobox')[1]!, { target: { value: places[1]!.id } });
    const input = screen.getByRole('textbox') as HTMLInputElement;
    expect(input.value).toBe('Fayoum City');
    fireEvent.change(input, { target: { value: 'Galala University' } });
    expect(input.value).toBe('Galala University');
  });
  it('without places it is a plain text field', () => {
    render(<PlaceField name="originName" label="Origin" places={[]} />);
    expect(screen.queryAllByRole('combobox')).toHaveLength(0);
  });
});
